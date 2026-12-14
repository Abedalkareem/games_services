// ignore_for_file: prefer_initializing_formals
import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../errors.dart';

/// A thin client for the [PlayFab REST API](https://learn.microsoft.com/rest/api/playfab/).
///
/// The app signs the player in and hands over the `SessionTicket`. This class
/// never logs in, creates an id or stores anything. Failures are thrown as
/// `PlatformException`s: `session_expired` when PlayFab rejects the ticket and
/// `request_failed` for everything else.
///
/// The REST groundwork is adapted from PR #230 by RealMeeseeks.
class PlayFabClient {
  PlayFabClient({
    required this.titleId,
    required String sessionTicket,
    http.Client? httpClient,
    this.requestTimeout = const Duration(seconds: 30),
  }) : _sessionTicket = sessionTicket,
       _http = httpClient ?? http.Client();

  /// The PlayFab title id.
  final String titleId;
  final String _sessionTicket;
  final http.Client _http;

  /// How long one HTTP request may take before it fails with `request_failed`.
  final Duration requestTimeout;

  String? _entityToken;
  ({String id, String type})? _entityKey;

  // Error names (and codes) from PlayFab's error list. Names are matched
  // first, the numeric code is the fallback.
  // https://learn.microsoft.com/gaming/playfab/api-references/global-api-method-error-codes
  //   NotAuthenticated 1074: the call needs a session ticket and has none.
  // Codes of the other names are from PlayFab's published SDK error enum
  // (https://github.com/PlayFab/JavaSDK/blob/master/PlayFabServerSDK/src/main/java/com/playfab/PlayFabErrors.java):
  //   InvalidSessionTicket 1100, ExpiredAuthToken 1153, InvalidAuthToken 1326,
  //   EntityTokenMissing 1334, EntityTokenInvalid 1335,
  //   EntityTokenExpired 1336, EntityTokenRevoked 1337.
  // Header names: X-Authorization (session ticket) and X-EntityToken, see
  // https://learn.microsoft.com/rest/api/playfab/client/account-management/get-player-profile
  // and https://learn.microsoft.com/rest/api/playfab/authentication/authentication/get-entity-token
  static const _sessionErrors = {
    'NotAuthenticated': 1074,
    'InvalidSessionTicket': 1100,
    'ExpiredAuthToken': 1153,
    'InvalidAuthToken': 1326,
  };
  static const _entityTokenErrors = {
    'EntityTokenMissing': 1334,
    'EntityTokenInvalid': 1335,
    'EntityTokenExpired': 1336,
    'EntityTokenRevoked': 1337,
  };

  String get _baseUrl => 'https://$titleId.playfabapi.com';

  /// The entity of the signed-in player, known after the first [entity] call.
  ({String id, String type})? get entityKey => _entityKey;

  /// Calls a `Client/*` endpoint with the session ticket.
  /// Returns the `data` of the response.
  Future<Map<String, dynamic>> client(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      return await _post(path, body, {'X-Authorization': _sessionTicket});
    } on _PlayFabError catch (e) {
      throw e.toPlatformException();
    }
  }

  /// The entity of the signed-in player. Fetches the entity token first if
  /// nothing called an entity endpoint yet.
  Future<({String id, String type})> ensureEntityKey() async {
    if (_entityKey == null) {
      try {
        await _fetchEntityToken();
      } on _PlayFabError catch (e) {
        throw e.toPlatformException(entityAuthMeansSession: true);
      }
    }
    return _entityKey!;
  }

  /// Calls an entity endpoint (`File/*`, `Object/*`, ...) with the entity
  /// token. The token is fetched on first use, cached, and fetched again once
  /// if PlayFab rejects it. Returns the `data` of the response.
  Future<Map<String, dynamic>> entity(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final token = _entityToken ?? await _fetchEntityToken();
      try {
        return await _post(path, body, {'X-EntityToken': token});
      } on _PlayFabError catch (e) {
        if (!e.isEntityAuthFailure) rethrow;
      }
      final fresh = await _fetchEntityToken();
      return await _post(path, body, {'X-EntityToken': fresh});
    } on _PlayFabError catch (e) {
      // A token that was just refreshed from a valid ticket and still fails
      // means the session itself is no longer good.
      throw e.toPlatformException(entityAuthMeansSession: true);
    }
  }

  Future<String> _fetchEntityToken() async {
    final data = await _post('/Authentication/GetEntityToken', const {}, {
      'X-Authorization': _sessionTicket,
    });
    final token = data['EntityToken'];
    final entity = data['Entity'];
    if (token is! String || entity is! Map || entity['Id'] is! String) {
      throw _PlayFabError(
        status: 200,
        message: 'GetEntityToken returned an unexpected response.',
      );
    }
    _entityToken = token;
    _entityKey = (id: entity['Id'] as String, type: '${entity['Type']}');
    return token;
  }

  /// PUTs [bytes] to an Azure blob upload [url] from `File/InitiateFileUploads`.
  Future<void> uploadBytes(String url, List<int> bytes) async {
    final http.Response response;
    try {
      response = await _http
          .put(
            Uri.parse(url),
            headers: {'x-ms-blob-type': 'BlockBlob'},
            body: bytes,
          )
          .timeout(requestTimeout);
    } on Exception catch (e) {
      throw _networkError(e);
    }
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw windowsError(
        GamesServicesWindowsErrorCode.requestFailed,
        'Upload failed with HTTP ${response.statusCode}.',
      );
    }
  }

  /// Downloads the bytes behind a `DownloadUrl` or an avatar URL.
  Future<Uint8List> downloadBytes(String url) async {
    final http.Response response;
    try {
      response = await _http.get(Uri.parse(url)).timeout(requestTimeout);
    } on Exception catch (e) {
      throw _networkError(e);
    }
    if (response.statusCode != 200) {
      throw windowsError(
        GamesServicesWindowsErrorCode.requestFailed,
        'Download failed with HTTP ${response.statusCode}.',
      );
    }
    return response.bodyBytes;
  }

  /// Downloads an image and returns it as base64. Images are optional extras,
  /// so any failure (bad URL, 404, timeout, no network) gives `null`.
  Future<String?> downloadImageBase64(String? url) async {
    if (url == null || url.isEmpty) return null;
    try {
      return base64Encode(await downloadBytes(url));
    } catch (_) {
      return null;
    }
  }

  /// Releases the underlying HTTP client.
  void close() => _http.close();

  PlatformException _networkError(Exception e) => windowsError(
    GamesServicesWindowsErrorCode.requestFailed,
    'Network request failed: ${_describe(e)}',
  );

  static String _describe(Exception e) =>
      e is http.ClientException ? e.message : '$e';

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
    Map<String, String> auth,
  ) async {
    final http.Response response;
    try {
      response = await _http
          .post(
            Uri.parse('$_baseUrl$path'),
            headers: {'Content-Type': 'application/json', ...auth},
            body: jsonEncode(body),
          )
          .timeout(requestTimeout);
    } on Exception catch (e) {
      throw _PlayFabError(
        status: 0,
        message: 'Network request failed: ${_describe(e)}',
      );
    }

    Map<String, dynamic> decoded = const {};
    try {
      if (response.body.isNotEmpty) {
        final json = jsonDecode(response.body);
        if (json is Map<String, dynamic>) decoded = json;
      }
    } on FormatException {
      // Not JSON (a proxy page, for instance). Handled as a plain failure.
    }

    if (response.statusCode != 200) {
      throw _PlayFabError(
        status: response.statusCode,
        name: decoded['error'] as String?,
        code: decoded['errorCode'] as int?,
        message:
            decoded['errorMessage'] as String? ??
            response.reasonPhrase ??
            'HTTP ${response.statusCode}',
      );
    }
    return (decoded['data'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  }
}

/// A failed PlayFab call, before it is mapped to a `PlatformException`.
class _PlayFabError implements Exception {
  _PlayFabError({
    required this.status,
    this.name,
    this.code,
    required this.message,
  });

  final int status;
  final String? name;
  final int? code;
  final String message;

  bool _matches(Map<String, int> errors) =>
      (name != null && errors.containsKey(name)) ||
      (code != null && errors.containsValue(code));

  bool get isSessionFailure => _matches(PlayFabClient._sessionErrors);

  /// The entity token (or the ticket behind it) was rejected.
  bool get isEntityAuthFailure =>
      isSessionFailure || _matches(PlayFabClient._entityTokenErrors);

  PlatformException toPlatformException({bool entityAuthMeansSession = false}) {
    final session =
        isSessionFailure || (entityAuthMeansSession && isEntityAuthFailure);
    return windowsError(
      session
          ? GamesServicesWindowsErrorCode.sessionExpired
          : GamesServicesWindowsErrorCode.requestFailed,
      session
          ? 'The PlayFab session ticket was rejected: $message'
          : 'PlayFab request failed: $message',
    );
  }
}

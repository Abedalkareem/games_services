import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:games_services_platform_interface/models.dart';

import '../errors.dart';
import 'playfab_client.dart';

/// Entity file holding the saved games index.
///
/// The index is a file and not an entity object because the entity object
/// docs only call objects "small JSON-serializable objects" and publish no
/// size limit
/// (https://learn.microsoft.com/gaming/playfab/features/data/entities/entity-objects),
/// while file size limits are configurable per title
/// (https://learn.microsoft.com/gaming/playfab/features/data/entities/entity-files).
/// Ten saves with descriptions must not hit an unknown object limit.
const savedGamesIndexFile = 'games_services_saves_index.json';

/// Saved games stored as PlayFab entity files, plus an index file.
///
/// Each save is the file `<hex of the name>.save` holding a JSON envelope
/// (`data`, `description`, `playedTimeMillis`, `modificationDate`,
/// `deviceName`, `coverImage` as base64). File names are limited to
/// `a-Z 0-9 ( ) _ - .`, so the name is hex encoded, as in PR #230 by
/// RealMeeseeks. The index file lists every save without its cover image,
/// so listing needs no file reads. The last write wins.
///
/// - https://learn.microsoft.com/rest/api/playfab/data/file/initiate-file-uploads
/// - https://learn.microsoft.com/rest/api/playfab/data/file/finalize-file-uploads
/// - https://learn.microsoft.com/rest/api/playfab/data/file/get-files
/// - https://learn.microsoft.com/rest/api/playfab/data/file/delete-files
class PlayFabSaves {
  PlayFabSaves(this._client);

  final PlayFabClient _client;

  // Writes read the profile version and the index, then write them back.
  // They run one after another so two saves started together keep both.
  Future<void> _tail = Future.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<String?> save({
    required String data,
    required String name,
    Uint8List? coverImage,
    String? description,
    Duration? playedTime,
  }) {
    final fileName = _fileName(name);
    return _serialized(() async {
      final entity = await _entity();
      final now = DateTime.now().millisecondsSinceEpoch;
      final device = _deviceName;
      final envelope = {
        'data': data,
        'description': description,
        'playedTimeMillis': playedTime?.inMilliseconds,
        'modificationDate': now,
        'deviceName': device,
        'coverImage': coverImage == null ? null : base64Encode(coverImage),
      };

      await _uploadFile(entity, fileName, utf8.encode(jsonEncode(envelope)));

      final index = await _readIndex(entity);
      index[name] = {
        'description': description,
        'playedTimeMillis': playedTime?.inMilliseconds,
        'modificationDate': now,
        'deviceName': device,
      };
      await _writeIndex(entity, index);
      return null;
    });
  }

  Future<String?> load(String name) async {
    final envelope = await _readEnvelope(await _entity(), _fileName(name));
    if (envelope == null) {
      throw windowsError(
        GamesServicesWindowsErrorCode.notFound,
        'No saved game named "$name".',
      );
    }
    return envelope['data'] as String?;
  }

  Future<String?> list({required bool ignoreImages}) async {
    final entity = await _entity();
    final files = await _fileMetadata(entity);
    final index = await _download(files[savedGamesIndexFile]) ?? {};
    final games = <Map>[];
    for (final item in index.entries) {
      final info = item.value is Map ? item.value as Map : const {};
      String? cover;
      if (!ignoreImages) {
        final envelope = await _download(files[_fileName(item.key)]);
        cover = envelope?['coverImage'] as String?;
      }
      games.add(
        SavedGame(
          item.key,
          (info['modificationDate'] as num?)?.toInt() ?? 0,
          '${info['deviceName'] ?? ''}',
          description: info['description'] as String?,
          timePlayed: info['playedTimeMillis'] == null
              ? null
              : Duration(
                  milliseconds: (info['playedTimeMillis'] as num).toInt(),
                ),
          coverImage: cover,
        ).toJson(),
      );
    }
    return jsonEncode(games);
  }

  Future<String?> delete(String name) {
    final fileName = _fileName(name);
    return _serialized(() async {
      final entity = await _entity();
      await _client.entity('/File/DeleteFiles', {
        'Entity': entity,
        'FileNames': [fileName],
      });
      final index = await _readIndex(entity);
      if (index.remove(name) != null) await _writeIndex(entity, index);
      return null;
    });
  }

  /// initiate, PUT, finalize for one file.
  Future<void> _uploadFile(
    Map<String, dynamic> entity,
    String fileName,
    List<int> bytes,
  ) async {
    final init = await _client.entity('/File/InitiateFileUploads', {
      'Entity': entity,
      'FileNames': [fileName],
    });
    final details = (init['UploadDetails'] as List? ?? const []);
    final url = details.isEmpty ? null : (details.first as Map)['UploadUrl'];
    if (url is! String) {
      throw windowsError(
        GamesServicesWindowsErrorCode.requestFailed,
        'InitiateFileUploads returned no upload URL.',
      );
    }
    await _client.uploadBytes(url, bytes);
    await _client.entity('/File/FinalizeFileUploads', {
      'Entity': entity,
      'FileNames': [fileName],
      'ProfileVersion': init['ProfileVersion'],
    });
  }

  Future<Map<String, dynamic>> _entity() async {
    final key = await _client.ensureEntityKey();
    return {'Id': key.id, 'Type': key.type};
  }

  Future<Map<String, dynamic>> _fileMetadata(
    Map<String, dynamic> entity,
  ) async {
    final data = await _client.entity('/File/GetFiles', {'Entity': entity});
    return (data['Metadata'] as Map?)?.cast<String, dynamic>() ?? const {};
  }

  Future<Map<String, dynamic>?> _readEnvelope(
    Map<String, dynamic> entity,
    String fileName,
  ) async => _download((await _fileMetadata(entity))[fileName]);

  Future<Map<String, dynamic>?> _download(Object? metadata) async {
    final url = metadata is Map ? metadata['DownloadUrl'] : null;
    if (url is! String) return null;
    final bytes = await _client.downloadBytes(url);
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      return decoded is Map ? decoded.cast<String, dynamic>() : null;
    } on FormatException {
      throw windowsError(
        GamesServicesWindowsErrorCode.requestFailed,
        'A saved game file is not valid JSON.',
      );
    }
  }

  Future<Map<String, dynamic>> _readIndex(Map<String, dynamic> entity) async =>
      await _readEnvelope(entity, savedGamesIndexFile) ?? {};

  Future<void> _writeIndex(
    Map<String, dynamic> entity,
    Map<String, dynamic> index,
  ) => _uploadFile(entity, savedGamesIndexFile, utf8.encode(jsonEncode(index)));

  String _fileName(String name) {
    if (name.isEmpty ||
        name.length > 64 ||
        name.contains('/') ||
        name.contains(r'\') ||
        name.contains('..')) {
      throw ArgumentError.value(
        name,
        'name',
        'A save name is 1 to 64 characters and has no "/", "\\" or "..".',
      );
    }
    final hex = utf8
        .encode(name)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return '$hex.save';
  }

  String get _deviceName {
    try {
      return Platform.localHostname;
    } catch (_) {
      return 'Windows';
    }
  }
}

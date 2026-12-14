import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:games_services_windows/games_services_windows.dart';
import 'package:games_services_windows/src/playfab/playfab_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

Map<String, dynamic> _tokenResponse([String token = 'E1']) => {
  'code': 200,
  'status': 'OK',
  'data': {
    'EntityToken': token,
    'Entity': {'Id': 'ENT', 'Type': 'title_player_account'},
  },
};

Map<String, dynamic> _error(int status, String name, int code, String msg) => {
  'code': status,
  'status': 'Error',
  'error': name,
  'errorCode': code,
  'errorMessage': msg,
};

PlayFabClient _client(MockClient mock) =>
    PlayFabClient(titleId: 'ABC', sessionTicket: 'T', httpClient: mock);

Future<PlatformException> _thrown(Future<Object?> future) async {
  try {
    await future;
  } on PlatformException catch (e) {
    return e;
  }
  fail('expected a PlatformException');
}

void main() {
  test('client sends session ticket header', () async {
    late http.Request seen;
    final client = _client(
      MockClient((request) async {
        seen = request;
        return _json({
          'code': 200,
          'data': {'a': 1},
        });
      }),
    );

    final data = await client.client('/Client/GetPlayerProfile', {'x': 1});

    expect(data, {'a': 1});
    expect(
      // Uri lower-cases the host, which DNS treats the same.
      seen.url.toString().toLowerCase(),
      'https://abc.playfabapi.com/client/getplayerprofile',
    );
    expect(seen.method, 'POST');
    expect(seen.headers['X-Authorization'], 'T');
    expect(seen.headers['Content-Type'], startsWith('application/json'));
    expect(jsonDecode(seen.body), {'x': 1});
  });

  test('entity fetches and caches entity token', () async {
    final paths = <String>[];
    final entityHeaders = <String?>[];
    final client = _client(
      MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path == '/Authentication/GetEntityToken') {
          expect(request.headers['X-Authorization'], 'T');
          return _json(_tokenResponse());
        }
        entityHeaders.add(request.headers['X-EntityToken']);
        return _json({'data': <String, dynamic>{}});
      }),
    );

    expect(client.entityKey, isNull);
    await client.entity('/File/GetFiles', {});
    await client.entity('/File/GetFiles', {});

    expect(
      paths.where((p) => p == '/Authentication/GetEntityToken'),
      hasLength(1),
    );
    expect(entityHeaders, ['E1', 'E1']);
    expect(client.entityKey, (id: 'ENT', type: 'title_player_account'));
  });

  test('entity token refetched once on auth failure', () async {
    var tokens = 0;
    final used = <String?>[];
    final client = _client(
      MockClient((request) async {
        if (request.url.path == '/Authentication/GetEntityToken') {
          tokens++;
          return _json(_tokenResponse('E$tokens'));
        }
        used.add(request.headers['X-EntityToken']);
        if (request.headers['X-EntityToken'] == 'E1') {
          return _json(_error(401, 'EntityTokenExpired', 1336, 'expired'), 401);
        }
        return _json({
          'data': {'ok': true},
        });
      }),
    );

    final data = await client.entity('/File/GetFiles', {});

    expect(data, {'ok': true});
    expect(tokens, 2);
    expect(used, ['E1', 'E2']);
  });

  test('entity auth failure that persists is not retried again', () async {
    var calls = 0;
    final client = _client(
      MockClient((request) async {
        if (request.url.path == '/Authentication/GetEntityToken') {
          return _json(_tokenResponse());
        }
        calls++;
        return _json(_error(401, 'EntityTokenExpired', 1336, 'expired'), 401);
      }),
    );

    final error = await _thrown(client.entity('/File/GetFiles', {}));

    expect(calls, 2);
    expect(error.code, GamesServicesWindowsErrorCode.sessionExpired);
  });

  test('expired ticket maps to session_expired', () async {
    for (final (name, code) in [
      ('NotAuthenticated', 1074),
      ('InvalidSessionTicket', 1100),
    ]) {
      final client = _client(
        MockClient(
          (_) async => _json(_error(401, name, code, 'bad ticket'), 401),
        ),
      );

      final error = await _thrown(
        client.client('/Client/GetPlayerProfile', {}),
      );

      expect(error.code, GamesServicesWindowsErrorCode.sessionExpired);
    }
  });

  test(
    'rejected ticket during entity token fetch maps to session_expired',
    () async {
      final client = _client(
        MockClient(
          (_) async =>
              _json(_error(401, 'NotAuthenticated', 1074, 'no ticket'), 401),
        ),
      );

      final error = await _thrown(client.entity('/File/GetFiles', {}));

      expect(error.code, GamesServicesWindowsErrorCode.sessionExpired);
    },
  );

  test('other errors map to request_failed', () async {
    final client = _client(
      MockClient(
        (_) async => _json(_error(400, 'InvalidParams', 1000, 'x'), 400),
      ),
    );

    final error = await _thrown(client.client('/Client/GetPlayerProfile', {}));

    expect(error.code, GamesServicesWindowsErrorCode.requestFailed);
    expect(error.message, contains('x'));
  });

  test('non json error body maps to request_failed', () async {
    final client = _client(
      MockClient((_) async => http.Response('<html>bad gateway</html>', 502)),
    );

    final error = await _thrown(client.client('/Client/GetPlayerProfile', {}));

    expect(error.code, GamesServicesWindowsErrorCode.requestFailed);
  });

  test('network failure maps to request_failed', () async {
    final client = _client(
      MockClient((_) async => throw http.ClientException('offline')),
    );

    final error = await _thrown(client.client('/Client/GetPlayerProfile', {}));

    expect(error.code, GamesServicesWindowsErrorCode.requestFailed);
  });

  test('a request that never answers times out as request_failed', () async {
    final never = Completer<http.Response>();
    final client = PlayFabClient(
      titleId: 'ABC',
      sessionTicket: 'T',
      httpClient: MockClient((_) => never.future),
      requestTimeout: const Duration(milliseconds: 20),
    );

    expect(
      (await _thrown(client.client('/Client/GetPlayerProfile', {}))).code,
      GamesServicesWindowsErrorCode.requestFailed,
    );
    expect(
      (await _thrown(client.uploadBytes('https://f.test/u', [1]))).code,
      GamesServicesWindowsErrorCode.requestFailed,
    );
    expect(
      (await _thrown(client.downloadBytes('https://f.test/d'))).code,
      GamesServicesWindowsErrorCode.requestFailed,
    );
  });

  test('a non-ClientException failure maps to request_failed', () async {
    final client = _client(
      MockClient((_) async => throw const FormatException('bad url')),
    );

    expect(
      (await _thrown(client.client('/Client/GetPlayerProfile', {}))).code,
      GamesServicesWindowsErrorCode.requestFailed,
    );
    expect(
      (await _thrown(client.downloadBytes('https://f.test/d'))).code,
      GamesServicesWindowsErrorCode.requestFailed,
    );
    expect(
      (await _thrown(client.uploadBytes('https://f.test/u', [1]))).code,
      GamesServicesWindowsErrorCode.requestFailed,
    );
  });

  test('uploadBytes puts the blob and maps failures', () async {
    late http.Request seen;
    var status = 201;
    final client = _client(
      MockClient((request) async {
        seen = request;
        return http.Response('', status);
      }),
    );

    await client.uploadBytes('https://blob.example/u?sig=1', [1, 2, 3]);

    expect(seen.method, 'PUT');
    expect(seen.headers['x-ms-blob-type'], 'BlockBlob');
    expect(seen.bodyBytes, [1, 2, 3]);

    status = 403;
    final error = await _thrown(
      client.uploadBytes('https://blob.example/u', []),
    );
    expect(error.code, GamesServicesWindowsErrorCode.requestFailed);
  });

  test('downloadBytes returns the body and maps failures', () async {
    var status = 200;
    final client = _client(
      MockClient((_) async => http.Response.bytes([9, 8, 7], status)),
    );

    expect(await client.downloadBytes('https://blob.example/d'), [9, 8, 7]);

    status = 404;
    final error = await _thrown(client.downloadBytes('https://blob.example/d'));
    expect(error.code, GamesServicesWindowsErrorCode.requestFailed);
  });
}

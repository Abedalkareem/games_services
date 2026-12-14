import 'dart:convert';
import 'dart:typed_data';

import 'package:games_services_windows/src/playfab/playfab_client.dart';
import 'package:games_services_windows/src/playfab/playfab_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response json(Object data) => http.Response(
  jsonEncode({'code': 200, 'status': 'OK', 'data': data}),
  200,
  headers: {'content-type': 'application/json'},
);

http.Response sessionError() => http.Response(
  jsonEncode({
    'code': 401,
    'status': 'Unauthorized',
    'error': 'NotAuthenticated',
    'errorCode': 1074,
    'errorMessage': 'bad ticket',
  }),
  401,
  headers: {'content-type': 'application/json'},
);

/// A fake PlayFab: routes by request path and records the requests.
class FakePlayFab {
  FakePlayFab({
    this.profile = const {
      'PlayerId': 'P1',
      'DisplayName': 'Sam',
      'AvatarUrl': 'https://img.test/a.png',
    },
    this.achievements = const [],
    this.friends = const [],
    this.progress,
  });

  Map<String, dynamic> profile;
  List<Map<String, dynamic>> achievements;
  List<Map<String, dynamic>> friends;
  String? progress;
  bool expired = false;

  /// Leaderboard rows by name; `versions` maps name to its current version.
  Map<String, List<Map<String, dynamic>>> leaderboards = {};
  Map<String, int> versions = {};

  /// Objects by name and entity files by name (the bytes behind the URLs).
  final objects = <String, Map<String, dynamic>>{};
  final files = <String, Uint8List>{};
  final pendingUploads = <String>{};
  int profileVersion = 1;
  final requests = <http.Request>[];
  final downloads = <String>[];

  late final MockClient mock = MockClient((request) async {
    requests.add(request);
    if (request.method == 'GET') {
      downloads.add(request.url.toString());
      final path = request.url.path;
      if (path.startsWith('/files/')) {
        final bytes = files[path.substring(7)];
        return bytes == null
            ? http.Response('', 404)
            : http.Response.bytes(bytes, 200);
      }
      return http.Response.bytes([1, 2, 3], 200);
    }
    if (request.method == 'PUT') {
      files[request.url.path.substring(4)] = request.bodyBytes;
      return http.Response('', 201);
    }
    if (expired) return sessionError();
    final body = request.body.isEmpty ? {} : jsonDecode(request.body);
    switch (request.url.path) {
      case '/Client/GetPlayerProfile':
        return json({'PlayerProfile': profile});
      case '/Client/GetTitleData':
        return json({
          'Data': {'achievements': jsonEncode(achievements)},
        });
      case '/Client/GetUserData':
        return json({
          'Data': {
            if (progress != null) 'achievements_progress': {'Value': progress},
          },
        });
      case '/Client/UpdateUserData':
        progress = (body['Data'] as Map)['achievements_progress'] as String;
        return json({'DataVersion': 1});
      case '/Client/GetFriendsList':
        return json({'Friends': friends});
      case '/Authentication/GetEntityToken':
        return json({
          'EntityToken': 'ET',
          'Entity': {'Id': 'E1', 'Type': 'title_player_account'},
        });
      case '/Statistic/UpdateStatistics':
        return json({});
      case '/Leaderboard/GetLeaderboard':
      case '/Leaderboard/GetLeaderboardAroundEntity':
      case '/Leaderboard/GetFriendLeaderboardForEntity':
      case '/Leaderboard/GetLeaderboardForEntities':
        final name = body['LeaderboardName'] as String;
        final current = versions[name] ?? 0;
        final version = (body['Version'] as int?) ?? current;
        final rows = leaderboards['$name#$version'] ?? leaderboards[name];
        return json({'Version': version, 'Rankings': rows ?? []});
      case '/File/InitiateFileUploads':
        final fileName = (body['FileNames'] as List).first as String;
        pendingUploads.add(fileName);
        return json({
          'ProfileVersion': profileVersion,
          'UploadDetails': [
            {
              'FileName': fileName,
              'UploadUrl': 'https://files.test/up/$fileName',
            },
          ],
        });
      case '/File/FinalizeFileUploads':
        final fileName = (body['FileNames'] as List).first as String;
        if (body['ProfileVersion'] != profileVersion) {
          return http.Response(
            jsonEncode({
              'code': 400,
              'status': 'BadRequest',
              'error': 'EntityProfileVersionMismatch',
              'errorCode': 1,
              'errorMessage': 'version mismatch',
            }),
            400,
          );
        }
        profileVersion++;
        pendingUploads.remove(fileName);
        return json({'ProfileVersion': profileVersion});
      case '/File/GetFiles':
        return json({
          'ProfileVersion': profileVersion,
          'Metadata': {
            for (final name in files.keys.where(
              (n) => !pendingUploads.contains(n),
            ))
              name: {
                'FileName': name,
                'DownloadUrl': 'https://files.test/files/$name',
              },
          },
        });
      case '/File/DeleteFiles':
        for (final name in body['FileNames'] as List) {
          files.remove(name);
        }
        profileVersion++;
        return json({'ProfileVersion': profileVersion});
      case '/Object/GetObjects':
        return json({
          'ProfileVersion': profileVersion,
          'Objects': {
            for (final e in objects.entries)
              e.key: {'ObjectName': e.key, 'DataObject': e.value},
          },
        });
      case '/Object/SetObjects':
        for (final o in body['Objects'] as List) {
          objects[o['ObjectName'] as String] = (o['DataObject'] as Map)
              .cast<String, dynamic>();
        }
        profileVersion++;
        return json({'ProfileVersion': profileVersion});
    }
    return http.Response('{}', 404);
  });

  PlayFabService service() => PlayFabService(
    client: PlayFabClient(titleId: 'ABC', sessionTicket: 'T', httpClient: mock),
  );

  Map<String, dynamic> get progressMap =>
      jsonDecode(progress ?? '{}') as Map<String, dynamic>;
}

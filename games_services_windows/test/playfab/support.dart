import 'dart:convert';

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
  final requests = <http.Request>[];
  final downloads = <String>[];

  late final MockClient mock = MockClient((request) async {
    requests.add(request);
    if (request.method == 'GET') {
      downloads.add(request.url.toString());
      return http.Response.bytes([1, 2, 3], 200);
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
    }
    return http.Response('{}', 404);
  });

  PlayFabService service() => PlayFabService(
    client: PlayFabClient(
      titleId: 'ABC',
      sessionTicket: 'T',
      httpClient: mock,
    ),
  );

  Map<String, dynamic> get progressMap =>
      jsonDecode(progress ?? '{}') as Map<String, dynamic>;
}

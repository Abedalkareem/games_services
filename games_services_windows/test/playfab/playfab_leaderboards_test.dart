import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:games_services_platform_interface/models.dart';
import 'package:games_services_windows/src/playfab/playfab_service.dart';

import 'playfab_service_auth_test.dart' show thrown;
import 'support.dart';

/// Mirrors the typed casts of `LeaderboardScoreData.fromJson` in
/// games_services (this package cannot depend on it).
class _Row {
  _Row.fromJson(Map<String, dynamic> json)
    : rank = json['rank'] as int,
      displayScore = json['displayScore'] as String,
      rawScore = json['rawScore'] as int,
      timestampMillis = json['timestampMillis'] as int,
      scoreHolder = PlayerData.fromJson(json['scoreHolder']),
      token = json['token'] as String?;

  final int rank, rawScore, timestampMillis;
  final String displayScore;
  final PlayerData scoreHolder;
  final String? token;
}

Future<(FakePlayFab, PlayFabService)> signedIn(FakePlayFab fake) async {
  final service = fake.service();
  await service.signIn(ignoreImages: true);
  return (fake, service);
}

Map<String, dynamic> _entry(int rank, String id, String name, String score) => {
  'Rank': rank,
  'Scores': [score],
  'DisplayName': name,
  'Entity': {'Id': id, 'Type': 'title_player_account'},
  'LastUpdated': '2026-01-02T03:04:05.000Z',
};

void main() {
  test('submitScore posts statistic', () async {
    final (fake, service) = await signedIn(FakePlayFab());
    await service.submitScore(
      score: Score(windowsLeaderboardID: 'high', value: 1234),
    );
    final request = fake.requests.last;
    expect(request.url.path, '/Statistic/UpdateStatistics');
    expect(request.headers['X-EntityToken'], 'ET');
    expect(jsonDecode(request.body), {
      'Statistics': [
        {
          'Name': 'high',
          'Scores': ['1234'],
        },
      ],
    });
  });

  test('empty leaderboard id throws', () async {
    final (_, service) = await signedIn(FakePlayFab());
    final calls = <Future<Object?> Function()>[
      () => service.submitScore(score: Score(value: 1)),
      () =>
          service.submitScore(score: Score(windowsLeaderboardID: '', value: 1)),
      () => service.loadLeaderboardScores(
        scope: PlayerScope.global,
        timeScope: TimeScope.allTime,
        maxResults: 5,
      ),
      () => service.getPlayerScore(),
      () => service.getPlayerScoreObject(
        scope: PlayerScope.global,
        timeScope: TimeScope.allTime,
      ),
      () => service.loadPreviousOccurrence(timeScope: TimeScope.allTime),
    ];
    for (final call in calls) {
      await expectLater(
        call(),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.toString(),
            'message',
            contains('windowsLeaderboardID'),
          ),
        ),
      );
    }
  });

  test('loadLeaderboardScores maps rows', () async {
    final fake = FakePlayFab()
      ..leaderboards['high'] = [
        _entry(1, 'A', 'Ann', '900'),
        _entry(2, 'B', 'Bob', '700'),
      ];
    final (_, service) = await signedIn(fake);
    final result = await service.loadLeaderboardScores(
      windowsLeaderboardID: 'high',
      scope: PlayerScope.global,
      timeScope: TimeScope.allTime,
      maxResults: 10,
    );
    final rows = [
      for (final e in jsonDecode(result!) as List)
        _Row.fromJson(e as Map<String, dynamic>),
    ];
    expect(rows, hasLength(2));
    expect(rows[0].rank, 1);
    expect(rows[0].rawScore, 900);
    expect(rows[0].displayScore, '900');
    expect(rows[0].timestampMillis, 1767323045000);
    expect(rows[0].scoreHolder.playerID, 'A');
    expect(rows[0].scoreHolder.displayName, 'Ann');
    expect(rows[0].token, isNull);
    final request = fake.requests.last;
    expect(request.url.path, '/Leaderboard/GetLeaderboard');
    expect(jsonDecode(request.body), {
      'LeaderboardName': 'high',
      'StartingPosition': 1,
      'PageSize': 10,
    });
  });

  test('maxResults below 1 is an ArgumentError', () async {
    final (_, service) = await signedIn(FakePlayFab());
    await expectLater(
      service.loadLeaderboardScores(
        windowsLeaderboardID: 'high',
        scope: PlayerScope.global,
        timeScope: TimeScope.allTime,
        maxResults: 0,
      ),
      throwsArgumentError,
    );
  });

  test('rows without display name or date use defaults', () async {
    final fake = FakePlayFab()
      ..leaderboards['high'] = [
        {
          'Rank': 3,
          'Scores': ['5'],
          'Entity': {'Id': 'A', 'Type': 'title_player_account'},
        },
      ];
    final (_, service) = await signedIn(fake);
    final result = await service.loadLeaderboardScores(
      windowsLeaderboardID: 'high',
      scope: PlayerScope.global,
      timeScope: TimeScope.allTime,
      maxResults: 10,
    );
    final row = _Row.fromJson((jsonDecode(result!) as List).single);
    expect(row.timestampMillis, 0);
    expect(row.scoreHolder.displayName, '');
  });

  test('page size is capped at 100 and playerCentered uses around', () async {
    final fake = FakePlayFab();
    final (_, service) = await signedIn(fake);
    await service.loadLeaderboardScores(
      windowsLeaderboardID: 'high',
      scope: PlayerScope.global,
      timeScope: TimeScope.allTime,
      maxResults: 500,
    );
    expect(jsonDecode(fake.requests.last.body)['PageSize'], 100);
    await service.loadLeaderboardScores(
      windowsLeaderboardID: 'high',
      playerCentered: true,
      scope: PlayerScope.global,
      timeScope: TimeScope.allTime,
      maxResults: 11,
    );
    expect(
      fake.requests.last.url.path,
      '/Leaderboard/GetLeaderboardAroundEntity',
    );
    expect(jsonDecode(fake.requests.last.body)['MaxSurroundingEntries'], 10);
  });

  test('friends scope uses friend endpoint', () async {
    final fake = FakePlayFab()
      ..leaderboards['high'] = [
        for (var i = 1; i <= 5; i++) _entry(i, 'F$i', 'F$i', '$i'),
      ];
    final (_, service) = await signedIn(fake);
    final result = await service.loadLeaderboardScores(
      windowsLeaderboardID: 'high',
      scope: PlayerScope.friendsOnly,
      timeScope: TimeScope.allTime,
      maxResults: 3,
    );
    expect(
      fake.requests.last.url.path,
      '/Leaderboard/GetFriendLeaderboardForEntity',
    );
    expect(jsonDecode(result!) as List, hasLength(3));
  });

  test(
    'getPlayerScore and getPlayerScoreObject return the player row',
    () async {
      final fake = FakePlayFab()
        ..leaderboards['high'] = [_entry(4, 'E1', 'Sam', '321')];
      final (_, service) = await signedIn(fake);
      expect(await service.getPlayerScore(windowsLeaderboardID: 'high'), 321);
      expect(jsonDecode(fake.requests.last.body)['EntityIds'], ['E1']);
      final object = await service.getPlayerScoreObject(
        windowsLeaderboardID: 'high',
        scope: PlayerScope.global,
        timeScope: TimeScope.allTime,
      );
      expect(_Row.fromJson(jsonDecode(object!)).rank, 4);
    },
  );

  test('getPlayerScore returns null when absent', () async {
    final (_, service) = await signedIn(FakePlayFab());
    expect(await service.getPlayerScore(windowsLeaderboardID: 'none'), isNull);
    expect(
      await service.getPlayerScoreObject(
        windowsLeaderboardID: 'none',
        scope: PlayerScope.global,
        timeScope: TimeScope.allTime,
      ),
      isNull,
    );
  });

  test('loadPreviousOccurrence uses previous version', () async {
    final fake = FakePlayFab()
      ..versions['weekly'] = 3
      ..leaderboards['weekly#2'] = [_entry(2, 'E1', 'Sam', '88')];
    final (_, service) = await signedIn(fake);
    final result = await service.loadPreviousOccurrence(
      windowsLeaderboardID: 'weekly',
      timeScope: TimeScope.week,
    );
    expect(_Row.fromJson(jsonDecode(result!)).rawScore, 88);
    expect(jsonDecode(fake.requests.last.body)['Version'], 2);
  });

  test('loadPreviousOccurrence is null on version 0', () async {
    final fake = FakePlayFab();
    final (_, service) = await signedIn(fake);
    expect(
      await service.loadPreviousOccurrence(
        windowsLeaderboardID: 'weekly',
        timeScope: TimeScope.week,
      ),
      isNull,
    );
    expect(
      fake.requests.last.url.path,
      '/Leaderboard/GetLeaderboardForEntities',
    );
  });

  test('leaderboard calls need sign-in', () async {
    final service = FakePlayFab().service();
    final error = await thrown(
      service.getPlayerScore(windowsLeaderboardID: 'high'),
    );
    expect(error.code, 'not_signed_in');
  });
}

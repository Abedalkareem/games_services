import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:games_services_platform_interface/models.dart';

import 'support.dart';

Future<PlatformException> thrown(Future<Object?> future) async {
  try {
    await future;
  } on PlatformException catch (e) {
    return e;
  }
  fail('expected a PlatformException');
}

void main() {
  test('signIn emits player', () async {
    final fake = FakePlayFab();
    final service = fake.service();
    final emitted = <PlayerData?>[];
    service.player.listen(emitted.add);

    final result = await service.signIn();
    await Future<void>.delayed(Duration.zero);

    final json = jsonDecode(result!) as Map<String, dynamic>;
    final player = PlayerData.fromJson(json);
    expect(player.playerID, 'E1');
    expect(player.displayName, 'Sam');
    expect(player.iconImage, base64Encode([1, 2, 3]));
    expect(emitted.single?.playerID, 'E1');
    final body = jsonDecode(fake.requests.first.body);
    expect(body['ProfileConstraints'], {
      'ShowDisplayName': true,
      'ShowAvatarUrl': true,
    });
  });

  test('the player id is the entity id leaderboard rows carry', () async {
    final fake = FakePlayFab()
      ..leaderboards['high'] = [
        {
          'Rank': 1,
          'Scores': ['5'],
          'Entity': {'Id': 'E1', 'Type': 'title_player_account'},
        },
      ];
    final service = fake.service();
    final me = PlayerData.fromJson(
      jsonDecode((await service.signIn(ignoreImages: true))!)
          as Map<String, dynamic>,
    );
    final rows =
        jsonDecode(
              (await service.loadLeaderboardScores(
                windowsLeaderboardID: 'high',
                scope: PlayerScope.global,
                timeScope: TimeScope.allTime,
                maxResults: 5,
              ))!,
            )
            as List;
    expect((rows.single as Map)['scoreHolder']['playerID'], me.playerID);
  });

  test('signIn succeeds when the avatar cannot be downloaded', () async {
    for (final url in ['https://img.test/files/missing.png', 'http://[bad']) {
      final fake = FakePlayFab(
        profile: {'PlayerId': 'P1', 'DisplayName': 'Sam', 'AvatarUrl': url},
      );
      final result = await fake.service().signIn();
      final json = jsonDecode(result!) as Map<String, dynamic>;
      expect(json['displayName'], 'Sam', reason: url);
      expect(json['iconImage'], isNull, reason: url);
    }
  });

  test('player replays the latest value to a late listener', () async {
    final service = FakePlayFab().service();
    await service.signIn();
    expect((await service.player.first)?.playerID, 'E1');
  });

  test('signIn with ignoreImages skips avatar download', () async {
    final fake = FakePlayFab();
    final result = await fake.service().signIn(ignoreImages: true);
    expect(fake.downloads, isEmpty);
    expect(jsonDecode(result!)['iconImage'], isNull);
  });

  test('signIn without display name gives an empty name', () async {
    final fake = FakePlayFab(profile: {'PlayerId': 'P2'});
    final result = await fake.service().signIn();
    expect(jsonDecode(result!)['displayName'], '');
    expect(fake.downloads, isEmpty);
  });

  test('calls before signIn throw not_signed_in', () async {
    final service = FakePlayFab().service();
    expect((await thrown(service.loadAchievements())).code, 'not_signed_in');
    expect(
      (await thrown(service.loadFriends(pageSize: 5))).code,
      'not_signed_in',
    );
  });

  test('player emits null on session_expired', () async {
    final fake = FakePlayFab(
      achievements: [
        {'id': 'a', 'name': 'A', 'description': 'd', 'totalSteps': 1},
      ],
    );
    final service = fake.service();
    final emitted = <PlayerData?>[];
    service.player.listen(emitted.add);
    await service.signIn(ignoreImages: true);

    fake.expired = true;
    final error = await thrown(service.loadAchievements());
    await Future<void>.delayed(Duration.zero);

    expect(error.code, 'session_expired');
    expect(emitted.map((p) => p?.playerID), ['E1', null]);
    expect((await thrown(service.loadAchievements())).code, 'not_signed_in');
  });

  test('signIn with a rejected ticket emits null and rethrows', () async {
    final fake = FakePlayFab()..expired = true;
    final service = fake.service();
    final emitted = <PlayerData?>[];
    service.player.listen(emitted.add);
    expect((await thrown(service.signIn())).code, 'session_expired');
    await Future<void>.delayed(Duration.zero);
    expect(emitted, [null]);
  });

  test('getAuthCode and screens throw not_supported', () async {
    final service = FakePlayFab().service();
    await service.signIn(ignoreImages: true);
    expect((await thrown(service.getAuthCode('x'))).code, 'not_supported');
    expect((await thrown(service.showAchievements())).code, 'not_supported');
  });

  test('dispose closes the player stream', () async {
    final service = FakePlayFab().service();
    var done = false;
    service.player.listen((_) {}, onDone: () => done = true);
    await service.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(done, isTrue);
  });

  test('friendsAccess is granted', () async {
    expect(await FakePlayFab().service().friendsAccess, FriendsAccess.granted);
  });
}

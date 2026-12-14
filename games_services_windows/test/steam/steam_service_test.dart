import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:games_services_platform_interface/models.dart';
import 'package:games_services_windows/src/steam/steam_api.dart';
import 'package:games_services_windows/src/steam/steam_service.dart';

import '../support.dart';
import 'fake_steam_api.dart';

SteamImage _image() =>
    SteamImage(width: 1, height: 1, rgba: Uint8List.fromList([1, 2, 3, 4]));

Future<(FakeSteamApi, SteamService)> signedIn([FakeSteamApi? api]) async {
  final fake = api ?? FakeSteamApi();
  final service = SteamService(api: fake);
  await service.signIn(ignoreImages: true);
  return (fake, service);
}

Matcher get throwsArg => throwsA(isA<ArgumentError>());

void main() {
  group('sign in', () {
    test('signIn reports init failure', () async {
      for (final code in ['steam_dll_missing', 'steam_not_running']) {
        final service = SteamService(
          api: FakeSteamApi(initResult: SteamInitFailed(code, 'nope')),
        );
        final error = await thrown(service.signIn());
        expect(error.code, code);
        expect(error.message, 'nope');
        expect(
          (await thrown(service.loadAchievements())).code,
          'not_signed_in',
        );
      }
    });

    test('calls before signIn throw not_signed_in', () async {
      final service = SteamService(api: FakeSteamApi());
      final calls = <Future<Object?>>[
        service.unlock(achievement: Achievement(windowsID: 'a')),
        service.increment(achievement: Achievement(windowsID: 'a', steps: 1)),
        service.setSteps(achievement: Achievement(windowsID: 'a', steps: 1)),
        service.loadAchievements(),
        service.resetAchievements(),
        service.showAchievements(),
        service.submitScore(score: Score(windowsLeaderboardID: 'b', value: 1)),
        service.getPlayerScore(windowsLeaderboardID: 'b'),
        service.saveGame(data: 'd', name: 'n'),
        service.loadGame(name: 'n'),
        service.getSavedGames(),
        service.loadFriends(pageSize: 1),
        service.showFriendsList(),
        service.viewPlayerProfile(playerID: '1'),
        service.getAuthCode('c'),
      ];
      for (final call in calls) {
        expect((await thrown(call)).code, 'not_signed_in');
      }
    });

    test('signIn emits player', () async {
      final api = FakeSteamApi(steamId: '7656', personaName: 'Sam');
      api.avatars['7656'] = _image();
      final service = SteamService(api: api);
      final emitted = <PlayerData?>[];
      service.player.listen(emitted.add);

      final json = jsonDecode((await service.signIn())!) as Map;
      await Future<void>.delayed(Duration.zero);

      expect(json['playerID'], '7656');
      expect(json['displayName'], 'Sam');
      final icon = base64Decode(json['iconImage'] as String);
      expect(icon.sublist(1, 4), 'PNG'.codeUnits);
      expect(emitted.single!.playerID, '7656');

      // A late listener gets the latest value.
      expect((await service.player.first)!.displayName, 'Sam');
    });

    test('signIn ignoreImages skips the avatar', () async {
      final api = FakeSteamApi()..avatars['76561197960287930'] = _image();
      final service = SteamService(api: api);
      final json = jsonDecode((await service.signIn(ignoreImages: true))!);
      expect(json['iconImage'], isNull);
    });

    test('dispose shuts down once and never throws', () async {
      final (api, service) = await signedIn();
      await service.dispose();
      await service.dispose();
      expect(api.shutdownCalls, 1);
      expect(
        (await thrown(service.loadFriends(pageSize: 1))).code,
        'not_signed_in',
      );
    });
  });

  group('achievements', () {
    FakeSteamApi seeded() => FakeSteamApi()
      ..achievements['win'] = FakeAchievement(
        displayName: 'Winner',
        description: 'Win once',
        icon: _image(),
      )
      ..achievements['quiet'] = FakeAchievement(displayName: 'Quiet')
      ..stats['win'] = 4;

    test('unlock stores stats', () async {
      final (api, service) = await signedIn(seeded());
      await service.unlock(achievement: Achievement(windowsID: 'win'));
      expect(api.achievements['win']!.achieved, isTrue);
      expect(api.storeStatsCalls, 1);
    });

    test('unlock unknown throws not_found', () async {
      final (_, service) = await signedIn(seeded());
      final error = await thrown(
        service.unlock(achievement: Achievement(windowsID: 'nope')),
      );
      expect(error.code, 'not_found');
    });

    test(
      'empty achievement id throws ArgumentError naming the field',
      () async {
        final (_, service) = await signedIn(seeded());
        // The getter would return the iOS id on a Mac; the service reads
        // windowsID directly.
        final achievement = Achievement(iOSID: 'win', steps: 1);
        expect(
          service.unlock(achievement: achievement),
          throwsA(
            isA<ArgumentError>().having((e) => e.name, 'name', 'windowsID'),
          ),
        );
        expect(service.increment(achievement: achievement), throwsArg);
        expect(service.setSteps(achievement: achievement), throwsArg);
      },
    );

    test('increment adds to stat', () async {
      final (api, service) = await signedIn(seeded());
      await service.increment(
        achievement: Achievement(windowsID: 'win', steps: 3),
      );
      expect(api.stats['win'], 7);
      expect(api.storeStatsCalls, 1);
    });

    test('increment missing stat throws not_found', () async {
      final (_, service) = await signedIn(seeded());
      final error = await thrown(
        service.increment(
          achievement: Achievement(windowsID: 'quiet', steps: 1),
        ),
      );
      expect(error.code, 'not_found');
    });

    test('increment past int32 throws ArgumentError', () async {
      final api = seeded()..stats['win'] = 0x7FFFFFFF;
      final (_, service) = await signedIn(api);
      expect(
        service.increment(achievement: Achievement(windowsID: 'win', steps: 1)),
        throwsArg,
      );
      expect(api.stats['win'], 0x7FFFFFFF);
    });

    test('setSteps sets the stat and rejects int32 overflow', () async {
      final (api, service) = await signedIn(seeded());
      await service.setSteps(
        achievement: Achievement(windowsID: 'win', steps: 9),
      );
      expect(api.stats['win'], 9);
      expect(
        service.setSteps(
          achievement: Achievement(windowsID: 'win', steps: 0x80000000),
        ),
        throwsArg,
      );
    });

    test('loadAchievements returns AchievementItemData json', () async {
      final api = seeded()..achievements['win']!.achieved = true;
      final (_, service) = await signedIn(api);
      final list = jsonDecode((await service.loadAchievements())!) as List;
      final win = list[0] as Map<String, dynamic>;
      final quiet = list[1] as Map<String, dynamic>;

      expect(win['id'], 'win');
      expect(win['name'], 'Winner');
      expect(win['description'], 'Win once');
      expect(win['unlocked'], isTrue);
      expect(win['completedSteps'], 1);
      expect(win['totalSteps'], 1);
      expect(win['unlockedImage'], isA<String>());
      expect(win['lockedImage'], isNull);
      expect(quiet['unlocked'], isFalse);
      expect(quiet['completedSteps'], 0);
      expect(quiet['unlockedImage'], isNull);
      expect(quiet['lockedImage'], isNull);
    });

    test('loadAchievements ignoreImages has no icons', () async {
      final api = seeded()..achievements['win']!.achieved = true;
      final (_, service) = await signedIn(api);
      final list =
          jsonDecode((await service.loadAchievements(ignoreImages: true))!)
              as List;
      expect((list[0] as Map)['unlockedImage'], isNull);
    });

    test('resetAchievements resets everything and shows overlay', () async {
      final (api, service) = await signedIn(seeded());
      await service.resetAchievements();
      expect(api.resetCalls, [true]);
      await service.showAchievements();
      expect(api.overlays.single, ('Achievements', null));
    });
  });

  group('leaderboards', () {
    FakeSteamApi seeded() {
      final api = FakeSteamApi(steamId: 'me', personaName: 'Me');
      api.friends['f1'] = 'Friend';
      api.leaderboards['top'] = FakeLeaderboard(5, {
        'a': 90,
        'f1': 70,
        'me': 50,
        'b': 30,
        'c': 10,
      });
      return api;
    }

    test('submitScore uploads', () async {
      final (api, service) = await signedIn(seeded());
      await service.submitScore(
        score: Score(windowsLeaderboardID: 'top', value: 80),
      );
      expect(api.leaderboards['top']!.scores['me'], 80);
    });

    test('submitScore out of int32 throws', () async {
      final (api, service) = await signedIn(seeded());
      for (final value in [0x80000000, -0x80000001]) {
        expect(
          service.submitScore(
            score: Score(windowsLeaderboardID: 'top', value: value),
          ),
          throwsArg,
        );
      }
      expect(api.leaderboards['top']!.scores['me'], 50);
      expect(
        service.submitScore(score: Score(windowsLeaderboardID: 'top')),
        throwsArg,
      );
    });

    test('empty leaderboard id throws', () async {
      final (_, service) = await signedIn(seeded());
      final score = Score(iOSLeaderboardID: 'top', value: 1);
      expect(
        service.submitScore(score: score),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.name,
            'name',
            'windowsLeaderboardID',
          ),
        ),
      );
      expect(
        service.loadLeaderboardScores(
          scope: PlayerScope.global,
          timeScope: TimeScope.allTime,
          maxResults: 5,
        ),
        throwsArg,
      );
      expect(service.getPlayerScore(), throwsArg);
      expect(
        service.getPlayerScoreObject(
          scope: PlayerScope.global,
          timeScope: TimeScope.allTime,
        ),
        throwsArg,
      );
    });

    test('missing leaderboard throws not_found', () async {
      final (_, service) = await signedIn(seeded());
      final error = await thrown(
        service.submitScore(
          score: Score(windowsLeaderboardID: 'none', value: 1),
        ),
      );
      expect(error.code, 'not_found');
    });

    test('loadLeaderboardScores maps entries', () async {
      final api = seeded()..avatars['a'] = _image();
      final (_, service) = await signedIn(api);
      final list =
          jsonDecode(
                (await service.loadLeaderboardScores(
                  windowsLeaderboardID: 'top',
                  scope: PlayerScope.global,
                  timeScope: TimeScope.allTime,
                  maxResults: 3,
                ))!,
              )
              as List;
      expect(list, hasLength(3));
      final first = list[0] as Map<String, dynamic>;
      expect(first['rank'], 1);
      expect(first['rawScore'], 90);
      expect(first['displayScore'], '90');
      expect(first['timestampMillis'], 0);
      expect(first['scoreHolder']['playerID'], 'a');
      expect(first['scoreHolder']['iconImage'], isA<String>());
      expect((list[1] as Map)['scoreHolder']['displayName'], 'Friend');
      expect(api.downloads.single.request, SteamLeaderboardRequest.global);
      expect((api.downloads.single.start, api.downloads.single.end), (1, 3));
    });

    test('playerCentered uses aroundUser', () async {
      final api = seeded();
      final (_, service) = await signedIn(api);
      final list =
          jsonDecode(
                (await service.loadLeaderboardScores(
                  windowsLeaderboardID: 'top',
                  playerCentered: true,
                  scope: PlayerScope.global,
                  timeScope: TimeScope.allTime,
                  maxResults: 3,
                  ignoreImages: true,
                ))!,
              )
              as List;
      expect(api.downloads.single.request, SteamLeaderboardRequest.aroundUser);
      expect((api.downloads.single.start, api.downloads.single.end), (-1, 1));
      expect([for (final e in list) (e as Map)['rawScore']], [70, 50, 30]);
    });

    test('friendsOnly requests friends', () async {
      final api = seeded();
      final (_, service) = await signedIn(api);
      final list =
          jsonDecode(
                (await service.loadLeaderboardScores(
                  windowsLeaderboardID: 'top',
                  scope: PlayerScope.friendsOnly,
                  timeScope: TimeScope.allTime,
                  maxResults: 10,
                ))!,
              )
              as List;
      expect(api.downloads.single.request, SteamLeaderboardRequest.friends);
      expect(list, hasLength(2));
    });

    test('getPlayerScore and object use aroundUser 0..0', () async {
      final api = seeded();
      final (_, service) = await signedIn(api);
      expect(await service.getPlayerScore(windowsLeaderboardID: 'top'), 50);
      final object =
          jsonDecode(
                (await service.getPlayerScoreObject(
                  windowsLeaderboardID: 'top',
                  scope: PlayerScope.global,
                  timeScope: TimeScope.allTime,
                ))!,
              )
              as Map;
      expect(object['rank'], 3);
      expect(object['scoreHolder']['displayName'], 'Me');
      expect(api.downloads.last.request, SteamLeaderboardRequest.aroundUser);
      expect((api.downloads.last.start, api.downloads.last.end), (0, 0));
    });

    test('player without a score gives null', () async {
      final api = seeded()..leaderboards['top']!.scores.remove('me');
      final (_, service) = await signedIn(api);
      expect(await service.getPlayerScore(windowsLeaderboardID: 'top'), isNull);
      expect(
        await service.getPlayerScoreObject(
          windowsLeaderboardID: 'top',
          scope: PlayerScope.global,
          timeScope: TimeScope.allTime,
        ),
        isNull,
      );
    });

    test(
      'previous occurrence and leaderboard screen are not supported',
      () async {
        final (_, service) = await signedIn(seeded());
        expect(
          (await thrown(
            service.loadPreviousOccurrence(
              windowsLeaderboardID: 'top',
              timeScope: TimeScope.today,
            ),
          )).code,
          'not_supported',
        );
        expect(
          (await thrown(service.showLeaderboards())).code,
          'not_supported',
        );
      },
    );
  });

  group('friends and misc', () {
    test('loadFriends maps friends and pages', () async {
      final api = FakeSteamApi();
      api.friends['f1'] = 'One';
      api.friends['f2'] = 'Two';
      final (_, service) = await signedIn(api);
      final list =
          jsonDecode((await service.loadFriends(pageSize: 1))!) as List;
      expect(list, [
        {'playerID': 'f1', 'displayName': 'One', 'iconImage': null},
      ]);
      expect(await service.friendsAccess, FriendsAccess.granted);
    });

    test('loadFriends with a negative pageSize is an ArgumentError', () async {
      final (_, service) = await signedIn();
      await expectLater(service.loadFriends(pageSize: -1), throwsArgumentError);
    });

    test('showFriendsList opens the overlay', () async {
      final (api, service) = await signedIn();
      await service.showFriendsList();
      expect(api.overlays.single, ('Friends', null));
    });

    test('viewPlayerProfile opens overlay to user', () async {
      final (api, service) = await signedIn();
      await service.viewPlayerProfile(playerID: '765');
      expect(api.overlays.single, ('steamid', '765'));
      expect(service.viewPlayerProfile(playerID: ''), throwsArg);
    });

    test('getAuthCode returns the web API ticket', () async {
      final (api, service) = await signedIn();
      final ticket = await service.getAuthCode('my-server');
      expect(api.ticketIdentities, ['my-server']);
      expect(utf8.decode(_unhex(ticket!)), 'ticket:my-server');
    });

    test('showSavedGames is not supported', () async {
      final (_, service) = await signedIn();
      expect(
        (await thrown(service.showSavedGames(title: 't'))).code,
        'not_supported',
      );
    });
  });
}

List<int> _unhex(String hex) => [
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
];

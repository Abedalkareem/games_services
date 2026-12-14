import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:games_services_platform_interface/models.dart';
import 'package:games_services_windows/src/playfab/playfab_service.dart';

import 'playfab_service_auth_test.dart' show thrown;
import 'support.dart';

final _definitions = [
  {
    'id': 'ten',
    'name': 'Ten',
    'description': 'Do ten',
    'totalSteps': 10,
    'lockedImage': 'https://img.test/l.png',
    'unlockedImage': 'https://img.test/u.png',
  },
  {'id': 'one', 'name': 'One', 'description': 'Do one', 'totalSteps': 1},
];

Future<(FakePlayFab, PlayFabService)> signedIn({String? progress}) async {
  final fake = FakePlayFab(achievements: _definitions, progress: progress);
  final service = fake.service();
  await service.signIn(ignoreImages: true);
  return (fake, service);
}

/// Mirrors the typed casts of `AchievementItemData.fromJson` in games_services
/// (this package cannot depend on it).
class _Item {
  _Item.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      name = json['name'] as String,
      description = json['description'] as String,
      lockedImage = json['lockedImage'] as String?,
      unlockedImage = json['unlockedImage'] as String?,
      totalSteps = json['totalSteps'] as int,
      completedSteps = json['completedSteps'] as int,
      unlocked = json['unlocked'] as bool;

  final String id, name, description;
  final String? lockedImage, unlockedImage;
  final int totalSteps, completedSteps;
  final bool unlocked;
}

void main() {
  test('unlock sets progress to totalSteps', () async {
    final (fake, service) = await signedIn();
    await service.unlock(achievement: Achievement(windowsID: 'ten'));
    expect(fake.progressMap, {'ten': 10});
  });

  test('unlock below 100 percent sets a share of totalSteps', () async {
    final (fake, service) = await signedIn();
    await service.unlock(
      achievement: Achievement(windowsID: 'ten', percentComplete: 25),
    );
    expect(fake.progressMap, {'ten': 3});
  });

  test('increment adds steps and caps at totalSteps', () async {
    final (fake, service) = await signedIn(progress: '{"ten":4,"one":1}');
    await service.increment(
      achievement: Achievement(windowsID: 'ten', steps: 3),
    );
    expect(fake.progressMap, {'ten': 7, 'one': 1});
    await service.increment(
      achievement: Achievement(windowsID: 'ten', steps: 9),
    );
    expect(fake.progressMap['ten'], 10);
  });

  test('setSteps sets and caps', () async {
    final (fake, service) = await signedIn();
    await service.setSteps(
      achievement: Achievement(windowsID: 'ten', steps: 6),
    );
    expect(fake.progressMap['ten'], 6);
    await service.setSteps(
      achievement: Achievement(windowsID: 'ten', steps: 60),
    );
    expect(fake.progressMap['ten'], 10);
  });

  test('unlock unknown id throws not_found', () async {
    final (_, service) = await signedIn();
    final error = await thrown(
      service.unlock(achievement: Achievement(windowsID: 'nope')),
    );
    expect(error.code, 'not_found');
  });

  test('empty windowsID throws ArgumentError naming windowsID', () async {
    final (_, service) = await signedIn();
    for (final call in [
      () => service.unlock(achievement: Achievement()),
      () => service.increment(achievement: Achievement()),
      () => service.setSteps(achievement: Achievement()),
    ]) {
      await expectLater(
        call(),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.toString(),
            'message',
            contains('windowsID'),
          ),
        ),
      );
    }
  });

  test('loadAchievements returns AchievementItemData json', () async {
    final (fake, service) = await signedIn(progress: '{"ten":4,"one":1}');
    final result = await service.loadAchievements();
    final items = [
      for (final e in jsonDecode(result!) as List)
        _Item.fromJson(e as Map<String, dynamic>),
    ];
    expect(items.map((i) => i.id), ['ten', 'one']);
    expect(items[0].completedSteps, 4);
    expect(items[0].totalSteps, 10);
    expect(items[0].unlocked, isFalse);
    expect(items[1].unlocked, isTrue);
    expect(items[0].lockedImage, base64Encode([1, 2, 3]));
    expect(items[1].lockedImage, isNull);
    expect(fake.downloads, hasLength(2));
  });

  test('loadAchievements with ignoreImages downloads nothing', () async {
    final (fake, service) = await signedIn();
    final result = await service.loadAchievements(ignoreImages: true);
    expect(jsonDecode(result!)[0]['lockedImage'], isNull);
    expect(fake.downloads, isEmpty);
    expect(jsonDecode(result)[0]['completedSteps'], 0);
  });

  test('concurrent unlocks and increments all persist', () async {
    final (fake, service) = await signedIn();
    await Future.wait([
      service.unlock(achievement: Achievement(windowsID: 'one')),
      service.increment(achievement: Achievement(windowsID: 'ten', steps: 2)),
      service.increment(achievement: Achievement(windowsID: 'ten', steps: 3)),
    ]);
    expect(fake.progressMap, {'one': 1, 'ten': 5});
  });

  test('loadFriends with a negative pageSize is an ArgumentError', () async {
    final (_, service) = await signedIn();
    await expectLater(service.loadFriends(pageSize: -1), throwsArgumentError);
  });

  test('loadFriends survives a bad avatar url', () async {
    final fake = FakePlayFab(
      friends: [
        {
          'FriendPlayFabId': 'F1',
          'Profile': {
            'PlayerId': 'F1',
            'DisplayName': 'Fay',
            'AvatarUrl': 'https://img.test/files/missing.png',
          },
        },
      ],
    );
    final service = fake.service();
    await service.signIn(ignoreImages: true);
    final players =
        jsonDecode((await service.loadFriends(pageSize: 5))!) as List;
    expect((players.single as Map)['iconImage'], isNull);
  });

  test('resetAchievements writes an empty object', () async {
    final (fake, service) = await signedIn(progress: '{"ten":4}');
    await service.resetAchievements();
    expect(fake.progressMap, isEmpty);
  });

  test('loadFriends returns PlayerData json', () async {
    final fake = FakePlayFab(
      friends: [
        {
          'FriendPlayFabId': 'F1',
          'Profile': {
            'PlayerId': 'F1',
            'DisplayName': 'Fay',
            'AvatarUrl': 'https://img.test/f.png',
          },
        },
        {'FriendPlayFabId': 'F2', 'TitleDisplayName': 'Gus'},
      ],
    );
    final service = fake.service();
    await service.signIn(ignoreImages: true);
    final result = await service.loadFriends(pageSize: 10);
    final players = [
      for (final e in jsonDecode(result!) as List)
        PlayerData.fromJson(e as Map<String, dynamic>),
    ];
    expect(players.map((p) => p.playerID), ['F1', 'F2']);
    expect(players.map((p) => p.displayName), ['Fay', 'Gus']);
    expect(players[0].iconImage, base64Encode([1, 2, 3]));
    expect(players[1].iconImage, isNull);
    expect(await service.loadFriends(pageSize: 1), isNot(contains('Gus')));
  });

  test('showAchievements throws not_supported', () async {
    final (_, service) = await signedIn();
    expect((await thrown(service.showAchievements())).code, 'not_supported');
  });
}

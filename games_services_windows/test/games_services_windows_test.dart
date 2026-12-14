import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:games_services_platform_interface/device.dart';
import 'package:games_services_platform_interface/game_services_platform_interface.dart';
import 'package:games_services_platform_interface/models.dart';
import 'package:games_services_windows/games_services_windows.dart';
// ignore: implementation_imports
import 'package:games_services_windows/src/windows_service.dart';

class FakeService extends WindowsService {
  int unlockCalls = 0;
  int disposeCount = 0;
  final playerController = StreamController<PlayerData?>.broadcast();

  @override
  Stream<PlayerData?> get player => playerController.stream;

  @override
  Future<String?> unlock({required Achievement achievement}) async {
    unlockCalls++;
    return 'ok';
  }

  @override
  Future<void> dispose() async => disposeCount++;
}

class BareService extends WindowsService {}

Matcher throwsCode(String code) =>
    throwsA(isA<PlatformException>().having((e) => e.code, 'code', code));

void main() {
  late bool originalIsWindows;

  setUp(() {
    originalIsWindows = Device.isPlatformWindows;
    Device.isPlatformWindows = true;
    GamesServicesWindows.resetForTesting();
  });

  tearDown(() {
    Device.isPlatformWindows = originalIsWindows;
    GamesServicesWindows.resetForTesting();
  });

  test('registerWith sets the platform instance', () {
    GamesServicesWindows.registerWith();
    expect(GamesServicesPlatform.instance, isA<GamesServicesWindows>());
  });

  test('calls before a service is chosen throw no_service_selected', () async {
    await expectLater(
      GamesServicesWindows().signIn(),
      throwsCode('no_service_selected'),
    );
  });

  test('calls are forwarded to the active service', () async {
    final fake = FakeService();
    GamesServicesWindows.useService(fake);
    final result = await GamesServicesWindows().unlock(
      achievement: Achievement(windowsID: 'a'),
    );
    expect(result, 'ok');
    expect(fake.unlockCalls, 1);
  });

  test('switching services disposes the old one and emits null', () async {
    final a = FakeService();
    final b = FakeService();
    final events = <PlayerData?>[];
    final sub = GamesServicesWindows().player.listen(events.add);
    GamesServicesWindows.useService(a);
    a.playerController.add(const PlayerData(playerID: '1', displayName: 'P'));
    await Future<void>.delayed(Duration.zero);
    GamesServicesWindows.useService(b);
    await Future<void>.delayed(Duration.zero);
    a.playerController.add(const PlayerData(playerID: '2', displayName: 'Old'));
    b.playerController.add(const PlayerData(playerID: '3', displayName: 'New'));
    await Future<void>.delayed(Duration.zero);

    expect(a.disposeCount, 1);
    expect(b.disposeCount, 0);
    expect(events.map((e) => e?.playerID), [null, '1', null, '3']);
    await sub.cancel();
  });

  test('a new listener gets null before any service is chosen', () async {
    expect(await GamesServicesWindows().player.first, isNull);
  });

  test(
    'a late listener gets the current player, null after a switch',
    () async {
      final a = FakeService();
      GamesServicesWindows.useService(a);
      a.playerController.add(const PlayerData(playerID: '1', displayName: 'P'));
      await Future<void>.delayed(Duration.zero);

      final late = await GamesServicesWindows().player.first;
      expect(late?.playerID, '1');

      GamesServicesWindows.useService(FakeService());
      await Future<void>.delayed(Duration.zero);
      expect(await GamesServicesWindows().player.first, isNull);
    },
  );

  test('use* do nothing off Windows', () async {
    Device.isPlatformWindows = false;
    GamesServicesWindows.useSteam();
    GamesServicesWindows.usePlayFab(titleId: 't', sessionTicket: 's');
    await expectLater(
      GamesServicesWindows().signIn(),
      throwsCode('no_service_selected'),
    );
  });

  test('useSteam and usePlayFab select a service on Windows', () async {
    GamesServicesWindows.useSteam();
    // Steam rejects calls before signIn; this proves the Steam service is
    // selected without loading the Steam DLL.
    await expectLater(
      GamesServicesWindows().showAchievements(),
      throwsCode('not_signed_in'),
    );
    GamesServicesWindows.usePlayFab(titleId: 't', sessionTicket: 's');
    // PlayFab has no screens; this proves a service is selected without
    // touching the network.
    await expectLater(
      GamesServicesWindows().showAchievements(),
      throwsCode('not_supported'),
    );
  });

  test('unsupported method throws not_supported', () async {
    GamesServicesWindows.useService(BareService());
    await expectLater(
      GamesServicesWindows().showAchievements(),
      throwsCode('not_supported'),
    );
    await expectLater(
      GamesServicesWindows().friendsAccess,
      throwsCode('not_supported'),
    );
  });
}

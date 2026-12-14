import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:games_services/games_services.dart';
import 'package:games_services_platform_interface/game_services_platform_interface.dart';
import 'package:games_services_platform_interface/models.dart';
import 'package:games_services_windows/games_services_windows.dart';
// ignore: implementation_imports
import 'package:games_services_windows/src/windows_service.dart';

class _FakeService extends WindowsService {
  final controller = StreamController<PlayerData?>.broadcast();

  @override
  Stream<PlayerData?> get player => controller.stream;
}

void main() {
  late _FakeService service;

  setUp(() {
    GamesServicesWindows.resetForTesting();
    GamesServicesWindows.registerWith();
    service = _FakeService();
    GamesServicesWindows.useService(service);
  });

  tearDown(GamesServicesWindows.resetForTesting);

  test('isSignedIn is false before and true after sign in', () async {
    expect(await GameAuth.isSignedIn.timeout(const Duration(seconds: 2)), false);

    service.controller.add(const PlayerData(playerID: 'p1', displayName: 'Me'));
    await Future<void>.delayed(Duration.zero);

    expect(await GameAuth.isSignedIn.timeout(const Duration(seconds: 2)), true);
    expect(
      await Player.getPlayerID().timeout(const Duration(seconds: 2)),
      'p1',
    );
    expect(
      await Player.getPlayerName().timeout(const Duration(seconds: 2)),
      'Me',
    );
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:games_services/games_services.dart';
import 'package:games_services_platform_interface/game_services_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class MockPlatform extends GamesServicesPlatform
    with MockPlatformInterfaceMixin {
  final captured = <String, String>{};

  @override
  Future<String?> showLeaderboards({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
    TimeScope timeScope = TimeScope.allTime,
    PlayerScope playerScope = PlayerScope.global,
  }) async {
    captured['showLeaderboards'] = windowsLeaderboardID;
    return null;
  }

  @override
  Future<String?> loadLeaderboardScores({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
    bool playerCentered = false,
    required PlayerScope scope,
    required TimeScope timeScope,
    bool forceRefresh = false,
    bool ignoreImages = false,
    required int maxResults,
  }) async {
    captured['loadLeaderboardScores'] = windowsLeaderboardID;
    return null;
  }

  @override
  Future<String?> getPlayerScoreObject({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
    required PlayerScope scope,
    required TimeScope timeScope,
  }) async {
    captured['getPlayerScoreObject'] = windowsLeaderboardID;
    return null;
  }

  @override
  Future<String?> loadPreviousOccurrence({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
    required TimeScope timeScope,
  }) async {
    captured['loadPreviousOccurrence'] = windowsLeaderboardID;
    return null;
  }

  @override
  Future<int?> getPlayerScore({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
  }) async {
    captured['getPlayerScore'] = windowsLeaderboardID;
    return null;
  }
}

void main() {
  late MockPlatform platform;

  setUp(() {
    platform = MockPlatform();
    GamesServicesPlatform.instance = platform;
  });

  test('Leaderboards pass windowsLeaderboardID to the platform', () async {
    await Leaderboards.showLeaderboards(windowsLeaderboardID: 'w1');
    await Leaderboards.loadLeaderboardScores(
      windowsLeaderboardID: 'w2',
      scope: PlayerScope.global,
      timeScope: TimeScope.allTime,
      maxResults: 5,
    );
    await Leaderboards.getPlayerScoreObject(
      windowsLeaderboardID: 'w3',
      scope: PlayerScope.global,
      timeScope: TimeScope.allTime,
    );
    await Leaderboards.loadPreviousOccurrence(
      windowsLeaderboardID: 'w4',
      timeScope: TimeScope.allTime,
    );
    expect(platform.captured, {
      'showLeaderboards': 'w1',
      'loadLeaderboardScores': 'w2',
      'getPlayerScoreObject': 'w3',
      'loadPreviousOccurrence': 'w4',
    });
  });

  test('Player.getPlayerScore passes windowsLeaderboardID', () async {
    await Player.getPlayerScore(windowsLeaderboardID: 'w5');
    expect(platform.captured['getPlayerScore'], 'w5');
  });

  test('GamesServices facade passes windowsLeaderboardID', () async {
    await GamesServices.showLeaderboards(windowsLeaderboardID: 'f1');
    await GamesServices.loadLeaderboardScores(
      windowsLeaderboardID: 'f2',
      scope: PlayerScope.global,
      timeScope: TimeScope.allTime,
      maxResults: 5,
    );
    await GamesServices.getPlayerScore(windowsLeaderboardID: 'f3');
    expect(platform.captured, {
      'showLeaderboards': 'f1',
      'loadLeaderboardScores': 'f2',
      'getPlayerScore': 'f3',
    });
  });

  test('windowsLeaderboardID defaults to empty', () async {
    await Leaderboards.showLeaderboards();
    expect(platform.captured['showLeaderboards'], '');
  });
}

import 'dart:convert';

import 'package:games_services/src/models/leaderboard_score_data.dart';
import 'package:games_services_platform_interface/errors.dart';
import 'package:games_services_platform_interface/game_services_platform_interface.dart';
import 'package:games_services_platform_interface/models.dart';

abstract class Leaderboards {
  /// Open the device's default leaderboards screen. If a leaderboard ID is provided,
  /// it will display the specific leaderboard, otherwise it will show the list of all leaderboards.
  ///
  /// The `timeScope` parameter allows you to specify the time range for the leaderboard scores.
  /// The `playerScope` parameter allows you to specify whether to show global scores or just the player's friends.
  ///
  /// [iOSLeaderboardID] is the leaderboard ID for Game Center, [androidLeaderboardID]
  /// the one for Google Play Games and [windowsLeaderboardID] the one for Windows
  /// (Steam leaderboard name or PlayFab statistic name).
  static Future<String?> showLeaderboards({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
    TimeScope timeScope = TimeScope.allTime,
    PlayerScope playerScope = PlayerScope.global,
  }) => GamesServicesPlatform.instance.showLeaderboards(
    iOSLeaderboardID: iOSLeaderboardID,
    androidLeaderboardID: androidLeaderboardID,
    windowsLeaderboardID: windowsLeaderboardID,
    timeScope: timeScope,
    playerScope: playerScope,
  );

  /// Get leaderboard scores as a list. Use this to build a custom UI.
  /// To show the device's default leaderboards screen use [showLeaderboards].
  ///
  /// The `forceRefresh` argument will invalidate the cache on Android, fetching
  /// the latest results. It has no affect on iOS.
  ///
  /// The `ignoreImages` argument skips loading each entry's player image, so
  /// `scoreHolder.iconImage` is null. The images are loaded one entry at a
  /// time before the call returns, so skipping them makes larger pages much
  /// faster.
  ///
  /// A failed request throws a `PlatformException`. Its code is one of the
  /// constants in [LeaderboardScoresErrorCode].
  static Future<List<LeaderboardScoreData>?> loadLeaderboardScores({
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
    final response = await GamesServicesPlatform.instance.loadLeaderboardScores(
      androidLeaderboardID: androidLeaderboardID,
      windowsLeaderboardID: windowsLeaderboardID,
      iOSLeaderboardID: iOSLeaderboardID,
      playerCentered: playerCentered,
      scope: scope,
      timeScope: timeScope,
      forceRefresh: forceRefresh,
      ignoreImages: ignoreImages,
      maxResults: maxResults,
    );
    if (response != null) {
      Iterable items = json.decode(response) as List;
      return List<LeaderboardScoreData>.from(
        items.map((model) => LeaderboardScoreData.fromJson(model)).toList(),
      );
    }
    return null;
  }

  /// Get leaderboard score data for the current player.
  /// Pass the leaderboard ID for each platform you support, including
  /// [windowsLeaderboardID] for Windows (Steam/PlayFab).
  static Future<LeaderboardScoreData?> getPlayerScoreObject({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
    required PlayerScope scope,
    required TimeScope timeScope,
  }) async {
    final response = await GamesServicesPlatform.instance.getPlayerScoreObject(
      androidLeaderboardID: androidLeaderboardID,
      windowsLeaderboardID: windowsLeaderboardID,
      iOSLeaderboardID: iOSLeaderboardID,
      scope: scope,
      timeScope: timeScope,
    );
    if (response == null) return null;
    return LeaderboardScoreData.fromJson(json.decode(response));
  }

  /// Load the previous occurrence of the player's score from a leaderboard.
  /// Returns the score data that precedes the player's current best score.
  ///
  /// This is useful for tracking score progression over time.
  ///
  /// Currently only supported on iOS 14.0+ and macOS 11.0+.
  /// [windowsLeaderboardID] is the Windows (Steam/PlayFab) leaderboard ID.
  static Future<LeaderboardScoreData?> loadPreviousOccurrence({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
    required TimeScope timeScope,
  }) async {
    final response = await GamesServicesPlatform.instance
        .loadPreviousOccurrence(
          androidLeaderboardID: androidLeaderboardID,
          windowsLeaderboardID: windowsLeaderboardID,
          iOSLeaderboardID: iOSLeaderboardID,
          timeScope: timeScope,
        );

    if (response == null) {
      return null;
    }

    return LeaderboardScoreData.fromJson(json.decode(response));
  }

  /// Submit a score to specific leaderboard.
  /// [Score] takes three parameters:
  /// [androidLeaderboardID] the leaderboard ID for Google Play Games.
  /// [iOSLeaderboardID] the leaderboard ID for Game Center.
  /// [windowsLeaderboardID] the leaderboard ID for Windows (Steam/PlayFab).
  /// [value] the score.
  static Future<String?> submitScore({required Score score}) =>
      GamesServicesPlatform.instance.submitScore(score: score);
}

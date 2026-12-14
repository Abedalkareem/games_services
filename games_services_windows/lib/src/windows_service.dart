import 'dart:typed_data';

import 'package:games_services_platform_interface/models.dart';

import 'errors.dart';

/// A backend (Steam or PlayFab) behind `GamesServicesWindows`.
///
/// Every method throws `not_supported` until a service overrides it.
abstract class WindowsService {
  /// Stream of the signed in player, `null` when signed out.
  Stream<PlayerData?> get player => const Stream.empty();

  /// Release resources. Called once when the service is replaced.
  Future<void> dispose() async {}

  Future<String?> increment({required Achievement achievement}) async =>
      throw notSupported('increment');

  Future<String?> setSteps({required Achievement achievement}) async =>
      throw notSupported('setSteps');

  Future<String?> unlock({required Achievement achievement}) async =>
      throw notSupported('unlock');

  Future<String?> submitScore({required Score score}) async =>
      throw notSupported('submitScore');

  Future<String?> showAchievements() async =>
      throw notSupported('showAchievements');

  Future<String?> showLeaderboards({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
    TimeScope timeScope = TimeScope.allTime,
    PlayerScope playerScope = PlayerScope.global,
  }) async => throw notSupported('showLeaderboards');

  Future<String?> loadAchievements({
    bool forceRefresh = false,
    bool ignoreImages = false,
  }) async => throw notSupported('loadAchievements');

  Future<String?> resetAchievements() async =>
      throw notSupported('resetAchievements');

  Future<String?> loadLeaderboardScores({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
    bool playerCentered = false,
    required PlayerScope scope,
    required TimeScope timeScope,
    required int maxResults,
    bool forceRefresh = false,
    bool ignoreImages = false,
  }) async => throw notSupported('loadLeaderboardScores');

  Future<String?> getPlayerScoreObject({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
    required PlayerScope scope,
    required TimeScope timeScope,
  }) async => throw notSupported('getPlayerScoreObject');

  Future<String?> loadPreviousOccurrence({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
    required TimeScope timeScope,
  }) async => throw notSupported('loadPreviousOccurrence');

  Future<int?> getPlayerScore({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
  }) async => throw notSupported('getPlayerScore');

  Future<String?> signIn({bool ignoreImages = false}) async =>
      throw notSupported('signIn');

  Future<String?> getAuthCode(
    String clientID, {
    bool forceRefreshToken = false,
  }) async => throw notSupported('getAuthCode');

  Future<String?> showAccessPoint(AccessPointLocation location) async =>
      throw notSupported('showAccessPoint');

  Future<String?> hideAccessPoint() async =>
      throw notSupported('hideAccessPoint');

  Future<String?> getPlayerHiResImage() async =>
      throw notSupported('getPlayerHiResImage');

  Future<String?> saveGame({
    required String data,
    required String name,
    Uint8List? coverImage,
    String? description,
    Duration? playedTime,
  }) async => throw notSupported('saveGame');

  Future<String?> loadGame({required String name}) async =>
      throw notSupported('loadGame');

  Future<String?> deleteGame({required String name}) async =>
      throw notSupported('deleteGame');

  Future<String?> showSavedGames({
    required String title,
    bool allowNew = true,
    bool allowDelete = true,
    int? maxResults,
  }) async => throw notSupported('showSavedGames');

  Future<String?> getSavedGames({
    bool forceRefresh = false,
    bool ignoreImages = false,
  }) async => throw notSupported('getSavedGames');

  Future<IdentityVerificationSignature?>
  fetchIdentityVerificationSignature() async =>
      throw notSupported('fetchIdentityVerificationSignature');

  Future<String?> showFriendsList() async =>
      throw notSupported('showFriendsList');

  Future<FriendsAccess> get friendsAccess async =>
      throw notSupported('friendsAccess');

  Future<String?> loadFriends({
    required int pageSize,
    bool forceRefresh = false,
  }) async => throw notSupported('loadFriends');

  Future<String?> viewPlayerProfile({
    required String playerID,
    String? playerInGameName,
    String? localInGameName,
  }) async => throw notSupported('viewPlayerProfile');

  Future<PlayerData?> searchForPlayer() async =>
      throw notSupported('searchForPlayer');

  Future<String?> sendFriendRequest() async =>
      throw notSupported('sendFriendRequest');
}

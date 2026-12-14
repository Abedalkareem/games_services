import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:games_services_platform_interface/device.dart';
import 'package:games_services_platform_interface/game_services_platform_interface.dart';
import 'package:games_services_platform_interface/models.dart';

import 'errors.dart';
import 'playfab/playfab_client.dart';
import 'playfab/playfab_service.dart';
import 'steam/steam_ffi.dart';
import 'steam/steam_service.dart';
import 'windows_service.dart';

/// The Windows implementation of games_services. It forwards every call to
/// the service chosen with [useSteam] or [usePlayFab].
class GamesServicesWindows extends GamesServicesPlatform {
  static WindowsService? _service;
  static StreamSubscription<PlayerData?>? _playerSubscription;
  static StreamController<PlayerData?> _playerController =
      StreamController<PlayerData?>.broadcast();

  // The latest player, replayed to every new listener so a listener added
  // after sign in still gets the current value (null before any sign in).
  static PlayerData? _latestPlayer;

  static void _emitPlayer(PlayerData? player) {
    _latestPlayer = player;
    _playerController.add(player);
  }

  /// Registers this class as the [GamesServicesPlatform] instance.
  static void registerWith() {
    GamesServicesPlatform.instance = GamesServicesWindows();
  }

  /// Use Steam for achievements, leaderboards and the player.
  /// Does nothing off Windows.
  static void useSteam() {
    if (!Device.isPlatformWindows) return;
    useService(SteamService(api: FfiSteamApi()));
  }

  /// Use PlayFab with a session ticket the game obtained itself.
  /// Does nothing off Windows.
  static void usePlayFab({
    required String titleId,
    required String sessionTicket,
  }) {
    if (!Device.isPlatformWindows) return;
    useService(
      PlayFabService(
        client: PlayFabClient(titleId: titleId, sessionTicket: sessionTicket),
      ),
    );
  }

  @visibleForTesting
  static void useService(WindowsService service) {
    final old = _service;
    if (identical(old, service)) return;
    _playerSubscription?.cancel();
    _service = service;
    _playerSubscription = service.player.listen(
      _emitPlayer,
      onError: _playerController.addError,
    );
    if (old != null) {
      _emitPlayer(null);
      old.dispose();
    }
  }

  /// Forget the active service and player stream. For tests only.
  @visibleForTesting
  static void resetForTesting() {
    _playerSubscription?.cancel();
    _playerSubscription = null;
    _service = null;
    _latestPlayer = null;
    _playerController.close();
    _playerController = StreamController<PlayerData?>.broadcast();
  }

  WindowsService get _active =>
      _service ??
      (throw windowsError(
        GamesServicesWindowsErrorCode.noServiceSelected,
        'Call GamesServicesWindows.useSteam() or usePlayFab() first.',
      ));

  @override
  Stream<PlayerData?> get player => Stream<PlayerData?>.multi((listener) {
    listener.add(_latestPlayer);
    final subscription = _playerController.stream.listen(
      listener.add,
      onError: listener.addError,
    );
    listener.onCancel = subscription.cancel;
  });

  @override
  Future<String?> increment({required Achievement achievement}) async =>
      _active.increment(achievement: achievement);

  @override
  Future<String?> setSteps({required Achievement achievement}) async =>
      _active.setSteps(achievement: achievement);

  @override
  Future<String?> unlock({required Achievement achievement}) async =>
      _active.unlock(achievement: achievement);

  @override
  Future<String?> submitScore({required Score score}) async =>
      _active.submitScore(score: score);

  @override
  Future<String?> showAchievements() async => _active.showAchievements();

  @override
  Future<String?> showLeaderboards({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
    TimeScope timeScope = TimeScope.allTime,
    PlayerScope playerScope = PlayerScope.global,
  }) async => _active.showLeaderboards(
    iOSLeaderboardID: iOSLeaderboardID,
    androidLeaderboardID: androidLeaderboardID,
    windowsLeaderboardID: windowsLeaderboardID,
    timeScope: timeScope,
    playerScope: playerScope,
  );

  @override
  Future<String?> loadAchievements({
    bool forceRefresh = false,
    bool ignoreImages = false,
  }) async => _active.loadAchievements(
    forceRefresh: forceRefresh,
    ignoreImages: ignoreImages,
  );

  @override
  Future<String?> resetAchievements() async => _active.resetAchievements();

  @override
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
  }) async => _active.loadLeaderboardScores(
    iOSLeaderboardID: iOSLeaderboardID,
    androidLeaderboardID: androidLeaderboardID,
    windowsLeaderboardID: windowsLeaderboardID,
    playerCentered: playerCentered,
    scope: scope,
    timeScope: timeScope,
    maxResults: maxResults,
    forceRefresh: forceRefresh,
    ignoreImages: ignoreImages,
  );

  @override
  Future<String?> getPlayerScoreObject({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
    required PlayerScope scope,
    required TimeScope timeScope,
  }) async => _active.getPlayerScoreObject(
    iOSLeaderboardID: iOSLeaderboardID,
    androidLeaderboardID: androidLeaderboardID,
    windowsLeaderboardID: windowsLeaderboardID,
    scope: scope,
    timeScope: timeScope,
  );

  @override
  Future<String?> loadPreviousOccurrence({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
    required TimeScope timeScope,
  }) async => _active.loadPreviousOccurrence(
    iOSLeaderboardID: iOSLeaderboardID,
    androidLeaderboardID: androidLeaderboardID,
    windowsLeaderboardID: windowsLeaderboardID,
    timeScope: timeScope,
  );

  @override
  Future<int?> getPlayerScore({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
  }) async => _active.getPlayerScore(
    iOSLeaderboardID: iOSLeaderboardID,
    androidLeaderboardID: androidLeaderboardID,
    windowsLeaderboardID: windowsLeaderboardID,
  );

  @override
  Future<String?> signIn({bool ignoreImages = false}) async =>
      _active.signIn(ignoreImages: ignoreImages);

  @override
  Future<String?> getAuthCode(
    String clientID, {
    bool forceRefreshToken = false,
  }) async =>
      _active.getAuthCode(clientID, forceRefreshToken: forceRefreshToken);

  @override
  Future<String?> showAccessPoint(AccessPointLocation location) async =>
      _active.showAccessPoint(location);

  @override
  Future<String?> hideAccessPoint() async => _active.hideAccessPoint();

  @override
  Future<String?> getPlayerHiResImage() async => _active.getPlayerHiResImage();

  @override
  Future<String?> saveGame({
    required String data,
    required String name,
    Uint8List? coverImage,
    String? description,
    Duration? playedTime,
  }) async => _active.saveGame(
    data: data,
    name: name,
    coverImage: coverImage,
    description: description,
    playedTime: playedTime,
  );

  @override
  Future<String?> loadGame({required String name}) async =>
      _active.loadGame(name: name);

  @override
  Future<String?> deleteGame({required String name}) async =>
      _active.deleteGame(name: name);

  @override
  Future<String?> showSavedGames({
    required String title,
    bool allowNew = true,
    bool allowDelete = true,
    int? maxResults,
  }) async => _active.showSavedGames(
    title: title,
    allowNew: allowNew,
    allowDelete: allowDelete,
    maxResults: maxResults,
  );

  @override
  Future<String?> getSavedGames({
    bool forceRefresh = false,
    bool ignoreImages = false,
  }) async => _active.getSavedGames(
    forceRefresh: forceRefresh,
    ignoreImages: ignoreImages,
  );

  @override
  Future<IdentityVerificationSignature?>
  fetchIdentityVerificationSignature() async =>
      _active.fetchIdentityVerificationSignature();

  @override
  Future<String?> showFriendsList() async => _active.showFriendsList();

  @override
  Future<FriendsAccess> get friendsAccess async => _active.friendsAccess;

  @override
  Future<String?> loadFriends({
    required int pageSize,
    bool forceRefresh = false,
  }) async =>
      _active.loadFriends(pageSize: pageSize, forceRefresh: forceRefresh);

  @override
  Future<String?> viewPlayerProfile({
    required String playerID,
    String? playerInGameName,
    String? localInGameName,
  }) async => _active.viewPlayerProfile(
    playerID: playerID,
    playerInGameName: playerInGameName,
    localInGameName: localInGameName,
  );

  @override
  Future<PlayerData?> searchForPlayer() async => _active.searchForPlayer();

  @override
  Future<String?> sendFriendRequest() async => _active.sendFriendRequest();
}

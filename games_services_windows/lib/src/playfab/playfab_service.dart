import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:games_services_platform_interface/models.dart';

import '../errors.dart';
import '../windows_service.dart';
import 'playfab_achievements.dart';
import 'playfab_client.dart';
import 'playfab_leaderboards.dart';
import 'playfab_saves.dart';

const _profileConstraints = {'ShowDisplayName': true, 'ShowAvatarUrl': true};

/// PlayFab backed service. The game signs the player in and passes the
/// session ticket through [PlayFabClient]; this class never logs in.
class PlayFabService extends WindowsService {
  PlayFabService({required PlayFabClient client})
    : _client = client,
      _achievements = PlayFabAchievements(client),
      _leaderboards = PlayFabLeaderboards(client),
      _saves = PlayFabSaves(client);

  final PlayFabClient _client;
  final PlayFabAchievements _achievements;
  final PlayFabLeaderboards _leaderboards;
  final PlayFabSaves _saves;
  final StreamController<PlayerData?> _player =
      StreamController<PlayerData?>.broadcast();

  bool _signedIn = false;
  bool _hasPlayer = false;
  PlayerData? _latest;

  /// Replays the latest value to new listeners.
  @override
  Stream<PlayerData?> get player async* {
    if (_hasPlayer) yield _latest;
    yield* _player.stream;
  }

  void _emit(PlayerData? value) {
    _hasPlayer = true;
    _latest = value;
    if (!_player.isClosed) _player.add(value);
  }

  /// Runs [call] after sign-in. A rejected ticket signs the player out.
  Future<T> _signedInCall<T>(Future<T> Function() call) async {
    if (!_signedIn) {
      throw windowsError(
        GamesServicesWindowsErrorCode.notSignedIn,
        'Call signIn() first.',
      );
    }
    try {
      return await call();
    } on PlatformException catch (e) {
      if (e.code == GamesServicesWindowsErrorCode.sessionExpired) {
        _signedIn = false;
        _emit(null);
      }
      rethrow;
    }
  }

  @override
  Future<String?> signIn({bool ignoreImages = false}) async {
    final Map<String, dynamic> data;
    final ({String id, String type}) entity;
    try {
      data = await _client.client('/Client/GetPlayerProfile', {
        'ProfileConstraints': _profileConstraints,
      });
      // The player id is the entity id, the same id leaderboard rows carry.
      entity = await _client.ensureEntityKey();
    } on PlatformException catch (e) {
      if (e.code == GamesServicesWindowsErrorCode.sessionExpired) {
        _signedIn = false;
        _emit(null);
      }
      rethrow;
    }
    final profile = (data['PlayerProfile'] as Map?)?.cast<String, dynamic>();
    if (profile == null || profile['PlayerId'] == null) {
      throw windowsError(
        GamesServicesWindowsErrorCode.requestFailed,
        'GetPlayerProfile returned no player profile.',
      );
    }
    final avatarUrl = profile['AvatarUrl'] as String?;
    final icon = ignoreImages
        ? null
        : await _client.downloadImageBase64(avatarUrl);
    _signedIn = true;
    final player = PlayerData(
      playerID: entity.id,
      displayName: (profile['DisplayName'] as String?) ?? '',
      iconImage: icon,
    );
    _emit(player);
    return jsonEncode(_playerJson(player));
  }

  Map<String, dynamic> _playerJson(PlayerData player) => {
    'playerID': player.playerID,
    'displayName': player.displayName,
    'iconImage': player.iconImage,
  };

  @override
  Future<String?> unlock({required Achievement achievement}) =>
      _signedInCall(() => _achievements.unlock(achievement));

  @override
  Future<String?> increment({required Achievement achievement}) =>
      _signedInCall(() => _achievements.increment(achievement));

  @override
  Future<String?> setSteps({required Achievement achievement}) =>
      _signedInCall(() => _achievements.setSteps(achievement));

  @override
  Future<String?> loadAchievements({
    bool forceRefresh = false,
    bool ignoreImages = false,
  }) => _signedInCall(() => _achievements.load(ignoreImages: ignoreImages));

  @override
  Future<String?> resetAchievements() => _signedInCall(_achievements.reset);

  @override
  Future<String?> submitScore({required Score score}) =>
      _signedInCall(() => _leaderboards.submitScore(score));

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
  }) => _signedInCall(
    () => _leaderboards.loadScores(
      leaderboardID: windowsLeaderboardID,
      playerCentered: playerCentered,
      scope: scope,
      maxResults: maxResults,
    ),
  );

  @override
  Future<String?> getPlayerScoreObject({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
    required PlayerScope scope,
    required TimeScope timeScope,
  }) => _signedInCall(
    () => _leaderboards.getPlayerScoreObject(windowsLeaderboardID),
  );

  @override
  Future<String?> loadPreviousOccurrence({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
    required TimeScope timeScope,
  }) => _signedInCall(
    () => _leaderboards.loadPreviousOccurrence(windowsLeaderboardID),
  );

  @override
  Future<int?> getPlayerScore({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
  }) => _signedInCall(() => _leaderboards.getPlayerScore(windowsLeaderboardID));

  @override
  Future<String?> saveGame({
    required String data,
    required String name,
    Uint8List? coverImage,
    String? description,
    Duration? playedTime,
  }) => _signedInCall(
    () => _saves.save(
      data: data,
      name: name,
      coverImage: coverImage,
      description: description,
      playedTime: playedTime,
    ),
  );

  @override
  Future<String?> loadGame({required String name}) =>
      _signedInCall(() => _saves.load(name));

  @override
  Future<String?> deleteGame({required String name}) =>
      _signedInCall(() => _saves.delete(name));

  @override
  Future<String?> getSavedGames({
    bool forceRefresh = false,
    bool ignoreImages = false,
  }) => _signedInCall(() => _saves.list(ignoreImages: ignoreImages));

  @override
  Future<FriendsAccess> get friendsAccess async => FriendsAccess.granted;

  @override
  Future<String?> loadFriends({
    required int pageSize,
    bool forceRefresh = false,
  }) => _signedInCall(() async {
    if (pageSize < 0) {
      throw ArgumentError.value(pageSize, 'pageSize', 'Must not be negative.');
    }
    final data = await _client.client('/Client/GetFriendsList', {
      'ProfileConstraints': _profileConstraints,
    });
    final friends = (data['Friends'] as List? ?? const []).whereType<Map>();
    final players = <Map<String, dynamic>>[];
    for (final friend in friends.take(pageSize)) {
      final profile = (friend['Profile'] as Map?) ?? const {};
      final avatarUrl = profile['AvatarUrl'] as String?;
      players.add({
        'playerID':
            (profile['PlayerId'] ?? friend['FriendPlayFabId']) as String?,
        'displayName':
            (profile['DisplayName'] ?? friend['TitleDisplayName'] ?? '')
                as String,
        'iconImage': await _client.downloadImageBase64(avatarUrl),
      });
    }
    return jsonEncode(players);
  });

  @override
  Future<String?> getAuthCode(
    String clientID, {
    bool forceRefreshToken = false,
  }) async => throw notSupported('getAuthCode');

  @override
  Future<void> dispose() async {
    _client.close();
    await _player.close();
  }
}

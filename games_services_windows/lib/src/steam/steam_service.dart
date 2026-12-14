import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:games_services_platform_interface/models.dart';

import '../errors.dart';
import '../png.dart';
import '../windows_service.dart';
import 'steam_api.dart';

/// File holding the saved games index in Steam Cloud.
const savedGamesIndexFile = 'games_services_saves.json';

const _int32Min = -0x80000000;
const _int32Max = 0x7FFFFFFF;

/// Steam backed service. Steam is the player's identity, so [signIn] only
/// initialises Steamworks; there is nothing to log in to.
///
/// - Achievements: Steam achievements; `increment` and `setSteps` use an int32
///   stat named like the achievement.
/// - Leaderboards: Steam leaderboards that already exist in Steamworks.
/// - Saved games: Steam Cloud files `<hex of the name>.save`, `<hex of the name>.cover.png` and the
///   index [savedGamesIndexFile].
class SteamService extends WindowsService {
  SteamService({required this._api});

  final SteamApi _api;
  final StreamController<PlayerData?> _player =
      StreamController<PlayerData?>.broadcast();
  final Map<String, int> _leaderboards = {};

  bool _signedIn = false;
  bool _hasPlayer = false;
  bool _disposed = false;
  PlayerData? _latest;

  // The index is read, changed and written back. Writes run one after another
  // so two saves started together keep both.
  Future<void> _tail = Future.value();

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

  void _requireSignedIn() {
    if (!_signedIn) {
      throw windowsError(
        GamesServicesWindowsErrorCode.notSignedIn,
        'Call signIn() first.',
      );
    }
  }

  // --- Player ---------------------------------------------------------------

  @override
  Future<String?> signIn({bool ignoreImages = false}) async {
    final result = _api.init();
    if (result is SteamInitFailed) {
      throw windowsError(result.code, result.message);
    }
    _signedIn = true;
    final image = ignoreImages ? null : await _api.largeAvatar(_api.steamId);
    final player = PlayerData(
      playerID: _api.steamId,
      displayName: _api.personaName,
      iconImage: _base64(image),
    );
    _emit(player);
    return jsonEncode(_playerJson(player));
  }

  Map<String, dynamic> _playerJson(PlayerData player) => {
    'playerID': player.playerID,
    'displayName': player.displayName,
    'iconImage': player.iconImage,
  };

  String? _base64(SteamImage? image) =>
      image == null ? null : base64Encode(encodePng(image));

  @override
  Future<String?> getAuthCode(
    String clientID, {
    bool forceRefreshToken = false,
  }) async {
    _requireSignedIn();
    final ticket = await _api.webApiTicket(clientID);
    if (ticket == null) {
      throw windowsError(
        GamesServicesWindowsErrorCode.requestFailed,
        'Steam did not return a web API ticket.',
      );
    }
    return ticket;
  }

  // --- Achievements ---------------------------------------------------------

  @override
  Future<String?> unlock({required Achievement achievement}) async {
    _requireSignedIn();
    final id = _achievementId(achievement);
    if (_api.isAchieved(id) == null || !_api.setAchievement(id)) {
      throw _achievementNotFound(id);
    }
    _storeStats();
    return null;
  }

  @override
  Future<String?> increment({required Achievement achievement}) async {
    _requireSignedIn();
    final id = _achievementId(achievement);
    final current = _api.getStatInt(id);
    if (current == null) throw _statNotFound(id);
    _setStat(id, current + achievement.steps);
    return null;
  }

  @override
  Future<String?> setSteps({required Achievement achievement}) async {
    _requireSignedIn();
    final id = _achievementId(achievement);
    if (_api.getStatInt(id) == null) throw _statNotFound(id);
    _setStat(id, achievement.steps);
    return null;
  }

  void _setStat(String id, int value) {
    _checkInt32(value, 'steps');
    if (!_api.setStatInt(id, value)) throw _statNotFound(id);
    _storeStats();
  }

  void _storeStats() {
    if (!_api.storeStats()) {
      throw windowsError(
        GamesServicesWindowsErrorCode.requestFailed,
        'Steam could not store the stats.',
      );
    }
  }

  @override
  Future<String?> loadAchievements({
    bool forceRefresh = false,
    bool ignoreImages = false,
  }) async {
    _requireSignedIn();
    final names = [
      for (var i = 0; i < _api.achievementCount; i++) _api.achievementName(i),
    ];
    final icons = await Future.wait([
      for (final name in names)
        ignoreImages ? Future.value(null) : _api.achievementIcon(name),
    ]);
    final items = <Map<String, dynamic>>[];
    for (var i = 0; i < names.length; i++) {
      final name = names[i];
      final unlocked = _api.isAchieved(name) ?? false;
      final icon = _base64(icons[i]);
      items.add({
        'id': name,
        'name': _api.achievementAttribute(name, 'name'),
        'description': _api.achievementAttribute(name, 'desc'),
        'lockedImage': unlocked ? null : icon,
        'unlockedImage': unlocked ? icon : null,
        'completedSteps': unlocked ? 1 : 0,
        'totalSteps': 1,
        'unlocked': unlocked,
      });
    }
    return jsonEncode(items);
  }

  @override
  Future<String?> resetAchievements() async {
    _requireSignedIn();
    if (!_api.resetAllStats(achievementsToo: true)) {
      throw windowsError(
        GamesServicesWindowsErrorCode.requestFailed,
        'Steam could not reset the stats.',
      );
    }
    _storeStats();
    return null;
  }

  @override
  Future<String?> showAchievements() async {
    _requireSignedIn();
    _api.openOverlay('Achievements');
    return null;
  }

  String _achievementId(Achievement achievement) {
    final id = achievement.windowsID;
    if (id.isEmpty) {
      throw ArgumentError.value(
        id,
        'windowsID',
        'Achievement.windowsID must be set to use Steam on Windows.',
      );
    }
    return id;
  }

  Exception _achievementNotFound(String id) => windowsError(
    GamesServicesWindowsErrorCode.notFound,
    'No Steam achievement named "$id".',
  );

  Exception _statNotFound(String id) => windowsError(
    GamesServicesWindowsErrorCode.notFound,
    'No Steam stat named "$id". Add an int32 stat with the achievement ID.',
  );

  // --- Leaderboards ---------------------------------------------------------

  @override
  Future<String?> submitScore({required Score score}) async {
    _requireSignedIn();
    final id = _leaderboardId(score.windowsLeaderboardID);
    final value = score.value;
    if (value == null) throw ArgumentError.notNull('score.value');
    _checkInt32(value, 'score.value');
    final handle = await _handle(id);
    if (!await _api.uploadScore(handle, value)) {
      throw windowsError(
        GamesServicesWindowsErrorCode.requestFailed,
        'Steam could not upload the score.',
      );
    }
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
    required int maxResults,
    bool forceRefresh = false,
    bool ignoreImages = false,
  }) async {
    _requireSignedIn();
    final id = _leaderboardId(windowsLeaderboardID);
    if (maxResults < 1) {
      throw ArgumentError.value(
        maxResults,
        'maxResults',
        'Must be at least 1.',
      );
    }
    final handle = await _handle(id);
    final List<SteamLeaderboardEntry> entries;
    if (scope == PlayerScope.friendsOnly) {
      entries = await _api.downloadEntries(
        handle,
        SteamLeaderboardRequest.friends,
        0,
        0,
      );
    } else if (playerCentered) {
      entries = await _api.downloadEntries(
        handle,
        SteamLeaderboardRequest.aroundUser,
        -(maxResults ~/ 2),
        maxResults ~/ 2,
      );
    } else {
      entries = await _api.downloadEntries(
        handle,
        SteamLeaderboardRequest.global,
        1,
        maxResults,
      );
    }
    final rows = entries.take(maxResults).toList();
    final avatars = await Future.wait([
      for (final row in rows)
        ignoreImages ? Future.value(null) : _api.largeAvatar(row.steamId),
    ]);
    return jsonEncode([
      for (var i = 0; i < rows.length; i++) _scoreJson(rows[i], avatars[i]),
    ]);
  }

  @override
  Future<String?> getPlayerScoreObject({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
    required PlayerScope scope,
    required TimeScope timeScope,
  }) async {
    final entry = await _playerEntry(windowsLeaderboardID);
    return entry == null ? null : jsonEncode(_scoreJson(entry, null));
  }

  @override
  Future<int?> getPlayerScore({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
  }) async => (await _playerEntry(windowsLeaderboardID))?.score;

  @override
  Future<String?> loadPreviousOccurrence({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
    required TimeScope timeScope,
  }) async => throw notSupported('loadPreviousOccurrence');

  @override
  Future<String?> showLeaderboards({
    String iOSLeaderboardID = "",
    String androidLeaderboardID = "",
    String windowsLeaderboardID = "",
    TimeScope timeScope = TimeScope.allTime,
    PlayerScope playerScope = PlayerScope.global,
  }) async => throw notSupported('showLeaderboards');

  Future<SteamLeaderboardEntry?> _playerEntry(String leaderboardId) async {
    _requireSignedIn();
    final handle = await _handle(_leaderboardId(leaderboardId));
    final entries = await _api.downloadEntries(
      handle,
      SteamLeaderboardRequest.aroundUser,
      0,
      0,
    );
    for (final entry in entries) {
      if (entry.steamId == _api.steamId) return entry;
    }
    return null;
  }

  Map<String, dynamic> _scoreJson(
    SteamLeaderboardEntry entry,
    SteamImage? avatar,
  ) => {
    'rank': entry.globalRank,
    'displayScore': entry.score.toString(),
    'rawScore': entry.score,
    'timestampMillis': 0,
    'scoreHolder': _playerJson(
      PlayerData(
        playerID: entry.steamId,
        displayName: _api.friendPersonaName(entry.steamId),
        iconImage: _base64(avatar),
      ),
    ),
    'token': null,
  };

  String _leaderboardId(String? id) {
    if (id == null || id.isEmpty) {
      throw ArgumentError.value(
        id,
        'windowsLeaderboardID',
        'windowsLeaderboardID must be set to use Steam on Windows.',
      );
    }
    return id;
  }

  Future<int> _handle(String name) async {
    final cached = _leaderboards[name];
    if (cached != null) return cached;
    final handle = await _api.findLeaderboard(name);
    if (handle == null) {
      throw windowsError(
        GamesServicesWindowsErrorCode.notFound,
        'No Steam leaderboard named "$name".',
      );
    }
    return _leaderboards[name] = handle;
  }

  void _checkInt32(int value, String name) {
    if (value < _int32Min || value > _int32Max) {
      throw ArgumentError.value(
        value,
        name,
        'Steam stores 32-bit integers: the value must fit in an int32.',
      );
    }
  }

  // --- Saved games ----------------------------------------------------------

  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  @override
  Future<String?> saveGame({
    required String data,
    required String name,
    Uint8List? coverImage,
    String? description,
    Duration? playedTime,
  }) async {
    _requireSignedIn();
    _checkSaveName(name);
    return _serialized(() async {
      final now = DateTime.now().millisecondsSinceEpoch;
      _write(_saveFile(name), Uint8List.fromList(utf8.encode(data)));
      if (coverImage != null) {
        _write(_coverFile(name), coverImage);
      } else if (_api.fileExists(_coverFile(name))) {
        _api.fileDelete(_coverFile(name));
      }
      final index = _readIndex();
      index[name] = {
        'description': description,
        'playedTimeMillis': playedTime?.inMilliseconds,
        'modificationDate': now,
        'deviceName': _deviceName,
      };
      _write(
        savedGamesIndexFile,
        Uint8List.fromList(utf8.encode(jsonEncode(index))),
      );
      return null;
    });
  }

  @override
  Future<String?> loadGame({required String name}) async {
    _requireSignedIn();
    _checkSaveName(name);
    final bytes = _api.fileRead(_saveFile(name));
    if (bytes == null) {
      throw windowsError(
        GamesServicesWindowsErrorCode.notFound,
        'No saved game named "$name".',
      );
    }
    return utf8.decode(bytes);
  }

  @override
  Future<String?> deleteGame({required String name}) async {
    _requireSignedIn();
    _checkSaveName(name);
    return _serialized(() async {
      _api.fileDelete(_saveFile(name));
      _api.fileDelete(_coverFile(name));
      final index = _readIndex();
      if (index.remove(name) != null) {
        _write(
          savedGamesIndexFile,
          Uint8List.fromList(utf8.encode(jsonEncode(index))),
        );
      }
      return null;
    });
  }

  @override
  Future<String?> getSavedGames({
    bool forceRefresh = false,
    bool ignoreImages = false,
  }) async {
    _requireSignedIn();
    final games = <Map>[];
    for (final item in _readIndex().entries) {
      final info = item.value is Map ? item.value as Map : const {};
      final cover = ignoreImages ? null : _api.fileRead(_coverFile(item.key));
      games.add(
        SavedGame(
          item.key,
          (info['modificationDate'] as num?)?.toInt() ?? 0,
          '${info['deviceName'] ?? ''}',
          description: info['description'] as String?,
          timePlayed: info['playedTimeMillis'] == null
              ? null
              : Duration(
                  milliseconds: (info['playedTimeMillis'] as num).toInt(),
                ),
          coverImage: cover == null ? null : base64Encode(cover),
        ).toJson(),
      );
    }
    return jsonEncode(games);
  }

  @override
  Future<String?> showSavedGames({
    required String title,
    bool allowNew = true,
    bool allowDelete = true,
    int? maxResults,
  }) async => throw notSupported('showSavedGames');

  void _write(String file, Uint8List bytes) {
    if (!_api.fileWrite(file, bytes)) {
      throw windowsError(
        GamesServicesWindowsErrorCode.requestFailed,
        'Steam Cloud could not write "$file".',
      );
    }
  }

  Map<String, dynamic> _readIndex() {
    final bytes = _api.fileRead(savedGamesIndexFile);
    if (bytes == null) return {};
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is Map) return decoded.cast<String, dynamic>();
    } on FormatException {
      // Falls through to the error below.
    }
    throw windowsError(
      GamesServicesWindowsErrorCode.requestFailed,
      'The saved games index is not valid JSON.',
    );
  }

  // The name is hex encoded so case and characters Windows forbids in file
  // names cannot make two saves collide or fail. The index keeps the real name.
  static String _hex(String name) =>
      utf8.encode(name).map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  static String _saveFile(String name) => '${_hex(name)}.save';

  static String _coverFile(String name) => '${_hex(name)}.cover.png';

  void _checkSaveName(String name) {
    if (name.isEmpty ||
        name.length > 64 ||
        name.contains('/') ||
        name.contains(r'\') ||
        name.contains('..')) {
      throw ArgumentError.value(
        name,
        'name',
        'A save name is 1 to 64 characters and has no "/", "\\" or "..".',
      );
    }
  }

  String get _deviceName {
    try {
      return Platform.localHostname;
    } catch (_) {
      return 'Windows';
    }
  }

  // --- Friends --------------------------------------------------------------

  @override
  Future<FriendsAccess> get friendsAccess async => FriendsAccess.granted;

  @override
  Future<String?> loadFriends({
    required int pageSize,
    bool forceRefresh = false,
  }) async {
    _requireSignedIn();
    if (pageSize < 0) {
      throw ArgumentError.value(pageSize, 'pageSize', 'Must not be negative.');
    }
    return jsonEncode([
      for (final id in _api.friendIds.take(pageSize))
        _playerJson(
          PlayerData(playerID: id, displayName: _api.friendPersonaName(id)),
        ),
    ]);
  }

  @override
  Future<String?> showFriendsList() async {
    _requireSignedIn();
    _api.openOverlay('Friends');
    return null;
  }

  @override
  Future<String?> viewPlayerProfile({
    required String playerID,
    String? playerInGameName,
    String? localInGameName,
  }) async {
    _requireSignedIn();
    if (playerID.isEmpty) {
      throw ArgumentError.value(playerID, 'playerID', 'Must not be empty.');
    }
    _api.openOverlayToUser('steamid', playerID);
    return null;
  }

  // --- Lifecycle ------------------------------------------------------------

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _signedIn = false;
    try {
      _api.shutdown();
    } catch (_) {
      // dispose is not awaited by its caller and must not throw.
    }
    try {
      await _player.close();
    } catch (_) {}
  }
}

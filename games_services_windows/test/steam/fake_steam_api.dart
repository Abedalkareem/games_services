import 'dart:convert';
import 'dart:typed_data';

import 'package:games_services_windows/src/steam/steam_api.dart';

/// An achievement held by [FakeSteamApi].
class FakeAchievement {
  FakeAchievement({
    this.displayName = '',
    this.description = '',
    this.hidden = false,
    this.achieved = false,
    this.icon,
  });

  String displayName;
  String description;
  bool hidden;
  bool achieved;
  SteamImage? icon;
}

/// A leaderboard held by [FakeSteamApi]: `steamId -> best score`.
class FakeLeaderboard {
  FakeLeaderboard(this.handle, [Map<String, int>? scores])
    : scores = scores ?? {};

  final int handle;
  final Map<String, int> scores;

  /// Rows sorted best first (higher is better), ranked from 1.
  List<SteamLeaderboardEntry> get ranked {
    final sorted = scores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [
      for (var i = 0; i < sorted.length; i++)
        SteamLeaderboardEntry(
          steamId: sorted[i].key,
          globalRank: i + 1,
          score: sorted[i].value,
        ),
    ];
  }
}

/// One [FakeSteamApi.downloadEntries] call.
typedef FakeDownload = ({
  int handle,
  SteamLeaderboardRequest request,
  int start,
  int end,
});

/// In-memory [SteamApi] for tests. Seed the public collections, then
/// inspect them and the recorded calls.
class FakeSteamApi implements SteamApi {
  FakeSteamApi({
    this.initResult = const SteamInitOk(),
    this.steamId = '76561197960287930',
    this.personaName = 'Player',
  });

  /// What [init] returns.
  SteamInitResult initResult;

  @override
  String steamId;

  @override
  String personaName;

  int initCalls = 0;
  int shutdownCalls = 0;
  bool initialized = false;

  /// Achievements by API name, in index order.
  final achievements = <String, FakeAchievement>{};

  /// int32 stats by name.
  final stats = <String, int>{};

  /// Leaderboards by name.
  final leaderboards = <String, FakeLeaderboard>{};

  /// Steam Cloud files and their timestamps (seconds since the epoch).
  final files = <String, Uint8List>{};
  final fileTimestamps = <String, int>{};

  /// What [fileTimestamp] gives files written by [fileWrite].
  int now = 1765700000;

  /// Friends: `steamId -> persona name`.
  final friends = <String, String>{};

  /// Avatars by Steam ID.
  final avatars = <String, SteamImage>{};

  /// Recorded calls.
  int storeStatsCalls = 0;
  final resetCalls = <bool>[];
  final progress = <(String, int, int)>[];
  final overlays = <(String, String?)>[];
  final downloads = <FakeDownload>[];
  final ticketIdentities = <String>[];

  @override
  SteamInitResult init() {
    initCalls++;
    if (initResult is SteamInitOk) initialized = true;
    return initResult;
  }

  @override
  void shutdown() {
    shutdownCalls++;
    initialized = false;
  }

  @override
  String friendPersonaName(String steamId) =>
      steamId == this.steamId ? personaName : friends[steamId] ?? '';

  @override
  Future<SteamImage?> largeAvatar(String steamId) async => avatars[steamId];

  @override
  int get achievementCount => achievements.length;

  @override
  String achievementName(int index) => index >= 0 && index < achievements.length
      ? achievements.keys.elementAt(index)
      : '';

  @override
  bool? isAchieved(String name) => achievements[name]?.achieved;

  @override
  String achievementAttribute(String name, String key) {
    final achievement = achievements[name];
    if (achievement == null) return '';
    return switch (key) {
      'name' => achievement.displayName,
      'desc' => achievement.description,
      'hidden' => achievement.hidden ? '1' : '0',
      _ => '',
    };
  }

  @override
  Future<SteamImage?> achievementIcon(String name) async =>
      achievements[name]?.icon;

  @override
  bool setAchievement(String name) {
    final achievement = achievements[name];
    if (achievement == null) return false;
    achievement.achieved = true;
    return true;
  }

  @override
  bool resetAllStats({required bool achievementsToo}) {
    resetCalls.add(achievementsToo);
    stats.updateAll((_, _) => 0);
    if (achievementsToo) {
      for (final achievement in achievements.values) {
        achievement.achieved = false;
      }
    }
    return true;
  }

  @override
  int? getStatInt(String name) => stats[name];

  @override
  bool setStatInt(String name, int value) {
    if (!stats.containsKey(name)) return false;
    stats[name] = value;
    return true;
  }

  @override
  bool indicateProgress(String name, int current, int max) {
    if (!achievements.containsKey(name)) return false;
    progress.add((name, current, max));
    return true;
  }

  @override
  bool storeStats() {
    storeStatsCalls++;
    return true;
  }

  @override
  Future<int?> findLeaderboard(String name) async => leaderboards[name]?.handle;

  FakeLeaderboard? _board(int handle) {
    for (final board in leaderboards.values) {
      if (board.handle == handle) return board;
    }
    return null;
  }

  @override
  Future<bool> uploadScore(int handle, int score) async {
    final board = _board(handle);
    if (board == null) return false;
    final best = board.scores[steamId];
    if (best == null || score > best) board.scores[steamId] = score;
    return true;
  }

  @override
  Future<List<SteamLeaderboardEntry>> downloadEntries(
    int handle,
    SteamLeaderboardRequest request,
    int start,
    int end,
  ) async {
    downloads.add((handle: handle, request: request, start: start, end: end));
    final rows = _board(handle)?.ranked ?? const <SteamLeaderboardEntry>[];
    switch (request) {
      case SteamLeaderboardRequest.global:
        return [
          for (final row in rows)
            if (row.globalRank >= start && row.globalRank <= end) row,
        ];
      case SteamLeaderboardRequest.aroundUser:
        final mine = rows.indexWhere((row) => row.steamId == steamId);
        if (mine < 0) return [];
        return [
          for (var i = mine + start; i <= mine + end; i++)
            if (i >= 0 && i < rows.length) rows[i],
        ];
      case SteamLeaderboardRequest.friends:
        return [
          for (final row in rows)
            if (row.steamId == steamId || friends.containsKey(row.steamId)) row,
        ];
    }
  }

  @override
  bool fileWrite(String name, Uint8List bytes) {
    files[name] = Uint8List.fromList(bytes);
    fileTimestamps[name] = now;
    return true;
  }

  @override
  Uint8List? fileRead(String name) => files[name];

  @override
  bool fileDelete(String name) {
    fileTimestamps.remove(name);
    return files.remove(name) != null;
  }

  @override
  bool fileExists(String name) => files.containsKey(name);

  @override
  int fileTimestamp(String name) => fileTimestamps[name] ?? 0;

  @override
  List<String> get friendIds => friends.keys.toList();

  @override
  void openOverlay(String dialog) => overlays.add((dialog, null));

  @override
  void openOverlayToUser(String dialog, String steamId) =>
      overlays.add((dialog, steamId));

  @override
  Future<String?> webApiTicket(String identity) async {
    ticketIdentities.add(identity);
    return utf8
        .encode('ticket:$identity')
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join();
  }
}

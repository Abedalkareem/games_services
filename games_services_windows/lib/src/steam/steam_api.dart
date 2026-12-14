import 'dart:typed_data';

/// The outcome of [SteamApi.init].
sealed class SteamInitResult {
  const SteamInitResult();
}

/// Steam is initialised and callbacks are running.
final class SteamInitOk extends SteamInitResult {
  const SteamInitOk();
}

/// Steam could not be initialised. [code] is a `GamesServicesWindowsErrorCode`
/// (`steam_dll_missing` or `steam_not_running`).
final class SteamInitFailed extends SteamInitResult {
  const SteamInitFailed(this.code, this.message);

  final String code;
  final String message;
}

/// An image in RGBA8 order, `width * height * 4` bytes.
class SteamImage {
  const SteamImage({
    required this.width,
    required this.height,
    required this.rgba,
  });

  final int width;
  final int height;
  final Uint8List rgba;
}

/// One downloaded leaderboard row.
class SteamLeaderboardEntry {
  const SteamLeaderboardEntry({
    required this.steamId,
    required this.globalRank,
    required this.score,
  });

  /// The player's 64-bit Steam ID in decimal.
  final String steamId;

  /// 1-based global rank.
  final int globalRank;
  final int score;
}

/// Which rows [SteamApi.downloadEntries] asks for.
enum SteamLeaderboardRequest {
  /// Ranks `start..end` (1-based, inclusive).
  global,

  /// Offsets around the player's rank: `-2..2` is two above to two below.
  aroundUser,

  /// The player's friends; `start` and `end` are ignored by Steam.
  friends,
}

/// The slice of Steamworks that the Steam service uses.
///
/// Steam IDs are 64-bit and are passed as decimal strings. Every method except
/// [init] and [shutdown] requires a successful [init].
abstract class SteamApi {
  /// Loads `steam_api64.dll`, initialises Steam and starts the callback pump.
  /// Calling it again while initialised returns [SteamInitOk].
  SteamInitResult init();

  /// Stops the callback pump and shuts Steam down. Safe to call more than
  /// once; never throws.
  void shutdown();

  /// The signed-in player's Steam ID.
  String get steamId;

  /// The signed-in player's persona name.
  String get personaName;

  /// The persona name of a user the player knows (friends, leaderboard rows).
  String friendPersonaName(String steamId);

  /// The user's large avatar, `null` when the user has none or it does not
  /// arrive within 15 s.
  Future<SteamImage?> largeAvatar(String steamId);

  /// The number of achievements defined for the app.
  int get achievementCount;

  /// The API name of achievement [index] (`0 <= index < achievementCount`).
  String achievementName(int index);

  /// Whether achievement [name] is unlocked; `null` if there is no such
  /// achievement.
  bool? isAchieved(String name);

  /// A display attribute of achievement [name]: [key] is `name`, `desc` or
  /// `hidden` (`"1"` when hidden). Empty when unknown.
  String achievementAttribute(String name, String key);

  /// The achievement's icon for its current state, `null` when it has none,
  /// the achievement is unknown, or the icon does not arrive within 15 s.
  Future<SteamImage?> achievementIcon(String name);

  /// Unlocks achievement [name] locally; call [storeStats] to upload.
  bool setAchievement(String name);

  /// Resets every stat, and achievements too when [achievementsToo].
  bool resetAllStats({required bool achievementsToo});

  /// The int32 stat [name], `null` if there is no such stat.
  int? getStatInt(String name);

  /// Sets the int32 stat [name] locally; call [storeStats] to upload.
  bool setStatInt(String name, int value);

  /// Shows Steam's progress popup for achievement [name].
  bool indicateProgress(String name, int current, int max);

  /// Uploads changed stats and achievements.
  bool storeStats();

  /// The handle of leaderboard [name], `null` if it does not exist.
  Future<int?> findLeaderboard(String name);

  /// Uploads an int32 [score], keeping the player's best.
  Future<bool> uploadScore(int handle, int score);

  /// Downloads the rows selected by [request], [start] and [end].
  Future<List<SteamLeaderboardEntry>> downloadEntries(
    int handle,
    SteamLeaderboardRequest request,
    int start,
    int end,
  );

  /// Writes a Steam Cloud file.
  bool fileWrite(String name, Uint8List bytes);

  /// Reads a Steam Cloud file, `null` if it does not exist.
  Uint8List? fileRead(String name);

  /// Deletes a Steam Cloud file.
  bool fileDelete(String name);

  /// Whether a Steam Cloud file exists.
  bool fileExists(String name);

  /// A Steam Cloud file's last write time in seconds since the Unix epoch.
  int fileTimestamp(String name);

  /// The Steam IDs of the player's friends.
  List<String> get friendIds;

  /// Opens the Steam overlay to [dialog] (for example `Achievements`).
  void openOverlay(String dialog);

  /// Opens the Steam overlay to [dialog] for a user (for example `steamid`).
  void openOverlayToUser(String dialog, String steamId);

  /// A web API auth ticket for [identity], hex encoded.
  Future<String?> webApiTicket(String identity);
}

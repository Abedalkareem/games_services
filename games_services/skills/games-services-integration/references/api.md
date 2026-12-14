# games_services API reference

Every method is static and returns a `Future` unless noted. "All" means Android, iOS and macOS. Windows works through Steam or PlayFab, chosen with `GamesServicesWindows.useSteam()` or `usePlayFab(...)`; see [Windows](#windows). Calls that need a signed-in player throw `PlatformException(code: 'not_authenticated')` without one.

## Contents

- [GameAuth](#gameauth)
- [Achievements](#achievements)
- [Leaderboards](#leaderboards)
- [Player](#player)
- [SaveGame](#savegame)
- [Friends](#friends)
- [Windows](#windows)
- [Models](#models)
- [Error codes](#error-codes)

## GameAuth

| Member | Platforms | Notes |
|---|---|---|
| `Stream<PlayerData?> player` | All | Getter. Emits the signed-in player or `null`. |
| `signIn({bool ignoreImages = false})` → `String?` | All | `ignoreImages` skips loading the player's icon (`PlayerData.iconImage` is then `null`). It applies until the next `signIn`. |
| `Future<bool> isSignedIn` | All | Getter. |
| `getAuthCode(String clientID, {bool forceRefreshToken = false})` → `String?` | Android | Play Games server auth code for a backend. `clientID` is the backend's web OAuth client ID. Returns `null` on other platforms. |
| `fetchIdentityVerificationSignature()` → `IdentityVerificationSignature?` | iOS, macOS | `publicKeyURL`, `signature`, `salt` (base64), `timestamp`. Returns `null` on other platforms. |

## Achievements

| Member | Platforms | Notes |
|---|---|---|
| `showAchievements()` → `String?` | All | Platform achievements UI. |
| `loadAchievements({bool forceRefresh = false, bool ignoreImages = false})` → `List<AchievementItemData>?` | All | `forceRefresh` is Android only. |
| `unlock({required Achievement achievement})` → `String?` | All | On iOS/macOS, `percentComplete` (default 100) sets the progress. |
| `increment({required Achievement achievement})` → `String?` | Android | Adds `achievement.steps` to an incremental achievement. |
| `setSteps({required Achievement achievement})` → `String?` | Android | Sets an incremental achievement to at least `achievement.steps` (> 0). Never lowers progress. Throws `UnsupportedError` elsewhere. |
| `resetAchievements()` → `String?` | iOS, macOS | Resets all of the player's progress. |

## Leaderboards

`TimeScope` is `today`, `week` or `allTime`. `PlayerScope` is `global` or `friendsOnly`.

| Member | Platforms | Notes |
|---|---|---|
| `showLeaderboards({String iOSLeaderboardID = "", String androidLeaderboardID = "", String windowsLeaderboardID = "", TimeScope timeScope = TimeScope.allTime, PlayerScope playerScope = PlayerScope.global})` → `String?` | All | Empty IDs show the list of all leaderboards. |
| `loadLeaderboardScores({String iOSLeaderboardID = "", String androidLeaderboardID = "", String windowsLeaderboardID = "", bool playerCentered = false, required PlayerScope scope, required TimeScope timeScope, required int maxResults, bool forceRefresh = false, bool ignoreImages = false})` → `List<LeaderboardScoreData>?` | All | Failures use `LeaderboardScoresErrorCode` codes. `forceRefresh` is Android only. `ignoreImages` makes big pages much faster. |
| `getPlayerScoreObject({String iOSLeaderboardID = "", String androidLeaderboardID = "", String windowsLeaderboardID = "", required PlayerScope scope, required TimeScope timeScope})` → `LeaderboardScoreData?` | All | `null` if the player has no score. On Android, `rank == -1` means the player's profile is private. |
| `loadPreviousOccurrence({String iOSLeaderboardID = "", String androidLeaderboardID = "", String windowsLeaderboardID = "", required TimeScope timeScope})` → `LeaderboardScoreData?` | iOS 14+, macOS 11+ | The player's score from the previous occurrence of a recurring leaderboard. |
| `submitScore({required Score score})` → `String?` | All | |

## Player

| Member | Platforms | Notes |
|---|---|---|
| `getPlayerID()` → `String?` | All | On iOS/macOS this ID is scoped to your game. |
| `getPlayerName()` → `String?` | All | Game Center alias on iOS/macOS. |
| `getPlayerIconImage()` → `String?` | All | Base64. `null` after `signIn(ignoreImages: true)`. |
| `getPlayerHiResImage()` → `String?` | All | Base64. |
| `getPlayerScore({String iOSLeaderboardID = "", String androidLeaderboardID = "", String windowsLeaderboardID = ""})` → `int?` | All | |
| `Future<bool?> isUnderage`, `isMultiplayerGamingRestricted`, `isPersonalizedCommunicationRestricted` | All | Getters. Always `false` on Android. |
| `viewProfile()` → `String?` | All | The signed-in player's profile. |
| `showAccessPoint(AccessPointLocation location)` → `String?` | iOS, macOS | `topLeading`, `topTrailing`, `bottomLeading`, `bottomTrailing`. |
| `hideAccessPoint()` → `String?` | iOS, macOS | |

`PlayerData` also has the extension getters `hiResImage` and `viewProfile()`.

## SaveGame

iOS/macOS need the iCloud capability (iCloud Documents and a container). Android needs Saved Games turned on in the Play Console.

| Member | Platforms | Notes |
|---|---|---|
| `saveGame({required String data, required String name, Uint8List? coverImage, String? description, Duration? playedTime})` → `String?` | All | `name`: 1–100 characters from `a-z A-Z 0-9 - . _ ~`. `coverImage`, `description` and `playedTime` are used on Android only; a cover image is needed for Play's quality checklist. |
| `loadGame({required String name})` → `String?` | All | The saved `data`. |
| `deleteGame({required String name})` → `String?` | All | |
| `getSavedGames({bool forceRefresh = false, bool ignoreImages = false})` → `List<SavedGame>?` | All | Both options are Android only. |
| `showSavedGames({required String title, bool allowNew = true, bool allowDelete = true, int? maxResults})` → `SavedGame?` | Android | Play Games picker. Returns `null` if closed, a `NewSave` if the player chose "new", otherwise the chosen `SavedGame`. |

## Friends

iOS/macOS need `NSGKFriendListUsageDescription` in `Info.plist`.

| Member | Platforms | Notes |
|---|---|---|
| `Future<FriendsAccess> access` | Android, iOS 14.5+, macOS 11.3+ | Getter. `granted`, `denied`, `notDetermined` or `unknown`. |
| `loadFriends({int pageSize = 25, bool forceRefresh = false})` → `List<PlayerData>?` | Android, iOS 14.5+, macOS 11.3+ | Asks for access on first use. Throws if access is denied. The options are Android only. |
| `viewPlayerProfile({required String playerID, String? playerInGameName, String? localInGameName})` → `String?` | All | Another player's profile needs iOS 18+/macOS 15+. On Android it shows a comparison with an "add friend" option; the in-game names are shown there. |
| `showFriendsList()` → `String?` | iOS 15+, macOS 12+ | |
| `sendFriendRequest()` → `String?` | iOS 15+, macOS 12+ | |
| `searchForPlayer()` → `PlayerData?` | Android | `null` if canceled. |

## Windows

Windows has no platform game service. Choose one before `GameAuth.signIn()` (the calls do nothing off Windows). `GamesServicesWindows` is in `package:games_services_windows/games_services_windows.dart`, which the app adds to its own `pubspec.yaml`.

```dart
GamesServicesWindows.useSteam();
GamesServicesWindows.usePlayFab(titleId: 'ABCD1', sessionTicket: ticket);
```

Use `Achievement.windowsID` and `windowsLeaderboardID` (on `Score` and the leaderboard methods). An empty one throws `ArgumentError`.

| Method | Steam | PlayFab |
|---|---|---|
| `GameAuth.getAuthCode` | Web API ticket | `not_supported` |
| `Achievements.unlock`, `loadAchievements`, `resetAchievements` | Yes | Yes |
| `Achievements.increment`, `setSteps` | Write an int32 stat named like `windowsID` | Yes (progress in user data) |
| `Achievements.showAchievements` | Overlay | `not_supported` |
| `Leaderboards.submitScore`, `loadLeaderboardScores`, `getPlayerScoreObject`, `Player.getPlayerScore` | Yes. The leaderboard must exist; scores are int32; best is kept; `timeScope` ignored | Yes. Leaderboards v2: a statistic and a leaderboard of the same name; `timeScope` ignored |
| `Leaderboards.loadPreviousOccurrence` | `not_supported` | Yes |
| `Leaderboards.showLeaderboards`, `SaveGame.showSavedGames` | `not_supported` | `not_supported` |
| `SaveGame.saveGame`, `loadGame`, `deleteGame`, `getSavedGames` | Yes (Steam Cloud) | Yes (entity files, last write wins) |
| `Friends.access`, `loadFriends` | Yes | Yes |
| `Friends.showFriendsList`, `viewPlayerProfile` | Overlay | `not_supported` |
| `Friends.searchForPlayer`, `sendFriendRequest`, `Player.showAccessPoint`, `hideAccessPoint`, `getPlayerHiResImage`, `GameAuth.fetchIdentityVerificationSignature` | `not_supported` | `not_supported` |

Saved game names are 1 to 64 characters without `/`, `\` or `..`. PlayFab achievements are the title data key `achievements` (array of `id`, `name`, `description`, `totalSteps`, `lockedImage`, `unlockedImage`) with progress in the client-writable user data key `achievements_progress`. After `session_expired`, log in to PlayFab again, call `usePlayFab` with the new ticket, then `signIn`.

## Models

- `Achievement({String androidID = "", String iOSID = "", String windowsID = "", double percentComplete = 100, bool showsCompletionBanner = true, int steps = 0})`
- `Score({String? androidLeaderboardID, String? iOSLeaderboardID, String? windowsLeaderboardID, int? value, String? token})`. `token` is stored with the score and returned as `LeaderboardScoreData.token`. On Android it's the score tag (up to 64 URL-safe characters). On Game Center it's the context and must be a whole number, such as `"42"`.
- `PlayerData`: `playerID`, `displayName`, `iconImage` (base64), `teamPlayerID`, `isUnderage`, `isMultiplayerGamingRestricted`, `isPersonalizedCommunicationRestricted`.
- `AchievementItemData`: `id`, `name`, `description`, `lockedImage`, `unlockedImage` (base64), `completedSteps`, `totalSteps`, `unlocked`.
- `LeaderboardScoreData`: `rank`, `displayScore`, `rawScore`, `timestampMillis`, `scoreHolder` (`PlayerData`), `token`.
- `SavedGame`: `name`, `modificationDate` (ms since epoch), `deviceName`, and on Android `description`, `timePlayed`, `coverImage` (base64).

## Error codes

Errors are `PlatformException`s from `package:flutter/services.dart`. Compare `code`, not `message`.

- **Any call:** `not_authenticated`, `operation_canceled`, `not_supported_for_this_os_version`
- **Sign-in:** `failed_to_authenticate`, `sign_in_unavailable` (iOS/macOS), `failed_to_get_auth_code` (Android), `failed_to_fetch_identity_verification` (iOS/macOS)
- **Achievements:** `failed_to_load_achievements`, `failed_to_send_achievement`, `failed_to_show_achievements` (Android), `failed_to_increment_achievements` (Android), `failed_to_set_achievement_steps` (Android), `failed_to_reset_achievements` (iOS/macOS)
- **Leaderboards:** `leaderboard_not_found`, `failed_to_send_score`, `failed_to_get_score`, `failed_to_load_leaderboard_scores`, `failed_to_load_previous_occurrence` (iOS/macOS), `friends_list_access_denied` (Android, friends-only scores). Constants: `LeaderboardScoresErrorCode.notAuthenticated`, `.friendsListAccessDenied`, `.operationCanceled`, `.failedToLoad`.
- **Player:** `failed_to_get_player_profile_image`, `failed_to_load_player`
- **Saved games:** `failed_to_save_game`, `failed_to_load_game`, `failed_to_delete_saved_game`, `failed_to_get_saved_games`, `failed_to_show_saved_games` (Android)
- **Friends:** `failed_to_load_friends`, `friends_list_access_denied` (Android), `missing_description_key` (iOS/macOS), `failed_to_send_friend_request` (iOS/macOS), `failed_to_launch_player_search` (Android)

- **Windows** (`GamesServicesWindowsErrorCode`): `no_service_selected` (no `useSteam`/`usePlayFab` yet), `not_supported` (the service lacks the method), `not_signed_in` (call `signIn` first), `session_expired` (PlayFab ticket rejected), `steam_not_running` (Steam client not running or not signed in), `steam_dll_missing` (`steam_api64.dll` missing or older than SDK 1.65), `not_found` (achievement, stat or save does not exist; a missing leaderboard is `not_found` on Steam only, PlayFab gives `request_failed`), `request_failed` (Steam or PlayFab call failed). Bad arguments throw `ArgumentError`.

Calling a method that a platform doesn't implement throws `MissingPluginException`.

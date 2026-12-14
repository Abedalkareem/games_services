# Windows

Windows support comes from the `games_services_windows` package. `games_services` depends on it, and Flutter registers it for you. Windows has no platform game service like Game Center, so you choose a backend in code: [Steam](#steam) or [PlayFab](#playfab).

The Windows implementation uses a separate ID for each item. Pass `windowsID` to `Achievement` and `windowsLeaderboardID` to `Score` and the leaderboard methods, next to the iOS and Android IDs.

## Choosing a service

Call `useSteam` or `usePlayFab` once, before `GameAuth.signIn()` and before any other call. Both do nothing on other platforms, so you can call them unconditionally.

```dart
import 'package:games_services/games_services.dart';
import 'package:games_services_windows/games_services_windows.dart';

// Steam
GamesServicesWindows.useSteam();

// or PlayFab (you sign the player in yourself, see below)
GamesServicesWindows.usePlayFab(
  titleId: 'ABCD1',
  sessionTicket: sessionTicketFromYourLogin,
);

await GameAuth.signIn();
```

`games_services` does not export the Windows class, so add `games_services_windows` to your own `pubspec.yaml` to import it:

```console
flutter pub add games_services_windows
```

Calls made before you choose a service throw `no_service_selected`. Calls made before `GameAuth.signIn()` succeeds throw `not_signed_in`.

Calling `useSteam` or `usePlayFab` again replaces the service. The player stream emits `null` and then the new player after `signIn`.

## Steam

Steam is the player's identity, so `GameAuth.signIn()` only starts Steamworks. There is nothing to log in to, and the Steam client must be running with the player signed in.

### Set up

1. The plugin targets **Steamworks SDK 1.65**. Take `steam_api64.dll` from `redistributable_bin/win64/` in SDK 1.65 or newer and ship it **next to your game's `.exe`**. Do not commit it to your repository; the example app keeps it git-ignored. An older DLL fails with `steam_dll_missing`.
2. For development, put a `steam_appid.txt` with your app ID next to the `.exe`. Do not ship it: Steam supplies the app ID when it launches your game.
3. In Steamworks, create the achievements, stats and leaderboards you use. The plugin never creates them.

To copy the DLL during `flutter build windows`, add this to `windows/CMakeLists.txt` (the example app does the same, with the files in `windows/steam/`):

```cmake
set(STEAM_DIR "${CMAKE_CURRENT_SOURCE_DIR}/steam")
if(EXISTS "${STEAM_DIR}/steam_api64.dll")
  install(FILES "${STEAM_DIR}/steam_api64.dll" "${STEAM_DIR}/steam_appid.txt"
    DESTINATION "${CMAKE_INSTALL_PREFIX}" COMPONENT Runtime)
endif()
```

After adding the DLL, run `flutter clean` (or re-run the CMake configure step) so the new file is picked up.

### Achievements

`Achievement.windowsID` is the achievement's **API name** in Steamworks.

```dart
await Achievements.unlock(
  achievement: Achievement(windowsID: 'ACH_WIN_ONE_GAME'),
);
```

- `unlock` unlocks the achievement. `percentComplete` is ignored.
- `increment` and `setSteps` write an **int32 Steam stat named like the achievement's `windowsID`**, then store it. Create that stat in Steamworks, and link it to the achievement (the achievement's progress stat and unlock threshold) if you want Steam to show progress and unlock it automatically. A missing stat throws `not_found`. `setSteps` sets the exact value, it can lower it.
- `loadAchievements` returns every achievement of the app. Steam has no steps, so `totalSteps` is `1` and `completedSteps` is `0` or `1`. The icon is returned as `lockedImage` or `unlockedImage`, depending on the state. `forceRefresh` is ignored.
- `resetAchievements` resets **all** the player's stats and achievements for the app. Use it for testing only.
- `showAchievements` opens the Steam overlay on the achievements page.

### Leaderboards

`Score.windowsLeaderboardID` is the leaderboard's **name** in Steamworks.

- The leaderboard must already exist. There is no auto-create, so a missing one throws `not_found`.
- Scores are **int32**. A `Score.value` outside `-2147483648` to `2147483647` throws `ArgumentError`.
- `submitScore` keeps the player's best score under the leaderboard's sort order. A worse score does not replace it.
- `loadLeaderboardScores` supports `PlayerScope.friendsOnly` and `playerCentered`. `timeScope` is ignored: Steam leaderboards have one scope.
- `getPlayerScoreObject` and `getPlayerScore` return `null` when the player has no score. `scope` and `timeScope` are ignored.
- Rows have `timestampMillis` set to `0`. Steam does not return a time.
- `showLeaderboards` and `loadPreviousOccurrence` are not supported and throw `not_supported`. Build your own screen from `loadLeaderboardScores`.

### Player, friends and overlays

- `Friends.showFriendsList` and `Friends.viewPlayerProfile` open the Steam overlay.
- `Friends.loadFriends` returns the player's Steam friends (up to `pageSize`, without avatars). `Friends.access` is always `granted`.
- Avatars are fetched from Steam. A player who is not your friend may not have their avatar loaded yet, so `iconImage` can be `null`. Image fetches time out after 15 seconds and come back empty.
- `GameAuth.getAuthCode(clientID)` returns a Steam web API auth ticket (the `clientID` is the identity string) for your backend.

### Saved games

Saved games use Steam Cloud, so enable Steam Cloud for your app in Steamworks. Each save is the file `<name>.save`, its cover image is `<name>.cover.png`, and the file `games_services_saves.json` is an index of every save. A name is 1 to 64 characters and cannot contain `/`, `\` or `..`. `description`, `playedTime` and `coverImage` are stored. `showSavedGames` is not supported.

## PlayFab

PlayFab does not sign players in for you. Your game logs the player in with any PlayFab method (custom ID, Steam, Xbox, Google and so on), then hands the plugin the title ID and the session ticket:

```dart
// Your own login. Here: the PlayFab REST API with a custom ID.
final ticket = await loginToPlayFab(); // returns the SessionTicket

GamesServicesWindows.usePlayFab(titleId: 'ABCD1', sessionTicket: ticket);
await GameAuth.signIn();
```

The plugin never logs in, creates IDs or stores anything on disk. `GameAuth.signIn()` loads the player's profile (ID, display name, avatar).

When a ticket is rejected or has expired, calls throw `session_expired`, the player stream emits `null` and the player is signed out. Log in again, call `usePlayFab` with the new ticket, then call `GameAuth.signIn()` again.

PlayFab has no built-in screens. `showAchievements`, `showLeaderboards`, `showSavedGames` and the friends screens throw `not_supported`: build your own UI from the load methods.

### Leaderboards

Leaderboards use **Leaderboards v2 and Statistics v2**. PlayFab blocks the legacy statistics for titles created after 2026-11-01: see [the announcement](https://developer.microsoft.com/en-us/games/articles/2026/09/update-new-titles-move-to-v2-economy-statistics-and-leaderboards/).

In Game Manager (Progression), for each leaderboard:

1. Create a **statistic** and a **leaderboard linked to it**, both with the **same name**. That name is `windowsLeaderboardID`.
2. Choose how the statistic aggregates values (last, min, max or sum). That choice decides whether a new score replaces, keeps or adds to the old one. For a high score, use max.
3. Set the leaderboard's reset schedule if you want a daily, weekly or monthly board.

Details:

- `submitScore` writes the statistic named `windowsLeaderboardID`.
- The time scope comes from the leaderboard's reset schedule. The `timeScope` argument is ignored.
- `loadLeaderboardScores` returns up to 100 rows. `PlayerScope.friendsOnly` uses PlayFab's friend leaderboard, which returns at most 25 friends. `playerCentered` returns the rows around the player.
- `getPlayerScoreObject` and `getPlayerScore` return `null` when the player has no score. `scope` and `timeScope` are ignored.
- `loadPreviousOccurrence` returns the player's entry in the leaderboard's previous version, or `null` when there is none. It needs a leaderboard with a reset schedule.
- Leaderboard rows have no avatar (`iconImage` is `null`).

### Achievements

Achievements are a JSON array in the **title data key `achievements`** (Game Manager > Content > Title data):

```json
[
  {
    "id": "first_win",
    "name": "First win",
    "description": "Win a game.",
    "totalSteps": 1,
    "lockedImage": "https://example.com/first_win_locked.png",
    "unlockedImage": "https://example.com/first_win.png"
  }
]
```

| Field | Notes |
|---|---|
| `id` | Required. This is `Achievement.windowsID`. |
| `name`, `description` | Shown by `loadAchievements`. Default to an empty string. |
| `totalSteps` | Default `1`. |
| `lockedImage`, `unlockedImage` | Optional image URLs. The plugin downloads them and returns base64. Skipped with `ignoreImages: true`. |

The player's progress is stored in the **user data key `achievements_progress`**, as `{"<id>": completedSteps}`.

- `unlock` sets the progress to `totalSteps`, or to `percentComplete` of `totalSteps` when `percentComplete` is under 100.
- `increment` adds `steps`. `setSteps` sets the value. Both clamp the result to `0` through `totalSteps`.
- `resetAchievements` clears all progress.
- An `id` missing from the title data throws `not_found`. Title data or user data that is not valid JSON throws `request_failed`.

User data written by the client is **client-writable**, so a player can change their own progress: achievements are not cheat-proof. Use them for display, not for rewards you must protect.

### Saved games

Each save is an entity file named with the hex encoding of the save name plus `.save`, holding a JSON envelope (`data`, `description`, `playedTimeMillis`, `modificationDate`, `deviceName` and the cover image as base64). An index object named `saved_games` on the player's entity lists every save, so `getSavedGames(ignoreImages: true)` needs no file downloads. A name is 1 to 64 characters and cannot contain `/`, `\` or `..`.

The **last write wins**: two devices saving the same name overwrite each other, and there is no conflict handling.

### Friends

`Friends.loadFriends` returns PlayFab's friends list (up to `pageSize`), with avatars when the friend has one. `Friends.access` is always `granted`.

## Method support

`Yes` means the method works. `No` means it throws `not_supported`.

| Method | Steam | PlayFab |
|---|:---:|:---:|
| `GameAuth.signIn`, `GameAuth.player` | Yes | Yes |
| `GameAuth.getAuthCode` | Yes | No |
| `GameAuth.fetchIdentityVerificationSignature` | No | No |
| `Achievements.unlock` | Yes | Yes |
| `Achievements.increment`, `setSteps` | Yes (stat) | Yes |
| `Achievements.loadAchievements`, `resetAchievements` | Yes | Yes |
| `Achievements.showAchievements` | Yes (overlay) | No |
| `Leaderboards.submitScore` | Yes | Yes |
| `Leaderboards.loadLeaderboardScores` | Yes | Yes |
| `Leaderboards.getPlayerScoreObject`, `Player.getPlayerScore` | Yes | Yes |
| `Leaderboards.loadPreviousOccurrence` | No | Yes |
| `Leaderboards.showLeaderboards` | No | No |
| `SaveGame.saveGame`, `loadGame`, `deleteGame`, `getSavedGames` | Yes | Yes |
| `SaveGame.showSavedGames` | No | No |
| `Friends.access`, `Friends.loadFriends` | Yes | Yes |
| `Friends.showFriendsList`, `Friends.viewPlayerProfile` | Yes (overlay) | No |
| `Friends.searchForPlayer`, `Friends.sendFriendRequest` | No | No |
| `Player.showAccessPoint`, `Player.hideAccessPoint` | No | No |
| `Player.getPlayerHiResImage` | No | No |

## Error codes

Failures are `PlatformException`s. Compare `code`, never `message`. The codes are constants on `GamesServicesWindowsErrorCode`.

| Code | When |
|---|---|
| `no_service_selected` | A call was made before `useSteam` or `usePlayFab`. |
| `not_supported` | The active service does not support the method (see the table above). |
| `not_signed_in` | A call was made before `GameAuth.signIn()` succeeded, or after the player was signed out. |
| `session_expired` | PlayFab rejected the session ticket (or the entity token behind it) as invalid or expired. |
| `steam_not_running` | Steam could not start: the Steam client is not running or the player is not signed in, or it lacks the 1.65 interfaces. |
| `steam_dll_missing` | `steam_api64.dll` is missing next to the `.exe`, or is older than SDK 1.65. |
| `not_found` | The achievement, stat, leaderboard or saved game does not exist. |
| `request_failed` | A Steam call failed, or a PlayFab request failed (network error, HTTP error, unexpected response or invalid stored data). |

Bad arguments throw `ArgumentError`, not a `PlatformException`:

- An empty `windowsID` or `windowsLeaderboardID` for the active service.
- A `Score.value` that is `null`, or (Steam) outside the int32 range. Steam stat steps must fit an int32 too.
- A saved game name that is empty, longer than 64 characters, or has `/`, `\` or `..`.
- On Steam, `maxResults` below 1 in `loadLeaderboardScores`, and an empty `playerID` in `viewPlayerProfile`.

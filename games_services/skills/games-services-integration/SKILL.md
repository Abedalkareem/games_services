---
name: games-services-integration
description: Add Game Center (iOS/macOS), Google Play Games Services (Android) and Steam or PlayFab (Windows) to a Flutter game with the games_services plugin. Use when a Flutter project needs sign-in, achievements, leaderboards, cloud saved games, friends or player info, or when fixing games_services setup, sign-in or platform errors.
license: MIT
---

# games_services

`games_services` gives a Flutter game one Dart API over Apple Game Center (iOS 14.0+, macOS 11.0+), Google Play Games Services v2 (Android) and, on Windows, Steam or PlayFab. Import it with:

```dart
import 'package:games_services/games_services.dart';
```

Use the static classes `GameAuth`, `Achievements`, `Leaderboards`, `Player`, `SaveGame` and `Friends`. The `GamesServices` class only exists for apps written against versions before 3.0; don't use it in new code.

The full API, with every parameter and platform, is in [references/api.md](references/api.md).

## 1. Native setup (do this first)

Without this setup, sign-in fails and every other call throws `not_authenticated`.

**iOS/macOS**
- In Xcode, select Runner → Signing & Capabilities → add **Game Center**. For macOS, add it to the macOS Runner too.
- Create the game's achievements and leaderboards in App Store Connect. Their IDs are the `iOSID` / `iOSLeaderboardID` values.
- Saved games also need the **iCloud** capability with **iCloud Documents** and a container.
- Friends need `NSGKFriendListUsageDescription` in `Info.plist`. Without it, friends calls fail with `missing_description_key`.

**Android**
- Set up Play Games Services for the game in the Google Play Console and create the achievements and leaderboards. Their IDs (they look like `CgkI...`) are the `androidID` / `androidLeaderboardID` values.
- Add the project ID inside `<application>` in `android/app/src/main/AndroidManifest.xml`:

```xml
<meta-data
    android:name="com.google.android.gms.games.APP_ID"
    android:value="@string/game_services_project_id" />
```

- Add it to `android/app/src/main/res/values/strings.xml`:

```xml
<resources>
    <string name="game_services_project_id" translatable="false">YOUR_PROJECT_ID</string>
</resources>
```

- In the Play Console's Play Games Services credentials, create an Android OAuth client for **each signing key's SHA-1**: the debug key, the upload key, and the Play App Signing key. A missing SHA-1 is the most common reason Android sign-in fails silently or with `failed_to_authenticate`.
- While the game is unpublished, only accounts listed as testers in Play Games Services can sign in.
- Saved games must be turned on in the Play Games Services configuration.

**Windows** (pick Steam or PlayFab; there is no platform service)
- Add `games_services_windows` to the app's `pubspec.yaml`. Choose the service once at startup, before `GameAuth.signIn()`; both calls do nothing off Windows:

```dart
import 'package:games_services_windows/games_services_windows.dart';

GamesServicesWindows.useSteam();
// or: the app logs the player in to PlayFab itself, then
GamesServicesWindows.usePlayFab(titleId: 'ABCD1', sessionTicket: ticket);
```

- **Steam:** ship `steam_api64.dll` (Steamworks SDK 1.65 or newer) next to the `.exe`, never commit it, and put `steam_appid.txt` next to it for development. Create the achievements, stats and leaderboards in Steamworks. `Achievement.windowsID` is the achievement API name; `increment`/`setSteps` write an int32 stat with the same name. `Score.windowsLeaderboardID` is an existing leaderboard name, scores are int32.
- **PlayFab:** the plugin never logs in. After a `session_expired` error, log in again, call `usePlayFab` with the new ticket and `signIn` again. Leaderboards use Leaderboards v2: create a statistic and a leaderboard with the same name, which is `windowsLeaderboardID`. Achievements are the title data key `achievements` (JSON array of `id`, `name`, `description`, `totalSteps`, `lockedImage`, `unlockedImage`); progress is the user data key `achievements_progress` and is client-writable.
- Full setup and the per-service method table: https://github.com/Abedalkareem/games_services/blob/develop/docs/windows.md

## 2. Sign in before anything else

```dart
// Early in the app, e.g. in initState of the root widget.
GameAuth.player.listen((player) {
  // null = signed out, PlayerData = signed in.
});
await GameAuth.signIn();
```

- Every other call needs a signed-in player. Calls made before sign-in throw a `PlatformException` with the code `not_authenticated`.
- `GameAuth.isSignedIn` is a one-off check. Use the `GameAuth.player` stream to update the UI.
- Pass `ignoreImages: true` to `signIn` if the game doesn't show the player's avatar. It skips decoding the icon on every sign-in.
- On Android, Play Games signs the player in automatically at launch, and `signIn` shows the sign-in UI only if that failed.

## 3. Pass both platform IDs

Achievements, scores and leaderboards take an ID for each platform, and the plugin picks the right one at runtime. Add `windowsID` and `windowsLeaderboardID` when the game ships on Windows:

```dart
await Achievements.unlock(
  achievement: Achievement(
    androidID: 'CgkI_android_id',
    iOSID: 'ios_id',
    windowsID: 'windows_id',
  ),
);

await Leaderboards.submitScore(
  score: Score(
    androidLeaderboardID: 'CgkI_android_leaderboard',
    iOSLeaderboardID: 'ios_leaderboard',
    windowsLeaderboardID: 'windows_leaderboard',
    value: 1200,
  ),
);
```

Keep the IDs in one constants file. Don't pass an empty ID for the platform you're running on: on Windows an empty `windowsID` or `windowsLeaderboardID` throws `ArgumentError`.

## 4. Respect platform-only calls

Calling a method on a platform that lacks it throws (usually `MissingPluginException`). Guard these with `Platform.isAndroid` / `Platform.isIOS` / `Platform.isMacOS` from `dart:io`:

| Only on Android | Only on iOS/macOS |
|---|---|
| `Achievements.increment`, `Achievements.setSteps` | `Achievements.resetAchievements` |
| `SaveGame.showSavedGames` | `Leaderboards.loadPreviousOccurrence` |
| `Friends.searchForPlayer` | `Friends.showFriendsList`, `Friends.sendFriendRequest` (iOS 15+/macOS 12+) |
| | `Player.showAccessPoint`, `Player.hideAccessPoint` |

- **Windows:** the methods a service lacks throw `PlatformException(code: 'not_supported')`. Neither Steam nor PlayFab supports `Leaderboards.showLeaderboards` (Steam also lacks `loadPreviousOccurrence`), `SaveGame.showSavedGames`, `Friends.searchForPlayer`, `Friends.sendFriendRequest` or the access point. Steam has overlays for achievements, friends and profiles; PlayFab has no built-in screens, so build the UI from the load methods.
- `GameAuth.getAuthCode` returns `null` off Android, and `GameAuth.fetchIdentityVerificationSignature` returns `null` off iOS/macOS. Neither throws.
- `Friends.access` and `Friends.loadFriends` need iOS 14.5+/macOS 11.3+.
- `Player.viewProfile` (the signed-in player's own profile) works on every supported version. `Friends.viewPlayerProfile` with another player's ID needs iOS 18+/macOS 15+, and fails with `not_supported_for_this_os_version` on older versions.
- Some options only affect Android, such as `forceRefresh`, the `coverImage`/`description`/`playedTime` of `SaveGame.saveGame`, and the `loadFriends` paging. They're ignored elsewhere, so you can pass them unconditionally.

## 5. Handle errors by code

Failures are `PlatformException`s. Branch on `error.code`, never on `message` (it's localized):

```dart
try {
  final scores = await Leaderboards.loadLeaderboardScores(
    iOSLeaderboardID: 'ios_leaderboard',
    androidLeaderboardID: 'CgkI_android_leaderboard',
    scope: PlayerScope.global,
    timeScope: TimeScope.allTime,
    maxResults: 25,
  );
} on PlatformException catch (error) {
  if (error.code == LeaderboardScoresErrorCode.notAuthenticated) {
    // Ask the player to sign in.
  }
}
```

On Windows the codes are `no_service_selected`, `not_supported`, `not_signed_in`, `session_expired`, `steam_not_running`, `steam_dll_missing`, `not_found` and `request_failed` (`GamesServicesWindowsErrorCode`).

`PlatformException` comes from `package:flutter/services.dart`. The common codes are `not_authenticated`, `operation_canceled`, `leaderboard_not_found`, `not_supported_for_this_os_version` and `failed_to_...` codes for each operation. There's a full list in [references/api.md](references/api.md#error-codes).

## 6. Common tasks

- **Show the platform UI:** `Achievements.showAchievements()` and `Leaderboards.showLeaderboards(...)`. Leave the leaderboard IDs empty to show all leaderboards.
- **Build a custom UI:** `Achievements.loadAchievements()` and `Leaderboards.loadLeaderboardScores(...)`. Pass `ignoreImages: true` if you draw your own images; it's much faster.
- **The player's rank:** `Leaderboards.getPlayerScoreObject(...)`. On Android, a `rank` of `-1` means the player's profile is private, so their score isn't public. Call `Player.viewProfile()` to let them change it.
- **Cloud saves:** `SaveGame.saveGame(data: jsonEncode(state), name: 'slot1')`, then `SaveGame.loadGame(name: 'slot1')`. The data is a `String`, so encode objects as JSON. The `name` must be 1–100 characters from `a-z A-Z 0-9 - . _ ~`.
- **Backend login (Firebase or your server):** `GameAuth.getAuthCode(webClientId)` on Android, and `GameAuth.fetchIdentityVerificationSignature()` on iOS/macOS.

## 7. Testing

- **iOS:** test on a real device or simulator signed in to a Game Center sandbox account. Game Center doesn't work in a build without the Game Center capability.
- **Windows:** for Steam, run with the Steam client open and signed in, using your app ID in `steam_appid.txt` (Valve's test app 480 works for a first run). For PlayFab, use a title in a test environment.
- **Android:** test on a device with Google Play services, signed in to a tester account. Use a build signed with a key whose SHA-1 is registered (see setup).
- There's a working example app in the plugin repo: https://github.com/Abedalkareem/games_services/tree/develop/games_services/example

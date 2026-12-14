# Windows support (Steam + PlayFab) — design

Date: 2026-12-14. Status: draft for owner approval.

## Intent

`games_services` runs on Android (Play Games), iOS and macOS (Game Center). Developers
want the same API on Windows (issue #112). Windows has no built-in games service, so the
plugin must talk to an online one. The owner wants more than one service available, Steam
and PlayFab to start with.

PR #230 (RealMeeseeks) added PlayFab inside the main `games_services` package. Co-maintainer
theLee3 reviewed it, and the owner agrees with both points:

1. The Windows code belongs in its own federated package, so `games_services` gains no
   `http`, `shared_preferences` or Windows-only public classes.
2. PlayFab sign-in is the developer's job. The package must not create device IDs or
   store anything. It takes a session from the developer, which allows cross-device
   accounts and any sign-in method (custom ID, Steam, Xbox, email, ...).

## Goals

- A new package `games_services_windows`, the **endorsed default Windows implementation**
  of `games_services`. Adding `games_services` to a Windows app brings it in automatically.
- Inside it, two services the app chooses between at startup: **Steam** and **PlayFab**.
- After that choice, the existing `GamesServices` API (achievements, leaderboards, saved
  games, player, friends) works unchanged.
- Both services ship in the first release.

## Non-goals

- No Xbox / Microsoft GDK service.
- No Steam on Linux or macOS (macOS stays Game Center). The package is Windows-only.
- No built-in PlayFab sign-in flow and no ID generation (see point 2 above).
- No change to how Android, iOS or macOS behave.

## Anti-goals (would make this a failure even if it works)

- `games_services` itself depending on `http`, `ffi`, `shared_preferences` or exposing
  Windows-specific classes.
- Bundling Valve's `steam_api64.dll` or Steamworks SDK files in the published package
  (Steamworks licence: the developer ships the DLL with their own game).
- Requiring a C++ build step or the Steamworks SDK just to compile an app that uses PlayFab.
- Silent no-ops: a method a service can't do must say so, not pretend to succeed.

## Constraints

- Repo: `Abedalkareem/games_services`, work branches off `develop`. Existing packages:
  `games_services` (5.4.2) and `games_services_platform_interface` (5.4.0). Local dev uses
  `pubspec_overrides.yaml`; the same pattern applies to the new package.
- Flutter ≥ 3.44, Dart ^3.12 (same as the plugin).
- Builds and Steam testing happen on the owner's Windows PC (Steam installed). This Mac
  can't build Windows apps. CI (GitHub Actions `windows-latest`) builds and runs unit tests.
- Steam testing uses Valve's public test app **Spacewar (app ID 480)**. PlayFab testing
  uses a free PlayFab title the owner creates.

## Approaches considered

| | Layout | Trade-off |
|---|---|---|
| A | One package per service (`games_services_steam`, `games_services_playfab`), app adds one | Leanest apps, easy to add a third service; but installing `games_services` alone does nothing on Windows, two more packages to publish |
| **B (picked)** | One endorsed `games_services_windows` with both services, app picks one at startup | Works on install, one package to publish; every Windows app carries both services' code |
| C | Thin endorsed Windows package + separate service packages plugging into it | Most packages to maintain, little gain over A |

The owner picked **B**: one Windows package.

## Design

### Packages and versions

- New folder `games_services_windows/` in the repo, a pure-Dart plugin:
  ```yaml
  flutter:
    plugin:
      implements: games_services
      platforms:
        windows:
          dartPluginClass: GamesServicesWindows
  ```
  Dependencies: `games_services_platform_interface`, `http`, `ffi`. No C++ code, no CMake.
- `games_services/pubspec.yaml` gains `windows: default_package: games_services_windows`
  and a dependency on it.
- All three packages release together as **5.5.0** (keeps versions in step).

### Choosing a service

The app imports the Windows package directly (it must list it in its own pubspec to do so)
and calls one of these before `signIn()`:

```dart
import 'package:games_services_windows/games_services_windows.dart';

GamesServicesWindows.useSteam();
GamesServicesWindows.usePlayFab(titleId: 'ABC12', sessionTicket: ticket);
```

- Both are safe to call on any platform; they do nothing off Windows, so app code needs no
  platform check.
- `usePlayFab` can be called again with a fresh ticket when the old one expires
  (PlayFab tickets last about 24 hours).
- Any `GamesServices` call on Windows before a service is chosen returns an error naming
  `useSteam` / `usePlayFab`.

### Shared interface changes (`games_services_platform_interface` 5.5.0)

- `Achievement` gains `windowsID`; `Score` gains `windowsLeaderboardID`. One field each,
  because an app uses one Windows service. The `id` getters pick the Windows value on
  Windows. Empty Windows ID on Windows → clear error, no fallback to the iOS ID.
- `Device.isPlatformWindows`.
- Any call sites in the method-channel implementation that pick Android vs iOS IDs get the
  Windows case too.

### Steam service

- Talks to `steam_api64.dll` through Steam's flat C API via `dart:ffi`. The DLL is loaded
  from next to the app's `.exe`. Missing DLL or Steam not running → `signIn()` fails with
  a clear message.
- Async Steam results (leaderboards, avatars) use Steam's manual callback dispatch,
  pumped by a Dart timer while the service is active.
- Mapping:
  - **signIn** → initialise Steam; player = Steam ID, persona name, avatar.
  - **Achievements** → Steam achievements by API name; `increment` / `setSteps` use
    Steam's progress indication with a stat; `showAchievements` → Steam overlay.
  - **Leaderboards** → Steam leaderboards by name (find, upload, download entries);
    friend scope maps to Steam's friends request.
  - **Saved games** → Steam Cloud (remote storage) files.
  - **Friends** → Steam friends list; `showFriendsList` and `viewPlayerProfile` → overlay.
  - **getAuthCode** → a Steam web API auth ticket (lets a server, or PlayFab's
    LoginWithSteam, verify the player).
- Leaderboards must already exist (created in Steamworks, like Game Center and Play Games
  consoles); no auto-create. `submitScore` keeps the best score. `showLeaderboards` is
  not supported (the overlay has no leaderboard page).
- `getAuthCode(clientID)` passes `clientID` as the web API identity string.
- Target one Steamworks SDK version (the current one) and its flat-API accessor names;
  the docs state the DLL must come from that SDK version or newer. No multi-version
  resolution.
- Only the async call results the mapping needs are implemented. If timer-pumped manual
  dispatch proves unreliable in practice, stop and bring it back to the owner rather than
  adding C++ (that would break an anti-goal).
- Developer setup documented: download the Steamworks SDK, copy `steam_api64.dll` next to
  the exe (CMake install snippet for the app's `windows/CMakeLists.txt`), and
  `steam_appid.txt` for running outside Steam during development.

### PlayFab service

- REST over `http`. Reuse the parts of #230's client that fit; credit RealMeeseeks in the
  changelog and PR.
- Takes only `titleId` + `sessionTicket`. Gets the entity token itself (needed for files
  and objects) via `GetEntityToken` using the session ticket. Player profile via
  `GetPlayerProfile`.
- Leaderboards → **PlayFab Leaderboards v2 / Statistics v2** (entity-based), not #230's
  legacy player statistics: Microsoft stopped legacy Statistics and Leaderboards calls for
  titles created after 2026-11-01, so any new title (including the owner's test title)
  can't use them. The developer creates each leaderboard in Game Manager; its name is the
  `windowsLeaderboardID`. Time scope comes from the leaderboard's own reset schedule, so
  the query's time scope is ignored (documented).
- Achievements (as in #230) → definitions in title data, progress in user data. The
  developer writes the definitions JSON by hand in Game Manager; docs give the schema.
- Saved games → entity files plus an index object holding description, cover image and
  played time. Last write wins.
- Friends → PlayFab friends list.
- No screens: `showAchievements`, `showLeaderboards`, `showSavedGames`, access point,
  friend/profile screens return a "not supported on PlayFab" error.

### Methods with no Windows meaning

Apple- or Google-only methods (identity verification signature, `searchForPlayer`, access
point, `getPlayerHiResImage` where no image exists) return a "not supported on Windows"
error, never a fake success.

### Example app, docs, skill

- `games_services/example` gets a `windows/` runner and a startup choice of service
  (via `--dart-define`), with Spacewar 480 as the Steam default.
- New `docs/windows.md` (setup for both services, the mapping, what's not supported);
  README platform table and install notes; CHANGELOGs for all three packages.
- The agent skill (`games_services/skills/games-services-integration/`: `SKILL.md` and
  `references/api.md`) gains the Windows setup; `skills_lint` stays clean.

### Testing

- Unit tests in `games_services_windows`: the Steam service sits behind a small Dart
  interface so its logic is tested with a fake (no DLL); PlayFab with a mocked
  `http.Client`. Interface package tests cover the new ID fields.
- CI: a Windows job runs the new package's tests and `flutter build windows` for the example.
- Manual, on the owner's PC: example app against Spacewar 480 (Steam) and the owner's
  PlayFab title, following a short checklist written as part of the work.

### Release and PR #230

Publishing to pub.dev, pushing, merging into `develop`, and closing #230 are outward
actions, done only on the owner's go. The plan should suggest closing #230 with thanks
once this lands, since it supersedes it.

## Rules settled after the builder review (agent's calls, owner to check)

- **Errors:** failures throw `PlatformException`, like the native platforms, with codes
  such as `not_supported`, `not_signed_in`, `no_service_selected`, `steam_not_running`,
  `steam_dll_missing`, `session_expired`; bad arguments throw `ArgumentError`, as
  `setSteps` already does. Documented in `docs/windows.md`.
- **Return formats:** Windows returns the same JSON shapes the `games_services` Dart
  models already parse (`fromJson`). Fields a service has no value for are `null`.
- **Service switching and sign-in:** calling `useSteam` / `usePlayFab` after a service is
  active shuts the old one down (Steam shutdown, timer stopped) and `player` emits `null`
  until the next `signIn()`. PlayFab `signIn()` checks the ticket and loads the profile.
  An expired or rejected ticket throws `session_expired` and `player` emits `null`; the
  app calls `usePlayFab` again with a new ticket. The entity token is fetched from the
  session ticket and re-fetched once on an auth failure.
- **The `GamesServices` facade** in `games_services/lib` has no platform checks, but its
  leaderboard methods take `iOSLeaderboardID` / `androidLeaderboardID` arguments directly
  (`showLeaderboards`, `loadLeaderboardScores`, `getPlayerScoreObject`,
  `loadPreviousOccurrence`, `Player.getPlayerScore`). Each gains an optional
  `windowsLeaderboardID`, in the facade and the interface (non-breaking).
- **CI:** a new `windows.yaml` workflow next to `danger.yaml`. Release order is
  interface → windows → plugin (the plugin resolves the windows package from pub.dev);
  the release recipe is documented, not scripted.
- **Example app:** for PlayFab, the example alone has a small `LoginWithCustomID` helper
  to get a ticket, so the package stays free of sign-in code.

## Left to the builder

- Internal structure of the Windows package, file layout, how the callback timer runs.
- Exact Steamworks SDK version to target (pick the current one, document it as the minimum).
- How Steam saved-game descriptions/cover images are stored (e.g. an index file in Steam
  Cloud), and PNG encoding of Steam avatars.
- Exact error codes/messages, following the plugin's existing error style.

# Windows support (Steam + PlayFab) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A new endorsed `games_services_windows` package that lets the existing `GamesServices` API run on Windows against Steam or PlayFab, chosen at app startup.

**Architecture:** Pure-Dart federated implementation (`dartPluginClass`). `GamesServicesWindows` is a `GamesServicesPlatform` that forwards every call to the active service (`SteamService` or `PlayFabService`), or throws `no_service_selected`. Steam talks to `steam_api64.dll` through `dart:ffi` behind a Dart `SteamApi` interface (so service logic is unit-tested with a fake); PlayFab talks REST through `http` behind `PlayFabClient`.

**Tech Stack:** Flutter ≥ 3.44 / Dart ^3.12, `dart:ffi` + `ffi`, `http`, `flutter_test`, GitHub Actions `windows-latest`.

**Spec:** `docs/superpowers/specs/2026-12-14-windows-support-design.md` (read it before any task).

## Global Constraints

- Branch `feature/windows-support` off `develop`, in place (no worktree). Commit per task; **do not push**, merge, publish or comment on GitHub (owner does outward actions).
- Flutter: use `~/Developer/SDK/flutter-3.50/bin/flutter` (Task 0). Never upgrade or reconfigure `~/Developer/SDK/flutter` (3.41.9, other apps use it). Never run global `flutter config`.
- All three packages version **5.5.0**; `games_services` depends on `games_services_platform_interface: ^5.5.0` and `games_services_windows: ^5.5.0`.
- `games_services` gains **no** `http`, `ffi` or `shared_preferences` dependency and exports no Windows class.
- No C++ in `games_services_windows`; never commit `steam_api64.dll` or any Steamworks SDK file anywhere in the repo.
- PlayFab code never creates IDs, never logs in, never persists anything.
- Errors: failures throw `PlatformException(code: ...)` with codes from `GamesServicesWindowsErrorCode` (Task 2); bad arguments throw `ArgumentError`. No method returns a fake success.
- Return JSON shapes match the `fromJson` of `AchievementItemData`, `LeaderboardScoreData`, `PlayerData`, `SavedGame` exactly; missing values are `null`. `loadAchievements`/`loadLeaderboardScores`/`getSavedGames`/`loadFriends` return a JSON array string; `getPlayerScoreObject`/`loadPreviousOccurrence` return one object (or `null`).
- Steam leaderboard scores are int32: a `Score.value` outside int32 → `ArgumentError`.
- PlayFab leaderboards use **Leaderboards v2 / Statistics v2** only (legacy statistics are blocked for titles created after 2026-11-01).
- Credit RealMeeseeks (PR #230) in the `games_services_windows` CHANGELOG for the PlayFab REST groundwork.
- Copy shown to players: none in this work. Docs are English.

## Review Focus

1. **Expired PlayFab ticket mid-session** → the next call throws `session_expired` and `player` emits `null`, never an unhandled `ClientException` or a hang. Test in Task 4 (`expired ticket maps to session_expired`) and Task 5 (`player emits null on session_expired`).
2. **Steam not running / DLL missing at `signIn()`** → `steam_not_running` / `steam_dll_missing`, and every later call throws `not_signed_in` rather than crashing in native code. Test in Task 7 (`signIn reports init failure` and `calls before signIn throw not_signed_in`).
3. **Calling `useSteam`/`usePlayFab` twice, or switching services** → old service is shut down exactly once, `player` emits `null`, no duplicate callback timers. Test in Task 2 (`switching services disposes the old one`).
4. **Empty Windows IDs** (`windowsID` / `windowsLeaderboardID` left `""`) → `ArgumentError` naming the field, never a request with an empty name. Test in Task 1 (`windows id getter`) and Tasks 6/8 (`empty leaderboard id throws`).
5. **Saved-game names with path characters or empty names** (`"a/b"`, `"..\\x"`, `""`) → `ArgumentError` on both services; no file outside the save namespace. Test in Task 6 and Task 8 (`rejects unsafe save names`).

---

### Task 0: Toolchain

**Files:** none in the repo.

- [ ] **Step 1: Install a separate Flutter 3.50.2**

Run: `git clone --depth 1 --branch 3.50.2 https://github.com/flutter/flutter.git ~/Developer/SDK/flutter-3.50 && ~/Developer/SDK/flutter-3.50/bin/flutter --version`
Expected: `Flutter 3.50.2`. (If the folder already exists, just run `--version`.)

- [ ] **Step 2: Baseline tests pass**

Run: `cd games_services_platform_interface && ~/Developer/SDK/flutter-3.50/bin/flutter test`
Expected: all existing tests pass.

---

### Task 1: Platform interface — Windows IDs

**Files:**
- Modify: `games_services_platform_interface/lib/src/util/device.dart`
- Modify: `games_services_platform_interface/lib/src/models/achievement.dart`, `.../models/score.dart`
- Modify: `games_services_platform_interface/lib/game_services_platform_interface.dart` (abstract signatures)
- Modify: `games_services_platform_interface/lib/src/game_services_platform_impl.dart` (accept + ignore new param)
- Modify: `games_services_platform_interface/pubspec.yaml` (5.5.0), `CHANGELOG.md`
- Test: `games_services_platform_interface/test/windows_ids_test.dart`

**Interfaces:**
- Produces: `Device.isPlatformWindows` (`static var`, from `Platform.isWindows`); `Achievement.windowsID` (`String`, default `""`); `Score.windowsLeaderboardID` (`String?`); optional named `String windowsLeaderboardID = ""` on `showLeaderboards`, `loadLeaderboardScores`, `getPlayerScore`, `getPlayerScoreObject`, `loadPreviousOccurrence` (abstract class and method-channel impl).

- [ ] **Step 1: Write the failing tests**

```dart
setUp(() { Device.isPlatformAndroid = false; Device.isPlatformIOS = false; Device.isPlatformWindows = true; });
test('windows id getter', () {
  expect(Achievement(windowsID: 'ACH_WIN', iOSID: 'i').id, 'ACH_WIN');
  expect(Score(windowsLeaderboardID: 'board', iOSLeaderboardID: 'i').leaderboardID, 'board');
});
test('android and ios unchanged', () {
  Device.isPlatformWindows = false; Device.isPlatformAndroid = true;
  expect(Achievement(androidID: 'a', windowsID: 'w').id, 'a');
});
```

- [ ] **Step 2: Run** `flutter test test/windows_ids_test.dart` — Expected: FAIL (no `windowsID`).
- [ ] **Step 3: Implement** the fields, getters (`windows ? windowsID : android ? androidID : iOSID`), `Device.isPlatformWindows`, and the new optional params. The method-channel impl accepts `windowsLeaderboardID` and does not send it. Bump to 5.5.0; CHANGELOG entry "Add Windows IDs (`windowsID`, `windowsLeaderboardID`) and `Device.isPlatformWindows`".
- [ ] **Step 4: Run** `flutter test && flutter analyze` — Expected: all pass, no issues.
- [ ] **Step 5: Commit** `feat(interface): add Windows IDs`

---

### Task 2: `games_services_windows` package skeleton and service switching

**Files:**
- Create: `games_services_windows/pubspec.yaml`, `pubspec_overrides.yaml`, `analysis_options.yaml` (copy plugin's), `LICENSE` (copy), `README.md` (short, points to `docs/windows.md`), `CHANGELOG.md` (5.5.0)
- Create: `games_services_windows/lib/games_services_windows.dart` (public: `GamesServicesWindows`, `GamesServicesWindowsErrorCode`)
- Create: `games_services_windows/lib/src/windows_service.dart` (abstract `WindowsService`)
- Create: `games_services_windows/lib/src/errors.dart`
- Test: `games_services_windows/test/games_services_windows_test.dart`

**Interfaces:**
- Produces:
  - `abstract class WindowsService` — every `GamesServicesPlatform` method (same signatures, including `windowsLeaderboardID`) plus `Stream<PlayerData?> get player` and `Future<void> dispose()`. Default bodies throw `notSupported(methodName)`.
  - `class GamesServicesWindowsErrorCode` with `static const` strings: `noServiceSelected = 'no_service_selected'`, `notSupported = 'not_supported'`, `notSignedIn = 'not_signed_in'`, `sessionExpired = 'session_expired'`, `steamNotRunning = 'steam_not_running'`, `steamDllMissing = 'steam_dll_missing'`, `notFound = 'not_found'`, `requestFailed = 'request_failed'`.
  - `PlatformException notSupported(String method)` and `PlatformException windowsError(String code, String message)` helpers in `errors.dart`.
  - `class GamesServicesWindows extends GamesServicesPlatform`: `static void registerWith()`; `static void useSteam()`; `static void usePlayFab({required String titleId, required String sessionTicket})`; `@visibleForTesting static void useService(WindowsService service)`. `use*` are no-ops when `!Device.isPlatformWindows`. Its `player` stream is one broadcast stream that re-emits the active service's player events and emits `null` on switch.
- `pubspec.yaml` plugin block exactly as in the spec (`implements: games_services`, `windows: dartPluginClass: GamesServicesWindows`); deps `flutter`, `games_services_platform_interface: ^5.5.0`, `http`, `ffi`, `plugin_platform_interface`; overrides file points at `../games_services_platform_interface`.
- `useSteam`/`usePlayFab` reference `SteamService`/`PlayFabService` from Tasks 5 and 7: in this task, add them as stubs extending `WindowsService` in `lib/src/steam/steam_service.dart` and `lib/src/playfab/playfab_service.dart` so the package compiles.

- [ ] **Step 1: Write the failing tests** (with a `FakeService extends WindowsService` that records calls and `dispose` count)

```dart
test('calls before a service is chosen throw no_service_selected', () async {
  await expectLater(GamesServicesWindows().signIn(),
      throwsA(isA<PlatformException>().having((e) => e.code, 'code', 'no_service_selected')));
});
test('calls are forwarded to the active service', ...);       // unlock → fake.unlockCalls == 1
test('switching services disposes the old one', () async {
  final a = FakeService(), b = FakeService();
  GamesServicesWindows.useService(a); GamesServicesWindows.useService(b);
  expect(a.disposeCount, 1); expect(b.disposeCount, 0);
  // player emitted null on switch
});
test('use* do nothing off Windows', ...);                      // Device.isPlatformWindows=false → still no_service_selected
test('unsupported method throws not_supported', ...);          // fake without override → code not_supported
```

- [ ] **Step 2: Run** `cd games_services_windows && flutter pub get && flutter test` — Expected: FAIL.
- [ ] **Step 3: Implement** the files above.
- [ ] **Step 4: Run** `flutter test && flutter analyze` — Expected: PASS, no issues.
- [ ] **Step 5: Commit** `feat(windows): package skeleton and service switching`

---

### Task 3: Wire `games_services` to the Windows package

**Files:**
- Modify: `games_services/pubspec.yaml` (`windows: default_package: games_services_windows`, deps at ^5.5.0, version 5.5.0)
- Modify: `games_services/pubspec_overrides.yaml`, `games_services/example/pubspec_overrides.yaml` (add `games_services_windows` path override)
- Modify: `games_services/lib/src/leaderboards.dart`, `games_services/lib/src/player.dart` (pass `windowsLeaderboardID` through every leaderboard method)
- Modify: `games_services/lib/src/games_services.dart` if it wraps those methods
- Modify: `games_services/example/.pubignore` if needed so overrides stay unpublished
- Test: `games_services/test/windows_wiring_test.dart` (create `test/` if absent)

**Interfaces:**
- Consumes: Task 1 params, Task 2 `GamesServicesWindows`.
- Produces: `Leaderboards.*` and `Player.getPlayerScore` accept `String windowsLeaderboardID = ""`.

- [ ] **Step 1: Write the failing test** — a `MockPlatform extends GamesServicesPlatform with MockPlatformInterfaceMixin` capturing args; `Leaderboards.loadLeaderboardScores(windowsLeaderboardID: 'w', scope: PlayerScope.global, timeScope: TimeScope.allTime, maxResults: 5)` → captured `windowsLeaderboardID == 'w'`; same for `showLeaderboards`, `getPlayerScoreObject`, `loadPreviousOccurrence`, `Player.getPlayerScore`.
- [ ] **Step 2: Run** `cd games_services && flutter test` — Expected: FAIL.
- [ ] **Step 3: Implement** the pass-through and pubspec changes.
- [ ] **Step 4: Run** `flutter pub get && flutter test && flutter analyze && cd example && flutter pub get && flutter analyze` — Expected: PASS; `example/.flutter-plugins-dependencies` lists `games_services_windows` under `windows`.
- [ ] **Step 5: Commit** `feat: make games_services_windows the default Windows implementation`

---

### Task 4: PlayFab REST client and session

**Files:**
- Create: `games_services_windows/lib/src/playfab/playfab_client.dart`
- Test: `games_services_windows/test/playfab/playfab_client_test.dart`

Reference: PR #230 `games_services/lib/src/playfab/playfab_client.dart` (`git show pr-230:...`; fetch with `git fetch origin pull/230/head:pr-230` if missing). Keep its `_post` shape; drop `loginWithCustomId`, `shared_preferences`, legacy statistic/leaderboard calls.

**Interfaces:**
- Produces: `class PlayFabClient { PlayFabClient({required String titleId, required String sessionTicket, http.Client? httpClient}); Future<Map<String, dynamic>> client(String path, Map<String, dynamic> body); Future<Map<String, dynamic>> entity(String path, Map<String, dynamic> body); Future<void> uploadBytes(String url, List<int> bytes); Future<Uint8List> downloadBytes(String url); ({String id, String type})? get entityKey; void close(); }`
  - Base URL `https://{titleId}.playfabapi.com`. `client(...)` sends `X-Authorization: <sessionTicket>`; `entity(...)` sends `X-EntityToken`, fetching it first via `/Authentication/GetEntityToken` (with `X-Authorization`) and caching token + entity key.
  - Returns the response's `data` map.

- [ ] **Step 1: Write the failing tests** with `MockClient` from `package:http/testing.dart`:
  - `client sends session ticket header` — header `X-Authorization == 'T'`, URL `https://ABC.playfabapi.com/Client/GetPlayerProfile`.
  - `entity fetches and caches entity token` — first `entity()` call hits `/Authentication/GetEntityToken` once, second call doesn't; `X-EntityToken` is set.
  - `entity token refetched once on auth failure` — 401 with `errorCode: 1074` (NotAuthenticated / EntityTokenExpired) on an entity call → one refetch, retry succeeds.
  - `expired ticket maps to session_expired` — `/Client/*` 401 (error `NotAuthenticated`/`InvalidSessionTicket`) → `PlatformException` code `session_expired`.
  - `other errors map to request_failed` — 400 with `errorMessage: 'x'` → code `request_failed`, message contains `x`.
  - `network failure maps to request_failed` — `MockClient` throws `ClientException`.
- [ ] **Step 2: Run** `flutter test test/playfab/playfab_client_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement** `PlayFabClient`. Confirm header names and error codes against https://learn.microsoft.com/rest/api/playfab/ (Authentication/GetEntityToken, error code list).
- [ ] **Step 4: Run** tests — Expected: PASS.
- [ ] **Step 5: Commit** `feat(windows): PlayFab REST client`

---

### Task 5: PlayFab service — sign-in, player, achievements, friends

**Files:**
- Modify: `games_services_windows/lib/src/playfab/playfab_service.dart` (replace stub)
- Create: `games_services_windows/lib/src/playfab/playfab_achievements.dart`
- Test: `games_services_windows/test/playfab/playfab_service_auth_test.dart`, `.../playfab_achievements_test.dart`

**Interfaces:**
- Consumes: `PlayFabClient` (Task 4), `WindowsService` + errors (Task 2).
- Produces: `class PlayFabService extends WindowsService { PlayFabService({required PlayFabClient client}); }` (the `usePlayFab` factory builds the client).
- Mapping:
  - `signIn` → `/Client/GetPlayerProfile` with `ProfileConstraints: {ShowDisplayName: true, ShowAvatarUrl: true}` → `PlayerData(playerID: PlayFabId, displayName: DisplayName ?? '', iconImage: base64 of AvatarUrl bytes unless ignoreImages or no URL)`; emits on `player`. Any later `session_expired` from the client → `player` emits `null`, then rethrow.
  - Achievements: definitions = title data key `achievements` (`/Client/GetTitleData` `Keys: ['achievements']`), a JSON array of `{"id","name","description","totalSteps","lockedImage","unlockedImage"}` (images are URLs → base64 unless `ignoreImages`). Progress = user data key `achievements_progress` → `{"<id>": completedSteps}`.
    - `unlock` → progress = totalSteps (percentComplete < 100 → `round(totalSteps * percent / 100)`).
    - `increment` → progress += steps, capped at totalSteps. `setSteps` → progress = steps, capped.
    - `loadAchievements` → array of `AchievementItemData` JSON, `unlocked = completedSteps >= totalSteps`.
    - `resetAchievements` → write `{}`.
    - Unknown achievement id → `not_found`.
  - Friends: `loadFriends` → `/Client/GetFriendsList` (`ProfileConstraints` as above) → array of `PlayerData` JSON. `friendsAccess` → `FriendsAccess.granted`.
  - `getAuthCode` → `not_supported` (the developer already holds the ticket).
  - Screens (`showAchievements`, `showLeaderboards`, `showSavedGames`, `showFriendsList`, `viewPlayerProfile`, access point) and Apple/Google-only methods → `not_supported` (inherited default).

- [ ] **Step 1: Write the failing tests** (MockClient fixtures):
  - `signIn emits player`, `signIn with ignoreImages skips avatar download`,
  - `player emits null on session_expired` (any call after a 401 ticket error),
  - `unlock sets progress to totalSteps`, `increment caps at totalSteps`, `unlock unknown id throws not_found`,
  - `loadAchievements returns AchievementItemData json` — decode with `AchievementItemData.fromJson` succeeds and `unlocked` is right,
  - `loadFriends returns PlayerData json`, `showAchievements throws not_supported`.
- [ ] **Step 2: Run** — Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `flutter test && flutter analyze` — Expected: PASS.
- [ ] **Step 5: Commit** `feat(windows): PlayFab sign-in, achievements, friends`

---

### Task 6: PlayFab service — leaderboards (v2) and saved games

**Files:**
- Create: `games_services_windows/lib/src/playfab/playfab_leaderboards.dart`, `.../playfab_saves.dart`
- Modify: `playfab_service.dart` (delegate)
- Test: `games_services_windows/test/playfab/playfab_leaderboards_test.dart`, `.../playfab_saves_test.dart`

**Interfaces:**
- Consumes: Tasks 4–5. Every leaderboard method uses its `windowsLeaderboardID` argument (or `Score.windowsLeaderboardID` via `score.leaderboardID`); empty → `ArgumentError`.
- Mapping (Leaderboards/Statistics v2 entity APIs; verify paths and fields at https://learn.microsoft.com/rest/api/playfab/progression/):
  - `submitScore` → `/Statistic/UpdateStatistics` with the entity key and `Statistics: [{Name: id, Scores: ['<value>']}]`. The developer links a leaderboard of the same name to that statistic (documented in Task 11).
  - `loadLeaderboardScores` → global: `/Leaderboard/GetLeaderboard` (`LeaderboardName`, `StartingPosition: 1`, `PageSize: maxResults`); `playerCentered`: `/Leaderboard/GetLeaderboardAroundEntity`; friends scope: `/Leaderboard/GetFriendLeaderboardForEntity`. `timeScope` ignored. Each row → `LeaderboardScoreData` JSON: `rank`, `rawScore` (first score), `displayScore` (`rawScore.toString()`), `timestampMillis` (`LastUpdated` parsed, else 0), `scoreHolder` (`playerID` = entity id, `displayName` = `DisplayName ?? ''`), `token: null`.
  - `getPlayerScore` / `getPlayerScoreObject` → `/Leaderboard/GetLeaderboardForEntities` with the player's entity; absent → `null`.
  - `loadPreviousOccurrence` → `GetLeaderboard` with `Version: current - 1` (current from the first response's `Version`); version 0 → `null`.
  - Saved games (follow #230's envelope): file `<name>.save` holds JSON `{"data", "description", "playedTimeMillis", "modificationDate", "deviceName", "coverImage"}` (cover base64); upload via `/File/InitiateFileUploads` → PUT → `/File/FinalizeFileUploads`. Index object `saved_games` via `/Object/SetObjects` / `GetObjects` holds `{name: {description, playedTimeMillis, modificationDate, deviceName}}` (no cover). `getSavedGames` → array of `SavedGame.toJson()`; `coverImage` filled only when `!ignoreImages` (reads each file). `loadGame` → the `data` string; missing → `not_found`. `deleteGame` → `/File/DeleteFiles` + remove from index. Last write wins. `deviceName` = `Platform.localHostname`.
  - Save names: non-empty, no `/`, `\`, `..`, max 64 chars → else `ArgumentError`.

- [ ] **Step 1: Write the failing tests:** `submitScore posts statistic`, `empty leaderboard id throws`, `loadLeaderboardScores maps rows` (decodes with `LeaderboardScoreData.fromJson`), `friends scope uses friend endpoint`, `getPlayerScore returns null when absent`, `loadPreviousOccurrence uses previous version`, `saveGame uploads envelope and updates index`, `loadGame returns data`, `loadGame missing throws not_found`, `getSavedGames ignoreImages skips file reads`, `rejects unsafe save names`.
- [ ] **Step 2: Run** — Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `flutter test && flutter analyze` — Expected: PASS.
- [ ] **Step 5: Commit** `feat(windows): PlayFab leaderboards v2 and saved games`

---

### Task 7: Steam API layer — Dart interface, FFI binding, callback pump

**Files:**
- Create: `games_services_windows/lib/src/steam/steam_api.dart` (abstract `SteamApi` + value types)
- Create: `games_services_windows/lib/src/steam/steam_ffi.dart` (`FfiSteamApi implements SteamApi`)
- Create: `games_services_windows/lib/src/steam/steam_callbacks.dart` (manual dispatch pump)
- Create: `games_services_windows/test/steam/fake_steam_api.dart` (shared fake for Tasks 7–8)
- Test: `games_services_windows/test/steam/steam_callbacks_test.dart`

**Interfaces:**
- Produces (`steam_api.dart`):
  ```dart
  sealed class SteamInitResult { }  // SteamInitOk | SteamInitFailed(String code, String message)
  class SteamImage { final int width, height; final Uint8List rgba; }
  class SteamLeaderboardEntry { final String steamId; final int globalRank; final int score; }
  enum SteamLeaderboardRequest { global, aroundUser, friends }
  abstract class SteamApi {
    SteamInitResult init();                 // loads DLL, SteamAPI_InitFlat, ManualDispatch_Init, starts pump
    void shutdown();                        // stops pump, SteamAPI_Shutdown
    String get steamId; String get personaName;
    String friendPersonaName(String steamId);
    Future<SteamImage?> largeAvatar(String steamId);
    int get achievementCount; String achievementName(int index);
    bool? isAchieved(String name);          // null = unknown achievement
    String achievementAttribute(String name, String key); // "name" | "desc" | "hidden"
    Future<SteamImage?> achievementIcon(String name);
    bool setAchievement(String name); bool resetAllStats({required bool achievementsToo});
    int? getStatInt(String name); bool setStatInt(String name, int value);
    bool indicateProgress(String name, int current, int max); bool storeStats();
    Future<int?> findLeaderboard(String name);           // handle, null if not found
    Future<bool> uploadScore(int handle, int score);     // KeepBest
    Future<List<SteamLeaderboardEntry>> downloadEntries(int handle, SteamLeaderboardRequest request, int start, int end);
    bool fileWrite(String name, Uint8List bytes); Uint8List? fileRead(String name);
    bool fileDelete(String name); bool fileExists(String name); int fileTimestamp(String name);
    List<String> get friendIds;
    void openOverlay(String dialog); void openOverlayToUser(String dialog, String steamId);
    Future<String?> webApiTicket(String identity);       // hex ticket
  }
  ```
- `FfiSteamApi`: target the current Steamworks SDK (record the version in a top-of-file comment and in Task 11 docs). Use the flat API names from that SDK's `steam_api_flat.h`; a public mirror of the exact names is Steamworks.NET's `NativeMethods.cs` (read it on GitHub; do **not** download the DLL or SDK). Accessors look like `SteamAPI_SteamUserStats_v0NN()` — use the ones in the chosen SDK. `DynamicLibrary.open('steam_api64.dll')` failure → `SteamInitFailed('steam_dll_missing', ...)`; `SteamAPI_InitFlat` non-OK → `SteamInitFailed('steam_not_running', <SteamErrMsg text>)`. Structs use Windows x64 Steam packing (8).
- `steam_callbacks.dart`: `class SteamCallbackPump { SteamCallbackPump(SteamDispatcher d, {Duration interval = const Duration(milliseconds: 50)}); Future<Uint8List> awaitCallResult(int apiCall, int expectedCallbackId, int size); Stream<Uint8List> callbacks(int callbackId); void start(); void stop(); }` where `abstract class SteamDispatcher { void runFrame(); SteamCallbackMsg? nextCallback(); Uint8List? apiCallResult(int apiCall, int callbackId, int size); void freeLastCallback(); }` — FFI implements `SteamDispatcher` with `SteamAPI_ManualDispatch_*`; `SteamAPICallCompleted_t` (id 703) completes the matching `awaitCallResult`. Call results needed: `LeaderboardFindResult_t` (1104), `LeaderboardScoresDownloaded_t` (1105), `LeaderboardScoreUploaded_t` (1106); callbacks: `AvatarImageLoaded_t` (334), `GetTicketForWebApiResponse_t` (168), `UserAchievementIconFetched_t` (1109). Verify IDs and layouts in the SDK headers.
- Pump runs only between `init()` and `shutdown()`; a call result not completed in 15 s fails with `request_failed`.

- [ ] **Step 1: Write the failing tests** with a `FakeDispatcher`: `call result completes the matching future`, `unmatched call results are freed`, `callbacks stream delivers by id`, `stop cancels the timer` (no further `runFrame`), `call result times out with request_failed`.
- [ ] **Step 2: Run** — Expected: FAIL.
- [ ] **Step 3: Implement** `steam_api.dart`, `steam_callbacks.dart`, `FfiSteamApi`, and the fake (`FakeSteamApi` with in-memory achievements/stats/leaderboards/files/friends and a configurable `initResult`).
- [ ] **Step 4: Run** `flutter test && flutter analyze` — Expected: PASS. (FFI code is compiled by analysis here and exercised on Windows in Tasks 10 and 12.)
- [ ] **Step 5: Commit** `feat(windows): Steam FFI layer and callback pump`

---

### Task 8: Steam service

**Files:**
- Modify: `games_services_windows/lib/src/steam/steam_service.dart` (replace stub)
- Create: `games_services_windows/lib/src/png.dart` (`Uint8List encodePng(SteamImage image)` — RGBA8, zlib from `dart:io`)
- Test: `games_services_windows/test/steam/steam_service_test.dart`, `.../steam_saves_test.dart`, `test/png_test.dart`

**Interfaces:**
- Consumes: `SteamApi` + `FakeSteamApi` (Task 7), `WindowsService` (Task 2).
- Produces: `class SteamService extends WindowsService { SteamService({required SteamApi api}); }`.
- Mapping:
  - `signIn` → `api.init()`; failure → `PlatformException(code)`; success → `PlayerData(playerID: steamId, displayName: personaName, iconImage: base64(encodePng(largeAvatar)) unless ignoreImages)`; emits on `player`. Before a successful `signIn`, every other call → `not_signed_in`. `dispose` → `api.shutdown()` once.
  - Achievements: `unlock` → `setAchievement` + `storeStats` (unknown name → `not_found`). `increment` → stat named the achievement ID: `getStatInt` + steps → `setStatInt` → `storeStats` (stat missing → `not_found`). `setSteps` → `setStatInt(steps)` + `storeStats`. `loadAchievements` → for each index: `id`, `name`/`description` from attributes, `unlocked`, `totalSteps: 1`, `completedSteps: unlocked ? 1 : 0`, icons as base64 PNG unless `ignoreImages`. `resetAchievements` → `resetAllStats(achievementsToo: true)`. `showAchievements` → `openOverlay('Achievements')`.
  - Leaderboards: `findLeaderboard(id)` (null → `not_found`; cache handles). `submitScore` → value outside int32 → `ArgumentError`; `uploadScore`. `loadLeaderboardScores` → request global / aroundUser (`playerCentered`, range `-maxResults ~/ 2 .. maxResults ~/ 2`) / friends; rows → `LeaderboardScoreData` JSON with `scoreHolder` from `friendPersonaName`, `displayScore = score.toString()`, `timestampMillis: 0`. `getPlayerScore`/`getPlayerScoreObject` → aroundUser `0..0`. `loadPreviousOccurrence` and `showLeaderboards` → `not_supported`.
  - Saved games: data in `<name>.save`, cover in `<name>.cover.png`, metadata index `games_services_saves.json` (`{name: {description, playedTimeMillis, modificationDate, deviceName}}`). `getSavedGames` → array of `SavedGame.toJson()`; cover base64 only when `!ignoreImages`. `loadGame` missing → `not_found`. `deleteGame` removes all three entries. Same name rules as Task 6. `showSavedGames` → `not_supported`.
  - Friends: `loadFriends` → `friendIds` (first `pageSize`) → `PlayerData` JSON (avatars skipped). `friendsAccess` → `granted`. `showFriendsList` → `openOverlay('Friends')`. `viewPlayerProfile(playerID)` → `openOverlayToUser('steamid', playerID)`.
  - `getAuthCode(clientID)` → `webApiTicket(clientID)`.

- [ ] **Step 1: Write the failing tests** against `FakeSteamApi`: `signIn reports init failure` (code `steam_dll_missing` and `steam_not_running`), `calls before signIn throw not_signed_in`, `signIn emits player`, `unlock stores stats`, `unlock unknown throws not_found`, `increment adds to stat`, `loadAchievements returns AchievementItemData json`, `submitScore out of int32 throws`, `empty leaderboard id throws`, `missing leaderboard throws not_found`, `loadLeaderboardScores maps entries`, `playerCentered uses aroundUser`, `save load delete round trip`, `rejects unsafe save names`, `getSavedGames ignoreImages has no cover`, `viewPlayerProfile opens overlay to user`, `dispose shuts down once`; `png_test`: `encodes a 2x1 image with valid signature and IHDR`.
- [ ] **Step 2: Run** — Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `flutter test && flutter analyze` — Expected: PASS.
- [ ] **Step 5: Commit** `feat(windows): Steam service`

---

### Task 9: Example app on Windows

**Files:**
- Create: `games_services/example/windows/` (`cd games_services/example && flutter create --platforms=windows --org com.abedalkareem .`; keep only the new `windows/` folder plus any `.metadata` update)
- Modify: `games_services/example/windows/CMakeLists.txt` — after the install rules: if `${CMAKE_CURRENT_SOURCE_DIR}/steam/steam_api64.dll` exists, install it and `steam_appid.txt` next to the exe.
- Create: `games_services/example/windows/steam/README.md` (put `steam_api64.dll` here from your Steamworks SDK), `games_services/example/windows/steam/steam_appid.txt` (`480`); add `steam_api64.dll` to `games_services/example/windows/.gitignore`.
- Create: `games_services/example/lib/windows_setup.dart` — `Future<void> setUpWindowsService()` reading `String.fromEnvironment('GS_WINDOWS_SERVICE', defaultValue: 'steam')`, `PLAYFAB_TITLE_ID`, `PLAYFAB_CUSTOM_ID`; for PlayFab it calls `/Client/LoginWithCustomID` itself (example-only helper, `CreateAccount: true`) and passes the ticket to `usePlayFab`.
- Modify: `games_services/example/lib/main.dart` — call `setUpWindowsService()` before `runApp` when `Platform.isWindows`; pass `windowsID` / `windowsLeaderboardID` in the example's achievement/score objects (Spacewar's `ACH_WIN_ONE_GAME`, leaderboard `Feet Traveled`).
- Modify: `games_services/example/pubspec.yaml` — add `games_services_windows` and `http` (example only).

- [ ] **Step 1: Run** `cd games_services/example && flutter pub get && flutter analyze` — Expected: no issues.
- [ ] **Step 2: Check the guard** — `git ls-files | grep -i steam_api64` prints nothing.
- [ ] **Step 3: Commit** `feat(example): run on Windows with Steam or PlayFab`

---

### Task 10: CI on Windows

**Files:**
- Create: `.github/workflows/windows.yaml`

- [ ] **Step 1: Write the workflow** — on `pull_request` and `workflow_dispatch`; `runs-on: windows-latest`; `subosito/flutter-action@v2` with `flutter-version: 3.50.2`; steps: `flutter test` in `games_services_platform_interface`, `games_services_windows`, `games_services`; `flutter analyze` in `games_services_windows`; `flutter build windows --debug` in `games_services/example`.
- [ ] **Step 2: Validate syntax** — `ruby -ryaml -e 'YAML.load_file(".github/workflows/windows.yaml")'` exits 0.
- [ ] **Step 3: Commit** `ci: build and test on Windows`

(It first runs when the owner pushes the branch; failures there come back to this plan.)

---

### Task 11: Docs, skill, changelogs

**Files:**
- Create: `docs/windows.md` — choosing a service (code from the spec); Steam setup (SDK version from Task 7, copy `steam_api64.dll` next to the exe with the CMake snippet from Task 9, `steam_appid.txt` for dev, achievements/stats/leaderboards created in Steamworks, stat-per-achievement convention for `increment`); PlayFab setup (title, Leaderboards v2: create a statistic and a linked leaderboard with the same name, `achievements` title-data JSON schema, note that user-data progress is client-writable); the error codes table; per-method support table for both services.
- Modify: `README.md` (root) and `games_services/README.md` — Windows in the platform table, link to `docs/windows.md`.
- Modify: `games_services/skills/games-services-integration/SKILL.md` and `references/api.md` — Windows setup and `windowsID` / `windowsLeaderboardID`.
- Modify: `games_services/CHANGELOG.md` (5.5.0: Windows support via `games_services_windows`); `games_services_windows/CHANGELOG.md` (5.5.0 initial, credit RealMeeseeks / #230).

- [ ] **Step 1: Lint the skill** — `dart pub global run skills_lint --skills-directory skills/ --published-skill-name --check-relative-paths --pub-archive-includes-skill` in `games_services/` (activate with `dart pub global activate skills_lint` using the 3.50 SDK's `dart`). Expected: clean.
- [ ] **Step 2: Dry-run publish all three** — `flutter pub publish --dry-run` in each package. Expected: no errors (warnings about path overrides are acceptable only if they're the known override files kept out by `.pubignore`).
- [ ] **Step 3: Commit** `docs: Windows support`

---

### Task 12: Owner's Windows checklist and final review

**Files:**
- Create: `docs/superpowers/plans/2026-12-14-windows-manual-test.md` — numbered steps for the owner's PC: install Flutter 3.50.2, clone branch, put `steam_api64.dll` in `games_services/example/windows/steam/`, Steam running and logged in, `flutter run -d windows` → sign in shows Steam name/avatar, unlock `ACH_WIN_ONE_GAME`, overlay opens, submit/load `Feet Traveled`, save/load/delete a game, reset achievements; then PlayFab: create title, statistic + linked leaderboard, `achievements` title data, run with `--dart-define=GS_WINDOWS_SERVICE=playfab --dart-define=PLAYFAB_TITLE_ID=...`, repeat. Each step lists the expected result.

- [ ] **Step 1: Run everything** — `flutter test` in all three packages and `flutter analyze` in all three plus example. Expected: all pass.
- [ ] **Step 2: Commit** `docs: Windows manual test checklist`
- [ ] **Step 3: Whole-branch review** (per the execution skill) against the spec and Global Constraints.

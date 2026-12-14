# Windows manual test checklist

You need a Windows PC with Steam installed. About 45 minutes. Do part A (Steam) first, then part B (PlayFab).

Important: the example app has no result screen. Every button prints its result (or its error) to the `flutter run` console. Keep that console visible, and read each "Expected" line there. Only the player name and avatar show in the window.

## Part 0: Get the code and tools onto the PC

1. On the Mac, push the branch: `git push -u origin feature/windows-support` (from `games_services`). It is local only until you do this.
2. On the PC, clone the repo and check out the branch:
   ```
   git clone <repo url> games_services
   cd games_services
   git checkout feature/windows-support
   ```
   Expected: `git branch --show-current` prints `feature/windows-support`.
3. Install Flutter 3.50.2 (Windows) and put its `bin` folder on PATH. Install Visual Studio with the "Desktop development with C++" workload.
   Expected: `flutter --version` shows 3.50.2, and `flutter doctor` shows no red item for Windows or Visual Studio.
4. Get `steam_api64.dll` from the Steamworks SDK, version 1.65 or newer, at `redistributable_bin\win64\steam_api64.dll`. Copy it to `games_services\example\windows\steam\`.
   Expected: the folder holds `README.md`, `steam_appid.txt` (contains `480`) and `steam_api64.dll`. `git status` does NOT list the dll (it is git-ignored). Never commit it.
5. Start the Steam client and sign in to your account. Leave it running. (App 480 is Valve's Spacewar test app: Steam does not need you to own it, `steam_appid.txt` tells it to use 480.)
   Expected: you see your library in Steam, not a login screen.
6. In `games_services\example`, get dependencies:
   ```
   cd games_services\example
   flutter pub get
   ```
   Expected: ends with "Got dependencies" and no error.

## Part A: Steam

7. Run the example, still in `games_services\example`:
   ```
   flutter run -d windows
   ```
   Expected: the build finishes (the first build takes a few minutes) and a window "Games Services plugin example" opens with the logo and a **Sign In** button. No red text above the logo. A pubspec or CMake error here means stop and send it (see the end).
8. Click **Sign In**.
   Expected: the button is replaced by your Steam avatar (or a circle with your first letter if no avatar loads), and the text `playerID: <your 17 digit SteamID>` and `displayName: <your Steam name>`. The console prints the signed in player. The buttons (Show Achievements, Submit Score and so on) appear. The name comes from the plugin's player stream (the same stream `GameAuth.isSignedIn` and `Player.getPlayerName` use), so also confirm nothing hangs: the window must not stay on the Sign In button or a spinner.
   If it fails: `steam_dll_missing` means the dll is missing or older than SDK 1.65 (re-do step 4, then `flutter clean` and run again). `steam_not_running` means Steam is not running or not signed in.
9. Click **Unlock Achievement** (unlocks `ACH_WIN_ONE_GAME`).
   Expected: console prints `true`. Steam may show the "achievement unlocked" popup in the corner.
10. Click **Load Achievement**.
    Expected: the console prints a list of Spacewar achievements. `ACH_WIN_ONE_GAME` shows as completed (`completedSteps` 1, `totalSteps` 1) and the others as not completed.
11. Click **Show Achievements**.
    Expected: the Steam overlay opens on the achievements page. (If nothing opens, the overlay may be off: Steam > Settings > In Game > "Enable the Steam Overlay while in-game". Also note that overlays over a Flutter window can be flaky, so tell me what you see.)
12. Click **Increment Achievement (Android, Windows)**. On Windows it writes the Steam stat `NumGames` by 50.
    Expected: console prints `true`. If you get `not_found`, the stat name is wrong for Spacewar, see step 21.
13. Click **Submit Score** (submits 5 to the leaderboard `Feet Traveled`).
    Expected: console prints `true`.
14. Click **Load Leaderboard Scores** (global, up to 10 rows).
    Expected: the console prints a list with your entry (score 5 or your better previous score, with your name and a rank). Steam rows have `timestampMillis` 0 (known).
15. Click **Get player score**, then **Load Player Centered Scores**.
    Expected: both print your score (5 or better). Rank is 1 or higher.
16. Click **Show Leaderboards**, then **Load Previous Occurrence (iOS only)**.
    Expected: each prints an error `not_supported`. Steam has no leaderboard screen and no previous occurrence. This is correct behaviour, not a bug.
17. Click **Save game**, then **Get saved games**.
    Expected: Save game prints `true`. Get saved games prints a list with one save named `slot1`, description `Level 96, sword equipped`, played time 42 minutes, with a cover image. (Steam Cloud must be allowed for the app. Spacewar normally allows it.)
18. Click **Load game**.
    Expected: console prints `Player progress 96` and `Player weapon sword`.
19. Click **Delete saved game**, then **Get saved games**.
    Expected: Delete prints `true`. Get saved games prints an empty list `[]`. Click **Load game** again: it prints nothing (null) or `not_found`, not the old data.
20. Click **Reset Achievement**, then **Load Achievement**.
    Expected: Reset prints `true`. Load Achievement shows every achievement as not completed again. Note this also resets your Spacewar stats (`NumGames` goes back to 0).
21. Unconfirmed IDs check. Two Spacewar IDs were taken from memory and are not yet confirmed against Valve's source: the leaderboard `Feet Traveled` and the stat `NumGames`. Check them:
    - Steps 13 and 14 already use `Feet Traveled`. If they print `not_found`, the leaderboard name is wrong.
    - Step 12 uses `NumGames`. If it prints `not_found`, the stat name is wrong.
    - To find the real names: Spacewar's stats and leaderboards are in Valve's Steamworks SDK sample `Spacewar` (`SpaceWar\Stats.cpp`, `SpaceWar\Leaderboards.cpp`), or see Steamworks partner site > app 480 > Stats / Leaderboards.
    - Report the real names. Do not guess: I will change `main.dart` and `windows\steam\README.md`.
22. Friends check. The example has no friends button, so there is nothing to click. Skip. (Known limit: avatars of non-friends may come back empty, which is expected.)
23. Close the app (close the window or press `q` in the console).

Known limits for part A, not failures: Steam has no leaderboard screen (`not_supported`), no previous occurrence, leaderboard rows have time 0, and avatars of players who are not your friends may be empty.

## Part B: PlayFab

### Set up the title (once)

24. Go to https://developer.playfab.com and sign in (free account). Create a new studio if asked, then **New title**. Name it anything.
    Expected: the title opens in Game Manager. Copy its **Title ID** (shown at the top of the title, also in Settings > API Features). It looks like `ABCD1`.
25. Create the statistic. Game Manager > Progression > Statistics (Leaderboards v2): create a statistic named exactly `Feet Traveled` and set aggregation to **Max**.
    Expected: the statistic appears in the list. If PlayFab rejects the space in the name, tell me: I will change the example to a name without a space.
26. Create the linked leaderboard. Progression > Leaderboards > New leaderboard: name exactly `Feet Traveled`, link it to the statistic `Feet Traveled`, no reset schedule.
    Expected: the leaderboard appears in the list.
27. Add the achievements title data. Content > Title data > New title data. Key: `achievements`. Value (the ids are the ones the example uses):
    ```json
    [
      {
        "id": "ACH_WIN_ONE_GAME",
        "name": "Win one game",
        "description": "Win a game.",
        "totalSteps": 1
      },
      {
        "id": "NumGames",
        "name": "Play 50 games",
        "description": "Play fifty games.",
        "totalSteps": 50
      }
    ]
    ```
    The second entry is only so the **Increment Achievement** button has an achievement to count on PlayFab.
    Expected: the key `achievements` is saved.

### Run with PlayFab

28. In `games_services\example` run (use your own Title ID):
    ```
    flutter run -d windows --dart-define=GS_WINDOWS_SERVICE=playfab --dart-define=PLAYFAB_TITLE_ID=ABCD1
    ```
    Optional: add `--dart-define=PLAYFAB_CUSTOM_ID=my-test-id` to use your own test account. Without it the example logs in as the custom ID `games-services-example` (created on first login).
    Expected: the window opens with a **Sign In** button and no red text. Red text "PlayFab login failed" means the Title ID is wrong or custom login is off. Send me the text. The Steam dll and Steam client are not needed for this part.
29. Click **Sign In**.
    Expected: the window shows a circle with the first letter of a name (PlayFab players have no avatar by default, an empty name shows `?`), `playerID` (the PlayFab entity ID, the same ID leaderboard rows carry) and `displayName`. The player name must show and nothing may hang (the window must not stay on the Sign In button). A new account may have a null or empty display name: send me what you see.
30. Click **Unlock Achievement**, then **Load Achievement**.
    Expected: Unlock prints `true`. Load prints the two achievements from step 27: `ACH_WIN_ONE_GAME` completed (1 of 1), `NumGames` 0 of 50.
31. Click **Increment Achievement (Android, Windows)**.
    Expected: prints `true`. **Load Achievement** now shows `NumGames` 50 of 50 (increment of 50, clamped to the total).
32. Click **Submit Score**, then **Load Leaderboard Scores**.
    Expected: Submit prints `true`. Load prints a list with your entry: score 5, rank 1 (PlayFab ranks start at 0 or 1, tell me which you see). The leaderboard may take a few seconds to show a new score: retry once after 10 seconds before reporting.
33. Click **Get player score** and **Load Player Centered Scores**.
    Expected: both print your score, 5.
34. Click **Load Previous Occurrence (iOS only)**.
    Expected: prints `No previous occurrence found` (the leaderboard has no reset schedule). An error here is a bug, send it.
35. Click **Show Achievements** and **Show Leaderboards**.
    Expected: each prints an error `not_supported`. PlayFab has no built-in screens. This is correct.
36. Click **Save game**, **Get saved games**, **Load game**.
    Expected: Save prints `true`. Get saved games prints one save `slot1` with description and played time (42 minutes). Load game prints `Player progress 96` and `Player weapon sword`.
37. Click **Delete saved game**, then **Get saved games**.
    Expected: Delete prints `true`, then an empty list.
37a. Click **Save 10 games** (saves `slot1` to `slot10`, each with a description), then **Get saved games**.
    Expected: Save 10 games prints `Saved 10 games`, and Get saved games lists all 10 saves with their descriptions. This checks the saved games index (stored as an entity file) holds ten saves. Report any missing entry or error.
38. Click **Reset Achievement**, then **Load Achievement**.
    Expected: Reset prints `true`. Both achievements show 0 progress.
39. Close the app.

Switching services in one run (Steam, then PlayFab, then Steam again) is not covered: the example picks one service at start-up from `GS_WINDOWS_SERVICE`, so it cannot switch. Re-initialising Steam in the same process after a switch is therefore unverified. If you build an app that switches, report if `signIn` fails after switching back to Steam.

## If something fails, send me

For each failure, send:
- The step number.
- The exact error code shown in the console (for example `not_found`, `steam_dll_missing`, `request_failed`). Codes are in `docs/windows.md`, "Error codes".
- The full `flutter run` console output from the start of that run (copy it into a text file).
- Which part you were in (Steam or PlayFab), and for PlayFab the command line without your Title ID if you prefer.
- For build failures (step 7 or 28): the full output of `flutter run -v -d windows` and the output of `flutter doctor -v`.

Do not send `steam_api64.dll`, or any Steamworks file.

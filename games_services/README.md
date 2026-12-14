<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/Abedalkareem/games_services/develop/logo-dark.png">
    <img src="https://raw.githubusercontent.com/Abedalkareem/games_services/develop/logo.png" width="260" alt="games_services logo">
  </picture>
</p>

<p align="center">
  <b>Game Center and Google Play Games Services for Flutter, with one Dart API.</b><br>
  Sign-in, achievements, leaderboards, cloud saves and friends on Android, iOS and macOS, plus Steam and PlayFab on Windows.
</p>

<p align="center">
  <a href="https://pub.dev/packages/games_services"><img src="https://img.shields.io/pub/v/games_services.svg" alt="pub version"></a>
  <a href="https://pub.dev/packages/games_services/score"><img src="https://img.shields.io/pub/likes/games_services" alt="pub likes"></a>
  <a href="https://pub.dev/packages/games_services/score"><img src="https://img.shields.io/pub/points/games_services" alt="pub points"></a>
  <a href="https://pub.dev/packages/games_services"><img src="https://img.shields.io/pub/dm/games_services" alt="downloads"></a>
  <img src="https://img.shields.io/badge/platform-android%20%7C%20ios%20%7C%20macos%20%7C%20windows-blue" alt="platforms">
  <a href="https://github.com/Abedalkareem/games_services/blob/develop/games_services/LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license"></a>
</p>

<p align="center">
  <a href="https://t.me/+NvUXzshmIg44N2M0"><img src="https://img.shields.io/badge/chat-telegram-0088cc" alt="Telegram"></a>
  <a href="https://www.youtube.com/@AkDebuging"><img src="https://img.shields.io/badge/subscribe-youtube-c4302b" alt="YouTube"></a>
  <a href="https://x.com/akdebuging"><img src="https://img.shields.io/badge/follow-x-000000" alt="X"></a>
  <a href="https://www.buymeacoffee.com/akdebuging"><img src="https://img.shields.io/badge/buy%20me%20a-coffee-orange" alt="Buy me a coffee"></a>
</p>

## Features

| Feature | Android | iOS | macOS | Windows |
|---|:---:|:---:|:---:|:---:|
| Sign-in and player stream | ✅ | ✅ | ✅ | ✅ |
| Player info (ID, name, avatar) | ✅ | ✅ | ✅ | ✅ |
| Show, load and unlock achievements | ✅ | ✅ | ✅ | ✅ |
| Incremental achievements (increment, set steps) | ✅ | | | ✅ |
| Reset achievements | | ✅ | ✅ | ✅ |
| Show leaderboards, load scores, submit scores | ✅ | ✅ | ✅ | load and submit |
| Player score and rank | ✅ | ✅ | ✅ | ✅ |
| Previous score occurrence | | ✅ | ✅ | PlayFab |
| Cloud saved games (save, load, list, delete) | ✅ | ✅ | ✅ | ✅ |
| Saved game picker, cover image and metadata | ✅ | | | no picker |
| Friends list and player profiles | ✅ | ✅ | ✅ | ✅ |
| Friends list UI and friend requests | | ✅ | ✅ | Steam overlay |
| Player search | ✅ | | | |
| Game Center access point | | ✅ | ✅ | |
| Server auth code (for Firebase or your backend) | ✅ | | | Steam |
| Identity verification signature | | ✅ | ✅ | |

Requires iOS 14.0+ and macOS 11.0+. On Windows you choose [Steam or PlayFab](https://github.com/Abedalkareem/games_services/blob/develop/docs/windows.md) in code; the Windows column shows what at least one of them supports. Some features need newer versions; the [docs](#documentation) list them.

## Installing

```console
flutter pub add games_services
```

Then set up Game Center and Play Games Services for your game: see [Setup](https://github.com/Abedalkareem/games_services/blob/develop/docs/auth.md#setup).

## Quick start

```dart
import 'package:games_services/games_services.dart';

// Sign in once, when the game starts.
await GameAuth.signIn();

// Submit a score.
await Leaderboards.submitScore(
  score: Score(
    androidLeaderboardID: 'android_leaderboard_id',
    iOSLeaderboardID: 'ios_leaderboard_id',
    value: 100,
  ),
);

// Unlock an achievement.
await Achievements.unlock(
  achievement: Achievement(androidID: 'android_id', iOSID: 'ios_id'),
);

// Show the platform's leaderboards screen.
await Leaderboards.showLeaderboards();
```

On Windows, pick Steam or PlayFab once at startup and pass the Windows IDs (`windowsID`, `windowsLeaderboardID`) next to the others. See the [Windows guide](https://github.com/Abedalkareem/games_services/blob/develop/docs/windows.md).

## Documentation

| Page | What it covers |
|---|---|
| [Authentication](https://github.com/Abedalkareem/games_services/blob/develop/docs/auth.md) | Setup, sign-in, auth state, server auth codes, identity verification |
| [Leaderboards and achievements](https://github.com/Abedalkareem/games_services/blob/develop/docs/leaderboard_and_achievements.md) | Showing, loading, unlocking and submitting, error codes, private profiles |
| [Player](https://github.com/Abedalkareem/games_services/blob/develop/docs/player.md) | Player ID, name, avatar, score, restrictions, access point |
| [Save and load games](https://github.com/Abedalkareem/games_services/blob/develop/docs/save_load_game.md) | Cloud saves, cover images, the saved game picker |
| [Friends](https://github.com/Abedalkareem/games_services/blob/develop/docs/friends.md) | Friends list, profiles, friend requests, player search |
| [Windows](https://github.com/Abedalkareem/games_services/blob/develop/docs/windows.md) | Steam and PlayFab setup, method support, error codes |

There is also a [written tutorial](https://lp3.medium.com/add-game-center-play-games-features-to-your-flutter-game-621858698dcb) and a full [example app](https://github.com/Abedalkareem/games_services/tree/develop/games_services/example).

## Using an AI coding agent?

games_services comes with an [agent skill](https://dart.dev/tools/pub/package-skills) that teaches coding agents (Claude Code, Cursor, Copilot, Codex, Gemini and others) how to set up and use the plugin: native setup, sign-in, platform-only calls and error codes. From version 5.4.1, install it by running this in your app's folder:

```console
dart run skills@ get -p games_services --all
```

If the tool can't tell which agent you use, add `--agent` with one of `claude`, `cursor`, `copilot`, `codex`, `cline`, `antigravity`, `opencode` or `generic`.

## Screenshots

| iOS | Android | macOS |
|:---:|:---:|:---:|
| <img src="https://raw.githubusercontent.com/Abedalkareem/games_services/develop/screenshots/screenshot2.png" width="180" alt="iOS achievements"> | <img src="https://raw.githubusercontent.com/Abedalkareem/games_services/develop/screenshots/screenshot5.png" width="180" alt="Android achievements"> | <img src="https://raw.githubusercontent.com/Abedalkareem/games_services/develop/screenshots/screenshot7.png" width="300" alt="macOS achievements"> |
| <img src="https://raw.githubusercontent.com/Abedalkareem/games_services/develop/screenshots/screenshot3.png" width="180" alt="iOS leaderboard"> | <img src="https://raw.githubusercontent.com/Abedalkareem/games_services/develop/screenshots/screenshot4.png" width="180" alt="Android leaderboard"> | <img src="https://raw.githubusercontent.com/Abedalkareem/games_services/develop/screenshots/screenshot8.png" width="300" alt="macOS leaderboard"> |

## Games using games_services

- **Nonogram Colors** by [@tommybuonomo](https://github.com/tommybuonomo): [Android](https://play.google.com/store/apps/details?id=com.tbuonomo.nonogramcolordot)
- **Ripple Effect Puzzle** by [@tommybuonomo](https://github.com/tommybuonomo): [Android](https://play.google.com/store/apps/details?id=com.tbuonomo.rippleeffectpuzzle)
- **Lights: A Memory Game** by [@theLee3](https://github.com/theLee3): [Android](https://play.google.com/store/apps/details?id=us.leephillips.lights), [iOS](https://apps.apple.com/us/app/lights-a-memory-game/id1580230611)
- **TTG - Through The Galaxies** by [@imaNNeo](https://github.com/imaNNeo): [Android](https://play.google.com/store/apps/details?id=dev.app2pack.ttg), [iOS](https://apps.apple.com/app/ttg-through-the-galaxy/id6444870791)

Using games_services in your game? Open a pull request to add it here.

## Contributors

Thanks to everyone who made this plugin possible.

<a href="https://github.com/Abedalkareem/games_services/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=Abedalkareem/games_services" alt="Contributors">
</a>

## Support

If games_services helps your game, you can support it by:

- Starring the repo
- Sharing it with other Flutter game developers
- Checking out [my apps](https://apps.apple.com/us/developer/id928910207)
- [Buying me a coffee](https://www.buymeacoffee.com/akdebuging)

Follow me on [X](https://x.com/akdebuging), [YouTube](https://www.youtube.com/@akdebuging), [Instagram](https://instagram.com/abedalkareemomreyh/) and [Facebook](https://www.facebook.com/Abedalkareem.Omreyh/).

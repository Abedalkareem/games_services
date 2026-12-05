# Player

All of these require a signed-in player. The getters that read the current player throw a `PlatformException` with the code `not_authenticated` if no player is signed in.

## Player ID

Get the current player's ID. On iOS/macOS this ID is unique to your game, not shared across other games.

```dart
final playerID = await Player.getPlayerID();
```

## Player name

Get the current player's name. This returns the player's alias on iOS/macOS.

```dart
final playerName = await Player.getPlayerName();
```

## Player icon image

Get the player's icon image as a base64 encoded string.

```dart
// icon-size image (null if you signed in with `ignoreImages: true`)
final base64iconImage = await Player.getPlayerIconImage();

// hi-res image
final base64hiResImage = await Player.getPlayerHiResImage();
```

## Player score

Get the current player's score for a specific leaderboard.

```dart
final playerScore = await Player.getPlayerScore(
  iOSLeaderboardID: 'ios_leaderboard_id',
  androidLeaderboardID: 'android_leaderboard_id',
);
```

To get the full score entry (rank, display score, timestamp), use `Leaderboards.getPlayerScoreObject`. See [Leaderboard and achievements](leaderboard_and_achievements.md#get-the-players-score-entry).

## Player restrictions (iOS/macOS)

Check Game Center restrictions for the current player. These are always `false` on Android.

```dart
final isUnderage = await Player.isUnderage;
final isMultiplayerRestricted = await Player.isMultiplayerGamingRestricted;
final isCommunicationRestricted =
    await Player.isPersonalizedCommunicationRestricted;
```

## View the player's profile

Show the platform profile UI for the signed-in player. Supported on Android, iOS 18.0+ and macOS 15.0+.

```dart
await Player.viewProfile();
```

## Show AccessPoint (iOS/macOS only)

Show the Game Center Access Point for the current player.

```dart
await Player.showAccessPoint(AccessPointLocation.topLeading);
```

This feature is available on iOS and macOS, not on Android.
`AccessPointLocation` specifies the corner of the screen to display the access point: `topLeading`, `topTrailing`, `bottomLeading` or `bottomTrailing`. If you pass `topLeading` the access point will be shown on the top left corner in case of LTR layout.

## Hide AccessPoint (iOS/macOS only)

Hide the Game Center Access Point.

```dart
await Player.hideAccessPoint();
```

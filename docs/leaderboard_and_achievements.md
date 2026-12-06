# Leaderboard and achievements

## Show achievements

Display the device's default achievements screen.

```dart
Achievements.showAchievements();
```  

## Load achievements

Get achievements as a list. Use this to build a custom UI.

```dart
final result = await Achievements.loadAchievements();
```

**Optional Parameters:**

- `forceRefresh` (default: `false`): Forces a refresh from the server instead of using cached data.
- `ignoreImages` (default: `false`): When set to `true`, skips loading achievement images for better performance.

**Example with parameters:**

```dart
final result = await Achievements.loadAchievements(
  forceRefresh: true,
  ignoreImages: true, // Skip image loading for better performance
);
```

## Unlock achievement

Unlock an `Achievement`.
The `Achievement` takes these parameters:

- `androidID` the achievement id for Google Play Games.
- `iOSID` the achievement id for Game Center.
- `percentComplete` (iOS/macOS, default: `100`) the completion percentage of the achievement.
- `showsCompletionBanner` (iOS/macOS, default: `true`) whether Game Center shows a banner when the achievement is completed.
- `steps` the achievement steps for Google Play Games (as seen in the next sections).

```dart
Achievements.unlock(achievement: Achievement(
  androidID: 'android_id',
  iOSID: 'ios_id',
  percentComplete: 100,
));
```  

## Reset achievements (iOS/macOS only)

Reset all of the player's achievement progress in Game Center. Not available on Android.

```dart
await Achievements.resetAchievements();
```

## Increment (Android Only)

Increment the steps for a Google Play Games achievement.

```dart
final result = await Achievements.increment(
  achievement: Achievement(androidID: 'android_id', steps: 50),
);
```

## Set steps (Android only)

Set an incremental achievement to at least an absolute number of completed
steps. Existing progress is never reduced, and the step count must be greater
than zero.

```dart
final result = await Achievements.setSteps(
  achievement: Achievement(androidID: 'android_id', steps: 50),
);
print(result);
```

## Show leaderboards

Display the device's default leaderboards screen. If a leaderboard ID is provided, it will display the specific leaderboard, otherwise it will show the list of all leaderboards.

```dart
Leaderboards.showLeaderboards(
  iOSLeaderboardID: 'ios_leaderboard_id',
  androidLeaderboardID: 'android_leaderboard_id',
);
```

**Optional Parameters:**

- `timeScope` (default: `TimeScope.allTime`): `TimeScope.today`, `TimeScope.week` or `TimeScope.allTime`.
- `playerScope` (default: `PlayerScope.global`): `PlayerScope.global` or `PlayerScope.friendsOnly`.

## Load leaderboard scores

Get leaderboard scores as a list. Use this to build a custom UI.

```dart
final result = await Leaderboards.loadLeaderboardScores(
  iOSLeaderboardID: "ios_leaderboard_id",
  androidLeaderboardID: "android_leaderboard_id",
  // Returns a list centered around the player's rank on the leaderboard.
  // Defaults to false
  playerCentered: false,
  scope: PlayerScope.global,
  timeScope: TimeScope.allTime,
  maxResults: 10,
);
```

**Optional Parameters:**

- `forceRefresh` (default: `false`): Forces a refresh from the server instead of using cached data (Android only).
- `ignoreImages` (default: `false`): When set to `true`, skips loading each entry's player image, so `scoreHolder.iconImage` is `null`. The images are loaded one entry at a time before the call returns, so skipping them makes larger pages much faster. Useful when your UI draws its own avatars.

**Example with parameters:**

``` dart
final result = await Leaderboards.loadLeaderboardScores(
        iOSLeaderboardID: "ios_leaderboard_id",
        androidLeaderboardID: "android_leaderboard_id",
        scope: PlayerScope.global,
        timeScope: TimeScope.allTime,
        maxResults: 25,
        ignoreImages: true); // Skip image loading for better performance
```

Loading scores throws a `PlatformException` when the native service cannot
complete the request. Compare `error.code` with
`LeaderboardScoresErrorCode.notAuthenticated`,
`LeaderboardScoresErrorCode.friendsListAccessDenied` (Android),
`LeaderboardScoresErrorCode.operationCanceled` (GameKit), or
`LeaderboardScoresErrorCode.failedToLoad` instead of matching localized error
messages.

## Get the player's score entry

Get the current player's entry on a leaderboard as a `LeaderboardScoreData` (rank, display score, raw score, timestamp and player). Returns `null` if the player has no score on that leaderboard.

```dart
final entry = await Leaderboards.getPlayerScoreObject(
  iOSLeaderboardID: 'ios_leaderboard_id',
  androidLeaderboardID: 'android_leaderboard_id',
  scope: PlayerScope.global,
  timeScope: TimeScope.allTime,
);
print('Rank ${entry?.rank}: ${entry?.displayScore}');
```

## Load previous occurrence (iOS/macOS only)

Supported on iOS 14.0+ and macOS 11.0+. Load the previous occurrence of the player's score from a leaderboard. This returns the score data that precedes the player's current best score, which is useful for tracking score progression over time.

```dart
final previousScore = await Leaderboards.loadPreviousOccurrence(
  iOSLeaderboardID: 'ios_leaderboard_id',
  timeScope: TimeScope.allTime
);

if (previousScore != null) {
  print('Previous score: ${previousScore.rawScore}');
  final timestamp = DateTime.fromMillisecondsSinceEpoch(
    previousScore.timestampMillis,
  );
  print('Achieved on: $timestamp');
}
```

## Submit score

Submit a `Score` to specific leaderboard.
The `Score` class takes these parameters:

- `androidLeaderboardID`: the leaderboard ID for Google Play Games.
- `iOSLeaderboardID` the leaderboard ID for Game Center.
- `value` the score.
- `token` (optional) extra data saved with the score and returned as `LeaderboardScoreData.token`. On Google Play Games it is the score tag (up to 64 URL-safe characters). On Game Center it is the score context and must be a whole number, such as `"42"`.

```dart
Leaderboards.submitScore(score: Score(
  androidLeaderboardID: 'android_leaderboard_id',
  iOSLeaderboardID: 'ios_leaderboard_id',
  value: 5,
));
```

## Handling private profiles (Android only)

On Google Play Games, a player's profile may be marked private, keeping their scores from appearing on public leaderboards. In fact, this is the default setting for new accounts. Fortunately, we can determine if this is the case and handle it appropriately.

If a `LeaderboardScoreData` for the player exists but its `rank` is `-1`, then the score is not visible on the public leaderboard. We can adjust our UI accordingly, as well as guide the player to their profile to adjust their privacy settings.

```dart
final score = await Leaderboards.getPlayerScoreObject(
  scope: PlayerScope.global,
  timeScope: TimeScope.allTime,
  androidLeaderboardID: leaderboardID,
);

if (score != null && score.rank == -1) {
  // Opens the player's Play Games profile, where they can change the setting.
  await Player.viewProfile();
}
```

# Friends

## iOS/macOS Setup

On iOS and macOS, you must provide a reason to access a player’s friends by adding the `NSGKFriendListUsageDescription` key to `Info.plist`.

There is no additional setup required for Android.

## Check for access to the player's friends list

Get the access status to the player's friends list. This can be useful for presenting a different UI if friends list access is unavailable or to delay the request to access the friends list once value is established. It is not strictly necessary to use this as the call to `loadFriends` will automatically request access to the friends list on first call or throw an error if the access has been denied.

The result is one of `FriendsAccess.granted`, `FriendsAccess.denied`, `FriendsAccess.notDetermined` or `FriendsAccess.unknown`.

Supported on Android, iOS 14.5+ and macOS 11.3+.

```dart
final FriendsAccess friendsAccess = await Friends.access;
```

## Get the player's friends list

Return a list of `PlayerData` objects representing the player's platform friends.

Supported on Android, iOS 14.5+ and macOS 11.3+.

```dart
final friends = await Friends.loadFriends();
```

**Optional Parameters (Android only):**

- `pageSize` (default: `25`): The minimum number of friends to return (or the full list if it is smaller). The list may be larger if the data is already cached.
- `forceRefresh` (default: `false`): Forces a refresh from the server instead of using cached data.

## Show the player's friends list (iOS/macOS only)

Show the platform friends list UI. Friends access is not required.

Supported on iOS 15.0+ and macOS 12.0+. Not available on Android.

```dart
await Friends.showFriendsList();
```

## Show a player's profile

Show the platform UI displaying a player's profile. Passing in the current player's ID will display their profile.

Supported on Android, iOS and macOS. On iOS/macOS, showing another player's profile needs iOS 18.0+ or macOS 15.0+; the current player's own profile works on every version.

```dart
await Friends.viewPlayerProfile(playerID: playerID);
```

To show the signed-in player's own profile, you can also use `Player.viewProfile()`.

On Android, the UI will contain a comparison of the current player's profile with the profile corresponding to the provided `playerID`. If the players are not platform friends, an option to add as a friend will be available. If in game nicknames differ from the platform `displayName`s, these can be provided to display in the profile comparison UI. If provided, the `localInGameName` will also be included in the friend request.

```dart
await Friends.viewPlayerProfile(
  playerID: playerID,
  playerInGameName: 'otherPlayersNickname',
  localInGameName: 'currentPlayersNickname',
);
```

## Send a platform friend request (iOS/macOS only)

Launch the platform friend request UI.

Supported on iOS 15.0+ and macOS 12.0+. Not available on Android.

```dart
await Friends.sendFriendRequest();
```

## Search for a platform player by name (Android only)

Launch the platform player search UI. Returns a `PlayerData` object representing the selected player or `null` if canceled.

```dart
final player = await Friends.searchForPlayer();
```

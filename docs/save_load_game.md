# Save/Load Game  

## Setup

### iOS/macOS

You must provide an iCloud container ID in your Xcode project to save game data to the player’s iCloud account:

- Open your Xcode project.
- Select Runner.
- Navigate to `Signing and Capabilities`.
- Click on the plus (`+`) icon.
- Search for iCloud.
- Now tick the `iCloud Documents`.
- Click on the plus (`+`) icon in the `Containers` section.
- Enter a name for the container.

### Android

Enable saved games support for your game in the Google Play Console:

- In the Google Play Console, open the game you want to turn on Saved Games for and navigate to Play Games Services - Configuration page (Grow > Play Games Services > Setup and management > Configuration) and select Edit properties.  
- Turn the `Saved Games` option to `ON`.  
- Click `Save`.

## Save game

Save a game with `data` and a unique `name`.

```dart
final data = "55";
final result = await SaveGame.saveGame(data: data, name: "slot1");
```

The data is a `String` but you can pass a json string to save more complex data.  

```dart
final data = jsonEncode(GameData(96, "sword").toJson());
final result = await SaveGame.saveGame(data: data, name: "slot1");
```

*The `name` must be between 1 and 100 non-URL-reserved characters (a-z, A-Z, 0-9, or the symbols "-", ".", "_", or "~").*  

### Saving a cover image (and other metadata)

On Android (Google Play Games Services) you can attach a cover image, a
description, and the total played time to a saved game. Providing a cover image
is required to pass Google's [Play Games Services quality checklist](https://developer.android.com/games/pgs/quality#saved-games) (item 6.1).

```dart
// `coverImage` is the raw bytes of an image, e.g. a PNG or JPEG.
final Uint8List coverImage =
    (await rootBundle.load("assets/cover.png")).buffer.asUint8List();

final result = await SaveGame.saveGame(
  data: data,
  name: "slot1",
  coverImage: coverImage,
  description: "Level 96, sword equipped",
  playedTime: const Duration(minutes: 42),
);
```

All three parameters are optional, so existing calls keep working unchanged.
They are ignored on iOS/macOS (Game Center), which does not support snapshot
metadata.

## Load game

Load a game save by `name`.

```dart
final result = await SaveGame.loadGame(name: "slot1");
if (result != null) {
  print("Player progress ${result}");
}
```

If the data you saved is a json string you can retrieve it like so:  

```dart
final result = await SaveGame.loadGame(name: "slot1");
if (result != null) {
  final Map json = jsonDecode(result);
  final gameData = GameData.fromJson(json);
  print("Player progress ${gameData.progress}");
  print("Player weapon ${gameData.weapon}");
}
```

## Delete game

Delete a saved game.

```dart
final result = await SaveGame.deleteGame(name: "slot1");
```

## Get saved games

Get all saved games as a list of `SavedGame`. Each `SavedGame` has a `name`, a `modificationDate` (milliseconds since epoch) and a `deviceName`. On Android it also has the `description`, `timePlayed` and `coverImage` (base64 encoded) saved with it.

```dart
final result = await SaveGame.getSavedGames();
```

**Optional Parameters:**

- `forceRefresh` (default: `false`): Forces a refresh from the server instead of using cached data (Android only).
- `ignoreImages` (default: `false`): When set to `true`, skips loading each save's cover image (Android only).

## Show saved games (Android only)

Open the Google Play Games saved games screen and let the player pick a save.

```dart
final selected = await SaveGame.showSavedGames(title: "Saved Games");
if (selected == null) {
  // The player closed the screen.
} else if (selected is NewSave) {
  // The player chose to create a new save.
} else {
  final data = await SaveGame.loadGame(name: selected.name);
}
```

**Optional Parameters:**

- `allowNew` (default: `true`): Shows a button to create a new save.
- `allowDelete` (default: `true`): Lets the player delete saves from this screen.
- `maxResults` (default: `null`): The most saves to show. `null` shows all of them.

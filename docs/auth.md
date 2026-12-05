# Authentication

## Setup

### iOS/macOS

- Requires iOS 14.0+ or macOS 11.0+.
- In Xcode, select Runner, open `Signing & Capabilities` and add the `Game Center` capability.
- Set up your game, leaderboards and achievements in App Store Connect.

### Android

- Set up Play Games Services for your game in the Google Play Console and create your leaderboards and achievements.
- Add your Play Games Services project ID to `android/app/src/main/AndroidManifest.xml`, inside the `<application>` tag:

```xml
<meta-data
    android:name="com.google.android.gms.games.APP_ID"
    android:value="@string/game_services_project_id" />
```

- Add the ID to `android/app/src/main/res/values/strings.xml` (the Play Console shows it under Play Games Services → Configuration):

```xml
<resources>
    <string name="game_services_project_id" translatable="false">YOUR_PROJECT_ID</string>
</resources>
```

## Listen for Auth Changes

Subscribe to the `player` stream to listen for auth changes. The data will be `null` if the player is not authenticated. When authenticated, the data will be a `PlayerData` object containing all relevant player information.

```dart
GameAuth.player.listen((player) {
    if (player != null) {
        // signed in
    } else {
        // not signed in
    }
});
```

## Sign In

Sign the user into Game Center (iOS/macOS) or Google Play Games (Android). This must be called before taking any action (such as submitting a score or unlocking an achievement).

```dart
 GameAuth.signIn();
```

**Optional Parameters:**

- `ignoreImages` (default: `false`): When set to `true`, skips loading the player's icon image, so `PlayerData.iconImage` and `Player.getPlayerIconImage()` are `null`. Otherwise the icon is loaded and encoded on every sign-in and for each new `player` stream subscription, including `isSignedIn`. On Android the decode goes through Play services `ImageManager` without downsampling, which Play Console's Android vitals reports. Useful when your UI does not show the Game Center or Play Games avatar. The setting is kept until the next `signIn` call; `Player.getPlayerHiResImage()` is not affected.

```dart
 GameAuth.signIn(ignoreImages: true); // Skip loading the player's icon image
```

## Is Signed In

A boolean value to check if the user is currently signed into Game Center or Google Play Games.

```dart
final isSignedIn = await GameAuth.isSignedIn;
```

## Get Auth Code

Retrieve a Google Play Games `server_auth_code` to be used by a backend, such as Firebase, to authenticate the user. `clientID` is the web client ID of your backend's OAuth client. Returns `null` on other platforms.

```dart
final authCode = await GameAuth.getAuthCode('your_web_client_id');
```

Set `forceRefreshToken: true` to get a new refresh token when you exchange the code, for example if the backend lost the old one:

```dart
final authCode = await GameAuth.getAuthCode(
  'your_web_client_id',
  forceRefreshToken: true,
);
```

## Fetch Identity Verification Signature (iOS and macOS)

Fetch the identity verification signature from Game Center. This can be used to verify the player's identity with your backend server.

Returns an `IdentityVerificationSignature` object containing:

- `publicKeyURL`: URL to the public key for verifying the signature
- `signature`: Base64 encoded signature
- `salt`: Base64 encoded salt
- `timestamp`: Timestamp value

Returns `null` on platforms other than macOS and iOS.

```dart
final signature = await GameAuth.fetchIdentityVerificationSignature();
if (signature != null) {
  print('Public Key URL: ${signature.publicKeyURL}');
  print('Signature: ${signature.signature}');
  print('Salt: ${signature.salt}');
  print('Timestamp: ${signature.timestamp}');
  
  // Send to your backend for verification
}
```

## Prevent auto sign-in on Android

While the default and suggested behavior is to allow Play Games Services to automatically sign the user in on app launch, this can be prevented if desired. To do so, first, add `play-services-games-v2` to your `dependencies` in `android/app/build.gradle`.

```gradle
implementation "com.google.android.gms:play-services-games-v2:21.0.0" // or latest version
```


Next, make the following changes in `AndroidManifest.xml` to prevent the auto sign in:

```xml
<!-- Add the tools namespace via the manifest tag -->
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:tools="http://schemas.android.com/tools">

<!-- Add the following provider tag inside the <application> tag -->
<provider tools:node="remove" android:name="com.google.android.gms.games.provider.PlayGamesInitProvider" />
```

Then, add the following to `MainActivity.kt` to initialize the Play Games SDK:

```kotlin
import android.os.Bundle
// import the PlayGames SDK
import com.google.android.gms.games.PlayGamesSdk
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // initialize the play games SDK
        PlayGamesSdk.initialize(this)
    }
}
```

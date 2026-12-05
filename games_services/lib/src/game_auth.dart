import 'dart:async';

import 'package:games_services/games_services.dart';
import 'package:games_services_platform_interface/game_services_platform_interface.dart';

abstract class GameAuth {
  /// Stream of the currently authenticated player. If not null, the player
  /// is signed in & games_services functionality is available.
  static Stream<PlayerData?> get player =>
      GamesServicesPlatform.instance.player;

  /// Sign the user into Game Center or Google Play Games. This must be called before
  /// taking any action (such as submitting a score or unlocking an achievement).
  ///
  /// The `ignoreImages` argument skips loading the player's icon image, so
  /// `PlayerData.iconImage` and `getPlayerIconImage()` are null. The image is
  /// otherwise loaded and encoded on every sign-in and for each new `player`
  /// stream subscription (including `isSignedIn`). The setting is kept until
  /// the next `signIn` call. `getPlayerHiResImage()` is not affected.
  static Future<String?> signIn({bool ignoreImages = false}) =>
      GamesServicesPlatform.instance.signIn(ignoreImages: ignoreImages);

  /// Check to see if the user is currently signed into Game Center or Google Play Games.
  static Future<bool> get isSignedIn async {
    // resuses player stream to reduce code and platform channel communciation
    final completer = Completer<bool>();
    StreamSubscription? sub;
    sub = player.listen(
      (data) {
        completer.complete(data != null);
        sub?.cancel();
      },
      onError: (_) {
        completer.complete(false);
        sub?.cancel();
      },
    );
    return completer.future;
  }

  /// Retrieve a Google Play Games `server_auth_code` to be used by a backend,
  /// such as Firebase, to authenticate the user. `null` on other platforms.
  static Future<String?> getAuthCode(
    String clientID, {
    bool forceRefreshToken = false,
  }) => GamesServicesPlatform.instance.getAuthCode(
    clientID,
    forceRefreshToken: forceRefreshToken,
  );

  /// Fetch identity verification signature from Game Center (iOS and MacOS).
  /// Returns identity verification data including:
  /// - `publicKeyURL`: URL to the public key
  /// - `signature`: Base64 encoded signature
  /// - `salt`: Base64 encoded salt
  /// - `timestamp`: Timestamp value
  ///
  /// Only available on (iOS and MacOS), returns `null` on other platforms or versions.
  static Future<IdentityVerificationSignature?>
  fetchIdentityVerificationSignature() =>
      GamesServicesPlatform.instance.fetchIdentityVerificationSignature();
}

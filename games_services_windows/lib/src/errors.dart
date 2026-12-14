import 'package:flutter/services.dart';

/// Stable `PlatformException.code` values thrown by the Windows implementation.
abstract final class GamesServicesWindowsErrorCode {
  /// No service was chosen with `useSteam` or `usePlayFab`.
  static const noServiceSelected = 'no_service_selected';

  /// The active service does not support this method.
  static const notSupported = 'not_supported';

  /// The player is not signed in.
  static const notSignedIn = 'not_signed_in';

  /// The session ticket was rejected or has expired.
  static const sessionExpired = 'session_expired';

  /// The Steam client is not running.
  static const steamNotRunning = 'steam_not_running';

  /// `steam_api64.dll` could not be found.
  static const steamDllMissing = 'steam_dll_missing';

  /// The requested item does not exist.
  static const notFound = 'not_found';

  /// A request to the backend failed.
  static const requestFailed = 'request_failed';
}

/// The error thrown when the active service does not implement [method].
PlatformException notSupported(String method) => windowsError(
  GamesServicesWindowsErrorCode.notSupported,
  '$method is not supported by the selected Windows service.',
);

/// Builds a `PlatformException` with a Windows error [code].
PlatformException windowsError(String code, String message) =>
    PlatformException(code: code, message: message);

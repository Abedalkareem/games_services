import 'dart:ffi';

import 'package:flutter_test/flutter_test.dart';
import 'package:games_services_windows/src/errors.dart';
import 'package:games_services_windows/src/steam/steam_api.dart';
import 'package:games_services_windows/src/steam/steam_ffi.dart';
import 'package:games_services_windows/src/steam/steam_ffi_bindings.dart';

void main() {
  test('structs match the Windows x64 Steam layout', () {
    expect(sizeOf<CallbackMsgT>(), 24);
    expect(sizeOf<LeaderboardEntryT>(), 32);
  });

  test('init without the DLL reports steam_dll_missing', () {
    final api = FfiSteamApi(dllName: 'no_such_steam_api64.dll');
    final result = api.init();
    expect(
      result,
      isA<SteamInitFailed>().having(
        (r) => r.code,
        'code',
        GamesServicesWindowsErrorCode.steamDllMissing,
      ),
    );
  });

  test('calls before init throw and shutdown is safe twice', () {
    final api = FfiSteamApi();
    expect(() => api.steamId, throwsStateError);
    api
      ..shutdown()
      ..shutdown();
  });
}

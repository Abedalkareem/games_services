import 'dart:convert';

import 'package:games_services_windows/games_services_windows.dart';
import 'package:http/http.dart' as http;

const _service = String.fromEnvironment(
  'GS_WINDOWS_SERVICE',
  defaultValue: 'steam',
);
const _playFabTitleId = String.fromEnvironment('PLAYFAB_TITLE_ID');
const _playFabCustomId = String.fromEnvironment('PLAYFAB_CUSTOM_ID');

/// Message to show in the app when the Windows service could not be set up.
/// `null` when setup worked.
String? windowsSetupError;

/// Chooses the Windows service for the example.
///
/// Run with `--dart-define=GS_WINDOWS_SERVICE=steam` (default) or
/// `--dart-define=GS_WINDOWS_SERVICE=playfab --dart-define=PLAYFAB_TITLE_ID=...`
/// (optionally `--dart-define=PLAYFAB_CUSTOM_ID=...`).
Future<void> setUpWindowsService() async {
  try {
    if (_service == 'playfab') {
      await _setUpPlayFab();
    } else {
      GamesServicesWindows.useSteam();
    }
  } catch (e) {
    windowsSetupError = 'Windows service setup failed: $e';
  }
}

Future<void> _setUpPlayFab() async {
  if (_playFabTitleId.isEmpty) {
    windowsSetupError =
        'PlayFab needs --dart-define=PLAYFAB_TITLE_ID=<your title id>.';
    return;
  }
  // Example-only login. The plugin never logs in; your game owns this step.
  // Demo default custom ID, so every run shares one test account.
  final customId = _playFabCustomId.isEmpty
      ? 'games-services-example'
      : _playFabCustomId;
  final response = await http.post(
    Uri.https('$_playFabTitleId.playfabapi.com', '/Client/LoginWithCustomID'),
    headers: {'Content-Type': 'application/json'},
    body: jsonEncode({
      'TitleId': _playFabTitleId,
      'CustomId': customId,
      'CreateAccount': true,
    }),
  );
  final body = jsonDecode(response.body) as Map<String, dynamic>;
  final ticket = (body['data'] as Map<String, dynamic>?)?['SessionTicket'];
  if (response.statusCode != 200 || ticket is! String) {
    windowsSetupError =
        'PlayFab login failed (${response.statusCode}): ${body['errorMessage'] ?? response.body}';
    return;
  }
  GamesServicesWindows.usePlayFab(
    titleId: _playFabTitleId,
    sessionTicket: ticket,
  );
}

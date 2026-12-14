import 'package:flutter_test/flutter_test.dart';
import 'package:games_services_platform_interface/models.dart';
import 'package:games_services_platform_interface/src/util/device.dart';

void main() {
  late bool android;
  late bool ios;
  late bool windows;

  setUp(() {
    android = Device.isPlatformAndroid;
    ios = Device.isPlatformIOS;
    windows = Device.isPlatformWindows;
    Device.isPlatformAndroid = false;
    Device.isPlatformIOS = false;
    Device.isPlatformWindows = true;
  });

  tearDown(() {
    Device.isPlatformAndroid = android;
    Device.isPlatformIOS = ios;
    Device.isPlatformWindows = windows;
  });

  test('windows id getter', () {
    expect(Achievement(windowsID: 'ACH_WIN', iOSID: 'i').id, 'ACH_WIN');
    expect(
      Score(windowsLeaderboardID: 'board', iOSLeaderboardID: 'i').leaderboardID,
      'board',
    );
  });

  test('windows getters return the raw value without throwing', () {
    expect(Achievement(iOSID: 'i').id, '');
    expect(Score(iOSLeaderboardID: 'i').leaderboardID, isNull);
  });

  test('android and ios unchanged', () {
    Device.isPlatformWindows = false;
    Device.isPlatformAndroid = true;
    expect(Achievement(androidID: 'a', windowsID: 'w').id, 'a');
    expect(
      Score(androidLeaderboardID: 'a', windowsLeaderboardID: 'w').leaderboardID,
      'a',
    );
    Device.isPlatformAndroid = false;
    expect(Achievement(iOSID: 'i', windowsID: 'w').id, 'i');
    expect(
      Score(iOSLeaderboardID: 'i', windowsLeaderboardID: 'w').leaderboardID,
      'i',
    );
  });
}

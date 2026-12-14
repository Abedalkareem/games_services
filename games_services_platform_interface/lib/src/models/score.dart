import '../util/device.dart';

class Score {
  String? androidLeaderboardID;
  String? iOSLeaderboardID;
  String? windowsLeaderboardID;
  int? value;
  String? token;

  String? get leaderboardID => Device.isPlatformWindows
      ? windowsLeaderboardID
      : Device.isPlatformAndroid
      ? androidLeaderboardID
      : iOSLeaderboardID;

  Score({
    this.iOSLeaderboardID,
    this.androidLeaderboardID,
    this.windowsLeaderboardID,
    this.value,
    this.token,
  });
}

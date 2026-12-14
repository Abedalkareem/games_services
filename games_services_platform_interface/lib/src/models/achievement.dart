import '../util/device.dart';

class Achievement {
  String androidID;
  String iOSID;
  String windowsID;
  bool showsCompletionBanner;
  double percentComplete;
  int steps;

  String get id => Device.isPlatformWindows
      ? windowsID
      : Device.isPlatformAndroid
      ? androidID
      : iOSID;

  Achievement({
    this.androidID = "",
    this.iOSID = "",
    this.windowsID = "",
    this.showsCompletionBanner = true,
    this.percentComplete = 100,
    this.steps = 0,
  });
}

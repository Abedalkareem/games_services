import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:games_services_platform_interface/src/game_services_platform_impl.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const methodChannel = MethodChannel('games_services');
  // EventChannel subscriptions go over a method channel of the same name.
  const playerChannel = MethodChannel('games_services.player');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late List<MethodCall> signInCalls;
  late List<MethodCall> playerCalls;

  setUp(() {
    signInCalls = [];
    playerCalls = [];
    messenger.setMockMethodCallHandler(methodChannel, (call) async {
      signInCalls.add(call);
      return 'success';
    });
    messenger.setMockMethodCallHandler(playerChannel, (call) async {
      playerCalls.add(call);
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(methodChannel, null);
    messenger.setMockMethodCallHandler(playerChannel, null);
  });

  test('signIn sends ignoreImages false by default', () async {
    final result = await MethodChannelGamesServices().signIn();

    expect(result, 'success');
    expect(signInCalls.single.method, 'signIn');
    expect(signInCalls.single.arguments, <String, Object>{
      'ignoreImages': false,
    });
  });

  test('signIn sends ignoreImages true when set', () async {
    await MethodChannelGamesServices().signIn(ignoreImages: true);

    expect(signInCalls.single.arguments, <String, Object>{
      'ignoreImages': true,
    });
  });

  test('player stream subscribes with the ignoreImages from signIn', () async {
    final platform = MethodChannelGamesServices();
    await platform.signIn(ignoreImages: true);

    final sub = platform.player.listen((_) {});
    await pumpEventQueue();
    await sub.cancel();

    final listen = playerCalls.firstWhere((call) => call.method == 'listen');
    expect(listen.arguments, <String, Object>{'ignoreImages': true});
  });

  test('player stream subscribes with ignoreImages false by default', () async {
    final sub = MethodChannelGamesServices().player.listen((_) {});
    await pumpEventQueue();
    await sub.cancel();

    final listen = playerCalls.firstWhere((call) => call.method == 'listen');
    expect(listen.arguments, <String, Object>{'ignoreImages': false});
  });
}

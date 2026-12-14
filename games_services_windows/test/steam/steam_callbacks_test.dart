import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:games_services_windows/src/errors.dart';
import 'package:games_services_windows/src/steam/steam_callbacks.dart';

/// A scripted dispatcher: hands out queued callbacks and records every call.
class FakeDispatcher implements SteamDispatcher {
  final queue = <SteamCallbackMsg>[];
  final results = <int, Uint8List>{};
  final resultRequests = <(int, int, int)>[];
  int runFrames = 0;
  int frees = 0;

  @override
  void runFrame() => runFrames++;

  @override
  SteamCallbackMsg? nextCallback() => queue.isEmpty ? null : queue.removeAt(0);

  @override
  Uint8List? apiCallResult(int apiCall, int callbackId, int size) {
    resultRequests.add((apiCall, callbackId, size));
    return results[apiCall];
  }

  @override
  void freeLastCallback() => frees++;
}

/// A `SteamAPICallCompleted_t` (id 703) message for [apiCall].
SteamCallbackMsg callCompleted(int apiCall, int callbackId, int size) {
  final data = ByteData(16)
    ..setUint64(0, apiCall, Endian.little)
    ..setInt32(8, callbackId, Endian.little)
    ..setUint32(12, size, Endian.little);
  return SteamCallbackMsg(703, data.buffer.asUint8List());
}

Future<void> waitFor(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 2));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) fail('condition not met in time');
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
}

void main() {
  late FakeDispatcher dispatcher;
  late SteamCallbackPump pump;

  setUp(() {
    dispatcher = FakeDispatcher();
    pump = SteamCallbackPump(
      dispatcher,
      interval: const Duration(milliseconds: 1),
    );
  });

  tearDown(() => pump.stop());

  test('call result completes the matching future', () async {
    final payload = Uint8List.fromList(List.generate(16, (i) => i));
    dispatcher.results[42] = payload;
    pump.start();

    final result = pump.awaitCallResult(42, 1104, 16);
    dispatcher.queue.add(callCompleted(42, 1104, 16));

    expect(await result, payload);
    expect(dispatcher.resultRequests, [(42, 1104, 16)]);
    expect(dispatcher.frees, 1);
  });

  test('unmatched call results are freed', () async {
    pump.start();
    dispatcher.queue.add(callCompleted(99, 1105, 24));

    await waitFor(() => dispatcher.frees == 1);
    // The result is still fetched (and dropped) so Steam can release it.
    expect(dispatcher.resultRequests, [(99, 1105, 24)]);
    expect(dispatcher.queue, isEmpty);
  });

  test('callbacks stream delivers by id', () async {
    pump.start();
    final avatar = Uint8List.fromList([1, 2, 3]);
    final received = <Uint8List>[];
    final sub = pump.callbacks(334).listen(received.add);

    dispatcher.queue
      ..add(SteamCallbackMsg(168, Uint8List.fromList([9])))
      ..add(SteamCallbackMsg(334, avatar));

    await waitFor(() => received.isNotEmpty);
    await sub.cancel();
    expect(received, [avatar]);
    expect(dispatcher.frees, 2);
  });

  test('stop cancels the timer', () async {
    pump.start();
    await waitFor(() => dispatcher.runFrames > 0);
    pump.stop();
    final frames = dispatcher.runFrames;

    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(dispatcher.runFrames, frames);
  });

  test('call result times out with request_failed', () async {
    pump = SteamCallbackPump(
      dispatcher,
      interval: const Duration(milliseconds: 1),
      callResultTimeout: const Duration(milliseconds: 20),
    )..start();

    await expectLater(
      pump.awaitCallResult(7, 1104, 16),
      throwsA(
        isA<PlatformException>().having(
          (e) => e.code,
          'code',
          GamesServicesWindowsErrorCode.requestFailed,
        ),
      ),
    );
  });
}

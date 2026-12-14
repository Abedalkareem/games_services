import 'dart:async';
import 'dart:typed_data';

import '../errors.dart';

/// `SteamAPICallCompleted_t::k_iCallback` (k_iSteamUtilsCallbacks + 3).
///
/// Layout (pack 8, 16 bytes): `SteamAPICall_t m_hAsyncCall` at 0,
/// `int m_iCallback` at 8, `uint32 m_cubParam` at 12.
const steamApiCallCompletedId = 703;

/// One callback fetched from Steam's manual dispatch queue.
class SteamCallbackMsg {
  const SteamCallbackMsg(this.callbackId, this.data);

  /// The callback's `k_iCallback` id.
  final int callbackId;

  /// A copy of the callback struct's bytes (`m_pubParam`, `m_cubParam` long).
  final Uint8List data;
}

/// The manual dispatch calls the pump needs (`SteamAPI_ManualDispatch_*`).
abstract class SteamDispatcher {
  /// `SteamAPI_ManualDispatch_RunFrame`.
  void runFrame();

  /// `SteamAPI_ManualDispatch_GetNextCallback`; `null` when the queue is empty.
  /// Every non-null result must be followed by [freeLastCallback].
  SteamCallbackMsg? nextCallback();

  /// `SteamAPI_ManualDispatch_GetAPICallResult`; `null` when the result is not
  /// available or Steam reports the call failed.
  Uint8List? apiCallResult(int apiCall, int callbackId, int size);

  /// `SteamAPI_ManualDispatch_FreeLastCallback`.
  void freeLastCallback();
}

/// Polls a [SteamDispatcher] on a timer, completes call results and fans out
/// callbacks by id.
class SteamCallbackPump {
  SteamCallbackPump(
    this._dispatcher, {
    this.interval = const Duration(milliseconds: 50),
    this.callResultTimeout = const Duration(seconds: 15),
  });

  final SteamDispatcher _dispatcher;

  /// How often the dispatcher is polled.
  final Duration interval;

  /// How long [awaitCallResult] waits before failing.
  final Duration callResultTimeout;
  final _pending = <int, _PendingCallResult>{};
  final _streams = <int, StreamController<Uint8List>>{};
  Timer? _timer;

  /// Whether the pump is polling.
  bool get isRunning => _timer != null;

  /// Starts polling. Does nothing if already running.
  void start() {
    _timer ??= Timer.periodic(interval, (_) => _frame());
  }

  /// Stops polling, fails pending call results and closes callback streams.
  /// Safe to call more than once.
  void stop() {
    _timer?.cancel();
    _timer = null;
    final pending = _pending.values.toList();
    _pending.clear();
    for (final call in pending) {
      call.fail('Steam was shut down before the request completed.');
    }
    final streams = _streams.values.toList();
    _streams.clear();
    for (final stream in streams) {
      stream.close();
    }
  }

  /// Waits for the result of the Steam API call [apiCall]
  /// (a `SteamAPICall_t`), which must deliver callback [expectedCallbackId]
  /// of at least [size] bytes. Fails with `request_failed` when Steam reports
  /// a failure, the pump is not running, or nothing arrives in time.
  Future<Uint8List> awaitCallResult(
    int apiCall,
    int expectedCallbackId,
    int size,
  ) {
    if (!isRunning) {
      return Future.error(
        windowsError(
          GamesServicesWindowsErrorCode.requestFailed,
          'Steam is not running callbacks.',
        ),
      );
    }
    // k_uAPICallInvalid: Steam refused to start the call.
    if (apiCall == 0) {
      return Future.error(
        windowsError(
          GamesServicesWindowsErrorCode.requestFailed,
          'Steam did not start the request.',
        ),
      );
    }
    final call = _PendingCallResult(expectedCallbackId, size);
    _pending[apiCall] = call;
    call.timer = Timer(callResultTimeout, () {
      if (identical(_pending[apiCall], call)) _pending.remove(apiCall);
      call.fail('Steam did not answer in time.');
    });
    return call.completer.future;
  }

  /// A broadcast stream of the payloads of callback [callbackId].
  Stream<Uint8List> callbacks(int callbackId) => _streams
      .putIfAbsent(callbackId, () => StreamController<Uint8List>.broadcast())
      .stream;

  void _frame() {
    _dispatcher.runFrame();
    while (true) {
      final msg = _dispatcher.nextCallback();
      if (msg == null) return;
      try {
        if (msg.callbackId == steamApiCallCompletedId) {
          _completeCallResult(msg.data);
        } else {
          _streams[msg.callbackId]?.add(msg.data);
        }
      } finally {
        _dispatcher.freeLastCallback();
      }
    }
  }

  void _completeCallResult(Uint8List data) {
    if (data.length < 16) return;
    final view = ByteData.sublistView(data);
    final apiCall = view.getUint64(0, Endian.little);
    final callbackId = view.getInt32(8, Endian.little);
    final size = view.getUint32(12, Endian.little);
    final call = _pending.remove(apiCall);
    if (call == null) {
      // Nobody is waiting: still fetch it so Steam releases the result.
      _dispatcher.apiCallResult(apiCall, callbackId, size);
      return;
    }
    // Like Valve's manual dispatch template, fetch with the size Steam reports.
    final result = _dispatcher.apiCallResult(
      apiCall,
      call.expectedCallbackId,
      size,
    );
    if (result == null) {
      call.fail('Steam reported that the request failed.');
    } else if (result.length < call.size) {
      call.fail(
        'Steam returned ${result.length} bytes, expected ${call.size}.',
      );
    } else {
      call.complete(result);
    }
  }
}

class _PendingCallResult {
  _PendingCallResult(this.expectedCallbackId, this.size);

  final int expectedCallbackId;
  final int size;
  final completer = Completer<Uint8List>();
  Timer? timer;

  void complete(Uint8List result) {
    timer?.cancel();
    if (!completer.isCompleted) completer.complete(result);
  }

  void fail(String message) {
    timer?.cancel();
    if (!completer.isCompleted) {
      completer.completeError(
        windowsError(GamesServicesWindowsErrorCode.requestFailed, message),
      );
    }
  }
}

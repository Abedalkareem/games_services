// `SteamApi` over Valve's steam_api64.dll flat C API, through dart:ffi.
//
// Target: Steamworks SDK 1.65 (steam_api64.dll from SDK 1.65 or newer).
// Interface accessors: SteamAPI_SteamUser_v023, SteamAPI_SteamFriends_v018,
// SteamAPI_SteamUtils_v011, SteamAPI_SteamUserStats_v013,
// SteamAPI_SteamRemoteStorage_v016.
//
// Sources (read, nothing downloaded or committed):
// - Steamworks.NET 2025.165.0 (SteamworksSDKVersion "1.65"),
//   https://github.com/rlabrecque/Steamworks.NET/tree/master/com.rlabrecque.steamworks.net/Runtime
//   (autogen/NativeMethods.cs, SteamCallbacks.cs, SteamStructs.cs,
//   SteamConstants.cs, Packsize.cs, Version.cs, CallbackDispatcher.cs).
// - SDK 1.65 headers and steam_api.json as mirrored by steamworks-rs:
//   https://github.com/Noxime/steamworks-rs/tree/master/steamworks-sys/lib/steam/public/steam
//   (steam_api.h, steam_api_internal.h, steam_api_flat.h, isteam*.h).
// - https://partner.steamgames.com/doc/sdk/api (manual dispatch, flat API)
//   and https://partner.steamgames.com/doc/api/ISteamFriends,
//   .../ISteamUserStats, .../ISteamUser, .../ISteamRemoteStorage.
//
// Init order: steam_api.h says SteamAPI_ManualDispatch_Init "must be called
// after SteamAPI_Init, but before you use any of the other manual dispatch
// functions"; Steamworks.NET does the same (Steam.cs -> CallbackDispatcher
// .Initialize after a successful init). SteamAPI_InitFlat is
// `ESteamAPIInitResult SteamAPI_InitFlat( SteamErrMsg *pOutErrMsg )` with
// OK = 0, FailedGeneric = 1, NoSteamClient = 2, VersionMismatch = 3, and
// SteamErrMsg = char[1024] (steam_api.h, steam_api_common.h).

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../errors.dart';
import 'steam_api.dart';
import 'steam_callbacks.dart';
import 'steam_ffi_bindings.dart';

/// [SteamApi] backed by `steam_api64.dll`. Nothing native is touched until
/// [init], so it can be constructed on any OS.
class FfiSteamApi implements SteamApi {
  FfiSteamApi({this.dllName = 'steam_api64.dll'});

  /// The library to load; found next to the app's executable on Windows.
  final String dllName;

  /// How long to wait for avatar, icon and ticket callbacks.
  static const _callbackTimeout = Duration(seconds: 15);

  SteamBindings? _bindings;
  _FfiDispatcher? _dispatcher;
  SteamCallbackPump? _pump;
  Pointer<Void> _user = nullptr;
  Pointer<Void> _friends = nullptr;
  Pointer<Void> _utils = nullptr;
  Pointer<Void> _stats = nullptr;
  Pointer<Void> _storage = nullptr;

  bool get _initialized => _bindings != null;

  SteamBindings get _b =>
      _bindings ?? (throw StateError('Steam is not initialised.'));

  @override
  SteamInitResult init() {
    if (_initialized) return const SteamInitOk();

    final DynamicLibrary library;
    try {
      library = DynamicLibrary.open(dllName);
    } on ArgumentError catch (e) {
      return SteamInitFailed(
        GamesServicesWindowsErrorCode.steamDllMissing,
        'Could not load $dllName. Copy it from the Steamworks SDK next to the '
        'app executable. (${e.message})',
      );
    }
    final SteamBindings b;
    try {
      b = SteamBindings(library);
    } on ArgumentError catch (e) {
      return SteamInitFailed(
        GamesServicesWindowsErrorCode.steamDllMissing,
        '$dllName is older than Steamworks SDK 1.65. (${e.message})',
      );
    }

    final errMsg = calloc<Uint8>(steamErrMsgSize);
    try {
      final result = b.initFlat(errMsg.cast());
      if (result != steamInitOk) {
        final text = errMsg.cast<Utf8>().toDartString();
        return SteamInitFailed(
          GamesServicesWindowsErrorCode.steamNotRunning,
          text.isNotEmpty ? text : 'SteamAPI_InitFlat failed ($result).',
        );
      }
    } finally {
      calloc.free(errMsg);
    }

    b.manualDispatchInit();
    _user = b.steamUser();
    _friends = b.steamFriends();
    _utils = b.steamUtils();
    _stats = b.steamUserStats();
    _storage = b.steamRemoteStorage();
    if ([_user, _friends, _utils, _stats, _storage].contains(nullptr)) {
      b.shutdown();
      return const SteamInitFailed(
        GamesServicesWindowsErrorCode.steamNotRunning,
        'The Steam client does not provide the Steamworks 1.65 interfaces. '
        'Update Steam.',
      );
    }

    _bindings = b;
    final dispatcher = _FfiDispatcher(b, b.getHSteamPipe());
    _dispatcher = dispatcher;
    _pump = SteamCallbackPump(dispatcher)..start();
    return const SteamInitOk();
  }

  @override
  void shutdown() {
    final b = _bindings;
    if (b == null) return;
    _bindings = null;
    try {
      _pump?.stop();
    } catch (_) {}
    _pump = null;
    try {
      b.shutdown();
    } catch (_) {}
    try {
      _dispatcher?.dispose();
    } catch (_) {}
    _dispatcher = null;
    _user = _friends = _utils = _stats = _storage = nullptr;
  }

  // Player and friends -------------------------------------------------------

  @override
  String get steamId => _idToString(_b.userGetSteamId(_user));

  @override
  String get personaName => _string(_b.friendsGetPersonaName(_friends));

  @override
  String friendPersonaName(String steamId) =>
      _string(_b.friendsGetFriendPersonaName(_friends, _parseSteamId(steamId)));

  @override
  List<String> get friendIds {
    final b = _b;
    final count = b.friendsGetFriendCount(_friends, friendFlagImmediate);
    return [
      for (var i = 0; i < count; i++)
        _idToString(
          b.friendsGetFriendByIndex(_friends, i, friendFlagImmediate),
        ),
    ];
  }

  @override
  Future<SteamImage?> largeAvatar(String steamId) async {
    final b = _b;
    final id = _parseSteamId(steamId);
    var image = b.friendsGetLargeFriendAvatar(_friends, id);
    if (image == -1) {
      // Still downloading: wait for AvatarImageLoaded_t, then ask again.
      final data = await _awaitCallback(
        AvatarImageLoaded.id,
        AvatarImageLoaded.size,
        (view) =>
            view.getUint64(AvatarImageLoaded.steamId, Endian.little) == id,
      );
      if (data == null || !_initialized) return null;
      image = _b.friendsGetLargeFriendAvatar(_friends, id);
      if (image <= 0) {
        image = ByteData.sublistView(
          data,
        ).getInt32(AvatarImageLoaded.image, Endian.little);
      }
    }
    return image > 0 ? _readImage(image) : null;
  }

  @override
  void openOverlay(String dialog) => _withUtf8(
    dialog,
    (pDialog) => _b.friendsActivateGameOverlay(_friends, pDialog),
  );

  @override
  void openOverlayToUser(String dialog, String steamId) {
    final id = _parseSteamId(steamId);
    _withUtf8(
      dialog,
      (pDialog) => _b.friendsActivateGameOverlayToUser(_friends, pDialog, id),
    );
  }

  @override
  Future<String?> webApiTicket(String identity) async {
    final b = _b;
    final ticket = identity.isEmpty
        ? b.userGetAuthTicketForWebApi(_user, nullptr)
        : _withUtf8(identity, (p) => b.userGetAuthTicketForWebApi(_user, p));
    // k_HAuthTicketInvalid
    if (ticket == 0) throw _requestFailed('Steam refused a web API ticket.');
    final data = await _awaitCallback(
      GetTicketForWebApiResponse.id,
      GetTicketForWebApiResponse.ticket,
      (view) =>
          view.getUint32(
            GetTicketForWebApiResponse.authTicket,
            Endian.little,
          ) ==
          ticket,
    );
    if (data == null) throw _requestFailed('Steam did not issue the ticket.');
    final view = ByteData.sublistView(data);
    final result = view.getInt32(
      GetTicketForWebApiResponse.result,
      Endian.little,
    );
    final length = view.getInt32(
      GetTicketForWebApiResponse.ticketLength,
      Endian.little,
    );
    final start = GetTicketForWebApiResponse.ticket;
    if (result != steamResultOk ||
        length <= 0 ||
        length > GetTicketForWebApiResponse.ticketMax ||
        start + length > data.length) {
      throw _requestFailed('Steam could not issue the ticket ($result).');
    }
    final buffer = StringBuffer();
    for (final byte in data.sublist(start, start + length)) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0').toUpperCase());
    }
    return buffer.toString();
  }

  // Achievements and stats ---------------------------------------------------

  @override
  int get achievementCount => _b.statsGetNumAchievements(_stats);

  @override
  String achievementName(int index) {
    RangeError.checkNotNegative(index, 'index');
    return _string(_b.statsGetAchievementName(_stats, index));
  }

  @override
  bool? isAchieved(String name) {
    final b = _b;
    final achieved = calloc<Bool>();
    try {
      final known = _withUtf8(
        name,
        (pName) => b.statsGetAchievement(_stats, pName, achieved),
      );
      return known ? achieved.value : null;
    } finally {
      calloc.free(achieved);
    }
  }

  @override
  String achievementAttribute(String name, String key) {
    final b = _b;
    return _withUtf8(
      name,
      (pName) => _withUtf8(
        key,
        (pKey) =>
            _string(b.statsGetAchievementDisplayAttribute(_stats, pName, pKey)),
      ),
    );
  }

  @override
  Future<SteamImage?> achievementIcon(String name) async {
    final b = _b;
    // 0 means unknown achievement or still fetching; rule out the first.
    if (isAchieved(name) == null) return null;
    var icon = _withUtf8(name, (p) => b.statsGetAchievementIcon(_stats, p));
    if (icon == 0) {
      final data = await _awaitCallback(
        UserAchievementIconFetched.id,
        UserAchievementIconFetched.size,
        (view) =>
            _cString(
              view,
              UserAchievementIconFetched.name,
              UserAchievementIconFetched.nameMax,
            ) ==
            name,
      );
      if (data == null || !_initialized) return null;
      icon = ByteData.sublistView(
        data,
      ).getInt32(UserAchievementIconFetched.iconHandle, Endian.little);
    }
    return icon > 0 ? _readImage(icon) : null;
  }

  @override
  bool setAchievement(String name) {
    final b = _b;
    return _withUtf8(name, (p) => b.statsSetAchievement(_stats, p));
  }

  @override
  bool resetAllStats({required bool achievementsToo}) =>
      _b.statsResetAllStats(_stats, achievementsToo);

  @override
  int? getStatInt(String name) {
    final b = _b;
    final value = calloc<Int32>();
    try {
      final ok = _withUtf8(name, (p) => b.statsGetStatInt32(_stats, p, value));
      return ok ? value.value : null;
    } finally {
      calloc.free(value);
    }
  }

  @override
  bool setStatInt(String name, int value) {
    final b = _b;
    _checkInt32(value, 'value');
    return _withUtf8(name, (p) => b.statsSetStatInt32(_stats, p, value));
  }

  @override
  bool indicateProgress(String name, int current, int max) {
    final b = _b;
    _checkUint32(current, 'current');
    _checkUint32(max, 'max');
    return _withUtf8(
      name,
      (p) => b.statsIndicateAchievementProgress(_stats, p, current, max),
    );
  }

  @override
  bool storeStats() => _b.statsStoreStats(_stats);

  // Leaderboards ------------------------------------------------------------

  @override
  Future<int?> findLeaderboard(String name) async {
    final b = _b;
    final call = _withUtf8(name, (p) => b.statsFindLeaderboard(_stats, p));
    final data = await _pump!.awaitCallResult(
      call,
      LeaderboardFindResult.id,
      LeaderboardFindResult.size,
    );
    final view = ByteData.sublistView(data);
    final handle = view.getUint64(
      LeaderboardFindResult.leaderboard,
      Endian.little,
    );
    final found = view.getUint8(LeaderboardFindResult.found) != 0;
    return found && handle != 0 ? handle : null;
  }

  @override
  Future<bool> uploadScore(int handle, int score) async {
    final b = _b;
    _checkInt32(score, 'score');
    final call = b.statsUploadLeaderboardScore(
      _stats,
      handle,
      uploadScoreKeepBest,
      score,
      nullptr,
      0,
    );
    final data = await _pump!.awaitCallResult(
      call,
      LeaderboardScoreUploaded.id,
      LeaderboardScoreUploaded.size,
    );
    return data[LeaderboardScoreUploaded.success] != 0;
  }

  @override
  Future<List<SteamLeaderboardEntry>> downloadEntries(
    int handle,
    SteamLeaderboardRequest request,
    int start,
    int end,
  ) async {
    final b = _b;
    final dataRequest = switch (request) {
      SteamLeaderboardRequest.global => dataRequestGlobal,
      SteamLeaderboardRequest.aroundUser => dataRequestGlobalAroundUser,
      SteamLeaderboardRequest.friends => dataRequestFriends,
    };
    final call = b.statsDownloadLeaderboardEntries(
      _stats,
      handle,
      dataRequest,
      start,
      end,
    );
    final data = await _pump!.awaitCallResult(
      call,
      LeaderboardScoresDownloaded.id,
      LeaderboardScoresDownloaded.size,
    );
    if (!_initialized) {
      throw _requestFailed('Steam was shut down before the scores arrived.');
    }
    final view = ByteData.sublistView(data);
    final entries = view.getUint64(
      LeaderboardScoresDownloaded.entries,
      Endian.little,
    );
    final count = view.getInt32(
      LeaderboardScoresDownloaded.entryCount,
      Endian.little,
    );
    final entry = calloc<LeaderboardEntryT>();
    try {
      final rows = <SteamLeaderboardEntry>[];
      for (var i = 0; i < count; i++) {
        if (!b.statsGetDownloadedLeaderboardEntry(
          _stats,
          entries,
          i,
          entry,
          nullptr,
          0,
        )) {
          continue;
        }
        rows.add(
          SteamLeaderboardEntry(
            steamId: _idToString(entry.ref.steamIdUser),
            globalRank: entry.ref.globalRank,
            score: entry.ref.score,
          ),
        );
      }
      return rows;
    } finally {
      calloc.free(entry);
    }
  }

  // Steam Cloud -------------------------------------------------------------

  @override
  bool fileWrite(String name, Uint8List bytes) {
    final b = _b;
    final data = malloc<Uint8>(bytes.isEmpty ? 1 : bytes.length);
    try {
      data.asTypedList(bytes.length).setAll(0, bytes);
      return _withUtf8(
        name,
        (p) => b.storageFileWrite(_storage, p, data.cast(), bytes.length),
      );
    } finally {
      malloc.free(data);
    }
  }

  @override
  Uint8List? fileRead(String name) {
    final b = _b;
    return _withUtf8(name, (p) {
      if (!b.storageFileExists(_storage, p)) return null;
      final size = b.storageGetFileSize(_storage, p);
      if (size <= 0) return Uint8List(0);
      final data = malloc<Uint8>(size);
      try {
        final read = b.storageFileRead(_storage, p, data.cast(), size);
        if (read != size) {
          throw _requestFailed('Could not read the Steam Cloud file $name.');
        }
        return Uint8List.fromList(data.asTypedList(size));
      } finally {
        malloc.free(data);
      }
    });
  }

  @override
  bool fileDelete(String name) {
    final b = _b;
    return _withUtf8(name, (p) => b.storageFileDelete(_storage, p));
  }

  @override
  bool fileExists(String name) {
    final b = _b;
    return _withUtf8(name, (p) => b.storageFileExists(_storage, p));
  }

  @override
  int fileTimestamp(String name) {
    final b = _b;
    return _withUtf8(name, (p) => b.storageGetFileTimestamp(_storage, p));
  }

  // Helpers -----------------------------------------------------------------

  /// Waits for callback [id] whose payload (at least [minSize] bytes) passes
  /// [matches]; `null` on timeout or shutdown.
  Future<Uint8List?> _awaitCallback(
    int id,
    int minSize,
    bool Function(ByteData view) matches,
  ) {
    final completer = Completer<Uint8List?>();
    late final StreamSubscription<Uint8List> subscription;
    final timer = Timer(_callbackTimeout, () {
      subscription.cancel();
      if (!completer.isCompleted) completer.complete(null);
    });
    subscription = _pump!
        .callbacks(id)
        .listen(
          (data) {
            if (data.length < minSize || !matches(ByteData.sublistView(data))) {
              return;
            }
            timer.cancel();
            subscription.cancel();
            if (!completer.isCompleted) completer.complete(data);
          },
          onDone: () {
            timer.cancel();
            if (!completer.isCompleted) completer.complete(null);
          },
        );
    return completer.future;
  }

  SteamImage? _readImage(int image) {
    final b = _b;
    final width = calloc<Uint32>();
    final height = calloc<Uint32>();
    try {
      if (!b.utilsGetImageSize(_utils, image, width, height)) return null;
      final w = width.value;
      final h = height.value;
      if (w == 0 || h == 0) return null;
      final size = w * h * 4;
      final rgba = malloc<Uint8>(size);
      try {
        if (!b.utilsGetImageRgba(_utils, image, rgba, size)) return null;
        return SteamImage(
          width: w,
          height: h,
          rgba: Uint8List.fromList(rgba.asTypedList(size)),
        );
      } finally {
        malloc.free(rgba);
      }
    } finally {
      calloc.free(width);
      calloc.free(height);
    }
  }
}

/// [SteamDispatcher] over `SteamAPI_ManualDispatch_*` on one pipe.
class _FfiDispatcher implements SteamDispatcher {
  _FfiDispatcher(this._b, this._pipe);

  final SteamBindings _b;
  final int _pipe;
  final Pointer<CallbackMsgT> _msg = calloc<CallbackMsgT>();

  @override
  void runFrame() => _b.manualDispatchRunFrame(_pipe);

  @override
  SteamCallbackMsg? nextCallback() {
    if (!_b.manualDispatchGetNextCallback(_pipe, _msg)) return null;
    final msg = _msg.ref;
    final size = msg.cubParam;
    final data = size > 0 && msg.pubParam != nullptr
        ? Uint8List.fromList(msg.pubParam.asTypedList(size))
        : Uint8List(0);
    return SteamCallbackMsg(msg.callback, data);
  }

  @override
  Uint8List? apiCallResult(int apiCall, int callbackId, int size) {
    final buffer = calloc<Uint8>(size > 0 ? size : 1);
    final failed = calloc<Bool>();
    try {
      final ok = _b.manualDispatchGetApiCallResult(
        _pipe,
        apiCall,
        buffer.cast(),
        size,
        callbackId,
        failed,
      );
      if (!ok || failed.value) return null;
      return Uint8List.fromList(buffer.asTypedList(size));
    } finally {
      calloc.free(buffer);
      calloc.free(failed);
    }
  }

  @override
  void freeLastCallback() => _b.manualDispatchFreeLastCallback(_pipe);

  void dispose() => calloc.free(_msg);
}

T _withUtf8<T>(String value, T Function(Pointer<Utf8> pointer) body) {
  final pointer = value.toNativeUtf8();
  try {
    return body(pointer);
  } finally {
    malloc.free(pointer);
  }
}

String _string(Pointer<Utf8> pointer) =>
    pointer == nullptr ? '' : pointer.toDartString();

/// A NUL-terminated UTF-8 string of at most [max] bytes at [offset].
String _cString(ByteData view, int offset, int max) {
  final bytes = Uint8List.sublistView(view, offset, offset + max);
  final end = bytes.indexOf(0);
  return utf8.decode(
    bytes.sublist(0, end < 0 ? max : end),
    allowMalformed: true,
  );
}

final _steamIdPattern = RegExp(r'^\d{1,20}$');

/// Steam IDs are uint64: decimal strings at the API, raw bits in a Dart int.
int _parseSteamId(String steamId) {
  final value = _steamIdPattern.hasMatch(steamId)
      ? BigInt.parse(steamId)
      : null;
  if (value == null || value.bitLength > 64) {
    throw ArgumentError.value(steamId, 'steamId', 'Not a 64-bit Steam ID');
  }
  return value.toSigned(64).toInt();
}

String _idToString(int id) => BigInt.from(id).toUnsigned(64).toString();

void _checkInt32(int value, String name) {
  if (value < -0x80000000 || value > 0x7fffffff) {
    throw ArgumentError.value(value, name, 'Must fit in a signed 32-bit int');
  }
}

void _checkUint32(int value, String name) {
  if (value < 0 || value > 0xffffffff) {
    throw ArgumentError.value(
      value,
      name,
      'Must fit in an unsigned 32-bit int',
    );
  }
}

Exception _requestFailed(String message) =>
    windowsError(GamesServicesWindowsErrorCode.requestFailed, message);

// Native signatures, structs and callback layouts of the Steamworks flat API
// used by `FfiSteamApi` (see steam_ffi.dart for the SDK version and sources).
//
// Every signature below is copied from steam_api.h / steam_api_internal.h /
// steam_api_flat.h of Steamworks SDK 1.65 (public mirror:
// https://github.com/Noxime/steamworks-rs/tree/master/steamworks-sys/lib/steam/public/steam)
// and cross-checked against Steamworks.NET's generated
// com.rlabrecque.steamworks.net/Runtime/autogen/NativeMethods.cs
// (https://github.com/rlabrecque/Steamworks.NET, Steamworks SDK 1.65).
//
// C type mapping (Windows x64): bool -> Bool (1 byte), int/int32/enum ->
// Int32, uint32/HAuthTicket -> Uint32, uint64/CSteamID/uint64_steamid/
// SteamAPICall_t/SteamLeaderboard_t/SteamLeaderboardEntries_t -> Uint64,
// int64 -> Int64, HSteamPipe -> Int32, interface pointers -> Pointer<Void>.

import 'dart:ffi';

import 'package:ffi/ffi.dart';

// ---------------------------------------------------------------------------
// Structs passed by pointer to native code. Windows x64 Steam packing is
// `#pragma pack(push, 8)` (VALVE_CALLBACK_PACK_LARGE, steamclientpublic.h).
// ---------------------------------------------------------------------------

/// `CallbackMsg_t` (steam_api_internal.h), 24 bytes:
/// `HSteamUser m_hSteamUser` @0, `int m_iCallback` @4,
/// `uint8 *m_pubParam` @8, `int m_cubParam` @16, 4 bytes tail padding.
@Packed(8)
final class CallbackMsgT extends Struct {
  @Int32()
  external int steamUser;

  @Int32()
  external int callback;

  external Pointer<Uint8> pubParam;

  @Int32()
  external int cubParam;
}

/// `LeaderboardEntry_t` (isteamuserstats.h), 32 bytes:
/// `CSteamID m_steamIDUser` @0, `int32 m_nGlobalRank` @8,
/// `int32 m_nScore` @12, `int32 m_cDetails` @16, padding @20,
/// `UGCHandle_t m_hUGC` @24.
@Packed(8)
final class LeaderboardEntryT extends Struct {
  @Uint64()
  external int steamIdUser;

  @Int32()
  external int globalRank;

  @Int32()
  external int score;

  @Int32()
  external int details;

  @Uint64()
  external int ugc;
}

// ---------------------------------------------------------------------------
// Callback ids and layouts, read from the copied bytes with ByteData.
// Ids: k_iSteamUserCallbacks = 100, k_iSteamFriendsCallbacks = 300,
// k_iSteamUtilsCallbacks = 700, k_iSteamUserStatsCallbacks = 1100.
// CSteamID and CGameID are declared under pack(1) (8 bytes, alignment 1),
// which only changes the total size of AvatarImageLoaded_t.
// ---------------------------------------------------------------------------

/// `LeaderboardFindResult_t` (1100 + 4), 16 bytes:
/// `SteamLeaderboard_t m_hSteamLeaderboard` @0,
/// `uint8 m_bLeaderboardFound` @8.
abstract final class LeaderboardFindResult {
  static const id = 1104;
  static const size = 16;
  static const leaderboard = 0;
  static const found = 8;
}

/// `LeaderboardScoresDownloaded_t` (1100 + 5), 24 bytes:
/// `SteamLeaderboard_t m_hSteamLeaderboard` @0,
/// `SteamLeaderboardEntries_t m_hSteamLeaderboardEntries` @8,
/// `int m_cEntryCount` @16.
abstract final class LeaderboardScoresDownloaded {
  static const id = 1105;
  static const size = 24;
  static const entries = 8;
  static const entryCount = 16;
}

/// `LeaderboardScoreUploaded_t` (1100 + 6), 32 bytes:
/// `uint8 m_bSuccess` @0, `SteamLeaderboard_t m_hSteamLeaderboard` @8,
/// `int32 m_nScore` @16, `uint8 m_bScoreChanged` @20,
/// `int m_nGlobalRankNew` @24, `int m_nGlobalRankPrevious` @28.
abstract final class LeaderboardScoreUploaded {
  static const id = 1106;
  static const size = 32;
  static const success = 0;
}

/// `AvatarImageLoaded_t` (300 + 34), 20 bytes:
/// `CSteamID m_steamID` @0, `int m_iImage` @8, `int m_iWide` @12,
/// `int m_iTall` @16.
abstract final class AvatarImageLoaded {
  static const id = 334;
  static const size = 20;
  static const steamId = 0;
  static const image = 8;
}

/// `GetTicketForWebApiResponse_t` (100 + 68), 2572 bytes:
/// `HAuthTicket m_hAuthTicket` @0, `EResult m_eResult` @4,
/// `int m_cubTicket` @8, `uint8 m_rgubTicket[2560]` @12.
abstract final class GetTicketForWebApiResponse {
  static const id = 168;
  static const size = 2572;
  static const authTicket = 0;
  static const result = 4;
  static const ticketLength = 8;
  static const ticket = 12;
  static const ticketMax = 2560;
}

/// `UserAchievementIconFetched_t` (1100 + 9), 144 bytes:
/// `CGameID m_nGameID` @0, `char m_rgchAchievementName[128]` @8,
/// `bool m_bAchieved` @136, `int m_nIconHandle` @140.
abstract final class UserAchievementIconFetched {
  static const id = 1109;
  static const size = 144;
  static const name = 8;
  static const nameMax = 128;
  static const iconHandle = 140;
}

/// `ESteamAPIInitResult::k_ESteamAPIInitResult_OK` (steam_api.h).
const steamInitOk = 0;

/// `k_cchMaxSteamErrMsg` (steam_api_common.h): size of `SteamErrMsg`.
const steamErrMsgSize = 1024;

/// `EResult::k_EResultOK`.
const steamResultOk = 1;

/// `EFriendFlags::k_EFriendFlagImmediate` (regular friends).
const friendFlagImmediate = 0x04;

/// `ELeaderboardUploadScoreMethod::k_ELeaderboardUploadScoreMethodKeepBest`.
const uploadScoreKeepBest = 1;

/// `ELeaderboardDataRequest` values.
const dataRequestGlobal = 0;
const dataRequestGlobalAroundUser = 1;
const dataRequestFriends = 2;

// ---------------------------------------------------------------------------
// Function bindings, all looked up when constructed so a missing export
// (an older steam_api64.dll) fails init instead of a later call.
// ---------------------------------------------------------------------------

/// The flat-API functions of steam_api64.dll used by the Steam service.
class SteamBindings {
  SteamBindings(DynamicLibrary lib)
    // steam_api.h
    : initFlat = lib
          .lookupFunction<
            Int32 Function(Pointer<Utf8>),
            int Function(Pointer<Utf8>)
          >('SteamAPI_InitFlat'),
      shutdown = lib.lookupFunction<Void Function(), void Function()>(
        'SteamAPI_Shutdown',
      ),
      manualDispatchInit = lib.lookupFunction<Void Function(), void Function()>(
        'SteamAPI_ManualDispatch_Init',
      ),
      manualDispatchRunFrame = lib
          .lookupFunction<Void Function(Int32), void Function(int)>(
            'SteamAPI_ManualDispatch_RunFrame',
          ),
      manualDispatchGetNextCallback = lib
          .lookupFunction<
            Bool Function(Int32, Pointer<CallbackMsgT>),
            bool Function(int, Pointer<CallbackMsgT>)
          >('SteamAPI_ManualDispatch_GetNextCallback'),
      manualDispatchFreeLastCallback = lib
          .lookupFunction<Void Function(Int32), void Function(int)>(
            'SteamAPI_ManualDispatch_FreeLastCallback',
          ),
      manualDispatchGetApiCallResult = lib
          .lookupFunction<
            Bool Function(
              Int32,
              Uint64,
              Pointer<Void>,
              Int32,
              Int32,
              Pointer<Bool>,
            ),
            bool Function(int, int, Pointer<Void>, int, int, Pointer<Bool>)
          >('SteamAPI_ManualDispatch_GetAPICallResult'),
      // steam_api_internal.h
      getHSteamPipe = lib.lookupFunction<Int32 Function(), int Function()>(
        'SteamAPI_GetHSteamPipe',
      ),
      // steam_api_flat.h accessors (interface versions of SDK 1.65)
      steamUser = lib
          .lookupFunction<Pointer<Void> Function(), Pointer<Void> Function()>(
            'SteamAPI_SteamUser_v023',
          ),
      steamFriends = lib
          .lookupFunction<Pointer<Void> Function(), Pointer<Void> Function()>(
            'SteamAPI_SteamFriends_v018',
          ),
      steamUtils = lib
          .lookupFunction<Pointer<Void> Function(), Pointer<Void> Function()>(
            'SteamAPI_SteamUtils_v011',
          ),
      steamUserStats = lib
          .lookupFunction<Pointer<Void> Function(), Pointer<Void> Function()>(
            'SteamAPI_SteamUserStats_v013',
          ),
      steamRemoteStorage = lib
          .lookupFunction<Pointer<Void> Function(), Pointer<Void> Function()>(
            'SteamAPI_SteamRemoteStorage_v016',
          ),
      // ISteamUser
      userGetSteamId = lib
          .lookupFunction<
            Uint64 Function(Pointer<Void>),
            int Function(Pointer<Void>)
          >('SteamAPI_ISteamUser_GetSteamID'),
      userGetAuthTicketForWebApi = lib
          .lookupFunction<
            Uint32 Function(Pointer<Void>, Pointer<Utf8>),
            int Function(Pointer<Void>, Pointer<Utf8>)
          >('SteamAPI_ISteamUser_GetAuthTicketForWebApi'),
      // ISteamFriends
      friendsGetPersonaName = lib
          .lookupFunction<
            Pointer<Utf8> Function(Pointer<Void>),
            Pointer<Utf8> Function(Pointer<Void>)
          >('SteamAPI_ISteamFriends_GetPersonaName'),
      friendsGetFriendCount = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>, Int32),
            int Function(Pointer<Void>, int)
          >('SteamAPI_ISteamFriends_GetFriendCount'),
      friendsGetFriendByIndex = lib
          .lookupFunction<
            Uint64 Function(Pointer<Void>, Int32, Int32),
            int Function(Pointer<Void>, int, int)
          >('SteamAPI_ISteamFriends_GetFriendByIndex'),
      friendsGetFriendPersonaName = lib
          .lookupFunction<
            Pointer<Utf8> Function(Pointer<Void>, Uint64),
            Pointer<Utf8> Function(Pointer<Void>, int)
          >('SteamAPI_ISteamFriends_GetFriendPersonaName'),
      friendsActivateGameOverlay = lib
          .lookupFunction<
            Void Function(Pointer<Void>, Pointer<Utf8>),
            void Function(Pointer<Void>, Pointer<Utf8>)
          >('SteamAPI_ISteamFriends_ActivateGameOverlay'),
      friendsActivateGameOverlayToUser = lib
          .lookupFunction<
            Void Function(Pointer<Void>, Pointer<Utf8>, Uint64),
            void Function(Pointer<Void>, Pointer<Utf8>, int)
          >('SteamAPI_ISteamFriends_ActivateGameOverlayToUser'),
      friendsGetLargeFriendAvatar = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>, Uint64),
            int Function(Pointer<Void>, int)
          >('SteamAPI_ISteamFriends_GetLargeFriendAvatar'),
      // ISteamUtils
      utilsGetImageSize = lib
          .lookupFunction<
            Bool Function(
              Pointer<Void>,
              Int32,
              Pointer<Uint32>,
              Pointer<Uint32>,
            ),
            bool Function(Pointer<Void>, int, Pointer<Uint32>, Pointer<Uint32>)
          >('SteamAPI_ISteamUtils_GetImageSize'),
      utilsGetImageRgba = lib
          .lookupFunction<
            Bool Function(Pointer<Void>, Int32, Pointer<Uint8>, Int32),
            bool Function(Pointer<Void>, int, Pointer<Uint8>, int)
          >('SteamAPI_ISteamUtils_GetImageRGBA'),
      // ISteamUserStats
      statsGetStatInt32 = lib
          .lookupFunction<
            Bool Function(Pointer<Void>, Pointer<Utf8>, Pointer<Int32>),
            bool Function(Pointer<Void>, Pointer<Utf8>, Pointer<Int32>)
          >('SteamAPI_ISteamUserStats_GetStatInt32'),
      statsSetStatInt32 = lib
          .lookupFunction<
            Bool Function(Pointer<Void>, Pointer<Utf8>, Int32),
            bool Function(Pointer<Void>, Pointer<Utf8>, int)
          >('SteamAPI_ISteamUserStats_SetStatInt32'),
      statsGetAchievement = lib
          .lookupFunction<
            Bool Function(Pointer<Void>, Pointer<Utf8>, Pointer<Bool>),
            bool Function(Pointer<Void>, Pointer<Utf8>, Pointer<Bool>)
          >('SteamAPI_ISteamUserStats_GetAchievement'),
      statsSetAchievement = lib
          .lookupFunction<
            Bool Function(Pointer<Void>, Pointer<Utf8>),
            bool Function(Pointer<Void>, Pointer<Utf8>)
          >('SteamAPI_ISteamUserStats_SetAchievement'),
      statsStoreStats = lib
          .lookupFunction<
            Bool Function(Pointer<Void>),
            bool Function(Pointer<Void>)
          >('SteamAPI_ISteamUserStats_StoreStats'),
      statsGetAchievementIcon = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>, Pointer<Utf8>),
            int Function(Pointer<Void>, Pointer<Utf8>)
          >('SteamAPI_ISteamUserStats_GetAchievementIcon'),
      statsGetAchievementDisplayAttribute = lib
          .lookupFunction<
            Pointer<Utf8> Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>),
            Pointer<Utf8> Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>)
          >('SteamAPI_ISteamUserStats_GetAchievementDisplayAttribute'),
      statsIndicateAchievementProgress = lib
          .lookupFunction<
            Bool Function(Pointer<Void>, Pointer<Utf8>, Uint32, Uint32),
            bool Function(Pointer<Void>, Pointer<Utf8>, int, int)
          >('SteamAPI_ISteamUserStats_IndicateAchievementProgress'),
      statsGetNumAchievements = lib
          .lookupFunction<
            Uint32 Function(Pointer<Void>),
            int Function(Pointer<Void>)
          >('SteamAPI_ISteamUserStats_GetNumAchievements'),
      statsGetAchievementName = lib
          .lookupFunction<
            Pointer<Utf8> Function(Pointer<Void>, Uint32),
            Pointer<Utf8> Function(Pointer<Void>, int)
          >('SteamAPI_ISteamUserStats_GetAchievementName'),
      statsResetAllStats = lib
          .lookupFunction<
            Bool Function(Pointer<Void>, Bool),
            bool Function(Pointer<Void>, bool)
          >('SteamAPI_ISteamUserStats_ResetAllStats'),
      statsFindLeaderboard = lib
          .lookupFunction<
            Uint64 Function(Pointer<Void>, Pointer<Utf8>),
            int Function(Pointer<Void>, Pointer<Utf8>)
          >('SteamAPI_ISteamUserStats_FindLeaderboard'),
      statsDownloadLeaderboardEntries = lib
          .lookupFunction<
            Uint64 Function(Pointer<Void>, Uint64, Int32, Int32, Int32),
            int Function(Pointer<Void>, int, int, int, int)
          >('SteamAPI_ISteamUserStats_DownloadLeaderboardEntries'),
      statsGetDownloadedLeaderboardEntry = lib
          .lookupFunction<
            Bool Function(
              Pointer<Void>,
              Uint64,
              Int32,
              Pointer<LeaderboardEntryT>,
              Pointer<Int32>,
              Int32,
            ),
            bool Function(
              Pointer<Void>,
              int,
              int,
              Pointer<LeaderboardEntryT>,
              Pointer<Int32>,
              int,
            )
          >('SteamAPI_ISteamUserStats_GetDownloadedLeaderboardEntry'),
      statsUploadLeaderboardScore = lib
          .lookupFunction<
            Uint64 Function(
              Pointer<Void>,
              Uint64,
              Int32,
              Int32,
              Pointer<Int32>,
              Int32,
            ),
            int Function(Pointer<Void>, int, int, int, Pointer<Int32>, int)
          >('SteamAPI_ISteamUserStats_UploadLeaderboardScore'),
      // ISteamRemoteStorage
      storageFileWrite = lib
          .lookupFunction<
            Bool Function(Pointer<Void>, Pointer<Utf8>, Pointer<Void>, Int32),
            bool Function(Pointer<Void>, Pointer<Utf8>, Pointer<Void>, int)
          >('SteamAPI_ISteamRemoteStorage_FileWrite'),
      storageFileRead = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>, Pointer<Utf8>, Pointer<Void>, Int32),
            int Function(Pointer<Void>, Pointer<Utf8>, Pointer<Void>, int)
          >('SteamAPI_ISteamRemoteStorage_FileRead'),
      storageFileDelete = lib
          .lookupFunction<
            Bool Function(Pointer<Void>, Pointer<Utf8>),
            bool Function(Pointer<Void>, Pointer<Utf8>)
          >('SteamAPI_ISteamRemoteStorage_FileDelete'),
      storageFileExists = lib
          .lookupFunction<
            Bool Function(Pointer<Void>, Pointer<Utf8>),
            bool Function(Pointer<Void>, Pointer<Utf8>)
          >('SteamAPI_ISteamRemoteStorage_FileExists'),
      storageGetFileSize = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>, Pointer<Utf8>),
            int Function(Pointer<Void>, Pointer<Utf8>)
          >('SteamAPI_ISteamRemoteStorage_GetFileSize'),
      storageGetFileTimestamp = lib
          .lookupFunction<
            Int64 Function(Pointer<Void>, Pointer<Utf8>),
            int Function(Pointer<Void>, Pointer<Utf8>)
          >('SteamAPI_ISteamRemoteStorage_GetFileTimestamp');

  /// `ESteamAPIInitResult SteamAPI_InitFlat( SteamErrMsg *pOutErrMsg )`
  final int Function(Pointer<Utf8> errMsg) initFlat;

  /// `void SteamAPI_Shutdown()`
  final void Function() shutdown;

  /// `void SteamAPI_ManualDispatch_Init()`
  final void Function() manualDispatchInit;

  /// `void SteamAPI_ManualDispatch_RunFrame( HSteamPipe )`
  final void Function(int pipe) manualDispatchRunFrame;

  /// `bool SteamAPI_ManualDispatch_GetNextCallback( HSteamPipe, CallbackMsg_t * )`
  final bool Function(int pipe, Pointer<CallbackMsgT> msg)
  manualDispatchGetNextCallback;

  /// `void SteamAPI_ManualDispatch_FreeLastCallback( HSteamPipe )`
  final void Function(int pipe) manualDispatchFreeLastCallback;

  /// `bool SteamAPI_ManualDispatch_GetAPICallResult( HSteamPipe,
  /// SteamAPICall_t, void *pCallback, int cubCallback, int iCallbackExpected,
  /// bool *pbFailed )`
  final bool Function(
    int pipe,
    int apiCall,
    Pointer<Void> callback,
    int size,
    int expectedId,
    Pointer<Bool> failed,
  )
  manualDispatchGetApiCallResult;

  /// `HSteamPipe SteamAPI_GetHSteamPipe()`
  final int Function() getHSteamPipe;

  /// `ISteamUser *SteamAPI_SteamUser_v023()`
  final Pointer<Void> Function() steamUser;

  /// `ISteamFriends *SteamAPI_SteamFriends_v018()`
  final Pointer<Void> Function() steamFriends;

  /// `ISteamUtils *SteamAPI_SteamUtils_v011()`
  final Pointer<Void> Function() steamUtils;

  /// `ISteamUserStats *SteamAPI_SteamUserStats_v013()`
  final Pointer<Void> Function() steamUserStats;

  /// `ISteamRemoteStorage *SteamAPI_SteamRemoteStorage_v016()`
  final Pointer<Void> Function() steamRemoteStorage;

  /// `uint64_steamid SteamAPI_ISteamUser_GetSteamID( ISteamUser* )`
  final int Function(Pointer<Void>) userGetSteamId;

  /// `HAuthTicket SteamAPI_ISteamUser_GetAuthTicketForWebApi( ISteamUser*,
  /// const char *pchIdentity )`
  final int Function(Pointer<Void>, Pointer<Utf8> identity)
  userGetAuthTicketForWebApi;

  /// `const char *SteamAPI_ISteamFriends_GetPersonaName( ISteamFriends* )`
  final Pointer<Utf8> Function(Pointer<Void>) friendsGetPersonaName;

  /// `int SteamAPI_ISteamFriends_GetFriendCount( ISteamFriends*, int iFriendFlags )`
  final int Function(Pointer<Void>, int flags) friendsGetFriendCount;

  /// `uint64_steamid SteamAPI_ISteamFriends_GetFriendByIndex( ISteamFriends*,
  /// int iFriend, int iFriendFlags )`
  final int Function(Pointer<Void>, int index, int flags)
  friendsGetFriendByIndex;

  /// `const char *SteamAPI_ISteamFriends_GetFriendPersonaName( ISteamFriends*,
  /// uint64_steamid steamIDFriend )`
  final Pointer<Utf8> Function(Pointer<Void>, int steamId)
  friendsGetFriendPersonaName;

  /// `void SteamAPI_ISteamFriends_ActivateGameOverlay( ISteamFriends*,
  /// const char *pchDialog )`
  final void Function(Pointer<Void>, Pointer<Utf8> dialog)
  friendsActivateGameOverlay;

  /// `void SteamAPI_ISteamFriends_ActivateGameOverlayToUser( ISteamFriends*,
  /// const char *pchDialog, uint64_steamid steamID )`
  final void Function(Pointer<Void>, Pointer<Utf8> dialog, int steamId)
  friendsActivateGameOverlayToUser;

  /// `int SteamAPI_ISteamFriends_GetLargeFriendAvatar( ISteamFriends*,
  /// uint64_steamid steamIDFriend )`
  final int Function(Pointer<Void>, int steamId) friendsGetLargeFriendAvatar;

  /// `bool SteamAPI_ISteamUtils_GetImageSize( ISteamUtils*, int iImage,
  /// uint32 *pnWidth, uint32 *pnHeight )`
  final bool Function(
    Pointer<Void>,
    int image,
    Pointer<Uint32>,
    Pointer<Uint32>,
  )
  utilsGetImageSize;

  /// `bool SteamAPI_ISteamUtils_GetImageRGBA( ISteamUtils*, int iImage,
  /// uint8 *pubDest, int nDestBufferSize )`
  final bool Function(Pointer<Void>, int image, Pointer<Uint8> dest, int size)
  utilsGetImageRgba;

  /// `bool SteamAPI_ISteamUserStats_GetStatInt32( ISteamUserStats*,
  /// const char *pchName, int32 *pData )`
  final bool Function(Pointer<Void>, Pointer<Utf8> name, Pointer<Int32> data)
  statsGetStatInt32;

  /// `bool SteamAPI_ISteamUserStats_SetStatInt32( ISteamUserStats*,
  /// const char *pchName, int32 nData )`
  final bool Function(Pointer<Void>, Pointer<Utf8> name, int data)
  statsSetStatInt32;

  /// `bool SteamAPI_ISteamUserStats_GetAchievement( ISteamUserStats*,
  /// const char *pchName, bool *pbAchieved )`
  final bool Function(Pointer<Void>, Pointer<Utf8> name, Pointer<Bool> achieved)
  statsGetAchievement;

  /// `bool SteamAPI_ISteamUserStats_SetAchievement( ISteamUserStats*,
  /// const char *pchName )`
  final bool Function(Pointer<Void>, Pointer<Utf8> name) statsSetAchievement;

  /// `bool SteamAPI_ISteamUserStats_StoreStats( ISteamUserStats* )`
  final bool Function(Pointer<Void>) statsStoreStats;

  /// `int SteamAPI_ISteamUserStats_GetAchievementIcon( ISteamUserStats*,
  /// const char *pchName )`
  final int Function(Pointer<Void>, Pointer<Utf8> name) statsGetAchievementIcon;

  /// `const char *SteamAPI_ISteamUserStats_GetAchievementDisplayAttribute(
  /// ISteamUserStats*, const char *pchName, const char *pchKey )`
  final Pointer<Utf8> Function(
    Pointer<Void>,
    Pointer<Utf8> name,
    Pointer<Utf8> key,
  )
  statsGetAchievementDisplayAttribute;

  /// `bool SteamAPI_ISteamUserStats_IndicateAchievementProgress(
  /// ISteamUserStats*, const char *pchName, uint32 nCurProgress,
  /// uint32 nMaxProgress )`
  final bool Function(Pointer<Void>, Pointer<Utf8> name, int current, int max)
  statsIndicateAchievementProgress;

  /// `uint32 SteamAPI_ISteamUserStats_GetNumAchievements( ISteamUserStats* )`
  final int Function(Pointer<Void>) statsGetNumAchievements;

  /// `const char *SteamAPI_ISteamUserStats_GetAchievementName(
  /// ISteamUserStats*, uint32 iAchievement )`
  final Pointer<Utf8> Function(Pointer<Void>, int index)
  statsGetAchievementName;

  /// `bool SteamAPI_ISteamUserStats_ResetAllStats( ISteamUserStats*,
  /// bool bAchievementsToo )`
  final bool Function(Pointer<Void>, bool achievementsToo) statsResetAllStats;

  /// `SteamAPICall_t SteamAPI_ISteamUserStats_FindLeaderboard(
  /// ISteamUserStats*, const char *pchLeaderboardName )`
  final int Function(Pointer<Void>, Pointer<Utf8> name) statsFindLeaderboard;

  /// `SteamAPICall_t SteamAPI_ISteamUserStats_DownloadLeaderboardEntries(
  /// ISteamUserStats*, SteamLeaderboard_t, ELeaderboardDataRequest,
  /// int nRangeStart, int nRangeEnd )`
  final int Function(
    Pointer<Void>,
    int leaderboard,
    int request,
    int start,
    int end,
  )
  statsDownloadLeaderboardEntries;

  /// `bool SteamAPI_ISteamUserStats_GetDownloadedLeaderboardEntry(
  /// ISteamUserStats*, SteamLeaderboardEntries_t, int index,
  /// LeaderboardEntry_t *pLeaderboardEntry, int32 *pDetails, int cDetailsMax )`
  final bool Function(
    Pointer<Void>,
    int entries,
    int index,
    Pointer<LeaderboardEntryT> entry,
    Pointer<Int32> details,
    int detailsMax,
  )
  statsGetDownloadedLeaderboardEntry;

  /// `SteamAPICall_t SteamAPI_ISteamUserStats_UploadLeaderboardScore(
  /// ISteamUserStats*, SteamLeaderboard_t, ELeaderboardUploadScoreMethod,
  /// int32 nScore, const int32 *pScoreDetails, int cScoreDetailsCount )`
  final int Function(
    Pointer<Void>,
    int leaderboard,
    int method,
    int score,
    Pointer<Int32> details,
    int detailsCount,
  )
  statsUploadLeaderboardScore;

  /// `bool SteamAPI_ISteamRemoteStorage_FileWrite( ISteamRemoteStorage*,
  /// const char *pchFile, const void *pvData, int32 cubData )`
  final bool Function(
    Pointer<Void>,
    Pointer<Utf8> file,
    Pointer<Void> data,
    int size,
  )
  storageFileWrite;

  /// `int32 SteamAPI_ISteamRemoteStorage_FileRead( ISteamRemoteStorage*,
  /// const char *pchFile, void *pvData, int32 cubDataToRead )`
  final int Function(
    Pointer<Void>,
    Pointer<Utf8> file,
    Pointer<Void> data,
    int size,
  )
  storageFileRead;

  /// `bool SteamAPI_ISteamRemoteStorage_FileDelete( ISteamRemoteStorage*,
  /// const char *pchFile )`
  final bool Function(Pointer<Void>, Pointer<Utf8> file) storageFileDelete;

  /// `bool SteamAPI_ISteamRemoteStorage_FileExists( ISteamRemoteStorage*,
  /// const char *pchFile )`
  final bool Function(Pointer<Void>, Pointer<Utf8> file) storageFileExists;

  /// `int32 SteamAPI_ISteamRemoteStorage_GetFileSize( ISteamRemoteStorage*,
  /// const char *pchFile )`
  final int Function(Pointer<Void>, Pointer<Utf8> file) storageGetFileSize;

  /// `int64 SteamAPI_ISteamRemoteStorage_GetFileTimestamp(
  /// ISteamRemoteStorage*, const char *pchFile )`
  final int Function(Pointer<Void>, Pointer<Utf8> file) storageGetFileTimestamp;
}

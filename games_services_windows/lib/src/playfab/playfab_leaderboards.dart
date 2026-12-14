import 'dart:convert';

import 'package:games_services_platform_interface/models.dart';

import 'playfab_client.dart';

/// Leaderboards backed by PlayFab Statistics v2 and Leaderboards v2.
///
/// `submitScore` writes the statistic named like the leaderboard. The
/// developer links a leaderboard of the same name to that statistic in
/// PlayFab (Game Manager > Progression). The legacy statistics API is not
/// used.
///
/// Endpoints (all take the entity token):
/// - https://learn.microsoft.com/rest/api/playfab/progression/statistics/update-statistics
/// - https://learn.microsoft.com/rest/api/playfab/progression/leaderboards/get-leaderboard
/// - https://learn.microsoft.com/rest/api/playfab/progression/leaderboards/get-leaderboard-around-entity
/// - https://learn.microsoft.com/rest/api/playfab/progression/leaderboards/get-friend-leaderboard-for-entity
/// - https://learn.microsoft.com/rest/api/playfab/progression/leaderboards/get-leaderboard-for-entities
class PlayFabLeaderboards {
  PlayFabLeaderboards(this._client);

  final PlayFabClient _client;

  // GetLeaderboard: PageSize is 1..100.
  static const _maxPageSize = 100;

  Future<String?> submitScore(Score score) async {
    final name = _idOf(score.windowsLeaderboardID);
    final value = score.value;
    if (value == null) {
      throw ArgumentError.notNull('score.value');
    }
    await _client.entity('/Statistic/UpdateStatistics', {
      'Statistics': [
        {
          'Name': name,
          'Scores': ['$value'],
        },
      ],
    });
    return null;
  }

  Future<String?> loadScores({
    required String leaderboardID,
    required bool playerCentered,
    required PlayerScope scope,
    required int maxResults,
  }) async {
    final name = _idOf(leaderboardID);
    if (maxResults < 1) {
      throw ArgumentError.value(
        maxResults,
        'maxResults',
        'Must be at least 1.',
      );
    }
    final count = maxResults.clamp(1, _maxPageSize);
    final Map<String, dynamic> data;
    if (scope == PlayerScope.friendsOnly) {
      // PlayFab lists at most 25 friends and takes no page size.
      data = await _client.entity(
        '/Leaderboard/GetFriendLeaderboardForEntity',
        {'LeaderboardName': name},
      );
    } else if (playerCentered) {
      data = await _client.entity('/Leaderboard/GetLeaderboardAroundEntity', {
        'LeaderboardName': name,
        // The count is in addition to the player's own row.
        'MaxSurroundingEntries': count - 1,
      });
    } else {
      data = await _client.entity('/Leaderboard/GetLeaderboard', {
        'LeaderboardName': name,
        'StartingPosition': 1,
        'PageSize': count,
      });
    }
    return jsonEncode([
      for (final row in _rankings(data).take(count)) _row(row),
    ]);
  }

  /// The player's score, `null` when the player has none.
  Future<int?> getPlayerScore(String leaderboardID) async {
    final row = await _playerRow(_idOf(leaderboardID));
    return row == null ? null : _rawScore(row);
  }

  Future<String?> getPlayerScoreObject(String leaderboardID) async {
    final row = await _playerRow(_idOf(leaderboardID));
    return row == null ? null : jsonEncode(_row(row));
  }

  /// The player's entry in the previous version of the leaderboard.
  /// `null` when the leaderboard has no previous version.
  Future<String?> loadPreviousOccurrence(String leaderboardID) async {
    final name = _idOf(leaderboardID);
    final current = await _forPlayer(name);
    final version = (current['Version'] as num?)?.toInt() ?? 0;
    if (version <= 0) return null;
    final previous = await _forPlayer(name, version: version - 1);
    final rows = _rankings(previous);
    return rows.isEmpty ? null : jsonEncode(_row(rows.first));
  }

  Future<Map<String, dynamic>?> _playerRow(String name) async {
    final rows = _rankings(await _forPlayer(name));
    return rows.isEmpty ? null : rows.first;
  }

  Future<Map<String, dynamic>> _forPlayer(String name, {int? version}) async {
    final entity = await _client.ensureEntityKey();
    return _client.entity('/Leaderboard/GetLeaderboardForEntities', {
      'LeaderboardName': name,
      'EntityIds': [entity.id],
      'Version': ?version,
    });
  }

  List<Map<String, dynamic>> _rankings(Map<String, dynamic> data) => [
    for (final row in (data['Rankings'] as List? ?? const []))
      if (row is Map) row.cast<String, dynamic>(),
  ];

  int _rawScore(Map<String, dynamic> row) {
    final scores = row['Scores'] as List? ?? const [];
    if (scores.isEmpty) return 0;
    return num.tryParse('${scores.first}')?.toInt() ?? 0;
  }

  /// A `LeaderboardScoreData` JSON object.
  Map<String, dynamic> _row(Map<String, dynamic> row) {
    final raw = _rawScore(row);
    final entity = row['Entity'] as Map?;
    final updated = DateTime.tryParse('${row['LastUpdated']}');
    return {
      'rank': (row['Rank'] as num?)?.toInt() ?? 0,
      'displayScore': raw.toString(),
      'rawScore': raw,
      'timestampMillis': updated?.millisecondsSinceEpoch ?? 0,
      'scoreHolder': {
        'playerID': entity?['Id'] as String? ?? '',
        'displayName': row['DisplayName'] as String? ?? '',
        'iconImage': null,
      },
      'token': null,
    };
  }

  String _idOf(String? id) {
    if (id == null || id.isEmpty) {
      throw ArgumentError.value(
        id,
        'windowsLeaderboardID',
        'windowsLeaderboardID must be set to use PlayFab on Windows.',
      );
    }
    return id;
  }
}

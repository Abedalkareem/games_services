import 'dart:convert';

import 'package:games_services_platform_interface/models.dart';

import '../errors.dart';
import 'playfab_client.dart';

/// Title data key holding the achievement definitions (a JSON array).
const achievementsTitleDataKey = 'achievements';

/// User data key holding `{"<id>": completedSteps}` for the signed-in player.
const achievementsProgressKey = 'achievements_progress';

class _Definition {
  _Definition(Map<String, dynamic> json)
    : id = '${json['id']}',
      name = '${json['name'] ?? ''}',
      description = '${json['description'] ?? ''}',
      totalSteps = (json['totalSteps'] as num?)?.toInt() ?? 1,
      lockedImage = json['lockedImage'] as String?,
      unlockedImage = json['unlockedImage'] as String?;

  final String id;
  final String name;
  final String description;
  final int totalSteps;
  final String? lockedImage;
  final String? unlockedImage;
}

/// Achievements stored in PlayFab title data (definitions) and user data
/// (the player's progress).
class PlayFabAchievements {
  PlayFabAchievements(this._client);

  final PlayFabClient _client;

  // Progress updates read the whole progress map and write it back, so they
  // run one after another: two started together keep both changes.
  Future<void> _tail = Future.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<String?> unlock(Achievement achievement) {
    final id = _idOf(achievement);
    return _serialized(() async {
      final definition = await _definition(id);
      final percent = achievement.percentComplete;
      final steps = percent < 100
          ? (definition.totalSteps * percent / 100).round()
          : definition.totalSteps;
      await _update(id, steps, definition.totalSteps);
      return null;
    });
  }

  Future<String?> increment(Achievement achievement) {
    final id = _idOf(achievement);
    return _serialized(() async {
      final definition = await _definition(id);
      final progress = await _progress();
      await _update(
        id,
        (progress[id] ?? 0) + achievement.steps,
        definition.totalSteps,
        current: progress,
      );
      return null;
    });
  }

  Future<String?> setSteps(Achievement achievement) {
    final id = _idOf(achievement);
    return _serialized(() async {
      final definition = await _definition(id);
      await _update(id, achievement.steps, definition.totalSteps);
      return null;
    });
  }

  Future<String?> load({required bool ignoreImages}) async {
    final definitions = await _definitions();
    final progress = await _progress();
    final items = <Map<String, dynamic>>[];
    for (final definition in definitions) {
      final completed = progress[definition.id] ?? 0;
      items.add({
        'id': definition.id,
        'name': definition.name,
        'description': definition.description,
        'lockedImage': await _image(definition.lockedImage, ignoreImages),
        'unlockedImage': await _image(definition.unlockedImage, ignoreImages),
        'completedSteps': completed,
        'totalSteps': definition.totalSteps,
        'unlocked': completed >= definition.totalSteps,
      });
    }
    return jsonEncode(items);
  }

  Future<String?> reset() => _serialized(() async {
    await _write({});
    return null;
  });

  String _idOf(Achievement achievement) {
    final id = achievement.windowsID;
    if (id.isEmpty) {
      throw ArgumentError.value(
        id,
        'windowsID',
        'Achievement.windowsID must be set to use PlayFab on Windows.',
      );
    }
    return id;
  }

  Future<String?> _image(String? url, bool ignoreImages) async {
    if (ignoreImages) return null;
    return _client.downloadImageBase64(url);
  }

  Future<List<_Definition>> _definitions() async {
    final data = await _client.client('/Client/GetTitleData', {
      'Keys': [achievementsTitleDataKey],
    });
    final raw = (data['Data'] as Map?)?[achievementsTitleDataKey];
    if (raw is! String) return const [];
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw _badData('Title data "$achievementsTitleDataKey" is not JSON.');
    }
    if (decoded is! List) {
      throw _badData('Title data "$achievementsTitleDataKey" is not an array.');
    }
    return [
      for (final item in decoded)
        if (item is Map<String, dynamic>) _Definition(item),
    ];
  }

  Future<_Definition> _definition(String id) async {
    for (final definition in await _definitions()) {
      if (definition.id == id) return definition;
    }
    throw windowsError(
      GamesServicesWindowsErrorCode.notFound,
      'No achievement with id "$id" in title data "$achievementsTitleDataKey".',
    );
  }

  Future<Map<String, int>> _progress() async {
    final data = await _client.client('/Client/GetUserData', {
      'Keys': [achievementsProgressKey],
    });
    final entry = (data['Data'] as Map?)?[achievementsProgressKey];
    final raw = entry is Map ? entry['Value'] : null;
    if (raw is! String || raw.isEmpty) return {};
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw _badData('User data "$achievementsProgressKey" is not JSON.');
    }
    if (decoded is! Map) {
      throw _badData('User data "$achievementsProgressKey" is not an object.');
    }
    return {
      for (final e in decoded.entries)
        if (e.value is num) '${e.key}': (e.value as num).toInt(),
    };
  }

  Future<void> _update(
    String id,
    int steps,
    int totalSteps, {
    Map<String, int>? current,
  }) async {
    final progress = current ?? await _progress();
    progress[id] = steps.clamp(0, totalSteps);
    await _write(progress);
  }

  Future<void> _write(Map<String, int> progress) async {
    await _client.client('/Client/UpdateUserData', {
      'Data': {achievementsProgressKey: jsonEncode(progress)},
    });
  }

  Exception _badData(String message) =>
      windowsError(GamesServicesWindowsErrorCode.requestFailed, message);
}

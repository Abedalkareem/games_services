import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:games_services_platform_interface/models.dart';
import 'package:games_services_windows/src/steam/steam_service.dart';

import '../support.dart';
import 'fake_steam_api.dart';

Future<(FakeSteamApi, SteamService)> signedIn() async {
  final api = FakeSteamApi();
  final service = SteamService(api: api);
  await service.signIn(ignoreImages: true);
  return (api, service);
}

List<SavedGame> _games(String? json) => [
  for (final e in jsonDecode(json!) as List) SavedGame.fromJson(e as Map),
];

Map<String, dynamic> _index(FakeSteamApi api) =>
    jsonDecode(utf8.decode(api.files[savedGamesIndexFile]!))
        as Map<String, dynamic>;

void main() {
  test('save load delete round trip', () async {
    final (api, service) = await signedIn();
    await service.saveGame(
      data: 'level=3',
      name: 'slot1',
      description: 'Cave',
      playedTime: const Duration(seconds: 90),
      coverImage: Uint8List.fromList([9, 8, 7]),
    );
    expect(utf8.decode(api.files['slot1.save']!), 'level=3');
    expect(api.files['slot1.cover.png'], [9, 8, 7]);
    final entry = _index(api)['slot1'] as Map;
    expect(entry['description'], 'Cave');
    expect(entry['playedTimeMillis'], 90000);
    expect(entry['modificationDate'], isA<int>());
    expect(entry['deviceName'], isNotEmpty);

    expect(await service.loadGame(name: 'slot1'), 'level=3');

    final game = _games(await service.getSavedGames()).single;
    expect(game.name, 'slot1');
    expect(game.description, 'Cave');
    expect(game.timePlayed, const Duration(seconds: 90));
    expect(game.coverImage, base64Encode([9, 8, 7]));

    await service.deleteGame(name: 'slot1');
    expect(api.files.keys, [savedGamesIndexFile]);
    expect(_index(api), isEmpty);
    expect(_games(await service.getSavedGames()), isEmpty);
  });

  test('getSavedGames ignoreImages has no cover', () async {
    final (_, service) = await signedIn();
    await service.saveGame(
      data: 'x',
      name: 'a',
      coverImage: Uint8List.fromList([1]),
    );
    final game = _games(await service.getSavedGames(ignoreImages: true)).single;
    expect(game.coverImage, isNull);
  });

  test('a save without a cover has none, and drops an old one', () async {
    final (api, service) = await signedIn();
    await service.saveGame(
      data: 'x',
      name: 'a',
      coverImage: Uint8List.fromList([1]),
    );
    await service.saveGame(data: 'y', name: 'a');
    expect(api.files.containsKey('a.cover.png'), isFalse);
    expect(_games(await service.getSavedGames()).single.coverImage, isNull);
    expect(await service.loadGame(name: 'a'), 'y');
  });

  test('loadGame missing throws not_found', () async {
    final (_, service) = await signedIn();
    expect((await thrown(service.loadGame(name: 'nope'))).code, 'not_found');
  });

  test('rejects unsafe save names', () async {
    final (api, service) = await signedIn();
    for (final name in ['', 'a/b', r'a\b', '..', 'x..y', 'n' * 65]) {
      expect(service.saveGame(data: 'd', name: name), throwsArgumentError);
      expect(service.loadGame(name: name), throwsArgumentError);
      expect(service.deleteGame(name: name), throwsArgumentError);
    }
    expect(api.files, isEmpty);
  });

  test('two concurrent saves keep both in the index', () async {
    final (api, service) = await signedIn();
    await Future.wait([
      service.saveGame(data: '1', name: 'one'),
      service.saveGame(data: '2', name: 'two'),
      service.deleteGame(name: 'zero'),
    ]);
    expect(_index(api).keys, unorderedEquals(['one', 'two']));
  });

  test('a corrupt index is an error, not silently replaced', () async {
    final (api, service) = await signedIn();
    api.files[savedGamesIndexFile] = Uint8List.fromList(utf8.encode('{nope'));
    expect((await thrown(service.getSavedGames())).code, 'request_failed');
    expect(
      (await thrown(service.saveGame(data: 'd', name: 'a'))).code,
      'request_failed',
    );
  });
}

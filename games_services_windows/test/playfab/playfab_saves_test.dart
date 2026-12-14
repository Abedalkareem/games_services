import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:games_services_platform_interface/models.dart';
import 'package:games_services_windows/src/playfab/playfab_service.dart';

import 'playfab_service_auth_test.dart' show thrown;
import 'support.dart';

Future<(FakePlayFab, PlayFabService)> signedIn() async {
  final fake = FakePlayFab();
  final service = fake.service();
  await service.signIn(ignoreImages: true);
  return (fake, service);
}

String _hex(String name) =>
    '${utf8.encode(name).map((b) => b.toRadixString(16).padLeft(2, '0')).join()}.save';

const _indexFile = 'games_services_saves_index.json';

Map<String, dynamic> _index(FakePlayFab fake) =>
    jsonDecode(utf8.decode(fake.files[_indexFile]!)) as Map<String, dynamic>;

List<String> _saveFiles(FakePlayFab fake) =>
    fake.files.keys.where((k) => k != _indexFile).toList();

List<SavedGame> _games(String? json) => [
  for (final e in jsonDecode(json!) as List) SavedGame.fromJson(e as Map),
];

void main() {
  test('saveGame uploads envelope and updates index', () async {
    final (fake, service) = await signedIn();
    await service.saveGame(
      data: 'level=3',
      name: 'slot1',
      description: 'Cave',
      playedTime: const Duration(seconds: 90),
      coverImage: Uint8List.fromList([9, 8, 7]),
    );
    final envelope =
        jsonDecode(utf8.decode(fake.files[_hex('slot1')]!))
            as Map<String, dynamic>;
    expect(envelope['data'], 'level=3');
    expect(envelope['description'], 'Cave');
    expect(envelope['playedTimeMillis'], 90000);
    expect(envelope['coverImage'], base64Encode([9, 8, 7]));
    expect(envelope['deviceName'], isNotEmpty);
    expect(envelope['modificationDate'], isA<int>());

    final entry = _index(fake)['slot1'] as Map;
    expect(entry['description'], 'Cave');
    expect(entry['playedTimeMillis'], 90000);
    expect(entry['modificationDate'], envelope['modificationDate']);
    expect(entry.containsKey('coverImage'), isFalse);
    expect(fake.pendingUploads, isEmpty);
  });

  test('two saves started together both end up in the index', () async {
    final (fake, service) = await signedIn();
    await Future.wait([
      service.saveGame(data: 'a', name: 'one'),
      service.saveGame(data: 'b', name: 'two'),
    ]);
    expect(_index(fake).keys, unorderedEquals(['one', 'two']));
    expect(_saveFiles(fake), unorderedEquals([_hex('one'), _hex('two')]));
  });

  test('loadGame returns data', () async {
    final (_, service) = await signedIn();
    await service.saveGame(data: 'level=3', name: 'slot1');
    expect(await service.loadGame(name: 'slot1'), 'level=3');
  });

  test('loadGame missing throws not_found', () async {
    final (_, service) = await signedIn();
    expect((await thrown(service.loadGame(name: 'nope'))).code, 'not_found');
  });

  test('getSavedGames returns SavedGame json with covers', () async {
    final (_, service) = await signedIn();
    await service.saveGame(
      data: 'x',
      name: 'slot1',
      description: 'Cave',
      playedTime: const Duration(seconds: 5),
      coverImage: Uint8List.fromList([1, 2]),
    );
    final games = _games(await service.getSavedGames());
    expect(games, hasLength(1));
    expect(games.single.name, 'slot1');
    expect(games.single.description, 'Cave');
    expect(games.single.timePlayed, const Duration(seconds: 5));
    expect(games.single.coverImage, base64Encode([1, 2]));
    expect(games.single.deviceName, isNotEmpty);
    expect(games.single.modificationDate, greaterThan(0));
  });

  test('getSavedGames ignoreImages skips the cover downloads', () async {
    final (fake, service) = await signedIn();
    await service.saveGame(
      data: 'x',
      name: 'slot1',
      coverImage: Uint8List.fromList([1, 2]),
    );
    final games = _games(await service.getSavedGames(ignoreImages: true));
    expect(games.single.coverImage, isNull);
    // Only the index file is downloaded, not the save with the cover.
    expect(fake.downloads, hasLength(1));
    expect(fake.downloads.single, contains(_indexFile));
  });

  test('ten saves with descriptions are all listed', () async {
    final (_, service) = await signedIn();
    for (var i = 0; i < 10; i++) {
      await service.saveGame(
        data: 'd$i',
        name: 'slot$i',
        description: 'A long description of save number $i ' * 5,
      );
    }
    final games = _games(await service.getSavedGames(ignoreImages: true));
    expect(games.map((g) => g.name), [for (var i = 0; i < 10; i++) 'slot$i']);
  });

  test('getSavedGames on a fresh profile is empty', () async {
    final (_, service) = await signedIn();
    expect(await service.getSavedGames(), '[]');
  });

  test('deleteGame removes the file and the index entry', () async {
    final (fake, service) = await signedIn();
    await service.saveGame(data: 'a', name: 'one');
    await service.saveGame(data: 'b', name: 'two');
    await service.deleteGame(name: 'one');
    expect(_saveFiles(fake), [_hex('two')]);
    expect(_index(fake).keys, ['two']);
  });

  test('saving again overwrites (last write wins)', () async {
    final (fake, service) = await signedIn();
    await service.saveGame(data: 'a', name: 'one');
    await service.saveGame(data: 'b', name: 'one');
    expect(await service.loadGame(name: 'one'), 'b');
    expect(_index(fake).keys, ['one']);
  });

  test('rejects unsafe save names', () async {
    final (_, service) = await signedIn();
    for (final name in ['', 'a/b', r'a\b', '..', 'a..b', 'x' * 65]) {
      for (final call in [
        () => service.saveGame(data: 'd', name: name),
        () => service.loadGame(name: name),
        () => service.deleteGame(name: name),
      ]) {
        await expectLater(call(), throwsArgumentError);
      }
    }
    await service.saveGame(data: 'd', name: 'x' * 64);
  });

  test('non-ASCII names are stored under a legal file name', () async {
    final (fake, service) = await signedIn();
    await service.saveGame(data: 'd', name: 'حفظ 1');
    expect(_saveFiles(fake).single, matches(RegExp(r'^[A-Za-z0-9()_.\-]+$')));
    expect(await service.loadGame(name: 'حفظ 1'), 'd');
  });

  test('save calls need sign-in', () async {
    final service = FakePlayFab().service();
    expect(
      (await thrown(service.saveGame(data: 'd', name: 'a'))).code,
      'not_signed_in',
    );
  });
}

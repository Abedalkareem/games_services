import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:games_services_windows/src/png.dart';
import 'package:games_services_windows/src/steam/steam_api.dart';

void main() {
  test('encodes a 2x1 image with valid signature and IHDR', () {
    final rgba = Uint8List.fromList([255, 0, 0, 255, 0, 255, 0, 128]);
    final png = encodePng(SteamImage(width: 2, height: 1, rgba: rgba));
    final view = ByteData.sublistView(png);

    expect(png.sublist(0, 8), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    expect(view.getUint32(8), 13);
    expect(String.fromCharCodes(png.sublist(12, 16)), 'IHDR');
    expect(view.getUint32(16), 2); // width
    expect(view.getUint32(20), 1); // height
    expect(png[24], 8); // bit depth
    expect(png[25], 6); // RGBA

    final idatLength = view.getUint32(33);
    expect(String.fromCharCodes(png.sublist(37, 41)), 'IDAT');
    final raw = zlib.decode(png.sublist(41, 41 + idatLength));
    expect(raw, [0, ...rgba]);
    expect(
      String.fromCharCodes(png.sublist(png.length - 8, png.length - 4)),
      'IEND',
    );
    // The CRC of an empty IEND chunk is a fixed, well known value.
    expect(ByteData.sublistView(png).getUint32(png.length - 4), 0xAE426082);
  });

  test('rejects a buffer of the wrong size', () {
    expect(
      () => encodePng(SteamImage(width: 2, height: 2, rgba: Uint8List(3))),
      throwsArgumentError,
    );
  });
}

import 'dart:io';
import 'dart:typed_data';

import 'steam/steam_api.dart';

/// Encodes [image] (RGBA8) as a PNG file.
Uint8List encodePng(SteamImage image) {
  final width = image.width;
  final height = image.height;
  if (width <= 0 || height <= 0 || image.rgba.length != width * height * 4) {
    throw ArgumentError.value(
      image,
      'image',
      'Expected width * height * 4 RGBA bytes with a positive size.',
    );
  }

  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // bit depth
    ..setUint8(9, 6); // colour type: RGBA

  // Every scanline starts with filter type 0 (none).
  final stride = width * 4;
  final raw = Uint8List(height * (stride + 1));
  for (var y = 0; y < height; y++) {
    final out = y * (stride + 1);
    raw[out] = 0;
    raw.setRange(out + 1, out + 1 + stride, image.rgba, y * stride);
  }

  final out = BytesBuilder(copy: false)
    ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    ..add(_chunk('IHDR', header.buffer.asUint8List()))
    ..add(_chunk('IDAT', Uint8List.fromList(zlib.encode(raw))))
    ..add(_chunk('IEND', Uint8List(0)));
  return out.toBytes();
}

Uint8List _chunk(String type, Uint8List data) {
  final typeBytes = type.codeUnits;
  final chunk = Uint8List(12 + data.length);
  final view = ByteData.sublistView(chunk);
  view.setUint32(0, data.length);
  chunk.setRange(4, 8, typeBytes);
  chunk.setRange(8, 8 + data.length, data);
  view.setUint32(8 + data.length, _crc32(chunk, 4, 8 + data.length));
  return chunk;
}

final List<int> _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

int _crc32(Uint8List bytes, int start, int end) {
  var crc = 0xFFFFFFFF;
  for (var i = start; i < end; i++) {
    crc = _crcTable[(crc ^ bytes[i]) & 0xFF] ^ (crc >> 8);
  }
  return crc ^ 0xFFFFFFFF;
}

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:wristforge/core/devices.dart';
import 'package:wristforge/core/facekit.dart';
import 'package:wristforge/core/protocol.dart';

void main() {
  test('SMA smable3 CRC-16/ARC and frame roundtrip', () {
    final frame = SmaProtocol.buildFrame(SmaProtocol.keyPower, SmaProtocol.flagRead);
    expect(frame[0], 0xAB);
    final parsed = SmaProtocol.parseFrame(frame);
    expect(parsed['cmd'], 0x02);
    expect(parsed['key'], 0x03);
    expect(parsed['key_name'], 'POWER');
    expect(parsed['action'], SmaProtocol.flagRead);
  });

  test('Facekit RLE565, raw RGB565 analog needle, and container check', () {
    // 16x16 opaque red block for RLE565
    final rgba = Uint8List(16 * 16 * 4);
    for (int i = 0; i < 16 * 16; i++) {
      rgba[i * 4] = 255;
      rgba[i * 4 + 3] = 255;
    }
    final rle = Facekit.encodeRle565(rgba, 16, 16, alpha: false);
    final rawNeedle = Facekit.encodeRawRgb565(rgba, 16, 16);
    expect(rawNeedle.length, 16 * 16 * 2);

    final bin = Facekit.buildContainer([
      {'type': Facekit.typePreview, 'x': 0, 'y': 0, 'w': 16, 'h': 16, 'alpha': false, 'gravity': 0, 'ignore_black': 4, 'images': [rle]},
      {'type': Facekit.typeBackground, 'x': 0, 'y': 0, 'w': 16, 'h': 16, 'alpha': false, 'gravity': 9, 'ignore_black': 4, 'images': [rle]},
      {'type': Facekit.typeNeedleHour, 'x': 205, 'y': 251, 'w': 16, 'h': 16, 'alpha': false, 'gravity': 36, 'ignore_black': 1, 'bottom_offset': 12, 'left_offset': 8, 'images': [rawNeedle]},
    ]);

    final els = Facekit.checkContainer(bin, device: gs2Device);
    expect(els.length, 3);
    expect(els[2]['ignore_black'], 1);
    expect(els[2]['gravity'], 36);
  });
}

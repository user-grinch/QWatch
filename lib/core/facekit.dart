import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'devices.dart';

/// Pure-Dart SMA smable3 watch face renderer, JieLi PackBits RLE565 codec,
/// raw big-endian RGB565 analog needle encoder, and container validator.
class Facekit {
  static final Map<String, ui.Image> assetImages = {};

  static Future<ui.Image?> preloadAssetImage(String assetPath) async {
    if (assetImages.containsKey(assetPath)) return assetImages[assetPath];
    try {
      final bd = await rootBundle.load(assetPath);
      final codec = await ui.instantiateImageCodec(bd.buffer.asUint8List());
      final frame = await codec.getNextFrame();
      assetImages[assetPath] = frame.image;
      return frame.image;
    } catch (_) {
      return null;
    }
  }
  static const int typePreview = 1;
  static const int typeBackground = 2;
  static const int typeNeedleHour = 3;
  static const int typeNeedleMin = 4;
  static const int typeNeedleSec = 5;
  static const int typeYear = 6;
  static const int typeMonth = 7;
  static const int typeDay = 8;
  static const int typeHour = 9;
  static const int typeMin = 10;
  static const int typeSec = 11;
  static const int typeAmPm = 12;
  static const int typeWeekday = 13;
  static const int typeStep = 14;
  static const int typeHeart = 15;
  static const int typeCalorie = 16;
  static const int typeDistance = 17;
  static const int typeBattery = 18;
  static const int typeHourDivider = 20;
  static const int typeMonthDivider = 21;

  static const List<String> weekNames = ['SUN', 'MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT'];

  static const Map<int, int> digitCount = {
    typeYear: 10,
    typeMonth: 10,
    typeDay: 10,
    typeHour: 10,
    typeMin: 10,
    typeSec: 10,
    typeWeekday: 7,
    typeAmPm: 2,
    typeStep: 10,
    typeHeart: 10,
    typeCalorie: 10,
    typeDistance: 10,
    typeBattery: 10,
  };

  static Color parseColor(dynamic value, [Color fallback = Colors.white]) {
    if (value is Color) return value;
    if (value is String) {
      var hex = value.trim().replaceFirst('#', '');
      if (hex.length == 3) {
        hex = '${hex[0]}${hex[0]}${hex[1]}${hex[1]}${hex[2]}${hex[2]}';
      }
      if (hex.length == 6) {
        final parsed = int.tryParse('FF$hex', radix: 16);
        if (parsed != null) return Color(parsed);
      } else if (hex.length == 8) {
        final parsed = int.tryParse(hex, radix: 16);
        if (parsed != null) return Color(parsed);
      }
    }
    return fallback;
  }

  static String colorToHex(Color c) {
    final r = (c.r * 255).round().clamp(0, 255);
    final g = (c.g * 255).round().clamp(0, 255);
    final b = (c.b * 255).round().clamp(0, 255);
    return '#${r.toRadixString(16).padLeft(2, '0')}${g.toRadixString(16).padLeft(2, '0')}${b.toRadixString(16).padLeft(2, '0')}';
  }

  static String fontFamilyFor(String? style) {
    switch (style) {
      case 'mono':
        return 'NotoSansMono';
      case 'serif':
        return 'NotoSerif';
      default:
        return 'NotoSans';
    }
  }

  static FontWeight fontWeightFor(String? style) {
    return style == 'light' ? FontWeight.w400 : FontWeight.w700;
  }

  // ---------------------------------------------------------------------------
  // JieLi PackBits RLE565 & Raw RGB565 Encoders
  // ---------------------------------------------------------------------------

  static Uint8List encodeRle565(Uint8List rgba, int w, int h, {required bool alpha}) {
    final bpp = alpha ? 3 : 2;
    final rows = <Uint8List>[];
    final rowBuf = BytesBuilder();

    for (int y = 0; y < h; y++) {
      // Build pixel array for row y
      final px = Uint8List(w * bpp);
      for (int x = 0; x < w; x++) {
        final si = (y * w + x) * 4;
        final r = rgba[si];
        final g = rgba[si + 1];
        final b = rgba[si + 2];
        final a = rgba[si + 3];
        final rgb = ((r >> 3) << 11) | ((g >> 2) << 5) | (b >> 3);
        final di = x * bpp;
        if (!alpha) {
          px[di] = (rgb >> 8) & 0xFF;
          px[di + 1] = rgb & 0xFF;
        } else if (a == 0) {
          px[di] = 0;
          px[di + 1] = 0;
          px[di + 2] = 0;
        } else {
          px[di] = a;
          px[di + 1] = (rgb >> 8) & 0xFF;
          px[di + 2] = rgb & 0xFF;
        }
      }

      rowBuf.clear();
      int i = 0;
      bool samePx(int aIdx, int bIdx) {
        final oa = aIdx * bpp;
        final ob = bIdx * bpp;
        for (int k = 0; k < bpp; k++) {
          if (px[oa + k] != px[ob + k]) return false;
        }
        return true;
      }

      int runAt(int j) {
        int k = j;
        while (k < w && (k - j) < 127 && samePx(k, j)) {
          k++;
        }
        return k - j;
      }

      while (i < w) {
        final r = runAt(i);
        if (r >= 3) {
          rowBuf.addByte(0x80 | r);
          final o = i * bpp;
          for (int k = 0; k < bpp; k++) {
            rowBuf.addByte(px[o + k]);
          }
          i += r;
        } else {
          int j = i;
          while (j < w && (j - i) < 127 && runAt(j) < 3) {
            j++;
          }
          final count = j - i;
          rowBuf.addByte(count);
          rowBuf.add(px.sublist(i * bpp, j * bpp));
          i = j;
        }
      }
      rows.add(rowBuf.toBytes());
    }

    final table = Uint8List(h * 4);
    final tbd = ByteData.sublistView(table);
    int off = h * 4;
    for (int y = 0; y < h; y++) {
      final ln = rows[y].length;
      if (ln >= 2048 || off >= (1 << 21)) {
        throw StateError('Image row too large for JieLi row table');
      }
      tbd.setUint32(y * 4, (ln << 21) | off, Endian.little);
      off += ln;
    }

    final out = BytesBuilder()..add(table);
    for (final r in rows) {
      out.add(r);
    }
    final pad = (-out.length) % 4;
    if (pad > 0) out.add(Uint8List(pad));
    return out.toBytes();
  }

  /// Raw uncompressed 2-byte big-endian RGB565 for analog needles (0x0000 = transparent).
  static Uint8List encodeRawRgb565(Uint8List rgba, int w, int h) {
    final out = Uint8List(w * h * 2);
    for (int i = 0; i < w * h; i++) {
      final si = i * 4;
      final a = rgba[si + 3];
      if (a < 128) {
        out[i * 2] = 0;
        out[i * 2 + 1] = 0;
      } else {
        int rgb = ((rgba[si] >> 3) << 11) | ((rgba[si + 1] >> 2) << 5) | (rgba[si + 2] >> 3);
        if (rgb == 0) rgb = 0x0020; // keep opaque black from being transparent
        out[i * 2] = (rgb >> 8) & 0xFF;
        out[i * 2 + 1] = rgb & 0xFF;
      }
    }
    return out;
  }

  /// Build binary SMA watch face container from element records.
  static Uint8List buildContainer(List<Map<String, dynamic>> elements, {int imageFormat = 1}) {
    int nimg = 0;
    for (final e in elements) {
      nimg += (e['images'] as List<Uint8List>).length;
    }
    final hdr = Uint8List(4);
    final hbd = ByteData.sublistView(hdr);
    hbd.setUint16(0, nimg, Endian.little);
    hbd.setUint8(2, elements.length);
    hbd.setUint8(3, imageFormat);

    int off = 4 + 20 * elements.length + 4 * nimg;
    final recs = BytesBuilder();
    final sizes = BytesBuilder();
    final blobs = BytesBuilder();
    int idx = 0;

    for (final e in elements) {
      final imgs = e['images'] as List<Uint8List>;
      final rec = Uint8List(20);
      final rbd = ByteData.sublistView(rec);
      final alpha = (e['alpha'] as bool?) ?? false;
      rbd.setUint32(0, off, Endian.little);
      rbd.setUint16(4, idx, Endian.little);
      rbd.setUint16(6, e['w'] as int, Endian.little);
      rbd.setUint16(8, e['h'] as int, Endian.little);
      rbd.setInt16(10, e['x'] as int, Endian.little);
      rbd.setInt16(12, e['y'] as int, Endian.little);
      rbd.setUint8(14, imgs.length);
      rbd.setUint8(15, (e['type'] as int) | (alpha ? 0x80 : 0));
      rbd.setUint8(16, (e['gravity'] as int?) ?? 9);
      rbd.setUint8(17, (e['ignore_black'] as int?) ?? 4);
      rbd.setUint8(18, (e['bottom_offset'] as int?) ?? 0);
      rbd.setUint8(19, (e['left_offset'] as int?) ?? 0);
      recs.add(rec);

      for (final im in imgs) {
        final sb = Uint8List(4);
        ByteData.sublistView(sb).setUint32(0, im.length, Endian.little);
        sizes.add(sb);
        blobs.add(im);
        off += im.length;
      }
      idx += imgs.length;
    }

    return (BytesBuilder()
          ..add(hdr)
          ..add(recs.toBytes())
          ..add(sizes.toBytes())
          ..add(blobs.toBytes()))
        .toBytes();
  }

  /// Validate a compiled SMA watch face container before BLE upload.
  static List<Map<String, dynamic>> checkContainer(Uint8List data, {DeviceProfile? device}) {
    final maxW = device?.width ?? 454;
    final maxH = device?.bgHeight ?? 503;
    final bd = ByteData.sublistView(data);
    final nimg = bd.getUint16(0, Endian.little);
    final nel = bd.getUint8(2);
    int sumSizes = 0;
    final sizes = List<int>.generate(nimg, (i) {
      final s = bd.getUint32(4 + nel * 20 + i * 4, Endian.little);
      sumSizes += s;
      return s;
    });
    if (4 + nel * 20 + nimg * 4 + sumSizes != data.length) {
      throw const FormatException('Watch face size fields do not match file length');
    }
    int pos = 4 + nel * 20 + nimg * 4;
    final els = <Map<String, dynamic>>[];
    for (int i = 0; i < nel; i++) {
      final ro = 4 + i * 20;
      final off = bd.getUint32(ro, Endian.little);
      final idx = bd.getUint16(ro + 4, Endian.little);
      final w = bd.getUint16(ro + 6, Endian.little);
      final h = bd.getUint16(ro + 8, Endian.little);
      final x = bd.getInt16(ro + 10, Endian.little);
      final y = bd.getInt16(ro + 12, Endian.little);
      final cnt = bd.getUint8(ro + 14);
      final typ = bd.getUint8(ro + 15);
      final grav = bd.getUint8(ro + 16);
      final ignoreBlack = bd.getUint8(ro + 17);
      if (off != pos) throw FormatException('Element $i offset $off != expected $pos');
      final t = typ & 0x7F;
      final alpha = (typ & 0x80) != 0;
      if (digitCount.containsKey(t) && cnt != digitCount[t]) {
        throw FormatException('Element $i (type $t) has $cnt images, needs ${digitCount[t]}');
      }
      if (t != typePreview && t != typeNeedleHour && t != typeNeedleMin && t != typeNeedleSec) {
        if (x < 0 || y < 0 || x + w > maxW || y + h > maxH) {
          throw FormatException('Element $i (type $t) out of screen bounds ($maxW x $maxH)');
        }
      }
      for (int k = 0; k < cnt; k++) {
        final sz = sizes[idx + k];
        if (ignoreBlack != 4) {
          final expected = w * h * (alpha ? 3 : 2);
          if (sz < expected) {
            throw FormatException('Element $i raw image $k too short ($sz < $expected)');
          }
        }
        pos += sz;
      }
      els.add({'type': t, 'alpha': alpha, 'x': x, 'y': y, 'w': w, 'h': h, 'images': cnt, 'gravity': grav, 'ignore_black': ignoreBlack});
    }
    return els;
  }

  // ---------------------------------------------------------------------------
  // Canvas Drawing (shared between live Flutter UI preview & .bin compiler)
  // ---------------------------------------------------------------------------

  static void paintFace(
    Canvas canvas,
    Map<String, dynamic> spec,
    DeviceProfile dev, {
    bool drawDynamicSamples = true,
    ui.Image? customBgImage,
  }) {
    final w = dev.width.toDouble();
    final h = dev.height.toDouble();
    final colors = (spec['colors'] as Map<String, dynamic>?) ?? const {};
    final bgCol = parseColor(colors['bg'], const Color(0xFF060608));
    final bg2Col = parseColor(colors['bg2'], const Color(0xFF1A1E28));
    final accent = parseColor(colors['accent'], const Color(0xFF4F46E5));
    final primary = parseColor(colors['primary'], Colors.white);
    final secondary = parseColor(colors['secondary'], const Color(0xFFC8C2BD));
    final muted = parseColor(colors['muted'], const Color(0xFF6E7688));

    final bgSpec = (spec['background'] as Map<String, dynamic>?) ?? const {};
    final bgType = (bgSpec['type'] as String?) ?? 'radial';
    final effectiveBg1 = bgSpec['color1'] != null ? parseColor(bgSpec['color1'], bgCol) : bgCol;
    final effectiveBg2 = bgSpec['color2'] != null ? parseColor(bgSpec['color2'], bg2Col) : bg2Col;
    final bgAngleDeg = ((bgSpec['angle'] as num?) ?? 135).toDouble();
    final bgIntensity = ((bgSpec['intensity'] as num?) ?? 0.65).toDouble().clamp(0.05, 1.0);
    final bgVignette = ((bgSpec['vignette'] as num?) ?? 0.0).toDouble().clamp(0.0, 0.9);

    // 1. Background fill
    final rect = Rect.fromLTWH(0, 0, w, h);
    final bgAssetPath = bgSpec['asset']?.toString();
    final bgAssetImg = bgAssetPath != null ? assetImages[bgAssetPath] : null;
    final resolvedBgImg = customBgImage ?? bgAssetImg;
    if (resolvedBgImg != null) {
      canvas.drawRect(rect, Paint()..color = effectiveBg1);
      final blur = ((bgSpec['blur'] as num?) ?? 0.0).toDouble().clamp(0.0, 18.0);
      final fitMode = (bgSpec['fit'] as String?) == 'contain' ? BoxFit.contain : BoxFit.cover;
      if (blur > 0.2) {
        canvas.saveLayer(rect, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur));
        paintImage(canvas: canvas, rect: rect, image: resolvedBgImg, fit: fitMode);
        canvas.restore();
      } else {
        paintImage(canvas: canvas, rect: rect, image: resolvedBgImg, fit: fitMode);
      }
      final tint = ((bgSpec['tint'] as num?) ?? 0.0).toDouble().clamp(0.0, 0.75);
      if (tint > 0.01) {
        canvas.drawRect(rect, Paint()..color = accent.withValues(alpha: tint));
      }
      final dim = ((bgSpec['dim'] as num?) ?? (customBgImage != null ? 0.35 : 0.0)).toDouble().clamp(0.0, 0.9);
      if (dim > 0.01) {
        canvas.drawRect(rect, Paint()..color = Colors.black.withValues(alpha: dim));
      }
    } else {
      _paintProceduralBackdrop(
        canvas,
        rect,
        bgType,
        effectiveBg1,
        effectiveBg2,
        accent,
        bgAngleDeg,
        bgIntensity,
      );
    }

    if (bgVignette > 0.01) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: Alignment.center,
            radius: 0.78,
            colors: [
              Colors.transparent,
              Colors.black.withValues(alpha: bgVignette),
            ],
            stops: const [0.35, 1.0],
          ).createShader(rect),
      );
    }

    // 2. Bezel
    final bezel = (spec['bezel'] as Map<String, dynamic>?) ?? const {};
    if (bezel['ring'] == true) {
      final p = Paint()
        ..color = accent.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3;
      if (dev.isRound) {
        canvas.drawOval(Rect.fromLTWH(8, 8, w - 16, h - 16), p);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(8, 8, w - 16, h - 16), Radius.circular((dev.cornerRadius - 6).toDouble())),
          p,
        );
      }
    }
    if (bezel['ticks'] == true) {
      final cx = w / 2;
      final cy = h / 2;
      final r = math.min(w, h) / 2 - 14;
      for (int i = 0; i < 60; i++) {
        final ang = (i * 6 - 90) * math.pi / 180;
        final isHr = i % 5 == 0;
        final r1 = r - (isHr ? 14 : 6);
        canvas.drawLine(
          Offset(cx + r1 * math.cos(ang), cy + r1 * math.sin(ang)),
          Offset(cx + r * math.cos(ang), cy + r * math.sin(ang)),
          Paint()
            ..color = isHr ? primary.withValues(alpha: 0.85) : muted.withValues(alpha: 0.5)
            ..strokeWidth = isHr ? 3 : 1.5
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    // 3. Layers
    final layers = (spec['layers'] as List<dynamic>?) ?? const [];
    for (final rawLayer in layers) {
      final layer = rawLayer as Map<String, dynamic>;
      if (layer['visible'] == false) continue;
      final kind = (layer['kind'] as String?) ?? '';
      final x = ((layer['x'] as num?) ?? 0).toDouble();
      final y = ((layer['y'] as num?) ?? 0).toDouble();
      final lw = ((layer['w'] as num?) ?? 100).toDouble();
      final lh = ((layer['h'] as num?) ?? 40).toDouble();
      final col = layer['color'] != null ? parseColor(layer['color'], primary) : primary;
      final fontStyle = (layer['font'] as String?) ?? 'condensed';
      final fontSize = ((layer['font_size'] as num?) ?? 32).toDouble();

      // Optional card backdrop
      if (layer['card_bg'] == true) {
        final pad = ((layer['card_pad'] as num?) ?? 8).toDouble();
        final cardCol = parseColor(layer['card_color'], const Color(0xFF141820));
        final cr = RRect.fromRectAndRadius(
          Rect.fromLTWH(x - pad, y - pad, lw + pad * 2, lh + pad * 2),
          const Radius.circular(14),
        );
        canvas.drawRRect(cr, Paint()..color = cardCol.withValues(alpha: 0.72));
        canvas.drawRRect(
          cr,
          Paint()
            ..color = accent.withValues(alpha: 0.28)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
      }

      if (kind == 'divider') {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x, y, lw, math.max(2, lh)), Radius.circular(math.max(1, lh / 2))),
          Paint()..color = col.withValues(alpha: 0.88),
        );
      } else if (kind == 'progress_bar') {
        final pct = ((layer['value'] as num?) ?? 0.76).toDouble().clamp(0.0, 1.0);
        final track = parseColor(layer['track_color'], const Color(0xFF232834));
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, lw, lh), Radius.circular(lh / 2)), Paint()..color = track.withValues(alpha: 0.85));
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, math.max(lh, lw * pct), lh), Radius.circular(lh / 2)), Paint()..color = col);
      } else if (kind == 'arc_ring') {
        _drawArcRings(canvas, layer, accent);
      } else if (kind == 'dial_numerals') {
        _drawDialNumerals(canvas, layer, primary, accent);
      } else if (kind == 'pill_badge') {
        _drawPillBadge(canvas, layer, primary, accent);
      } else if (kind == 'text') {
        _drawCenteredText(canvas, (layer['text'] ?? 'QWATCH').toString(), Rect.fromLTWH(x, y, lw, lh), col, fontSize, fontStyle);
      } else if (kind == 'time_digital' && drawDynamicSamples) {
        final colonCol = layer['colon_color'] != null ? parseColor(layer['colon_color'], accent) : accent;
        final text = '10:09';
        _drawCenteredText(canvas, text, Rect.fromLTWH(x, y, lw, lh), col, fontSize, fontStyle, accentColon: colonCol);
      } else if (kind == 'time_stacked' && drawDynamicSamples) {
        final hrCol = layer['hour_color'] != null ? parseColor(layer['hour_color'], primary) : primary;
        final minCol = layer['minute_color'] != null ? parseColor(layer['minute_color'], accent) : accent;
        _drawCenteredText(canvas, '10', Rect.fromLTWH(x, y, lw, lh * 0.5), hrCol, fontSize, fontStyle);
        _drawCenteredText(canvas, '09', Rect.fromLTWH(x, y + lh * 0.48, lw, lh * 0.52), minCol, fontSize, fontStyle);
      } else if (kind == 'seconds' && drawDynamicSamples) {
        _drawCenteredText(canvas, ':30', Rect.fromLTWH(x, y, lw, lh), col, fontSize, fontStyle);
      } else if (kind == 'date' && drawDynamicSamples) {
        _drawCenteredText(canvas, '12-19', Rect.fromLTWH(x, y, lw, lh), col, fontSize, fontStyle);
      } else if (kind == 'weekday' && drawDynamicSamples) {
        _drawCenteredText(canvas, 'SAT', Rect.fromLTWH(x, y, lw, lh), col, fontSize, fontStyle);
      } else if (kind == 'ampm' && drawDynamicSamples) {
        _drawCenteredText(canvas, 'AM', Rect.fromLTWH(x, y, lw, lh), col, fontSize, fontStyle);
      } else if (const {'steps', 'heart_rate', 'calories', 'distance', 'battery'}.contains(kind)) {
        const defaults = {
          'steps': ('STEPS', '8420'),
          'heart_rate': ('BPM', '74'),
          'calories': ('KCAL', '420'),
          'distance': ('KM', '62'),
          'battery': ('BAT', '86'),
        };
        final (defLbl, sampleVal) = defaults[kind]!;
        final lbl = (layer['label'] ?? defLbl).toString();
        final lblH = lbl.isNotEmpty ? 18.0 : 0.0;
        if (lbl.isNotEmpty) {
          final lblCol = layer['label_color'] != null ? parseColor(layer['label_color'], muted) : muted;
          _drawCenteredText(canvas, lbl, Rect.fromLTWH(x, y, lw, lblH), lblCol, 13, 'semi');
        }
        if (drawDynamicSamples) {
          _drawCenteredText(canvas, sampleVal, Rect.fromLTWH(x, y + lblH, lw, math.max(16, lh - lblH)), col, math.min(fontSize, lh - lblH), fontStyle);
        }
      } else if (kind == 'analog_hands' && drawDynamicSamples) {
        final cx = x + lw / 2;
        final cy = y + lh / 2;
        final radius = math.min(lw, lh) / 2;
        final handStyle = (layer['hand_style'] as String?) ?? 'baton';
        final hrCol = layer['hour_color'] != null ? parseColor(layer['hour_color'], primary) : primary;
        final minCol = layer['minute_color'] != null ? parseColor(layer['minute_color'], secondary) : primary;
        final secCol = layer['second_color'] != null ? parseColor(layer['second_color'], accent) : accent;
        _drawPreviewHand(canvas, cx, cy, radius * 0.56, 10, -55, hrCol, handStyle);
        _drawPreviewHand(canvas, cx, cy, radius * 0.80, 7, 54, minCol, handStyle);
        _drawPreviewHand(canvas, cx, cy, radius * 0.88, 3, 180, secCol, handStyle, isSecond: true);
        canvas.drawCircle(Offset(cx, cy), 6, Paint()..color = secCol);
        canvas.drawCircle(
          Offset(cx, cy),
          6,
          Paint()
            ..color = const Color(0xFF1C2026)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    }
  }

  static void _paintProceduralBackdrop(
    Canvas canvas,
    Rect rect,
    String bgType,
    Color bgCol,
    Color bg2Col,
    Color accent,
    double angleDeg,
    double intensity,
  ) {
    final w = rect.width;
    final h = rect.height;
    final rad = angleDeg * math.pi / 180;
    final beginAlign = Alignment(-math.cos(rad), -math.sin(rad));
    final endAlign = Alignment(math.cos(rad), math.sin(rad));

    if (bgType == 'solid') {
      canvas.drawRect(rect, Paint()..color = bgCol);
      return;
    }

    if (bgType == 'linear') {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: beginAlign,
            end: endAlign,
            colors: [bg2Col, bgCol],
          ).createShader(rect),
      );
      return;
    }

    if (bgType == 'diagonal') {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: beginAlign,
            end: endAlign,
            colors: [accent.withValues(alpha: 0.65 * intensity), bg2Col, bgCol],
          ).createShader(rect),
      );
      return;
    }

    if (bgType == 'aurora') {
      canvas.drawRect(rect, Paint()..color = bgCol);
      canvas.drawCircle(
        Offset(w * 0.22, h * 0.20),
        w * 0.72,
        Paint()
          ..shader = RadialGradient(
            colors: [accent.withValues(alpha: 0.65 * intensity), accent.withValues(alpha: 0.0)],
          ).createShader(Rect.fromCircle(center: Offset(w * 0.22, h * 0.20), radius: w * 0.72)),
      );
      canvas.drawCircle(
        Offset(w * 0.82, h * 0.80),
        w * 0.70,
        Paint()
          ..shader = RadialGradient(
            colors: [bg2Col.withValues(alpha: 0.95 * intensity), bg2Col.withValues(alpha: 0.0)],
          ).createShader(Rect.fromCircle(center: Offset(w * 0.82, h * 0.80), radius: w * 0.70)),
      );
      return;
    }

    if (bgType == 'sunset') {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              bgCol,
              bg2Col,
              accent.withValues(alpha: 0.75 * intensity),
              bgCol,
            ],
            stops: const [0.0, 0.42, 0.68, 1.0],
          ).createShader(rect),
      );
      return;
    }

    if (bgType == 'nebula') {
      canvas.drawRect(rect, Paint()..color = bgCol);
      final blobs = [
        (Offset(w * 0.25, h * 0.30), w * 0.65, accent.withValues(alpha: 0.55 * intensity)),
        (Offset(w * 0.78, h * 0.62), w * 0.60, bg2Col.withValues(alpha: 0.85 * intensity)),
        (Offset(w * 0.50, h * 0.85), w * 0.50, accent.withValues(alpha: 0.32 * intensity)),
      ];
      for (final b in blobs) {
        canvas.drawCircle(
          b.$1,
          b.$2,
          Paint()
            ..shader = RadialGradient(
              colors: [b.$3, Colors.transparent],
            ).createShader(Rect.fromCircle(center: b.$1, radius: b.$2)),
        );
      }
      _drawStars(canvas, w, h, intensity * 0.75);
      return;
    }

    if (bgType == 'spotlight') {
      canvas.drawRect(rect, Paint()..color = bgCol);
      final topCenter = Offset(w * 0.5, -h * 0.05);
      canvas.drawCircle(
        topCenter,
        h * 0.95,
        Paint()
          ..shader = RadialGradient(
            colors: [
              accent.withValues(alpha: 0.65 * intensity),
              bg2Col.withValues(alpha: 0.55 * intensity),
              Colors.transparent,
            ],
            stops: const [0.0, 0.45, 1.0],
          ).createShader(Rect.fromCircle(center: topCenter, radius: h * 0.95)),
      );
      return;
    }

    if (bgType == 'duotone') {
      canvas.drawRect(rect, Paint()..color = bgCol);
      canvas.save();
      canvas.translate(w / 2, h / 2);
      canvas.rotate(rad);
      canvas.drawRect(
        Rect.fromLTRB(-w * 1.5, -h * 1.5, w * 1.5, 0),
        Paint()..color = bg2Col,
      );
      canvas.drawLine(
        Offset(-w * 1.5, 0),
        Offset(w * 1.5, 0),
        Paint()
          ..color = accent.withValues(alpha: 0.85 * intensity)
          ..strokeWidth = 3,
      );
      canvas.restore();
      return;
    }

    // Base radial backdrop for all texture/geometry styles
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: Alignment.center,
          radius: 0.80,
          colors: [bg2Col, bgCol],
        ).createShader(rect),
    );

    if (bgType == 'cyber_grid') {
      final gridP = Paint()
        ..color = accent.withValues(alpha: 0.24 * intensity)
        ..strokeWidth = 1.1;
      for (double gx = 0; gx < w; gx += 28) {
        canvas.drawLine(Offset(gx, 0), Offset(gx, h), gridP);
      }
      for (double gy = 0; gy < h; gy += 28) {
        canvas.drawLine(Offset(0, gy), Offset(w, gy), gridP);
      }
    } else if (bgType == 'sunburst') {
      final rayP = Paint()
        ..color = accent.withValues(alpha: 0.20 * intensity)
        ..strokeWidth = 1.8;
      final c = Offset(w / 2, h / 2);
      for (int i = 0; i < 36; i++) {
        final a = i * math.pi / 18;
        canvas.drawLine(c, Offset(c.dx + math.cos(a) * w, c.dy + math.sin(a) * h), rayP);
      }
    } else if (bgType == 'concentric') {
      final ringP = Paint()
        ..color = accent.withValues(alpha: 0.28 * intensity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      final c = Offset(w / 2, h / 2);
      for (double r = 32; r < math.max(w, h) * 0.72; r += 30) {
        canvas.drawCircle(c, r, ringP);
      }
    } else if (bgType == 'dots') {
      final dotP = Paint()..color = accent.withValues(alpha: 0.34 * intensity);
      for (double dy = 14; dy < h; dy += 20) {
        for (double dx = 14; dx < w; dx += 20) {
          canvas.drawCircle(Offset(dx, dy), 2.1, dotP);
        }
      }
    } else if (bgType == 'carbon') {
      final p1 = Paint()
        ..color = Colors.white.withValues(alpha: 0.10 * intensity)
        ..strokeWidth = 4;
      final p2 = Paint()
        ..color = accent.withValues(alpha: 0.08 * intensity)
        ..strokeWidth = 2;
      for (double d = -h; d < w + h; d += 14) {
        canvas.drawLine(Offset(d, 0), Offset(d - h, h), p1);
        canvas.drawLine(Offset(d, 0), Offset(d + h, h), p2);
      }
    } else if (bgType == 'hex_mesh') {
      final hexP = Paint()
        ..color = accent.withValues(alpha: 0.26 * intensity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;
      const double r = 22;
      final dx = r * 1.5;
      final dy = r * math.sqrt(3);
      int col = 0;
      for (double x = -r; x < w + r * 2; x += dx) {
        final yOff = (col % 2 == 1) ? dy / 2 : 0.0;
        for (double y = -r + yOff; y < h + r * 2; y += dy) {
          final path = Path();
          for (int i = 0; i < 6; i++) {
            final a = (60 * i) * math.pi / 180;
            final px = x + r * math.cos(a);
            final py = y + r * math.sin(a);
            if (i == 0) {
              path.moveTo(px, py);
            } else {
              path.lineTo(px, py);
            }
          }
          path.close();
          canvas.drawPath(path, hexP);
        }
        col++;
      }
    } else if (bgType == 'waves') {
      for (int i = 0; i < 7; i++) {
        final baseY = h * (0.18 + i * 0.12);
        final path = Path()..moveTo(0, baseY);
        for (double x = 0; x <= w; x += 12) {
          final y = baseY + math.sin((x / w) * math.pi * 2.5 + i * 0.9 + rad) * 18;
          path.lineTo(x, y);
        }
        canvas.drawPath(
          path,
          Paint()
            ..color = accent.withValues(alpha: (0.14 + i * 0.03) * intensity)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0,
        );
      }
    } else if (bgType == 'topography') {
      final topoP = Paint()
        ..color = accent.withValues(alpha: 0.26 * intensity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3;
      final c1 = Offset(w * 0.32, h * 0.36);
      final c2 = Offset(w * 0.74, h * 0.72);
      for (int i = 1; i <= 9; i++) {
        final path = Path();
        final r = i * 24.0;
        for (int s = 0; s <= 48; s++) {
          final a = (s / 48) * math.pi * 2;
          final wobble = 1.0 + 0.14 * math.sin(a * 3 + i) + 0.08 * math.cos(a * 5);
          final px = c1.dx + math.cos(a) * r * wobble;
          final py = c1.dy + math.sin(a) * r * 0.82 * wobble;
          if (s == 0) {
            path.moveTo(px, py);
          } else {
            path.lineTo(px, py);
          }
        }
        path.close();
        canvas.drawPath(path, topoP);
      }
      for (int i = 1; i <= 5; i++) {
        canvas.drawOval(Rect.fromCenter(center: c2, width: i * 44.0, height: i * 32.0), topoP);
      }
    } else if (bgType == 'starfield') {
      _drawStars(canvas, w, h, intensity);
    } else if (bgType == 'brushed_metal') {
      final c = Offset(w / 2, h / 2);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = SweepGradient(
            center: Alignment.center,
            colors: [
              bgCol,
              bg2Col,
              Colors.white.withValues(alpha: 0.18 * intensity),
              bgCol,
              bg2Col,
              Colors.white.withValues(alpha: 0.14 * intensity),
              bgCol,
            ],
          ).createShader(rect),
      );
      final grooveP = Paint()
        ..color = Colors.white.withValues(alpha: 0.07 * intensity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      for (double r = 10; r < math.max(w, h) * 0.75; r += 6) {
        canvas.drawCircle(c, r, grooveP);
      }
    } else if (bgType == 'circuit') {
      final traceP = Paint()
        ..color = accent.withValues(alpha: 0.28 * intensity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round;
      final padP = Paint()..color = accent.withValues(alpha: 0.45 * intensity);
      final step = 44.0;
      for (double y = 26; y < h; y += step) {
        for (double x = 22; x < w; x += step) {
          final seed = ((x * 7 + y * 13).round()) % 4;
          if (seed == 0) {
            canvas.drawLine(Offset(x, y), Offset(x + step * 0.7, y), traceP);
            canvas.drawCircle(Offset(x, y), 3.0, padP);
          } else if (seed == 1) {
            canvas.drawLine(Offset(x, y), Offset(x, y + step * 0.7), traceP);
            canvas.drawCircle(Offset(x, y + step * 0.7), 3.0, padP);
          } else if (seed == 2) {
            final p = Path()
              ..moveTo(x, y)
              ..lineTo(x + step * 0.4, y)
              ..lineTo(x + step * 0.7, y + step * 0.35);
            canvas.drawPath(p, traceP);
            canvas.drawCircle(Offset(x + step * 0.7, y + step * 0.35), 2.8, padP);
          }
        }
      }
    }
  }

  static void _drawStars(Canvas canvas, double w, double h, double intensity) {
    final rng = math.Random(42);
    for (int i = 0; i < 85; i++) {
      final sx = rng.nextDouble() * w;
      final sy = rng.nextDouble() * h;
      final sr = 0.7 + rng.nextDouble() * 1.9;
      final alpha = (0.25 + rng.nextDouble() * 0.75) * intensity;
      canvas.drawCircle(Offset(sx, sy), sr, Paint()..color = Colors.white.withValues(alpha: alpha.clamp(0.0, 1.0)));
    }
  }

  static void _drawHandShape(
    Canvas canvas,
    double len,
    double width,
    Color col,
    String style, {
    bool isSecond = false,
    bool forWatch = false,
  }) {
    if (isSecond) {
      if (style == 'neon' && !forWatch) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(-width / 2 - 1, -len, width + 2, len + 12), Radius.circular(width)),
          Paint()
            ..color = col.withValues(alpha: 0.55)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
        );
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(-width / 2, -len, width, len + 12), Radius.circular(width / 2)),
        Paint()..color = col,
      );
      if (style == 'mercedes' || style == 'cathedral') {
        canvas.drawCircle(Offset(0, -len * 0.72), width * 1.4, Paint()..color = col);
      }
      return;
    }

    switch (style) {
      case 'sword':
        final path = Path()
          ..moveTo(0, -len)
          ..lineTo(width * 0.85, -len * 0.64)
          ..lineTo(width * 0.48, 10)
          ..lineTo(-width * 0.48, 10)
          ..lineTo(-width * 0.85, -len * 0.64)
          ..close();
        canvas.drawPath(path, Paint()..color = col);
        canvas.drawLine(
          Offset(0, -len + 6),
          const Offset(0, 6),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.42)
            ..strokeWidth = 1.4
            ..strokeCap = StrokeCap.round,
        );
      case 'neon':
        if (!forWatch) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(-width / 2 - 1.5, -len, width + 3, len + 10), Radius.circular((width + 3) / 2)),
            Paint()
              ..color = col.withValues(alpha: 0.55)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
          );
        }
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(-width / 2 - 0.5, -len, width + 1, len + 10), Radius.circular((width + 1) / 2)),
          Paint()..color = col,
        );
        final coreW = math.max(1.8, width * 0.42);
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(-coreW / 2, -len + 3, coreW, len + 4), Radius.circular(coreW / 2)),
          Paint()..color = Colors.white.withValues(alpha: 0.94),
        );
      case 'dauphine':
        final leftFacet = Path()
          ..moveTo(0, -len)
          ..lineTo(-width * 0.95, 8)
          ..lineTo(0, 12)
          ..close();
        final rightFacet = Path()
          ..moveTo(0, -len)
          ..lineTo(width * 0.95, 8)
          ..lineTo(0, 12)
          ..close();
        canvas.drawPath(leftFacet, Paint()..color = col);
        canvas.drawPath(rightFacet, Paint()..color = Color.lerp(col, Colors.black, 0.28)!);
      case 'skeleton':
        final rr = RRect.fromRectAndRadius(
          Rect.fromLTWH(-width * 0.62, -len, width * 1.24, len + 10),
          Radius.circular(width * 0.62),
        );
        canvas.drawRRect(
          rr,
          Paint()
            ..color = col
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(2.2, width * 0.28),
        );
        canvas.drawCircle(Offset(0, -len + width * 0.8), width * 0.35, Paint()..color = col);
      case 'cathedral':
        // Vintage aviation cathedral hand with diamond lume bulb
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(-width * 0.36, -len, width * 0.72, len + 10), Radius.circular(width * 0.36)),
          Paint()..color = col,
        );
        final bulbY = -len * 0.58;
        final diamond = Path()
          ..moveTo(0, bulbY - width * 1.35)
          ..lineTo(width * 1.05, bulbY)
          ..lineTo(0, bulbY + width * 1.35)
          ..lineTo(-width * 1.05, bulbY)
          ..close();
        canvas.drawPath(diamond, Paint()..color = col);
        final innerDiamond = Path()
          ..moveTo(0, bulbY - width * 0.75)
          ..lineTo(width * 0.55, bulbY)
          ..lineTo(0, bulbY + width * 0.75)
          ..lineTo(-width * 0.55, bulbY)
          ..close();
        canvas.drawPath(innerDiamond, Paint()..color = const Color(0xFF0E1117));
      case 'alpha':
        // Leaf / lance tapered dress hand with narrow neck
        final leaf = Path()
          ..moveTo(0, -len)
          ..quadraticBezierTo(width * 1.05, -len * 0.45, width * 0.25, 10)
          ..lineTo(-width * 0.25, 10)
          ..quadraticBezierTo(-width * 1.05, -len * 0.45, 0, -len)
          ..close();
        canvas.drawPath(leaf, Paint()..color = col);
      case 'mercedes':
        // Classic diver hand with circular emblem
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(-width * 0.42, -len, width * 0.84, len + 10), Radius.circular(width * 0.42)),
          Paint()..color = col,
        );
        final cY = -len * 0.62;
        final cR = width * 0.95;
        canvas.drawCircle(Offset(0, cY), cR, Paint()..color = col);
        canvas.drawCircle(
          Offset(0, cY),
          cR * 0.62,
          Paint()..color = const Color(0xFF0E1117),
        );
        for (int i = 0; i < 3; i++) {
          final a = (i * 120 - 90) * math.pi / 180;
          canvas.drawLine(
            Offset(0, cY),
            Offset(math.cos(a) * cR * 0.7, cY + math.sin(a) * cR * 0.7),
            Paint()
              ..color = col
              ..strokeWidth = 1.8,
          );
        }
      default:
        // Classic rounded baton
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(-width / 2, -len, width, len + 10), Radius.circular(width / 2)),
          Paint()..color = col,
        );
    }
  }

  static void _drawPreviewHand(
    Canvas canvas,
    double cx,
    double cy,
    double len,
    double width,
    double deg,
    Color col,
    String style, {
    bool isSecond = false,
  }) {
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(deg * math.pi / 180);
    _drawHandShape(canvas, len, width, col, style, isSecond: isSecond);
    canvas.restore();
  }

  static void _drawArcRings(Canvas canvas, Map<String, dynamic> layer, Color accent) {
    final x = ((layer['x'] as num?) ?? 0).toDouble();
    final y = ((layer['y'] as num?) ?? 0).toDouble();
    final lw = ((layer['w'] as num?) ?? 100).toDouble();
    final lh = ((layer['h'] as num?) ?? 100).toDouble();
    final cx = x + lw / 2;
    final cy = y + lh / 2;
    final stroke = math.max(4.0, ((layer['stroke_width'] as num?) ?? 14).toDouble());
    final gap = math.max(3.0, ((layer['ring_gap'] as num?) ?? 5).toDouble());
    final startDeg = ((layer['start_angle'] as num?) ?? -90).toDouble();
    final rings = (layer['rings'] as List<dynamic>?) ??
        [
          {'value': layer['value'] ?? 0.78, 'color': layer['color'] ?? colorToHex(accent)}
        ];
    final outerR = math.min(lw, lh) / 2 - 2;
    for (int i = 0; i < rings.length && i < 4; i++) {
      final r = outerR - i * (stroke + gap);
      if (r <= stroke) break;
      final ring = rings[i] as Map<String, dynamic>;
      final col = parseColor(ring['color'], accent);
      final pct = ((ring['value'] as num?) ?? 0.75).toDouble().clamp(0.02, 1.0);
      final rect = Rect.fromCircle(center: Offset(cx, cy), radius: r);
      canvas.drawArc(
        rect,
        0,
        math.pi * 2,
        false,
        Paint()
          ..color = col.withValues(alpha: 0.2)
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
      canvas.drawArc(
        rect,
        startDeg * math.pi / 180,
        math.pi * 2 * pct,
        false,
        Paint()
          ..color = col
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  static void _drawDialNumerals(Canvas canvas, Map<String, dynamic> layer, Color primary, Color accent) {
    final x = ((layer['x'] as num?) ?? 0).toDouble();
    final y = ((layer['y'] as num?) ?? 0).toDouble();
    final lw = ((layer['w'] as num?) ?? 340).toDouble();
    final lh = ((layer['h'] as num?) ?? 340).toDouble();
    final cx = x + lw / 2;
    final cy = y + lh / 2;
    final r = math.min(lw, lh) / 2 - 8;
    final style = (layer['dial_style'] as String?) ?? 'arabic';
    final col = layer['color'] != null ? parseColor(layer['color'], primary) : primary;
    final acc = layer['accent'] != null ? parseColor(layer['accent'], accent) : accent;
    final fontSize = ((layer['font_size'] as num?) ?? 22).toDouble();
    final fontStyle = (layer['font'] as String?) ?? 'bold';

    for (int i = 0; i < 60; i++) {
      final ang = (i * 6 - 90) * math.pi / 180;
      if (i % 5 != 0) {
        canvas.drawLine(
          Offset(cx + (r - 5) * math.cos(ang), cy + (r - 5) * math.sin(ang)),
          Offset(cx + r * math.cos(ang), cy + r * math.sin(ang)),
          Paint()
            ..color = col.withValues(alpha: 0.35)
            ..strokeWidth = 1.2,
        );
      }
    }

    final Map<int, String> labels = switch (style) {
      'roman' => {12: 'XII', 3: 'III', 6: 'VI', 9: 'IX'},
      'roman_all' => {
          1: 'I',
          2: 'II',
          3: 'III',
          4: 'IV',
          5: 'V',
          6: 'VI',
          7: 'VII',
          8: 'VIII',
          9: 'IX',
          10: 'X',
          11: 'XI',
          12: 'XII',
        },
      'california' => {12: 'XII', 1: 'I', 2: 'II', 4: '4', 5: '5', 7: '7', 8: '8', 10: 'X', 11: 'XI'},
      'arabic_all' => {for (int h = 1; h <= 12; h++) h: '$h'},
      'pilot' => {for (int h = 1; h <= 11; h++) h: '$h'},
      'chrono' => {for (int h = 1; h <= 12; h++) h: (h * 5).toString().padLeft(2, '0')},
      'diver' || 'minimal' || 'dots_ring' => {},
      _ => {12: '12', 3: '3', 6: '6', 9: '9'},
    };

    for (int hr = 1; hr <= 12; hr++) {
      final ang = ((hr % 12) * 30 - 90) * math.pi / 180;
      if (style == 'diver') {
        if (hr == 12) {
          final path = Path()
            ..moveTo(cx, cy - r + 24)
            ..lineTo(cx - 11, cy - r + 3)
            ..lineTo(cx + 11, cy - r + 3)
            ..close();
          canvas.drawPath(path, Paint()..color = acc);
        } else if (hr == 3 || hr == 6 || hr == 9) {
          canvas.drawLine(
            Offset(cx + (r - 24) * math.cos(ang), cy + (r - 24) * math.sin(ang)),
            Offset(cx + (r - 2) * math.cos(ang), cy + (r - 2) * math.sin(ang)),
            Paint()
              ..color = acc
              ..strokeWidth = 7
              ..strokeCap = StrokeCap.round,
          );
        } else {
          canvas.drawCircle(Offset(cx + (r - 13) * math.cos(ang), cy + (r - 13) * math.sin(ang)), 6, Paint()..color = col);
        }
      } else if (style == 'pilot' && hr == 12) {
        final path = Path()
          ..moveTo(cx, cy - r + 2)
          ..lineTo(cx - 11, cy - r + 22)
          ..lineTo(cx + 11, cy - r + 22)
          ..close();
        canvas.drawPath(path, Paint()..color = acc);
        canvas.drawCircle(Offset(cx - 18, cy - r + 14), 3.2, Paint()..color = acc);
        canvas.drawCircle(Offset(cx + 18, cy - r + 14), 3.2, Paint()..color = acc);
      } else if (style == 'dots_ring') {
        final isCard = hr == 12 || hr == 3 || hr == 6 || hr == 9;
        canvas.drawCircle(
          Offset(cx + (r - 13) * math.cos(ang), cy + (r - 13) * math.sin(ang)),
          isCard ? 6.5 : 3.5,
          Paint()..color = hr == 12 ? acc : (isCard ? col : col.withValues(alpha: 0.7)),
        );
      } else if (style == 'minimal') {
        final isCard = hr == 12 || hr == 3 || hr == 6 || hr == 9;
        canvas.drawLine(
          Offset(cx + (r - (isCard ? 24 : 16)) * math.cos(ang), cy + (r - (isCard ? 24 : 16)) * math.sin(ang)),
          Offset(cx + (r - 2) * math.cos(ang), cy + (r - 2) * math.sin(ang)),
          Paint()
            ..color = hr == 12 ? acc : col.withValues(alpha: isCard ? 0.95 : 0.6)
            ..strokeWidth = isCard ? 4.5 : 2.5
            ..strokeCap = StrokeCap.round,
        );
      } else if (labels.containsKey(hr)) {
        final tx = cx + (r - 18) * math.cos(ang);
        final ty = cy + (r - 18) * math.sin(ang);
        final sz = (style == 'roman_all' || style == 'chrono') ? math.max(14.0, fontSize * 0.78) : fontSize;
        _drawCenteredText(canvas, labels[hr]!, Rect.fromCenter(center: Offset(tx, ty), width: 48, height: 34), hr == 12 ? acc : col, sz, fontStyle);
      } else {
        canvas.drawLine(
          Offset(cx + (r - 18) * math.cos(ang), cy + (r - 18) * math.sin(ang)),
          Offset(cx + (r - 2) * math.cos(ang), cy + (r - 2) * math.sin(ang)),
          Paint()
            ..color = (hr == 3 || hr == 6 || hr == 9) ? acc.withValues(alpha: 0.9) : col.withValues(alpha: 0.65)
            ..strokeWidth = (hr == 3 || hr == 6 || hr == 9) ? 4 : 3
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  static void _drawPillBadge(Canvas canvas, Map<String, dynamic> layer, Color primary, Color accent) {
    final x = ((layer['x'] as num?) ?? 0).toDouble();
    final y = ((layer['y'] as num?) ?? 0).toDouble();
    final lw = ((layer['w'] as num?) ?? 120).toDouble();
    final lh = ((layer['h'] as num?) ?? 34).toDouble();
    final fill = parseColor(layer['fill'], const Color(0xFF161A22));
    final col = layer['color'] != null ? parseColor(layer['color'], primary) : primary;
    final rr = RRect.fromRectAndRadius(Rect.fromLTWH(x, y, lw, lh), Radius.circular(lh / 2));
    canvas.drawRRect(rr, Paint()..color = fill.withValues(alpha: 0.85));
    canvas.drawRRect(
      rr,
      Paint()
        ..color = accent.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    final txt = (layer['text'] ?? '').toString();
    if (txt.isNotEmpty) {
      _drawCenteredText(canvas, txt, Rect.fromLTWH(x, y, lw, lh), col, ((layer['font_size'] as num?) ?? 15).toDouble(), (layer['font'] as String?) ?? 'bold');
    }
  }

  static void _drawCenteredText(
    Canvas canvas,
    String text,
    Rect rect,
    Color color,
    double size,
    String fontStyle, {
    Color? accentColon,
  }) {
    final baseStyle = TextStyle(
      color: color,
      fontSize: size.clamp(8, 160),
      fontFamily: fontFamilyFor(fontStyle),
      fontWeight: fontWeightFor(fontStyle),
      height: 1.0,
    );

    InlineSpan span;
    if (accentColon != null && text.contains(':')) {
      final parts = text.split(':');
      span = TextSpan(
        style: baseStyle,
        children: [
          TextSpan(text: parts[0]),
          TextSpan(text: ':', style: baseStyle.copyWith(color: accentColon)),
          TextSpan(text: parts.sublist(1).join(':')),
        ],
      );
    } else {
      span = TextSpan(text: text, style: baseStyle);
    }

    final tp = TextPainter(text: span, textDirection: TextDirection.ltr, maxLines: 1)..layout();
    double scale = 1.0;
    if (tp.width > rect.width && tp.width > 0) scale = math.min(scale, rect.width / tp.width);
    if (tp.height > rect.height && tp.height > 0) scale = math.min(scale, rect.height / tp.height);
    canvas.save();
    canvas.translate(rect.center.dx, rect.center.dy);
    if (scale < 1.0) canvas.scale(scale, scale);
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    canvas.restore();
  }

  // ---------------------------------------------------------------------------
  // Full .bin Compiler (Canvas -> RGBA -> JieLi RLE565 + Raw RGB565 Needles)
  // ---------------------------------------------------------------------------

  static Future<Uint8List> _rasterize(int w, int h, void Function(Canvas) drawFn) async {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
    drawFn(canvas);
    final pic = rec.endRecording();
    final img = await pic.toImage(w, h);
    final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    img.dispose();
    pic.dispose();
    return bd!.buffer.asUint8List();
  }

  static Future<List<Uint8List>> _renderGlyphBlobs(
    List<String> texts,
    int w,
    int h,
    String fontStyle,
    double fontSize,
    Color color,
  ) async {
    final blobs = <Uint8List>[];
    for (final t in texts) {
      final rgba = await _rasterize(w, h, (canvas) {
        _drawCenteredText(canvas, t, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), color, fontSize, fontStyle);
      });
      blobs.add(encodeRle565(rgba, w, h, alpha: true));
    }
    return blobs;
  }

  static Future<Uint8List> _renderNeedleRaw(int w, int h, int width, Color color, String style, {bool withPinion = false}) async {
    final rgba = await _rasterize(w, h, (canvas) {
      final cx = w / 2;
      final py = (h - 12).toDouble();
      canvas.save();
      canvas.translate(cx, py);
      _drawHandShape(
        canvas,
        (h - 16).toDouble(),
        width.toDouble(),
        color,
        style,
        isSecond: withPinion,
        forWatch: true,
      );
      canvas.restore();
      if (withPinion) {
        canvas.drawCircle(Offset(cx, py), 6, Paint()..color = color);
        canvas.drawCircle(
          Offset(cx, py),
          6,
          Paint()
            ..color = const Color(0xFF1C2026)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    });
    return encodeRawRgb565(rgba, w, h);
  }

  /// Compile any JSON FaceSpec into a hardware-checked `.bin` for [dev].
  static Future<Uint8List> compileFace(
    Map<String, dynamic> spec,
    DeviceProfile dev, {
    ui.Image? customBgImage,
  }) async {
    final colors = (spec['colors'] as Map<String, dynamic>?) ?? const {};
    final accent = parseColor(colors['accent'], const Color(0xFF4F46E5));
    final primary = parseColor(colors['primary'], Colors.white);
    final secondary = parseColor(colors['secondary'], const Color(0xFFC8C2BD));

    // 1. Static background (width x bgHeight)
    final bgRgba = await _rasterize(dev.width, dev.bgHeight, (canvas) {
      paintFace(canvas, spec, dev, drawDynamicSamples: false, customBgImage: customBgImage);
    });
    final bgBlob = encodeRle565(bgRgba, dev.width, dev.bgHeight, alpha: false);

    // 2. Preview thumbnail (previewWidth x previewHeight)
    final prevRgba = await _rasterize(dev.previewWidth, dev.previewHeight, (canvas) {
      canvas.drawRect(Rect.fromLTWH(0, 0, dev.previewWidth.toDouble(), dev.previewHeight.toDouble()), Paint()..color = Colors.black);
      final clipRect = Rect.fromLTWH(0, 0, dev.previewWidth.toDouble(), dev.previewHeight.toDouble());
      if (dev.isRound) {
        canvas.clipPath(Path()..addOval(clipRect));
      } else {
        final r = math.max(12.0, dev.cornerRadius * (dev.previewWidth / dev.width));
        canvas.clipRRect(RRect.fromRectAndRadius(clipRect, Radius.circular(r)));
      }
      canvas.scale(dev.previewWidth / dev.width, dev.previewHeight / dev.height);
      paintFace(canvas, spec, dev, drawDynamicSamples: true, customBgImage: customBgImage);
    });
    final prevBlob = encodeRle565(prevRgba, dev.previewWidth, dev.previewHeight, alpha: false);

    final elements = <Map<String, dynamic>>[
      {'type': typePreview, 'x': 0, 'y': 0, 'w': dev.previewWidth, 'h': dev.previewHeight, 'alpha': false, 'gravity': 0, 'ignore_black': 4, 'images': [prevBlob]},
      {'type': typeBackground, 'x': 0, 'y': 0, 'w': dev.width, 'h': dev.bgHeight, 'alpha': false, 'gravity': 9, 'ignore_black': 4, 'images': [bgBlob]},
    ];

    (int, int, int, int) clampBox(int x, int y, int w, int h) {
      final cw = w.clamp(8, dev.width);
      final ch = h.clamp(8, dev.height);
      final cx = x.clamp(0, dev.width - cw);
      final cy = y.clamp(0, dev.height - ch);
      return (cx, cy, cw, ch);
    }

    final layers = (spec['layers'] as List<dynamic>?) ?? const [];
    final digits = List.generate(10, (i) => '$i');

    for (final rawLayer in layers) {
      final layer = rawLayer as Map<String, dynamic>;
      if (layer['visible'] == false) continue;
      final kind = (layer['kind'] as String?) ?? '';
      final lx = ((layer['x'] as num?) ?? 0).round();
      final ly = ((layer['y'] as num?) ?? 0).round();
      final lw = ((layer['w'] as num?) ?? 100).round();
      final lh = ((layer['h'] as num?) ?? 40).round();
      final col = layer['color'] != null ? parseColor(layer['color'], primary) : primary;
      final fontStyle = (layer['font'] as String?) ?? 'condensed';
      final fontSize = ((layer['font_size'] as num?) ?? 32).toDouble();

      if (kind == 'time_digital') {
        final (x, y, w, h) = clampBox(lx, ly, lw, lh);
        final dw = math.max(12, w ~/ 5);
        final digs = await _renderGlyphBlobs(digits, dw, h, fontStyle, fontSize, col);
        elements.add({'type': typeHour, 'x': x, 'y': y, 'w': dw, 'h': h, 'alpha': true, 'gravity': 9, 'ignore_black': 4, 'images': digs});
        elements.add({'type': typeMin, 'x': (x + dw * 3).clamp(0, dev.width - dw), 'y': y, 'w': dw, 'h': h, 'alpha': true, 'gravity': 9, 'ignore_black': 4, 'images': digs});
      } else if (kind == 'time_stacked') {
        final (x, y, w, h) = clampBox(lx, ly, lw, lh);
        final halfH = math.max(16, h ~/ 2);
        final dw = math.max(12, w ~/ 2);
        final hrCol = layer['hour_color'] != null ? parseColor(layer['hour_color'], primary) : primary;
        final minCol = layer['minute_color'] != null ? parseColor(layer['minute_color'], accent) : accent;
        final hDigs = await _renderGlyphBlobs(digits, dw, halfH, fontStyle, fontSize, hrCol);
        final mDigs = await _renderGlyphBlobs(digits, dw, halfH, fontStyle, fontSize, minCol);
        elements.add({'type': typeHour, 'x': x, 'y': y, 'w': dw, 'h': halfH, 'alpha': true, 'gravity': 9, 'ignore_black': 4, 'images': hDigs});
        elements.add({'type': typeMin, 'x': x, 'y': (y + halfH).clamp(0, dev.height - halfH), 'w': dw, 'h': halfH, 'alpha': true, 'gravity': 9, 'ignore_black': 4, 'images': mDigs});
      } else if (kind == 'seconds') {
        final (x, y, w, h) = clampBox(lx, ly, lw, lh);
        final dw = math.max(10, w ~/ 2);
        final digs = await _renderGlyphBlobs(digits, dw, h, fontStyle, fontSize, col);
        elements.add({'type': typeSec, 'x': x, 'y': y, 'w': dw, 'h': h, 'alpha': true, 'gravity': 9, 'ignore_black': 4, 'images': digs});
      } else if (kind == 'date') {
        final (x, y, w, h) = clampBox(lx, ly, lw, lh);
        final dw = math.max(10, w ~/ 5);
        final digs = await _renderGlyphBlobs(digits, dw, h, fontStyle, fontSize, col);
        elements.add({'type': typeMonth, 'x': x, 'y': y, 'w': dw, 'h': h, 'alpha': true, 'gravity': 9, 'ignore_black': 4, 'images': digs});
        elements.add({'type': typeDay, 'x': (x + dw * 3).clamp(0, dev.width - dw), 'y': y, 'w': dw, 'h': h, 'alpha': true, 'gravity': 9, 'ignore_black': 4, 'images': digs});
      } else if (kind == 'weekday') {
        final (x, y, w, h) = clampBox(lx, ly, lw, lh);
        final wk = await _renderGlyphBlobs(weekNames, w, h, fontStyle, fontSize, col);
        elements.add({'type': typeWeekday, 'x': x, 'y': y, 'w': w, 'h': h, 'alpha': true, 'gravity': 9, 'ignore_black': 4, 'images': wk});
      } else if (kind == 'ampm') {
        final (x, y, w, h) = clampBox(lx, ly, lw, lh);
        final ap = await _renderGlyphBlobs(const ['AM', 'PM'], w, h, fontStyle, fontSize, col);
        elements.add({'type': typeAmPm, 'x': x, 'y': y, 'w': w, 'h': h, 'alpha': true, 'gravity': 9, 'ignore_black': 4, 'images': ap});
      } else if (const {'steps', 'heart_rate', 'calories', 'distance', 'battery'}.contains(kind)) {
        const typeMap = {
          'steps': (typeStep, 4),
          'heart_rate': (typeHeart, 2),
          'calories': (typeCalorie, 3),
          'distance': (typeDistance, 2),
          'battery': (typeBattery, 2),
        };
        final (etype, nDigits) = typeMap[kind]!;
        final lblH = ((layer['label'] ?? 'X').toString().isNotEmpty) ? 18 : 0;
        final (x, y, w, h) = clampBox(lx, ly + lblH, math.max(10, math.min(lw ~/ nDigits, 36)), math.max(16, lh - lblH));
        final digs = await _renderGlyphBlobs(digits, w, h, fontStyle, math.min(fontSize, h.toDouble()), col);
        elements.add({'type': etype, 'x': x, 'y': y, 'w': w, 'h': h, 'alpha': true, 'gravity': 9, 'ignore_black': 4, 'images': digs});
      } else if (kind == 'analog_hands') {
        final cx = lx + lw ~/ 2;
        final cy = ly + lh ~/ 2;
        final radius = math.min(lw, lh) ~/ 2;
        final style = (layer['hand_style'] as String?) ?? 'baton';
        final hrCol = layer['hour_color'] != null ? parseColor(layer['hour_color'], primary) : primary;
        final minCol = layer['minute_color'] != null ? parseColor(layer['minute_color'], secondary) : primary;
        final secCol = layer['second_color'] != null ? parseColor(layer['second_color'], accent) : accent;

        int evenW(int raw) => raw.isOdd ? raw + 1 : raw;
        final specs = [
          (typeNeedleHour, evenW(math.max(18, 10 + 8)), math.max(24, (radius * 0.56).round() + 20), 10, hrCol, style, false),
          (typeNeedleMin, evenW(math.max(16, 7 + 8)), math.max(24, (radius * 0.80).round() + 20), 7, minCol, style, false),
          (typeNeedleSec, evenW(math.max(16, 3 + 8)), math.max(24, (radius * 0.88).round() + 20), 3, secCol, 'baton', true),
        ];

        for (final (etype, nw, nh, strokeW, ncol, nstyle, pinion) in specs) {
          final rawBlob = await _renderNeedleRaw(nw, nh, strokeW, ncol, nstyle, withPinion: pinion);
          elements.add({
            'type': etype,
            'x': cx,
            'y': cy,
            'w': nw,
            'h': nh,
            'alpha': false,
            'gravity': 36,
            'ignore_black': 1,
            'bottom_offset': 12,
            'left_offset': nw ~/ 2,
            'images': [rawBlob],
          });
        }
      }
    }

    final bin = buildContainer(elements);
    checkContainer(bin, device: dev);
    return bin;
  }
}

/// Live Flutter CustomPainter for any Watch Face JSON spec.
class WatchFacePainter extends CustomPainter {
  final Map<String, dynamic> spec;
  final DeviceProfile device;
  final ui.Image? customBgImage;

  WatchFacePainter({required this.spec, required this.device, this.customBgImage});

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / device.width;
    final sy = size.height / device.height;
    canvas.save();
    if (device.isRound) {
      canvas.clipPath(Path()..addOval(Offset.zero & size));
    } else {
      canvas.clipRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(device.cornerRadius * sx)),
      );
    }
    canvas.scale(sx, sy);
    Facekit.paintFace(canvas, spec, device, drawDynamicSamples: true, customBgImage: customBgImage);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant WatchFacePainter oldDelegate) =>
      oldDelegate.spec != spec || oldDelegate.device.id != device.id || oldDelegate.customBgImage != customBgImage;
}

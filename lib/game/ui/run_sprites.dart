import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Every sprite asset used by the run scene (hero frames, backgrounds,
/// obstacles and pickups). Shared by the live game and the button-placement
/// preview so both decode and process the exact same images.
const List<String> runSpriteAssets = [
  'assets/sprites/stickman_run_1.png',
  'assets/sprites/stickman_run_2.png',
  'assets/sprites/stickman_run_3.png',
  'assets/sprites/stickman_run_4.png',
  'assets/sprites/stickman_run_5.png',
  'assets/sprites/stickman_run_6.png',
  'assets/images/forest_background.png',
  'assets/images/desert_background.png',
  'assets/images/nightcity_background.png',
  'assets/images/darkcave_background.png',
  'assets/images/volcano_background.png',
  'assets/sprites/stickman_attack_1.png',
  'assets/sprites/stickman_attack_2.png',
  'assets/sprites/stickman_attack_3.png',
  'assets/sprites/stickman_attack_4.png',
  'assets/sprites/stickman_attack_5.png',
  'assets/sprites/stickman_attack_6.png',
  'assets/sprites/stickman_attack_7.png',
  'assets/sprites/stickman_attack_8.png',
  'assets/sprites/stickman_crawl_1.png',
  'assets/sprites/stickman_crawl_2.png',
  'assets/sprites/stickman_crawl_3.png',
  'assets/sprites/stickman_crawl_4.png',
  'assets/sprites/stickman_crawl_5.png',
  'assets/sprites/stickman_crawl_6.png',
  'assets/sprites/stickman_crawl_7.png',
  'assets/sprites/stickman_crawl_8.png',
  'assets/sprites/stickman_crawl_9.png',
  'assets/sprites/stickman_crawl_10.png',
  'assets/sprites/stickman_crawl_11.png',
  'assets/sprites/stickman_crawl_12.png',
  'assets/images/cactus_obstacle.png',
  'assets/images/spike_obstacle.png',
  'assets/images/stalagmite_obstacle.png',
  'assets/images/rollingrock_obstacle.png',
  'assets/images/drone_obstacle.png',
  'assets/images/laser_obstacle.png',
  'assets/images/bat_obstacle.png',
  'assets/images/firejet_obstacle.png',
  'assets/images/fireball_obstacle.png',
  'assets/images/pendulummine_obstacle.png',
  'assets/sprites/coin.png',
  'assets/sprites/magnet.png',
  'assets/sprites/shield.png',
];

/// Decodes one sprite with the exact processing used during gameplay:
/// backgrounds and hero frames keep full resolution, obstacles/pickups are
/// downscaled and cartoonized, the cactus/stalagmite are slightly darkened,
/// and black hero silhouettes are inverted so they can be tinted at draw time.
/// Returns null if the asset cannot be decoded.
Future<ui.Image?> decodeRunSprite(String asset) async {
  try {
    final data = await rootBundle.load(asset);
    final bytes = data.buffer.asUint8List();
    final isBackground =
        asset == 'assets/images/forest_background.png' ||
        asset == 'assets/images/desert_background.png' ||
        asset == 'assets/images/nightcity_background.png' ||
        asset == 'assets/images/darkcave_background.png' ||
        asset == 'assets/images/volcano_background.png';
    // Hero frames (run cycle + punch sequence + crawl sequence) keep their
    // full resolution so the stickman stays sharp; they are neither
    // downscaled nor cartoonized.
    final isHeroSprite =
        asset.startsWith('assets/sprites/stickman_run_') ||
        asset.startsWith('assets/sprites/stickman_attack_') ||
        asset.startsWith('assets/sprites/stickman_crawl_');
    final isFullRes = isBackground || isHeroSprite;
    final size = _pngSize(bytes);
    int? targetWidth;
    int? targetHeight;
    // Obstacle sprites are decoded small for a soft cartoon look, but the
    // level background and run frames keep their full resolution.
    if (size != null && !isFullRes) {
      const maxSide = 128.0;
      final scale = maxSide / max(size.$1, size.$2);
      if (scale < 1) {
        targetWidth = (size.$1 * scale).round();
        targetHeight = (size.$2 * scale).round();
      }
    }
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
    );
    final frame = await codec.getNextFrame();
    // Cartoonize the sprite (flat colors + ink outline) so the detailed
    // art reads as a soft cartoon during play. The laser and the level
    // background keep their original look.
    var sprite = frame.image;
    final cartoonized =
        !isHeroSprite &&
        asset != 'assets/images/laser_obstacle.png' &&
        asset != 'assets/images/cactus_obstacle.png' &&
        !isBackground;
    if (cartoonized) {
      try {
        final cartoon = await _cartoonize(frame.image);
        if (!identical(cartoon, frame.image)) {
          sprite = cartoon;
          frame.image.dispose();
        }
      } catch (_) {}
    } else if (asset == 'assets/images/cactus_obstacle.png' ||
        asset == 'assets/images/stalagmite_obstacle.png') {
      // Slightly darken the cactus/stalagmite art while keeping its
      // original colors.
      try {
        final darkened = await _darken(
          frame.image,
          factor: 0.72,
          alphaFactor: 0.9,
        );
        if (!identical(darkened, frame.image)) {
          sprite = darkened;
          frame.image.dispose();
        }
      } catch (_) {}
    } else if (isHeroSprite) {
      // Convert black silhouette to white so it can be tinted at draw time
      // with BlendMode.srcIn using the stickman color from settings.
      try {
        final inverted = await _invertColors(frame.image);
        if (!identical(inverted, frame.image)) {
          sprite = inverted;
          frame.image.dispose();
        }
      } catch (_) {}
    }
    return sprite;
  } catch (_) {
    return null;
  }
}

/// Approximates the sprite's main color by averaging its non-transparent
/// pixels of a sampled subset (used for obstacle damage/debris color).
Future<Color?> dominantSpriteColor(ui.Image image) async {
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return null;
    final bytes = data.buffer.asUint8List();
    final pxCount = image.width * image.height;
    final stride = pxCount > 60000 ? (pxCount ~/ 60000) : 1;
    var r = 0.0, g = 0.0, b = 0.0, n = 0.0;
    for (var i = 0; i < pxCount; i += stride) {
      final o = i * 4;
      if (bytes[o + 3] < 16) continue;
      r += bytes[o];
      g += bytes[o + 1];
      b += bytes[o + 2];
      n += 1;
    }
    if (n == 0) return null;
    return Color.fromARGB(
      255,
      (r / n).round(),
      (g / n).round(),
      (b / n).round(),
    );
  } catch (_) {
    return null;
  }
}

/// Converts a sprite to a flat cartoon: quantized colors, boosted
/// saturation, and a dark ink outline around transparent edges.
Future<ui.Image> _cartoonize(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  if (data == null) return image;
  final src = data.buffer.asUint8List();
  final w = image.width;
  final h = image.height;
  final out = Uint8List(w * h * 4);

  const q = 64; // color levels per channel (4 bands).
  const sat = 1.35;

  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      final a = src[i + 3];
      if (a < 8) continue;
      final r = src[i].toDouble();
      final g = src[i + 1].toDouble();
      final b = src[i + 2].toDouble();
      final lum = 0.299 * r + 0.587 * g + 0.114 * b;
      out[i] = (lum + (r - lum) * sat).clamp(0.0, 255.0) ~/ q * q;
      out[i + 1] = (lum + (g - lum) * sat).clamp(0.0, 255.0) ~/ q * q;
      out[i + 2] = (lum + (b - lum) * sat).clamp(0.0, 255.0) ~/ q * q;
      out[i + 3] = a;
    }
  }

  // Ink outline: darken opaque pixels that touch transparent ones.
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      if (out[i + 3] == 0) continue;
      var edge = false;
      for (var dy = -1; dy <= 1 && !edge; dy++) {
        for (var dx = -1; dx <= 1 && !edge; dx++) {
          if (dx == 0 && dy == 0) continue;
          final nx = x + dx;
          final ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= w || ny >= h) {
            edge = true;
            break;
          }
          if (src[((ny * w + nx) * 4) + 3] < 64) {
            edge = true;
            break;
          }
        }
      }
      if (edge) {
        out[i] = 8;
        out[i + 1] = 8;
        out[i + 2] = 12;
        out[i + 3] = 255;
      }
    }
  }

  final buffer = await ui.ImmutableBuffer.fromUint8List(out);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: w,
    height: h,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  final codec = await descriptor.instantiateCodec();
  final frame = await codec.getNextFrame();
  return frame.image;
}

/// Multiplies the RGB of every opaque pixel by [factor] (0..1 darkens,
/// >1 brightens) while leaving the alpha untouched. Used to gently darken
/// sprites that keep their original detail.
Future<ui.Image> _darken(
  ui.Image image, {
  required double factor,
  double alphaFactor = 1.0,
}) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  if (data == null) return image;
  final src = data.buffer.asUint8List();
  final w = image.width;
  final h = image.height;
  final out = Uint8List(w * h * 4);
  for (var i = 0; i < src.length; i += 4) {
    out[i] = (src[i] * factor).round().clamp(0, 255);
    out[i + 1] = (src[i + 1] * factor).round().clamp(0, 255);
    out[i + 2] = (src[i + 2] * factor).round().clamp(0, 255);
    out[i + 3] = (src[i + 3] * alphaFactor).round().clamp(0, 255);
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(out);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: w,
    height: h,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  final codec = await descriptor.instantiateCodec();
  final frame = await codec.getNextFrame();
  return frame.image;
}

/// Inverts RGB of every opaque pixel (black↔white) while preserving alpha.
/// Used to convert black stickman silhouettes to white so they can be
/// tinted at draw time with [BlendMode.srcIn].
Future<ui.Image> _invertColors(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  if (data == null) return image;
  final src = data.buffer.asUint8List();
  final w = image.width;
  final h = image.height;
  final out = Uint8List(w * h * 4);
  for (var i = 0; i < src.length; i += 4) {
    final a = src[i + 3];
    if (a == 0) {
      out[i] = 0;
      out[i + 1] = 0;
      out[i + 2] = 0;
      out[i + 3] = 0;
    } else {
      out[i] = 255 - src[i];
      out[i + 1] = 255 - src[i + 1];
      out[i + 2] = 255 - src[i + 2];
      out[i + 3] = a;
    }
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(out);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: w,
    height: h,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  final codec = await descriptor.instantiateCodec();
  final frame = await codec.getNextFrame();
  return frame.image;
}

/// Reads the PNG width/height from its IHDR header so we can decode at a
/// smaller size. Returns null for non-PNG data.
(int, int)? _pngSize(Uint8List bytes) {
  if (bytes.length < 24) return null;
  // PNG signature + IHDR length/type, then 4-byte big-endian width/height.
  if (bytes[0] != 0x89 ||
      bytes[1] != 0x50 ||
      bytes[2] != 0x4E ||
      bytes[3] != 0x47) {
    return null;
  }
  int readInt(int o) =>
      (bytes[o] << 24) |
      (bytes[o + 1] << 16) |
      (bytes[o + 2] << 8) |
      bytes[o + 3];
  return (readInt(16), readInt(20));
}

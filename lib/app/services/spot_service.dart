import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../data/models/difference.dart';
import '../data/models/spot_data.dart';

class SpotService {
  // Local placeholder generator: creates two 1024x512 images with N circles slightly changed.
  static Future<SpotData> generateSpotDifference({
    required int width,
    required int height,
    required int differences,
    int seed = 42,
  }) async {
    final rng = Random(seed);
    final base = img.Image(width: width, height: height);

    // Background
    img.fill(base, color: img.ColorUint8.rgb(245, 248, 255));

    // Draw a simple scene: stripes and shapes
    for (int y = 0; y < height; y += 32) {
      final col = (y ~/ 32) % 2 == 0
          ? img.ColorUint8.rgb(230, 240, 255)
          : img.ColorUint8.rgb(250, 252, 255);
      img.fillRect(base, x1: 0, y1: y, x2: width, y2: min(y + 16, height), color: col);
    }

    // Random non-difference shapes
    for (int i = 0; i < 20; i++) {
      final cx = rng.nextInt(width);
      final cy = rng.nextInt(height);
      final r = 8 + rng.nextInt(18);
      final color = img.ColorUint8.rgb(rng.nextInt(180), rng.nextInt(180), rng.nextInt(180));
      img.fillCircle(base, x: cx, y: cy, radius: r, color: color);
    }

    // Clone for left/right
    final left = img.Image.from(base);
    final right = img.Image.from(base);

    final diffs = <Difference>[];

    for (int i = 0; i < differences; i++) {
      final cx = 40 + rng.nextInt(width - 80);
      final cy = 40 + rng.nextInt(height - 80);
      final r = 18 + rng.nextInt(20);

      // draw a colored circle on left
      final colorLeft = img.ColorUint8.rgb(255, 100 + rng.nextInt(155), 100 + rng.nextInt(155));
      img.fillCircle(left, x: cx, y: cy, radius: r, color: colorLeft);

      // on right, draw a slightly different circle (color/offset)
      final dx = rng.nextBool() ? 0 : (rng.nextBool() ? 6 : -6);
      final dy = rng.nextBool() ? 0 : (rng.nextBool() ? 6 : -6);
      final colorRight = img.ColorUint8.rgb(100 + rng.nextInt(155), 100, 255);
      img.fillCircle(right, x: cx + dx, y: cy + dy, radius: r, color: colorRight);

      final nx = cx / width;
      final ny = cy / height;
      final nr = r / min(width, height);
      diffs.add(Difference(x: nx, y: ny, radius: nr));
    }

    final leftPng = Uint8List.fromList(img.encodePng(left));
    final rightPng = Uint8List.fromList(img.encodePng(right));

    return SpotData(leftImage: leftPng, rightImage: rightPng, differences: diffs);
  }
}

// Photos of papers made in code, for the tests: printed lines on off-white paper with camera noise. No binary
// files in the repository, and the sizes are whatever a test needs (up to a 12 MP phone photo).

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// A [w]×[h] phone photo of a paper, optionally out of focus ([blur] in pixels).
img.Image paperPhoto(int w, int h, {double blur = 0, int seed = 1}) {
  final r = math.Random(seed);
  final p = img.Image(width: w, height: h);
  for (final px in p) {
    final n = r.nextInt(24);
    px.setRgb(226 + n ~/ 2, 222 + n ~/ 2, 210 + n ~/ 2);
  }
  final font = w > 2000 ? img.arial48 : img.arial24;
  for (var y = h ~/ 12; y < h - h ~/ 12; y += font.lineHeight * 2) {
    img.drawString(p, 'TAX CARD 123-456-789  COMMERCIAL REGISTER 40213  CAIRO', font: font, x: w ~/ 14, y: y,
        color: img.ColorRgb8(30, 30, 40));
  }
  return blur > 0 ? img.gaussianBlur(p, radius: blur.round()) : p;
}

/// The same as a JPEG file, as a phone saves it.
Uint8List paperJpeg(int w, int h, {double blur = 0, int seed = 1, int quality = 95}) =>
    img.encodeJpg(paperPhoto(w, h, blur: blur, seed: seed), quality: quality);

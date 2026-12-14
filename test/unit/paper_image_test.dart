import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:feedtech/features/profile/data/paper_image.dart';

import '../support/paper_photos.dart';

Uint8List jpeg(img.Image p, {int quality = 95}) => img.encodeJpg(p, quality: quality);

void main() {
  test('TC-UNIT-086 sharp papers pass the blur check, out-of-focus ones do not', () {
    final sharp = sharpness(paperPhoto(1400, 1980));
    final soft = sharpness(paperPhoto(1400, 1980, blur: 6));
    // ignore: avoid_print
    print('sharpness: sharp $sharp, blurred $soft (limit $blurLimit)');
    expect(sharp, greaterThan(blurLimit * 4));
    expect(soft, lessThan(blurLimit));
    // Real phone photos of papers (tool/samples) must pass with room to spare. On the phone (test package) the
    // repository's files are not there; the generated pages above still run.
    for (final f in ['register.jpg', 'tax-card.jpg'].where((f) => File('tool/samples/$f').existsSync())) {
      final s = sharpness(img.decodeJpg(File('tool/samples/$f').readAsBytesSync())!);
      // ignore: avoid_print
      print('sharpness of $f: $s');
      expect(s, greaterThan(blurLimit * 2), reason: f);
    }
    expect(framePaper((jpeg(paperPhoto(1400, 1980, blur: 6)), const PaperFrame())).$2, PaperProblem.blurry);
  });

  test('TC-UNIT-087 a photo narrower than 1000 px, or cropped below it, is refused as too small', () {
    expect(framePaper((jpeg(paperPhoto(900, 1270)), const PaperFrame())).$2, PaperProblem.small);
    expect(framePaper((jpeg(paperPhoto(1400, 1980)), const PaperFrame(left: 0.4))).$2, PaperProblem.small);
    expect(framePaper((Uint8List.fromList([1, 2, 3]), const PaperFrame())).$2, PaperProblem.unreadable);
  });

  test('TC-UNIT-088 a 12 MP photo comes out at most 1600 px, upright, without metadata, and under 900 KB', () {
    final big = paperPhoto(3024, 4032, seed: 7);
    big.exif.imageIfd['Orientation'] = 6; // the camera held sideways: turn 90° clockwise to read it
    big.exif.gpsIfd['GPSLatitudeRef'] = 'N';
    final raw = jpeg(big, quality: 98);
    expect(raw.length, greaterThan(3 * 1024 * 1024)); // a real phone photo is this heavy
    final (pixels, problem) = framePaper((raw, const PaperFrame()));
    expect(problem, isNull);
    expect((pixels!.width, pixels.height), (1600, 1200)); // turned upright: landscape now
    final out = encodePaper(pixels);
    // ignore: avoid_print
    print('12 MP photo: ${raw.length ~/ 1024} KB → ${out.jpeg.length ~/ 1024} KB at ${out.width}×${out.height}');
    expect(out.jpeg.length, lessThanOrEqualTo(paperMaxBytes));
    final back = img.decodeJpg(out.jpeg)!;
    expect(back.exif.isEmpty, isTrue);
    expect((back.width, back.height), (out.width, out.height));
  });

  test('TC-UNIT-089 quarter turns and the crop are applied in that order', () {
    final (p, _) = framePaper((jpeg(paperPhoto(1400, 1980)), const PaperFrame(turns: 1, right: 0.75)));
    expect((p!.width, p.height), (1485, 1400).toScale());
  });

  test('TC-UNIT-090 pure noise that cannot be made small enough is shrunk until it fits the hard cap', () {
    final r = math.Random(3);
    final noise = img.Image(width: 1600, height: 1600);
    for (final px in noise) {
      px.setRgb(r.nextInt(256), r.nextInt(256), r.nextInt(256));
    }
    final out = encodePaper((rgba: noise.getBytes(order: img.ChannelOrder.rgba), width: 1600, height: 1600));
    expect(out.jpeg.length, lessThanOrEqualTo(paperMaxBytes));
    expect(out.width, lessThan(1600));
  });
}

extension on (int, int) {
  /// The size after the 1600 px cap.
  (int, int) toScale() {
    final s = math.min(1, paperMaxSide / math.max($1, $2));
    return (($1 * s).round(), ($2 * s).round());
  }
}

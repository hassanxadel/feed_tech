// A photo of a paper (tax card, commercial register), made ready for review: upright, turned and cropped as the
// business framed it, checked for size and sharpness, at most 1600 px, watermarked, and a JPEG without metadata.
// The heavy steps run in a background isolate; only the watermark (Arabic text) needs the UI isolate.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:image/image.dart' as img;

const paperMaxSide = 1600;
const paperMinWidth = 1000; // narrower, the numbers on a card cannot be read
const paperSoftBytes = 700 * 1024; // above this, lower the JPEG quality step by step
const paperMaxBytes = 900 * 1024; // hard cap: a Firestore document holds at most 1 MiB
const paperWatermark = 'للتوثيق على فيد تك فقط';

/// Below this the photo is too blurry to read. Variance of the Laplacian at 800 px wide; sharp phone photos of
/// papers score well above 100, a shaken or out-of-focus one far below (calibrated in test/paper_image_test.dart).
const blurLimit = 25.0;

/// Why a photo cannot be used, with what to tell the business.
enum PaperProblem {
  unreadable('تعذّر فتح هذه الصورة. جرّب صورة أخرى.'),
  small('الصورة صغيرة ولا تظهر تفاصيلها. صوّر المستند من قريب في مكان مضيء، أو اختر صورة أكبر.'),
  blurry('الصورة غير واضحة. ثبّت الهاتف وصوّر المستند في مكان مضيء، ثم حاول مرة أخرى.');

  const PaperProblem(this.message);
  final String message;
}

class PaperException implements Exception {
  const PaperException(this.problem);
  final PaperProblem problem;
  @override
  String toString() => problem.message;
}

/// How the business framed the photo: clockwise quarter turns, then the part kept, as fractions of the turned photo.
class PaperFrame {
  const PaperFrame({this.turns = 0, this.left = 0, this.top = 0, this.right = 1, this.bottom = 1});
  final int turns;
  final double left, top, right, bottom;
}

typedef Pixels = ({Uint8List rgba, int width, int height});

/// Sharpness: the variance of the Laplacian on a grey copy 800 px wide.
double sharpness(img.Image photo) {
  final small = photo.width > 800 ? img.copyResize(photo, width: 800) : photo;
  final rgb = small.convert(numChannels: 3, format: img.Format.uint8).getBytes(order: img.ChannelOrder.rgb);
  final w = small.width, h = small.height;
  final grey = Float64List(w * h);
  for (var i = 0; i < w * h; i++) {
    grey[i] = 0.299 * rgb[i * 3] + 0.587 * rgb[i * 3 + 1] + 0.114 * rgb[i * 3 + 2];
  }
  var sum = 0.0, sum2 = 0.0;
  var n = 0;
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final i = y * w + x;
      final l = 4 * grey[i] - grey[i - 1] - grey[i + 1] - grey[i - w] - grey[i + w];
      sum += l;
      sum2 += l * l;
      n++;
    }
  }
  if (n == 0) return 0;
  final mean = sum / n;
  return sum2 / n - mean * mean;
}

/// Step 1, in an isolate: (photo, frame) → upright, turned, cropped, checked and resized pixels with no metadata.
/// Returns the pixels, or the problem.
(Pixels?, PaperProblem?) framePaper((Uint8List, PaperFrame) job) {
  final (bytes, f) = job;
  img.Image? photo;
  try {
    photo = img.decodeImage(bytes);
  } catch (_) {} // not a picture
  if (photo == null) return (null, PaperProblem.unreadable);
  photo = img.bakeOrientation(photo); // the camera's EXIF rotation
  final turns = f.turns % 4;
  if (turns != 0) photo = img.copyRotate(photo, angle: 90 * turns);
  final x = (f.left.clamp(0, 1) * photo.width).round(), y = (f.top.clamp(0, 1) * photo.height).round();
  final w = ((f.right.clamp(0, 1) - f.left.clamp(0, 1)) * photo.width).round();
  final h = ((f.bottom.clamp(0, 1) - f.top.clamp(0, 1)) * photo.height).round();
  if (w < 1 || h < 1) return (null, PaperProblem.small);
  if (x != 0 || y != 0 || w != photo.width || h != photo.height) {
    photo = img.copyCrop(photo, x: x, y: y, width: w, height: h);
  }
  if (photo.width < paperMinWidth) return (null, PaperProblem.small);
  if (sharpness(photo) < blurLimit) return (null, PaperProblem.blurry);
  final scale = paperMaxSide / math.max(photo.width, photo.height);
  if (scale < 1) {
    photo = img.copyResize(photo,
        width: (photo.width * scale).round(), height: (photo.height * scale).round(), interpolation: img.Interpolation.average);
  }
  final rgba = photo.convert(numChannels: 4, format: img.Format.uint8, alpha: 255).getBytes(order: img.ChannelOrder.rgba);
  return ((rgba: rgba, width: photo.width, height: photo.height), null);
}

/// Step 3, in an isolate: pixels → a JPEG of at most [paperMaxBytes], quality 75 and lower only when needed.
/// Built from bare pixels, so nothing of the original file (GPS, camera, date) is in it.
typedef PaperJpeg = ({Uint8List jpeg, int width, int height});

PaperJpeg encodePaper(Pixels p) {
  var photo = img.Image.fromBytes(
      width: p.width, height: p.height, bytes: p.rgba.buffer, numChannels: 4, order: img.ChannelOrder.rgba);
  for (;;) {
    late Uint8List out;
    for (var q = 75; q >= 45; q -= 10) {
      out = img.encodeJpg(photo, quality: q);
      if (out.length <= paperSoftBytes) break;
    }
    if (out.length <= paperMaxBytes) return (jpeg: out, width: photo.width, height: photo.height);
    photo = img.copyResize(photo, width: (photo.width * 0.85).round());
  }
}

/// Step 2, on the UI isolate (it draws Arabic text): a light diagonal watermark repeated across the page, so the
/// copy cannot be used anywhere else and cannot be cropped away.
Future<Pixels> watermark(Pixels p) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(p.rgba);
  final desc = ui.ImageDescriptor.raw(buffer, width: p.width, height: p.height, pixelFormat: ui.PixelFormat.rgba8888);
  final photo = (await (await desc.instantiateCodec()).getNextFrame()).image;
  final w = p.width.toDouble(), h = p.height.toDouble();
  final rec = ui.PictureRecorder();
  final c = Canvas(rec)..drawImage(photo, Offset.zero, Paint());
  final line = TextPainter(
    text: TextSpan(
      text: paperWatermark,
      style: TextStyle(fontSize: math.max(w, h) / 22, fontWeight: FontWeight.w700, color: const Color(0x38000000)),
    ),
    textDirection: TextDirection.rtl,
  )..layout();
  final diagonal = math.sqrt(w * w + h * h);
  c
    ..translate(w / 2, h / 2)
    ..rotate(-math.atan2(h, w));
  final gap = line.height * 3.2;
  for (var y = -diagonal / 2; y < diagonal / 2; y += gap) {
    line.paint(c, Offset(-line.width / 2, y));
  }
  final out = await rec.endRecording().toImage(p.width, p.height);
  final bytes = (await out.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
  photo.dispose();
  out.dispose();
  return (rgba: bytes, width: p.width, height: p.height);
}

/// The whole way from a picked photo to the JPEG that is sent. Throws a [PaperException] the business can act on.
Future<PaperJpeg> preparePaper(Uint8List photo, PaperFrame frame) async {
  final (pixels, problem) = await compute(framePaper, (photo, frame));
  if (pixels == null) throw PaperException(problem!);
  return compute(encodePaper, await watermark(pixels));
}

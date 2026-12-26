// Taking or choosing a photo, and showing one.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/data/photo_store.dart';
import 'package:feedtech/core/constants/app_constants.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/arabic.dart';

/// Lets the user take or choose a photo, resized and compressed to [maxBytes]. Returns its bytes.
Future<Uint8List?> pickPhoto(BuildContext context, {double maxSide = 1000, int maxBytes = maxPhotoBytes}) async {
  final source = await actionSheet<ImageSource>(context, title: 'من أين الصورة؟', actions: const [
    (ImageSource.camera, 'التقط صورة بالكاميرا', Symbols.photo_camera_rounded),
    (ImageSource.gallery, 'اختر من الصور', Symbols.photo_library_rounded),
  ]);
  if (source == null || !context.mounted) return null;
  return takePhoto(context, source, maxSide: maxSide, maxBytes: maxBytes);
}

/// A photo from the camera or the gallery, resized and compressed to [maxBytes]. Returns its bytes.
Future<Uint8List?> takePhoto(BuildContext context, ImageSource source,
    {double maxSide = 1000, int maxBytes = 500 * 1024}) async {
  XFile? x;
  try {
    x = await ImagePicker().pickImage(source: source, maxWidth: maxSide, maxHeight: maxSide, imageQuality: 70);
  } catch (_) {
    // Usually a refused camera or photos permission.
    if (context.mounted) {
      showProblem(context, 'لا يمكن فتح ${source == ImageSource.camera ? 'الكاميرا' : 'الصور'}. اسمح للتطبيق بذلك من إعدادات الهاتف.');
    }
    return null;
  }
  if (x == null) return null;
  final bytes = await x.readAsBytes();
  // A close-up of grain is full of detail and a screenshot is not a JPEG: both can come out too big.
  final fits = bytes.length <= maxBytes ? bytes : await compute(shrinkPhoto, (bytes, maxBytes));
  if (fits == null && context.mounted) showProblem(context, 'تعذّر فتح هذه الصورة. جرّب صورة أخرى.');
  return fits;
}

/// (bytes, max) → a JPEG of at most max bytes, as large as that allows; null when it cannot be read.
Uint8List? shrinkPhoto((Uint8List, int) job) {
  final (bytes, max) = job;
  try {
    final photo = img.bakeOrientation(img.decodeImage(bytes)!);
    for (var scale = 1.0; scale > 0.2; scale *= 0.8) {
      final out = img.encodeJpg(scale == 1 ? photo : img.copyResize(photo, width: (photo.width * scale).round()), quality: 60);
      if (out.length <= max) return out;
    }
  } catch (_) {} // not a picture
  return null;
}

/// The middle square of a photo, [size]×[size] PNG: profile photos are shown as circles.
Future<Uint8List> cropSquare(Uint8List bytes, {int size = 256}) async {
  final img = (await (await ui.instantiateImageCodec(bytes)).getNextFrame()).image;
  final side = math.min(img.width, img.height).toDouble();
  final src = Rect.fromLTWH((img.width - side) / 2, (img.height - side) / 2, side, side);
  final rec = ui.PictureRecorder();
  Canvas(rec).drawImageRect(
      img, src, Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()), Paint()..filterQuality = FilterQuality.high);
  final out = await rec.endRecording().toImage(size, size);
  return (await out.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

/// How the app asks for the business's photo, the same everywhere.
const photoLabel = 'أضف صورة أو لوجو شركتك';
const photoHint = 'استخدم لوجو شركتك أو صورة تعبر عن نشاطك';

/// A logo or personal photo: picked, cropped to the middle square and made small. Returns its bytes.
Future<Uint8List?> pickAvatar(BuildContext context) async {
  final b = await pickPhoto(context, maxSide: 800, maxBytes: 500 * 1024); // cropSquare makes it small
  if (b == null) return null;
  try {
    return await cropSquare(b);
  } catch (_) {
    if (context.mounted) showProblem(context, 'تعذّر فتح هذه الصورة. جرّب صورة أخرى.');
    return null;
  }
}

/// Picks a photo and saves it to the shared `photos` collection; returns what to keep (see photo_store.dart).
Future<String?> addPhoto(BuildContext context) async {
  final bytes = await pickPhoto(context);
  if (bytes == null || !context.mounted) return null;
  String? id;
  await attempt(context, () async => id = await savePhoto(bytes));
  return id;
}

/// A photo from the `photos` collection, or a clear placeholder when there is none.
class PhotoBox extends StatelessWidget {
  const PhotoBox(this.id,
      {super.key,
      this.size = 84,
      this.icon = Symbols.image_rounded,
      this.label = 'لا توجد صورة',
      this.circle = false,
      this.letters = ''});
  final String? id;
  final double size;
  final IconData icon;
  final String label;
  final String letters; // in a circle instead of the icon
  final bool circle;

  Widget _frame(Widget child) => ClipRRect(
        borderRadius: BorderRadius.circular(circle ? size : R.field),
        child: SizedBox.square(dimension: size, child: child),
      );

  Widget _placeholder(BuildContext context) => _frame(ColoredBox(
        color: circle ? C.greenBg : C.group,
        child: letters.isNotEmpty ? _letters(context) : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: size * (circle ? 0.5 : 0.36), color: circle ? C.green : C.edge),
          if (size >= 80 && !circle && label.isNotEmpty)
            Text(label, style: tt(context).labelSmall?.copyWith(color: C.muted), textAlign: TextAlign.center),
        ]),
      ));

  Widget _letters(BuildContext context) => Center(
        child: ExcludeSemantics(
          child: Text(letters,
              textScaler: TextScaler.noScaling, // it fills its circle already
              style: tt(context).titleMedium?.copyWith(
                  color: C.green, fontSize: size * 0.36, fontWeight: FontWeight.w800, height: 1.2)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (id == null || id!.isEmpty) return _placeholder(context);
    return FutureBuilder<Uint8List?>(
      future: loadPhoto(id!),
      builder: (context, s) => s.data == null
          ? (s.connectionState == ConnectionState.done ? _placeholder(context) : _frame(const ColoredBox(color: C.group)))
          : _frame(Image.memory(s.data!, fit: BoxFit.cover, semanticLabel: 'صورة', gaplessPlayback: true)),
    );
  }
}

/// A business's round photo or logo; the placeholder shows its initials when [name] is given, else what kind of
/// business it is.
class Avatar extends StatelessWidget {
  const Avatar(this.photoId, {super.key, this.size = 48, this.kind, this.name = ''});
  final String? photoId;
  final double size;
  final String? kind;
  final String name;
  @override
  Widget build(BuildContext context) =>
      PhotoBox(photoId, size: size, circle: true, icon: kinds[kind]?.icon ?? Symbols.storefront_rounded, letters: initials(name));
}

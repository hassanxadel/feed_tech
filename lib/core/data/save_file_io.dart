import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

/// Opens the phone's share sheet with the file. On an iPad the sheet is a popover and needs a point to come from
/// (without one it fails): the middle of the screen.
Future<void> saveFile(String name, Uint8List bytes, String mime) => SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(bytes, mimeType: mime, name: name)],
    fileNameOverrides: [name],
    title: name,
    sharePositionOrigin: screenMiddle()));

Rect screenMiddle() {
  final v = WidgetsBinding.instance.platformDispatcher.views.first;
  return Rect.fromCenter(center: (v.physicalSize / v.devicePixelRatio).center(Offset.zero), width: 1, height: 1);
}

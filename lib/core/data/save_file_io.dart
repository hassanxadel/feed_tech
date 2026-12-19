import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

/// Opens the phone's share sheet with the file.
Future<void> saveFile(String name, Uint8List bytes, String mime) => SharePlus.instance
    .share(ShareParams(files: [XFile.fromData(bytes, mimeType: mime, name: name)], fileNameOverrides: [name], title: name));

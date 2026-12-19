// Saves a file the app made on the device: the share sheet on phones (save to Files, send on WhatsApp, e-mail…),
// a direct download in the browser.

import 'dart:typed_data';

import 'save_file_io.dart' if (dart.library.js_interop) 'save_file_web.dart' as platform;

const xlsxMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
const csvMime = 'text/csv;charset=utf-8';

/// Tests replace it: they have neither a share sheet nor a browser.
Future<void> Function(String name, Uint8List bytes, String mime) saveFile = platform.saveFile;

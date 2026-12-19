import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Downloads the file straight away.
Future<void> saveFile(String name, Uint8List bytes, String mime) async {
  final url = web.URL.createObjectURL(web.Blob(<JSAny>[bytes.toJS].toJS, web.BlobPropertyBag(type: mime)));
  (web.document.createElement('a') as web.HTMLAnchorElement)
    ..href = url
    ..download = name
    ..click();
  Future.delayed(const Duration(seconds: 10), () => web.URL.revokeObjectURL(url));
}

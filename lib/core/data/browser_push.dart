// What a browser needs around push notifications (web/firebase-messaging-sw.js shows them and handles the tap).
export 'browser_push_io.dart' if (dart.library.js_interop) 'browser_push_web.dart';

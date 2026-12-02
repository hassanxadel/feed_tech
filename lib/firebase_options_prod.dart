// Placeholder for the PRODUCTION Firebase project (real users). Replace this whole file by running:
//
//   flutterfire configure --project=<production-project-id> --out=lib/firebase_options_prod.dart \
//     --platforms=android,ios,web --android-package-name=com.feedtech.app --ios-bundle-id=com.feedtech.app
//
// See docs/PRODUCTION.md. Until then, production builds stop with this clear message instead of
// silently writing real users into the test project.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => throw UnsupportedError(
      'The production Firebase project is not connected yet. Run flutterfire configure as described in docs/PRODUCTION.md.');
}

// The admin dashboard: a separate web app on its own Hosting site (see docs/ADMIN.md).
//   flutter build web --release --pwa-strategy=none -t lib/admin/main.dart -o build/admin
// Local testing against the emulators: add --dart-define=EMULATOR=true (and -o build/admin_emu).

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';

import 'package:feedtech/admin/shell.dart';
import 'package:feedtech/firebase_options.dart' as test;
import 'package:feedtech/firebase_options_prod.dart' as prod;
import 'package:feedtech/services/app_services.dart' show AppEnv;

const _emulator = bool.fromEnvironment('EMULATOR');
const _recaptchaKey = String.fromEnvironment('RECAPTCHA_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
      options:
          AppEnv.isProd ? prod.DefaultFirebaseOptions.currentPlatform : test.DefaultFirebaseOptions.currentPlatform);
  if (_emulator) {
    await FirebaseAuth.instance.useAuthEmulator('localhost', 9099);
    FirebaseFirestore.instance.useFirestoreEmulator('localhost', 8085);
    await FirebaseStorage.instance.useStorageEmulator('localhost', 9199);
    FirebaseFunctions.instance.useFunctionsEmulator('localhost', 5001);
  } else if (_recaptchaKey.isNotEmpty) {
    try {
      await FirebaseAppCheck.instance.activate(providerWeb: ReCaptchaV3Provider(_recaptchaKey));
    } catch (e) {
      debugPrint('app check: $e');
    }
  }
  // A staff session ends when the browser window closes (shared office computers). Emulator builds keep none:
  // a release build checks a saved session while starting, before the emulator is attached, and would then
  // quietly talk to the live project.
  await FirebaseAuth.instance.setPersistence(_emulator ? Persistence.NONE : Persistence.SESSION);
  runApp(const AdminApp());
}

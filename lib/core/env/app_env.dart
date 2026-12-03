// App-wide services: which Firebase project to use, connectivity, crash reporting and public links.

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Test or production data. Android builds pick it from the flavor (`--flavor prod`); iOS and web
/// builds from `--dart-define=ENV=prod`. Everything else (and debug runs) uses the test project.
class AppEnv {
  static bool get isProd => appFlavor == 'prod' || const String.fromEnvironment('ENV') == 'prod';

  /// Where the privacy policy and terms are published (the Firebase Hosting site of the same project).
  static String get webUrl =>
      const String.fromEnvironment('WEB_URL').isNotEmpty
          ? const String.fromEnvironment('WEB_URL')
          : (isProd ? 'https://feedtech-prod.web.app' : 'https://feedtech-fabe2.web.app');
  static Uri get privacyUrl => Uri.parse('$webUrl/privacy.html');
  static Uri get termsUrl => Uri.parse('$webUrl/terms.html');
}

/// Whether the phone has a network at all (Wi-Fi or mobile data).
class Net {
  static bool _online(List<ConnectivityResult> r) => r.isEmpty || r.any((x) => x != ConnectivityResult.none);
  static Future<bool> online() async {
    try {
      return _online(await Connectivity().checkConnectivity());
    } catch (_) {
      return true; // if the check itself fails, let the request try
    }
  }

  // Where the check is unavailable (some browsers), no banner rather than an error.
  static Stream<bool> get changes =>
      Connectivity().onConnectivityChanged.map(_online).distinct().handleError((Object _) {});
}

/// Sends unexpected errors to Crashlytics on phones (the web has no Crashlytics).
void reportError(Object error, StackTrace stack, {String? reason}) {
  if (kIsWeb) return;
  FirebaseCrashlytics.instance.recordError(error, stack, reason: reason);
}

// App-wide services: connectivity, crash reporting and public links.

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

class AppEnv {
  /// Where the privacy policy and terms are published (the project's Firebase Hosting site).
  static String get webUrl =>
      const String.fromEnvironment('WEB_URL').isNotEmpty
          ? const String.fromEnvironment('WEB_URL')
          : 'https://feedtech-prod.web.app';
  static Uri get privacyUrl => Uri.parse('$webUrl/privacy.html');
  static Uri get termsUrl => Uri.parse('$webUrl/terms.html');
  static const supportEmail = 'support@feedtech.app'; // also in web/terms.html and web/privacy.html

  /// The account backend (backend/, on Netlify): WhatsApp codes, account creation, staff decisions.
  static const backendUrl = String.fromEnvironment('BACKEND_URL', defaultValue: 'https://feedtech-api.netlify.app');

  /// Sign-up checks the phone with a WhatsApp code. `--dart-define=OTP_ENABLED=false` is for runs against the
  /// emulators: sign-up then creates the sign-in directly (production refuses such accounts).
  /// Not const, so a test can switch it.
  static bool otpEnabled = const bool.fromEnvironment('OTP_ENABLED', defaultValue: true);

  /// Who sends the sign-up code (docs/MANUAL_OTP.md). `manual`: FeedTech staff, by hand from WhatsApp Business,
  /// with Firebase alone (Spark); there is no backend then. `cloudApi`: the backend (backend/) through the WhatsApp
  /// Cloud API, once it is live: `--dart-define=OTP_PROVIDER=cloudApi`. Not const, so a test can switch it.
  static OtpProvider otpProvider = const String.fromEnvironment('OTP_PROVIDER') == 'cloudApi' ? OtpProvider.cloudApi : OtpProvider.manual;

  /// The backend answers only with the Cloud API: welcome messages, staff decisions, WhatsApp notices.
  static bool get usesBackend => otpProvider == OtpProvider.cloudApi;

  /// This iPhone build carries the Sign in with Apple entitlement, which only a build signed with the paid Apple
  /// Developer account can have: the TestFlight workflow (codemagic.yaml) passes
  /// `--dart-define=APPLE_SIGN_IN_ENABLED=true`, the unsigned build for Sideloadly does not. The web and Android need
  /// no flag: config/auth in Firestore switches Google and Apple there (docs/APPLE_SIGN_IN.md). Not const, so a test
  /// can switch it.
  static bool appleEntitlement = const bool.fromEnvironment('APPLE_SIGN_IN_ENABLED');

  /// The Android app (not the web on an Android phone). Not final, so a test can switch it.
  static bool android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// An iPhone, iPad or Mac, in the app or in a browser (Safari, the home-screen app): Apple's button comes first.
  static bool get appleDevice => const {TargetPlatform.iOS, TargetPlatform.macOS}.contains(defaultTargetPlatform);

  /// The iPhone app (not Safari): customer service's WhatsApp opens with whatsapp://. No platform shows a price, a
  /// plan or a way to pay: activation is arranged on WhatsApp, outside the app (activation.dart). Not final, so a test
  /// can switch it.
  static bool ios = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
}

enum OtpProvider { manual, cloudApi }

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

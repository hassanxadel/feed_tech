import 'dart:async';
import 'dart:ui';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/firebase_options.dart';
import 'package:feedtech/app/auth_gate.dart';
import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/new_version.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/features/auth/presentation/auth_screens.dart' show authMessage, signInCancelled;
import 'package:feedtech/core/widgets/keyboard.dart';

/// Local testing only: `flutter build web --dart-define=EMULATOR=true -o build/web_emu` talks to the
/// Firebase emulators (`firebase emulators:start`), never to the live project.
const _emulator = bool.fromEnvironment('EMULATOR');

/// App Check on the web needs a reCAPTCHA v3 site key: `--dart-define=RECAPTCHA_KEY=...`.
const _recaptchaKey = String.fromEnvironment('RECAPTCHA_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Sign in with Google or Apple on the web comes back to this same site (Hosting serves /__/auth/ on each of the project's
  // domains): Safari and Firefox block the storage that a different auth domain needs after a redirect.
  final options = DefaultFirebaseOptions.currentPlatform, host = Uri.base.host;
  await Firebase.initializeApp(
      options: kIsWeb && host.startsWith('feedtech-prod.') ? options.copyWith(authDomain: host) : options);
  if (_emulator) {
    await FirebaseAuth.instance.useAuthEmulator('localhost', 9099);
    // Keep no saved sign-in: a release web build checks a saved one while starting, before the emulator is
    // attached, and then quietly talks to the live project for the rest of the visit.
    if (kIsWeb) await FirebaseAuth.instance.setPersistence(Persistence.NONE);
    FirebaseFirestore.instance.useFirestoreEmulator('localhost', 8085);
    await FirebaseStorage.instance.useStorageEmulator('localhost', 9199);
  } else {
    await _appCheck();
  }
  if (!kIsWeb) {
    // Crash reports from phones (not from debug runs on a developer's machine).
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(!kDebugMode);
    FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
    PlatformDispatcher.instance.onError = (e, st) {
      FirebaseCrashlytics.instance.recordError(e, st, fatal: true);
      return true;
    };
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    // Android 15 and later always draw behind the system bars; older phones do the same, so every phone looks alike.
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
  deps = Deps.firebase();
  runApp(const FeedTechApp());
  if (kIsWeb) {
    // Back from Google's or Apple's page: Firebase finished the sign-in or link itself; a refusal is said here.
    deps.auth.finishRedirect().catchError((Object e) {
      if (!signInCancelled(e)) showTopBanner('تسجيل الدخول', authMessage(e));
    });
  }
}

/// Proves requests come from this app (not a script using the API key). Turn on enforcement in the
/// Firebase console only after the store builds are live, or older installs stop working.
Future<void> _appCheck() async {
  try {
    if (kIsWeb) {
      if (_recaptchaKey.isEmpty) return;
      await FirebaseAppCheck.instance.activate(providerWeb: ReCaptchaV3Provider(_recaptchaKey));
    } else {
      await FirebaseAppCheck.instance.activate(
        providerAndroid: kDebugMode ? const AndroidDebugProvider() : const AndroidPlayIntegrityProvider(),
        providerApple: kDebugMode ? const AppleDebugProvider() : const AppleAppAttestWithDeviceCheckFallbackProvider(),
      );
    }
  } catch (e, st) {
    reportError(e, st, reason: 'app check');
  }
}

class FeedTechApp extends StatelessWidget {
  const FeedTechApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'فيد تك',
        navigatorKey: appNavigator,
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'), // Arabic, right-to-left everywhere (dialogs and date picker too)
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: buildTheme(),
        // Follows the phone's text size, up to 1.5× (text is already large: 18pt body).
        builder: (context, child) =>
            MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.5, child: KeyboardFrame(child: _OfflineBanner(child: NewVersionBar(child: child!)))),
        home: const AuthGate(),
      );
}

/// A strip at the top while the phone has no network, so nobody wonders why nothing updates.
class _OfflineBanner extends StatefulWidget {
  const _OfflineBanner({required this.child});
  final Widget child;
  @override
  State<_OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends State<_OfflineBanner> {
  bool _online = true;
  StreamSubscription<bool>? _sub;

  @override
  void initState() {
    super.initState();
    Net.online().then((v) => mounted ? setState(() => _online = v) : null);
    _sub = Net.changes.listen((v) => setState(() => _online = v));
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 250),
          child: _online
              ? const SizedBox(width: double.infinity)
              : Material(
                  color: C.ink,
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      child: Row(children: [
                        const Icon(Symbols.wifi_off_rounded, color: Colors.white),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text('لا يوجد اتصال بالإنترنت. تظهر لك آخر بيانات محفوظة.',
                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.white)),
                        ),
                      ]),
                    ),
                  ),
                ),
        ),
        Expanded(child: _online ? widget.child : MediaQuery.removePadding(context: context, removeTop: true, child: widget.child)),
      ]);
}

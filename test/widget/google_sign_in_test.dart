// Sign in with Google (docs/APPLE_SIGN_IN.md, "Sign in with Google"): which buttons each platform shows, Google's
// own look, and a Google account proving its phone like an Apple one; a phone that already has an account gets Google
// linked instead of a second account.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/features/auth/presentation/auth_screens.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/me.dart';

import '../support/fakes.dart';
import '../support/screens.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  /// Where the app runs: the Android app, the iPhone app (with or without Apple's entitlement), or a browser on
  /// [platform]. Put back after the test; the platform by [home], before the test ends (Flutter checks it).
  void runOn({bool android = false, bool ios = false, bool entitled = false, TargetPlatform? platform}) {
    final was = (AppEnv.android, AppEnv.ios, AppEnv.appleEntitlement);
    AppEnv.android = android;
    AppEnv.ios = ios;
    AppEnv.appleEntitlement = entitled;
    debugDefaultTargetPlatformOverride = platform;
    addTearDown(() {
      AppEnv.android = was.$1;
      AppEnv.ios = was.$2;
      AppEnv.appleEntitlement = was.$3;
    });
  }

  void home() => debugDefaultTargetPlatformOverride = null;

  FilledButton filled(WidgetTester t, String key) =>
      t.widget<FilledButton>(find.descendant(of: byKey(key), matching: find.byWidgetPredicate((w) => w is FilledButton)));

  const both = {'google.com', 'apple.com'}, google = {'google.com'};

  testWidgets('TC-WIDGET-083 the buttons on each platform: Android Google only, Apple first on Apple devices', (t) async {
    useFakes();
    runOn(android: true, platform: TargetPlatform.android);
    expect(offeredFor(both), ['google.com'], reason: 'the Android app: Google only');

    runOn(ios: true, entitled: true, platform: TargetPlatform.iOS);
    expect(offeredFor(both), ['apple.com', 'google.com'], reason: 'the App Store build: Apple first');
    expect(offeredFor(google), isEmpty, reason: 'App Store 4.8: no Google without Apple in a store build');

    runOn(ios: true, platform: TargetPlatform.iOS);
    expect(offeredFor(both), ['google.com'], reason: 'the Sideloadly build has no Apple entitlement');

    runOn(platform: TargetPlatform.iOS);
    expect(offeredFor(both), ['apple.com', 'google.com'], reason: 'Safari on an iPhone, or the home-screen app');
    runOn(platform: TargetPlatform.macOS);
    expect(offeredFor(both), ['apple.com', 'google.com'], reason: 'an iPad (it says Mac) or a Mac');
    expect(offeredFor(google), ['google.com'], reason: 'Apple not switched on yet');

    runOn(platform: TargetPlatform.windows);
    expect(offeredFor(both), ['google.com', 'apple.com'], reason: 'a computer: Google first, Apple once switched on');
    expect(offeredFor(google), ['google.com']);
    expect(offeredFor({}), isEmpty, reason: 'both switched off in config/auth');

    // Google and Apple accounts prove their phone with the codes sent by hand: none with the backend's codes.
    AppEnv.otpProvider = OtpProvider.cloudApi;
    expect(offeredFor(both), isEmpty);
    home();
  });

  testWidgets('TC-WIDGET-084 the Google button: white with the four-colour G, as tall as the main button, on both screens',
      (t) async {
    final f = useFakes()..auth.switchedOn = google;
    runOn(android: true, platform: TargetPlatform.android);
    await show(t, const LoginScreen());
    expect(find.text('أو'), findsOneWidget);
    expect(find.text('المتابعة باستخدام Google'), findsOneWidget);
    expect(byKey('login-apple'), findsNothing);
    final style = filled(t, 'login-google').style!;
    expect(style.backgroundColor!.resolve({}), Colors.white);
    expect(style.side!.resolve({})!.color, const Color(0xFF747775));
    expect(find.descendant(of: byKey('login-google'), matching: find.byType(GoogleMark)), findsOneWidget);
    expect(t.getSize(byKey('login-google')).height, t.getSize(byKey('login-submit')).height);
    await tapKey(t, 'login-google');
    expect(f.auth.signedInWith, ['google.com']);

    await show(t, const PhoneCodeFlow(purpose: 'signup'));
    expect(byKey('signup-google'), findsOneWidget);

    // Google's dark button on a dark screen.
    await show(
        t,
        Theme(
            data: ThemeData(brightness: Brightness.dark),
            child: Scaffold(
                body: IdpButton(key: const Key('dark'), provider: 'google.com', label: 'G', onPressed: () async {}))));
    final dark = filled(t, 'dark').style!;
    expect(dark.backgroundColor!.resolve({}), const Color(0xFF131314));

    // A refusal is said; closing Google's sheet is not.
    f.auth.failWith = const AuthFailure('canceled');
    await show(t, const LoginScreen(key: Key('again')));
    await tapKey(t, 'login-google');
    expect(find.textContaining('حدثت مشكلة'), findsNothing);
    f.auth.failWith = const AuthFailure('google-failed');
    await tapKey(t, 'login-google');
    expect(find.textContaining('تعذّر الدخول بـ Google'), findsOneWidget);
    await messageLeaves(t);
    home();
  });

  testWidgets('TC-WIDGET-085 a new Google account proves its phone; a number that has an account gets Google linked',
      (t) async {
    final f = useFakes()..auth.methods = ['google.com'];
    var done = 0;
    await show(t, PhoneCodeFlow(purpose: 'idp', onDone: () => done++));
    expect(find.text('أكّد رقم موبايلك'), findsOneWidget);
    await typeIn(t, 'code-phone', '01012345678');
    await next(t);
    expect(f.otp.requests, ['+201012345678']);
    await typeIn(t, 'code-digits', '482913');
    await tapKey(t, 'code-skip-password');
    expect(done, 1);
    await t.pump(const Duration(minutes: 3)); // the resend timer

    // The same number from a second Google sign-in: no second account, the phone's password links Google to it.
    f.otp.requestFails = const AuthFailure('already-registered');
    await show(t, PhoneCodeFlow(key: const Key('again'), purpose: 'idp', onDone: () => done++));
    await typeIn(t, 'code-phone', '01012345678');
    await next(t);
    expect(find.text('ربط Google'), findsOneWidget);
    expect(find.text('ادخل برقم الموبايل وكلمة السر عشان نربط Google بحسابك.'), findsOneWidget);
    await typeIn(t, 'link-password', 'feed1234');
    await tapKey(t, 'link-submit');
    expect(f.auth.moved, [('google.com', '+201012345678', 'feed1234')]);
    expect(f.otp.requests, ['+201012345678'], reason: 'no code for a number that has an account');
    await messageLeaves(t);
  });

  testWidgets('TC-WIDGET-086 طرق الدخول: link or unlink Google, never the last way in; Apple not offered on Android',
      (t) async {
    final f = useFakes()
      ..auth.methods = ['google.com']
      ..auth.switchedOn = both;
    runOn(android: true, platform: TargetPlatform.android);
    Me.phone = '+201012345678';
    await show(t, const SignInMethodsScreen());
    expect(find.text('Google مربوط بحسابك'), findsOneWidget);
    expect(byKey('methods-google-off'), findsNothing, reason: 'Google is the only way in');
    expect(byKey('methods-apple'), findsNothing, reason: 'the Android app offers Google only');

    await tapKey(t, 'methods-password-add');
    await typeIn(t, 'password-new', 'feed1234');
    await typeIn(t, 'password-new2', 'feed1234');
    await tapKey(t, 'password-save');
    expect(f.auth.added, [('+201012345678', 'feed1234')]);

    await tapKey(t, 'methods-google-off');
    await t.tap(find.text('ألغِ الربط'));
    await settle(t);
    expect(f.auth.unlinked, ['google.com']);
    expect(byKey('methods-password-off'), findsNothing, reason: 'the password is now the only way in');

    await tapKey(t, 'methods-google');
    expect(f.auth.links, ['google.com']);
    expect(byKey('methods-password-off'), findsOneWidget);
    await messageLeaves(t);
    Me.clear();
    home();
  });
}

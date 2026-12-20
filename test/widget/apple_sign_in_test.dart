// Sign in with Apple (docs/APPLE_SIGN_IN.md): the button only with the flag, and an Apple account proves a phone
// before anything else; a phone that already has an account gets Apple linked instead of a second account.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:feedtech/app/auth_gate.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/features/auth/presentation/auth_screens.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/me.dart';

import '../support/fakes.dart';
import '../support/screens.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  void appleOn() {
    AppEnv.appleSignIn = true;
    addTearDown(() => AppEnv.appleSignIn = false);
  }

  Color fill(WidgetTester t, Finder button) => t
      .widget<FilledButton>(find.descendant(of: button, matching: find.byWidgetPredicate((w) => w is FilledButton)))
      .style!
      .backgroundColor!
      .resolve({})!;

  testWidgets('TC-WIDGET-070 the Apple button: only with the flag, black, as tall as the main button, on both screens',
      (t) async {
    final f = useFakes();
    await show(t, const LoginScreen());
    expect(byKey('login-apple'), findsNothing, reason: 'off until Apple is set up in Firebase');

    appleOn();
    await show(t, const LoginScreen());
    expect(find.text('أو'), findsOneWidget);
    expect(find.text('تسجيل الدخول باستخدام Apple'), findsOneWidget);
    expect(fill(t, byKey('login-apple')), Colors.black);
    expect(t.getSize(byKey('login-apple')).height, t.getSize(byKey('login-submit')).height);
    await tapKey(t, 'login-apple');
    expect(f.auth.appleSignIns, 1);

    await show(t, const PhoneCodeFlow(purpose: 'signup'));
    expect(find.text('المتابعة باستخدام Apple'), findsOneWidget);

    // White on a dark screen.
    await show(
        t,
        Theme(
            data: ThemeData(brightness: Brightness.dark),
            child: Scaffold(body: AppleButton(key: const Key('dark'), label: 'Apple', onPressed: () async {}))));
    expect(fill(t, byKey('dark')), Colors.white);

    // Apple accounts prove their phone with the codes sent by hand: none with the backend's codes.
    AppEnv.otpProvider = OtpProvider.cloudApi;
    await show(t, const LoginScreen());
    expect(byKey('login-apple'), findsNothing);
  });

  testWidgets('TC-WIDGET-071 an Apple account proves its phone first; the password is optional', (t) async {
    final f = useFakes();
    var done = 0;
    await show(t, PhoneCodeFlow(purpose: 'apple', onDone: () => done++));
    expect(find.text('أكّد رقم موبايلك'), findsOneWidget);
    await tapKey(t, 'step-back');
    expect(f.auth.signOuts, 1, reason: 'the first screen: back signs out, nothing opens without the phone');

    await typeIn(t, 'code-phone', '01012345678');
    await next(t);
    expect(f.otp.requests, ['+201012345678']);
    await typeIn(t, 'code-digits', '482913');
    expect(find.text('اعمل كلمة سر (اختياري)'), findsOneWidget);
    await tapKey(t, 'code-skip-password');
    expect(done, 1);
    expect(f.auth.added, isEmpty);

    // Or with a password, so the phone signs in too.
    await show(t, PhoneCodeFlow(key: const Key('again'), purpose: 'apple', onDone: () => done++));
    await typeIn(t, 'code-phone', '01012345678');
    await next(t);
    await typeIn(t, 'code-digits', '482913');
    await typeIn(t, 'code-password', 'feed1234');
    await typeIn(t, 'code-password2', 'feed1234');
    await next(t);
    expect(f.auth.added, [('+201012345678', 'feed1234')]);
    expect(done, 2);
    await t.pump(const Duration(minutes: 3)); // the resend timer
  });

  testWidgets('TC-WIDGET-072 a phone that already has an account: Apple joins it, no second account', (t) async {
    final f = useFakes()..otp.requestFails = const AuthFailure('already-registered');
    await show(t, PhoneCodeFlow(purpose: 'apple', onDone: () {}));
    await typeIn(t, 'code-phone', '01012345678');
    await next(t);
    expect(find.text('الرقم ده عليه حساب بالفعل'), findsOneWidget);
    expect(find.text('ادخل برقم الموبايل وكلمة السر عشان نربط Apple بحسابك.'), findsOneWidget);
    expect(find.text('01012345678'), findsOneWidget);

    f.auth.failWith = const AuthFailure('invalid-credential');
    await typeIn(t, 'link-apple-password', 'wrong123');
    await tapKey(t, 'link-apple-submit');
    expect(find.textContaining('رقم الهاتف أو كلمة السر غير صحيحة'), findsOneWidget);
    expect(f.auth.moved, isEmpty);

    f.auth.failWith = null;
    await typeIn(t, 'link-apple-password', 'feed1234');
    await tapKey(t, 'link-apple-submit');
    expect(f.auth.moved, [('+201012345678', 'feed1234')]);
    expect(f.otp.requests, isEmpty, reason: 'no code for a number that has an account');
    await messageLeaves(t);
  });

  testWidgets('TC-WIDGET-073 closed half-way, an Apple account opens at its phone step again', (t) async {
    final f = useFakes(); // phone '' (Apple's e-mail, no login name), nothing proved
    await show(t, const PhoneGate(uid: 'apple1'));
    expect(find.text('أكّد رقم موبايلك'), findsOneWidget);
    expect(f.otp.requests, isEmpty);
  });

  testWidgets('TC-WIDGET-074 the profile starts with the name Apple gave', (t) async {
    useFakes().auth.displayName = 'سارة أحمد';
    await show(t, const SignUpScreen());
    expect(find.text('سارة أحمد'), findsOneWidget);
  });

  testWidgets('TC-WIDGET-075 طرق الدخول: add a password, link or unlink Apple, never the last way in', (t) async {
    final f = useFakes()..auth.methods = ['apple.com'];
    appleOn();
    Me.phone = '+201012345678';
    await show(t, const SignInMethodsScreen());
    expect(byKey('methods-apple-off'), findsNothing, reason: 'Apple is the only way in');

    await tapKey(t, 'methods-password-add');
    expect(find.text('اعمل كلمة سر'), findsOneWidget);
    await typeIn(t, 'password-new', 'feed1234');
    await typeIn(t, 'password-new2', 'feed1234');
    await tapKey(t, 'password-save');
    expect(f.auth.added, [('+201012345678', 'feed1234')]);

    await tapKey(t, 'methods-apple-off');
    await t.tap(find.text('ألغِ الربط'));
    await settle(t);
    expect(f.auth.unlinked, ['apple.com']);
    expect(byKey('methods-password-off'), findsNothing, reason: 'the password is now the only way in');

    await tapKey(t, 'methods-apple');
    expect(f.auth.appleLinks, 1);
    expect(byKey('methods-password-off'), findsOneWidget);
    await messageLeaves(t);
    Me.clear();
  });
}

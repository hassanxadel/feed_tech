// Every keyboard of the app closes both ways, a tap outside and "تم", and never covers the main button: each screen with
// a field, as on an iPhone SE (375 × 667) with a 300-point keyboard. The dashboard's fields are at the end.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:feedtech/admin/sign_in.dart';
import 'package:feedtech/admin/ui.dart' as admin;
import 'package:feedtech/core/widgets/keyboard.dart';
import 'package:feedtech/core/widgets/pickers.dart';
import 'package:feedtech/features/auth/presentation/auth_screens.dart';
import 'package:feedtech/features/deals/presentation/payment_widgets.dart';
import 'package:feedtech/features/market/presentation/market_screens.dart';
import 'package:feedtech/features/market/presentation/my_ads_screens.dart';
import 'package:feedtech/features/moderation/domain/moderation.dart';
import 'package:feedtech/features/moderation/presentation/moderation_widgets.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/profile_screens.dart';
import 'package:feedtech/features/profile/presentation/verification_screens.dart';
import 'package:feedtech/features/reports/presentation/report_screens.dart';
import 'package:feedtech/features/requests/presentation/requests_screens.dart';

import '../support/fakes.dart';
import '../support/screens.dart';
import '../unit/report_test.dart' show order;

const _keyboard = 300.0;

/// Where the keyboard and its bar begin on the test's phone.
const _top = 667 - _keyboard - KeyboardFrame.barHeight;

Finder _editable(String key) => find.descendant(of: byKey(key), matching: find.byType(EditableText), matchRoot: true);

bool _typing(WidgetTester t) => t.testTextInput.isVisible;

Future<void> _keyboardIs(WidgetTester t, bool open) async {
  t.view.viewInsets = open ? const FakeViewPadding(bottom: _keyboard) : FakeViewPadding.zero;
  await settle(t);
}

/// Taps the field and lets the phone raise its keyboard.
Future<void> _type(WidgetTester t, String field) async {
  if (_editable(field).evaluate().isEmpty) await t.scrollUntilVisible(_editable(field), 200, scrollable: find.byType(Scrollable).first);
  await t.ensureVisible(_editable(field));
  await t.pump();
  await t.tap(_editable(field));
  await t.pump();
  expect(_typing(t), isTrue, reason: '$field opens the keyboard');
  await _keyboardIs(t, true);
}

/// Both ways of closing the keyboard of [field], and [button] in reach while it is open. [outside]: where to tap.
Future<void> _closes(WidgetTester t, String field, {Finder? button, Finder? outside}) async {
  await _type(t, field);
  expect(t.getTopLeft(_editable(field)).dy, inInclusiveRange(0, _top - 20), reason: '$field stays in sight');
  if (button != null) {
    expect(button.hitTestable(), findsOneWidget, reason: 'the main button of $field can be tapped');
    expect(t.getBottomLeft(button).dy, lessThanOrEqualTo(_top), reason: 'the main button of $field is not covered');
  }
  await t.tap(byKey('keyboard-done'));
  await t.pump();
  expect(_typing(t), isFalse, reason: '"تم" closes $field');
  await _keyboardIs(t, false);
  expect(byKey('keyboard-done'), findsNothing);

  await _type(t, field);
  outside == null ? await t.tapAt(const Offset(4, 150)) : await t.tap(outside);
  await t.pump();
  expect(_typing(t), isFalse, reason: 'a tap outside closes $field');
  await _keyboardIs(t, false);
}

Future<void> _phone(WidgetTester t, Widget screen) async {
  await t.pumpWidget(const SizedBox()); // a new app: no page, sheet or keyboard left from the screen before
  await show(t, screen);
  t.view.physicalSize = const Size(375, 667);
  await settle(t);
}

/// A button that opens a sheet or a dialog.
Widget _opener(void Function(BuildContext) f) =>
    Scaffold(body: Center(child: Builder(builder: (c) => TextButton(onPressed: () => f(c), child: const Text('افتح')))));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Me.uid = 'me';
    Me.profile = Business.empty;
  });
  tearDown(Me.clear);

  const phones = TargetPlatformVariant({TargetPlatform.iOS, TargetPlatform.android});
  final stepNext = byKey('step-next');

  testWidgets('TC-WIDGET-104 sign-in: phone, then "next" to the password, then "done" signs in', (t) async {
    final f = useFakes();
    await _phone(t, const LoginScreen());
    await _closes(t, 'login-phone', button: byKey('login-submit'));
    await _closes(t, 'login-password', button: byKey('login-submit'));

    await _type(t, 'login-phone');
    await t.enterText(_editable('login-phone'), '01012345678');
    await t.testTextInput.receiveAction(TextInputAction.next);
    await t.pump();
    expect(t.widget<EditableText>(_editable('login-password')).focusNode.hasFocus, isTrue);
    await t.enterText(_editable('login-password'), 'feed1234');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t);
    expect(_typing(t), isFalse);
    expect(f.auth.signIns, [('+201012345678', 'feed1234')]);
  }, variant: phones);

  testWidgets('TC-WIDGET-105 a new account: the phone, the code (its 6th digit confirms and closes the keyboard) and '
      'the two passwords', (t) async {
    final f = useFakes();
    await _phone(t, const PhoneCodeFlow(purpose: 'signup'));
    await _closes(t, 'code-phone', button: stepNext);
    await typeIn(t, 'code-phone', '01012345678');
    await next(t);

    await _closes(t, 'code-digits', button: stepNext);
    await _type(t, 'code-digits');
    await t.enterText(_editable('code-digits'), '482913');
    await t.pump();
    expect(_typing(t), isFalse);
    await _keyboardIs(t, false);
    expect(f.otp.tries, ['482913']);

    await _closes(t, 'code-password', button: stepNext);
    await _closes(t, 'code-password2', button: stepNext);
    // "next", and the arrows, go from one password to the other, not to the eye button.
    await _type(t, 'code-password');
    await t.testTextInput.receiveAction(TextInputAction.next);
    await t.pump();
    FocusNode focusOf(String key) => t.widget<EditableText>(_editable(key)).focusNode;
    expect(focusOf('code-password2').hasFocus, isTrue);
    await t.tap(byKey('keyboard-previous'));
    await t.pump();
    expect(focusOf('code-password').hasFocus, isTrue);
    await t.tap(byKey('keyboard-next'));
    await t.pump();
    expect(focusOf('code-password2').hasFocus, isTrue);
    expect(_typing(t), isTrue, reason: 'the keyboard never closed on the way');
    await t.pump(const Duration(minutes: 3)); // the resend timer
  }, variant: phones);

  testWidgets('TC-WIDGET-106 the company details after sign-up: name and company', (t) async {
    useFakes();
    await _phone(t, const SignUpScreen());
    await _closes(t, 'signup-name', button: stepNext);
    await typeIn(t, 'signup-name', 'محمود');
    await next(t);
    await tapKey(t, 'opt-factory');
    await next(t);
    await _closes(t, 'signup-company', button: stepNext);
  }, variant: phones);

  testWidgets('TC-WIDGET-107 posting an ad: specifications, a number and the notes', (t) async {
    useFakes();
    await _phone(t, const AdFlow());
    await tapKey(t, 'product-yellow_corn');
    await next(t);
    await tapKey(t, 'opt-برازيلي');
    await next(t);
    await _closes(t, 'ad-specs', button: stepNext);
    // A long specification keeps its new lines, and the line being typed stays in sight.
    await _type(t, 'ad-specs');
    await t.enterText(_editable('ad-specs'), 'رطوبة 13%\nبروتين 8%\nشوائب 1%\nأفلاتوكسين 10');
    await settle(t);
    expect(stepNext.hitTestable(), findsOneWidget);
    await _keyboardIs(t, false);
    await next(t);
    await tapKey(t, 'stepper-value');
    await _closes(t, 'stepper-input', button: byKey('stepper-done'), outside: find.text('اكتب الرقم'));
    await _type(t, 'stepper-input');
    await t.enterText(_editable('stepper-input'), '24.5');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await _keyboardIs(t, false);
    expect(find.text('25'), findsOneWidget, reason: 'whole tons: rounded, not 245');

    // The last step, from a saved draft.
    SharedPreferences.setMockInitialValues({
      'draft:ad': jsonEncode({'materialId': 'yellow_corn', 'origin': 'برازيلي', 'price': 25000, 'area': 'السادات', 'gov': 'المنوفية', '_step': 9}),
    });
    await _phone(t, const AdFlow());
    await _closes(t, 'notestrue', button: find.widgetWithText(FilledButton, 'انشر الإعلان'));
  }, variant: phones);

  testWidgets('TC-WIDGET-108 the place search, the market search and the clients search', (t) async {
    useFakes();
    await _phone(t, _opener((c) => pickPlace(c)));
    await t.tap(find.text('افتح'));
    await settle(t);
    await _closes(t, 'place-search');
    await _phone(t, const MarketScreen());
    await _closes(t, 'market-search');
    await _phone(t, const PartiesScreen());
    await _closes(t, 'parties-search');
  }, variant: phones);

  testWidgets('TC-WIDGET-109 requests and offers: specifications, notes to the sellers, a note on the offer',
      (t) async {
    useFakes();
    await _phone(t, const RequestFlow());
    await tapKey(t, 'product-yellow_corn');
    await next(t);
    await next(t);
    await next(t);
    await _closes(t, 'request-specs', button: stepNext);
    await next(t);
    await tapKey(t, 'opt-bulk');
    await next(t);
    await next(t);
    await tapKey(t, 'day-7');
    await next(t);
    await tapKey(t, 'place-tile');
    await typeIn(t, 'place-search', 'السادات');
    await tapKey(t, 'city-المنوفية-السادات');
    await next(t);
    await tapKey(t, 'opt-transfer');
    await next(t);
    await _closes(t, 'notesfalse', button: stepNext);
    await _phone(t, OfferFlow.onAd(ad: testAd()));
    for (var i = 0; i < 3; i++) {
      await next(t);
    }
    await _closes(t, 'notefalse', button: stepNext);
  }, variant: phones);

  testWidgets('TC-WIDGET-110 company details, papers and a new password', (t) async {
    useFakes();
    await _phone(t, const EditProfileScreen(profile: Business.empty));
    for (final key in ['company', 'name', 'about']) {
      await _closes(t, 'profile-$key', button: byKey('profile-save'));
    }
    await _phone(t, const PapersScreen());
    for (final key in papers.keys) {
      await _closes(t, 'paper-number-$key', button: byKey('papers-send'));
    }
    await _phone(t, const ChangePasswordScreen());
    await _closes(t, 'password-new', button: byKey('password-save'));
    await _closes(t, 'password-new2', button: byKey('password-save'));
    await _phone(t, const LinkAccountScreen(e164: '+201012345678', provider: 'google.com'));
    await _closes(t, 'link-password', button: byKey('link-submit'));
  }, variant: phones);

  testWidgets('TC-WIDGET-111 sheets stand above the keyboard: a report, a private note, deleting the account',
      (t) async {
    useFakes();
    final o = order('o1', buying: true, other: 'a', company: 'شركة النور', qty: 10, price: 25000, status: 'confirmed', at: DateTime(2026, 11, 3));
    await _phone(t, Scaffold(body: ListView(children: [PaymentPanel(order: o)])));
    await tapKey(t, 'payment-note');
    await _closes(t, 'payment-note-field', button: byKey('payment-note-save'), outside: find.text('ملاحظة خاصة'));
    await _phone(t, _opener((c) => reportSheet(c, type: ReportTarget.ad, target: 'ad1', owner: 'seller')));
    await t.tap(find.text('افتح'));
    await settle(t);
    await _closes(t, 'report-note', button: byKey('report-send'), outside: find.text('بلّغ عن الإعلان'));

    await _phone(t, _opener(deleteAccountFlow));
    await t.tap(find.text('افتح'));
    await settle(t);
    await t.tap(find.text('متابعة الحذف'));
    await settle(t);
    await _closes(t, 'delete-password',
        button: find.widgetWithText(FilledButton, 'احذف حسابي نهائياً'), outside: find.text('تأكيد حذف الحساب'));
  }, variant: phones);

  testWidgets('TC-WIDGET-112 the dashboard: the search box and the reason of a decision', (t) async {
    await _phone(
        t,
        Theme(
          data: admin.adminTheme(),
          child: Scaffold(body: Center(child: admin.SearchField(key: const Key('admin-search'), hint: 'ابحث', onChanged: (_) {}))),
        ));
    await _closes(t, 'admin-search');
    await _phone(t, _opener((c) => admin.reasonDialog(c, title: 'سبب الرفض', yes: 'ارفض')));
    await t.tap(find.text('افتح'));
    await settle(t);
    await _keyboardIs(t, true); // it opens by itself
    final reason = find.byType(EditableText), yes = find.widgetWithText(FilledButton, 'ارفض');
    expect(yes.hitTestable(), findsOneWidget);
    expect(t.getBottomLeft(yes).dy, lessThanOrEqualTo(_top));
    await t.tap(byKey('keyboard-done'));
    await t.pump();
    expect(_typing(t), isFalse);
    await t.tap(reason);
    await t.pump();
    expect(_typing(t), isTrue);
    await t.tap(find.text('سبب الرفض'));
    await t.pump();
    expect(_typing(t), isFalse);
  }, variant: phones);

  testWidgets('TC-WIDGET-113 the dashboard: sign-in and the new password', (t) async {
    /// The same checks as [_closes], for fields and a button known by their order and words.
    Future<void> closes(int field, String button) async {
      final box = find.byType(EditableText).at(field), main = find.widgetWithText(FilledButton, button);
      await t.ensureVisible(box);
      await t.pump();
      await t.tap(box);
      await t.pump();
      await _keyboardIs(t, true);
      expect(_typing(t), isTrue);
      expect(t.getTopLeft(box).dy, inInclusiveRange(0, _top - 20), reason: 'field $field stays in sight');
      expect(main.hitTestable(), findsOneWidget, reason: '$button, field $field');
      expect(t.getBottomLeft(main).dy, lessThanOrEqualTo(_top), reason: '$button, field $field');
      await t.tap(byKey('keyboard-done'));
      await t.pump();
      expect(_typing(t), isFalse);
      await t.tap(box);
      await t.pump();
      expect(_typing(t), isTrue);
      await t.tapAt(const Offset(4, 150));
      await t.pump();
      expect(_typing(t), isFalse);
      await _keyboardIs(t, false);
    }

    Widget dashboard(Widget page) => Theme(data: admin.adminTheme(), child: page);
    await _phone(t, dashboard(const StaffSignIn()));
    await closes(0, 'تسجيل الدخول');
    await closes(1, 'تسجيل الدخول');
    await _phone(t, dashboard(PasswordPage(forced: false, onDone: () {})));
    for (var i = 0; i < 3; i++) {
      await closes(i, 'حفظ كلمة المرور');
    }
  }, variant: phones);
}

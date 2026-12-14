// A new account: phone, the WhatsApp code and a password first, then one question per step.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:feedtech/core/data/drafts.dart';
import 'package:feedtech/core/widgets/step_flow.dart';
import 'package:feedtech/features/auth/presentation/auth_screens.dart';
import 'package:feedtech/features/profile/domain/business.dart';

import '../support/fakes.dart';
import '../support/screens.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('TC-WIDGET-006 sign-up: phone, the WhatsApp code, then a checked password', (t) async {
    final f = useFakes();
    await show(t, const PhoneCodeFlow(purpose: 'signup'));
    expect(find.text('أرسل الكود على واتساب'), findsOneWidget);
    await typeIn(t, 'code-phone', '0101');
    await next(t);
    expect(f.auth.codes, isEmpty);

    await typeIn(t, 'code-phone', '٠١٠١٢٣٤٥٦٧٨'); // Arabic digits
    await next(t);
    expect(f.auth.codes, [('+201012345678', 'signup')]);
    expect(byKey('code-wait'), findsOneWidget, reason: 'resend waits 60 seconds');

    // A pasted message: only its 6 digits are kept, and the 6th digit confirms by itself.
    await typeIn(t, 'code-digits', 'الكود ١٢٣٤٥٦ صالح');
    expect(f.auth.verified, [('+201012345678', '123456', 'signup')]);

    await typeIn(t, 'code-password', 'feedtech');
    await next(t);
    expect(find.text('كلمة السر 8 أحرف على الأقل، فيها حروف وأرقام'), findsOneWidget);
    await typeIn(t, 'code-password', 'feed1234');
    await typeIn(t, 'code-password2', 'feed1235');
    await next(t);
    expect(find.text('كلمتا السر غير متطابقتين. اكتبها مرة أخرى.'), findsOneWidget);
    expect(f.auth.accounts, isEmpty);

    await typeIn(t, 'code-password2', 'feed1234');
    await next(t);
    expect(f.auth.accounts, [('token-signup', 'feed1234')]);
  });

  testWidgets('TC-WIDGET-007 a number that already has an account says so', (t) async {
    final f = useFakes()..auth.failWith = const AuthFailure('already-registered');
    await show(t, const PhoneCodeFlow(purpose: 'signup'));
    await typeIn(t, 'code-phone', '01012345678');
    await next(t);
    expect(find.textContaining('هذا الرقم لديه حساب بالفعل'), findsOneWidget);
    expect(f.auth.codes, isEmpty);
  });

  testWidgets('TC-WIDGET-049 a wrong code says how many tries are left; the timer allows a new code after 60 s', (t) async {
    final f = useFakes()..auth.codeFails = const AuthFailure('wrong-code', {'attemptsLeft': 2});
    await show(t, const PhoneCodeFlow(purpose: 'signup'));
    await typeIn(t, 'code-phone', '01012345678');
    await next(t);
    await typeIn(t, 'code-digits', '111111');
    expect(find.text('الكود غير صحيح. باقية لك محاولتان.'), findsOneWidget);

    f.auth.codeFails = const AuthFailure('expired');
    await typeIn(t, 'code-digits', '222222');
    expect(find.textContaining('انتهت صلاحية الكود'), findsOneWidget);

    await t.pump(const Duration(seconds: 61));
    await settle(t);
    await tapKey(t, 'code-resend');
    expect(f.auth.codes.length, 2);
  });

  testWidgets('TC-WIDGET-050 forgot password: the code, then a new password, then signed in', (t) async {
    final f = useFakes();
    await show(t, const PhoneCodeFlow(purpose: 'reset'));
    expect(find.text('نسيت كلمة السر'), findsOneWidget);
    await typeIn(t, 'code-phone', '01012345678');
    await next(t);
    expect(f.auth.codes, [('+201012345678', 'reset')]);
    await typeIn(t, 'code-digits', '123456');
    await typeIn(t, 'code-password', 'new12345');
    await typeIn(t, 'code-password2', 'new12345');
    await next(t);
    expect(f.auth.resets, [('token-reset', 'new12345')]);
    expect(f.auth.signIns, [('+201012345678', 'new12345')]);
    await messageLeaves(t);
  });

  testWidgets('TC-WIDGET-008 every required question is asked before the profile is created', (t) async {
    final f = useFakes();
    await show(t, const SignUpScreen());
    await next(t);
    expect(find.text('اكتب اسمك'), findsOneWidget);
    await typeIn(t, 'signup-name', 'محمود');
    await next(t);
    await next(t);
    expect(find.text('اختر واحداً على الأقل'), findsOneWidget);
    await tapKey(t, 'opt-factory');
    await next(t);
    await next(t);
    expect(find.text('اكتب اسم المصنع'), findsOneWidget);
    await typeIn(t, 'signup-company', ' مصنع النور ');
    await next(t);
    await next(t);
    expect(t.widget<StepFlow>(find.byType(StepFlow)).error, 'اختر المحافظة والمدينة');
    await tapKey(t, 'place-tile');
    await typeIn(t, 'place-search', 'السادات');
    await tapKey(t, 'city-المنوفية-السادات');
    await next(t);
    expect(f.profiles.created, isEmpty);
    await next(t); // the photo is optional
    expect(find.text('وثّق نشاطك'), findsOneWidget);
    expect(f.profiles.created, isEmpty);
    await next(t); // and so are the papers: "تخطي الآن"

    final b = f.profiles.created.single;
    expect(f.profiles.submitted, isEmpty);
    expect([b.name, b.company, b.kinds, b.role], ['محمود', 'مصنع النور', ['factory'], 'buy']);
    expect([b.area, b.gov, b.logo], ['السادات', 'المنوفية', null]);
    expect(await Drafts.load('signup'), isNull);
    await messageLeaves(t);
  });

  testWidgets('TC-WIDGET-051 a factory owner who also trades picks both and can buy and sell', (t) async {
    final f = useFakes();
    await show(t, const SignUpScreen());
    await typeIn(t, 'signup-name', 'محمود');
    await next(t);
    await tapKey(t, 'opt-trader');
    await tapKey(t, 'opt-factory');
    await tapKey(t, 'opt-supplier');
    await tapKey(t, 'opt-supplier'); // changed their mind
    await next(t);
    await typeIn(t, 'signup-company', 'مصنع النور');
    await next(t);
    await tapKey(t, 'place-tile');
    await typeIn(t, 'place-search', 'السادات');
    await tapKey(t, 'city-المنوفية-السادات');
    await next(t);
    await next(t); // no photo
    await next(t); // no papers
    final b = f.profiles.created.single;
    expect([b.kinds, b.kind, b.role], [['factory', 'trader'], 'factory', 'both']);
    await messageLeaves(t);
  });

  testWidgets('TC-WIDGET-009 going back keeps the answers', (t) async {
    useFakes();
    await show(t, const SignUpScreen());
    await typeIn(t, 'signup-name', 'محمود');
    await next(t);
    await tapKey(t, 'step-back');
    expect(find.text('محمود'), findsOneWidget);
    expect((await Drafts.load('signup'))!['name'], 'محمود');
  });
}

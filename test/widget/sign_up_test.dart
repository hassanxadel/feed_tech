// A new account: phone, the WhatsApp code and a password first, then one question per step.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'package:feedtech/core/data/drafts.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/widgets/step_flow.dart';
import 'package:feedtech/features/auth/presentation/auth_screens.dart';
import 'package:feedtech/features/profile/domain/account.dart';
import 'package:feedtech/features/profile/domain/business.dart';

import '../support/fakes.dart';
import '../support/screens.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  /// The backend's codes (OTP_PROVIDER=cloudApi), for when the WhatsApp Cloud API is live.
  ({FakeAds ads, FakeRequests requests, FakeDeals deals, FakeAuth auth, FakeProfiles profiles, FakeManualOtp otp, FakePayments payments, FakeReports reports})
      cloudApi() {
    final f = useFakes();
    AppEnv.otpProvider = OtpProvider.cloudApi;
    return f;
  }

  testWidgets('TC-WIDGET-060 sign-up with a code sent by hand: asked, its live status, a wrong try, then the password',
      (t) async {
    final f = useFakes();
    await show(t, const PhoneCodeFlow(purpose: 'signup'));
    expect(find.text('اطلب كود التفعيل'), findsOneWidget);
    await typeIn(t, 'code-phone', '01012345678');
    await next(t);
    expect(f.otp.requests, ['+201012345678']);
    expect(find.textContaining('هيوصلك كود التفعيل على واتساب من رقم فيد تك خلال دقائق'), findsOneWidget);
    expect(find.textContaining('صالح لمدة 30 دقيقة'), findsOneWidget);
    expect(find.textContaining(RegExp(r'يمكنك طلب كود جديد بعد (2:00|1:5\d)')), findsOneWidget,
        reason: 'a new request after 2 minutes');
    expect(find.text('وصل طلبك إلى فريق فيد تك، وسيصلك الكود قريباً.'), findsOneWidget);

    f.otp.statuses.add('sent'); // staff pressed "اتبعت" in the dashboard
    await settle(t);
    expect(find.text('أرسلنا لك الكود على واتساب. اكتبه هنا.'), findsOneWidget);

    await typeIn(t, 'code-digits', '111111');
    expect(find.text('الكود غير صحيح. باقية لك 4 محاولات.'), findsOneWidget);
    expect(byKey('code-password'), findsNothing);
    await typeIn(t, 'code-digits', '482913');
    expect(f.otp.tries, ['111111', '482913']);

    await typeIn(t, 'code-password', 'feed1234');
    await typeIn(t, 'code-password2', 'feed1234');
    await next(t);
    expect(f.otp.accounts, [('+201012345678', 'req1', 'feed1234')]);
    expect(f.auth.accounts, isEmpty, reason: 'no backend');
    await t.pump(const Duration(minutes: 3)); // the resend timer
  });

  testWidgets('TC-WIDGET-061 a request too soon or past the day\'s 5, or a code not sent yet, says so', (t) async {
    final f = useFakes()..otp.requestFails = const AuthFailure('wait', {'retryAfter': 90});
    await show(t, const PhoneCodeFlow(purpose: 'signup'));
    await typeIn(t, 'code-phone', '01012345678');
    await next(t);
    expect(find.text('انتظر 90 ثانية ثم اطلب الكود مرة أخرى.'), findsOneWidget);
    f.otp.requestFails = const AuthFailure('too-many-sends', {'retryAfter': 3600});
    await t.pump(const Duration(seconds: 91));
    await next(t);
    expect(find.text('طلبت الكود مرات كثيرة. حاول مرة أخرى بعد 60 دقيقة.'), findsOneWidget);
    expect(f.otp.requests, isEmpty);
    expect(authMessage(const AuthFailure('not-sent')), 'لم يُرسل الكود بعد. سيصلك على واتساب من رقم فيد تك خلال دقائق.');
  });

  testWidgets('TC-WIDGET-062 forgot password with codes sent by hand: WhatsApp to customer service', (t) async {
    final f = useFakes();
    f.profiles.plan0 = const Plan(supportPhone: '+201099998888');
    final phone = FakeLauncher();
    UrlLauncherPlatform.instance = phone;
    await show(t, const LoginScreen());
    await typeIn(t, 'login-phone', '01012345678');
    await tapKey(t, 'login-forgot');
    expect(find.byType(PhoneCodeFlow), findsNothing);
    expect(phone.tried.single, startsWith('https://wa.me/201099998888?text='));
    expect(Uri.decodeFull(phone.tried.single), contains('نسيت كلمة السر لحسابي في فيد تك برقم 01012345678'));
  });

  testWidgets('TC-WIDGET-006 sign-up through the backend: phone, the WhatsApp code, then a checked password', (t) async {
    final f = cloudApi();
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
    final f = cloudApi()..auth.failWith = const AuthFailure('already-registered');
    await show(t, const PhoneCodeFlow(purpose: 'signup'));
    await typeIn(t, 'code-phone', '01012345678');
    await next(t);
    expect(find.textContaining('هذا الرقم لديه حساب بالفعل'), findsOneWidget);
    expect(f.auth.codes, isEmpty);
  });

  testWidgets('TC-WIDGET-049 a wrong code says how many tries are left; the timer allows a new code after 60 s', (t) async {
    final f = cloudApi()..auth.codeFails = const AuthFailure('wrong-code', {'attemptsLeft': 2});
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

  testWidgets('TC-WIDGET-050 forgot password through the backend: the code, a new password, then signed in', (t) async {
    final f = cloudApi();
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

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/constants/app_constants.dart';
import 'package:feedtech/core/data/drafts.dart';
import 'package:feedtech/core/data/photo_store.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/arabic.dart';
import 'package:feedtech/core/utils/phone.dart';
import 'package:feedtech/core/utils/validators.dart';
import 'package:feedtech/core/widgets/app_logo.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/keyboard.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/core/widgets/photos.dart';
import 'package:feedtech/core/widgets/pickers.dart';
import 'package:feedtech/core/widgets/step_flow.dart';
import 'package:feedtech/features/profile/domain/account.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/verification_screens.dart';

// Sign-in is phone number + password. A new account proves its phone with a 6-digit code on WhatsApp (deps.otp):
// for now sent by hand by FeedTech staff (docs/MANUAL_OTP.md), later by the backend (backend/), where "نسيت كلمة
// السر" uses the same code. Firebase email/password sign-in is used underneath; the phone becomes a hidden login
// name (lib/features/profile/data/firebase_profile_repository.dart).

String authMessage(Object e) {
  final code = e is AuthFailure ? e.code : '';
  final extra = e is AuthFailure ? e.extra : const <String, Object?>{};
  final wait = (extra['retryAfter'] as num?)?.toInt() ?? 60;
  return switch (code) {
    'invalid-credential' ||
    'invalid-login-credentials' ||
    'wrong-password' ||
    'user-not-found' ||
    'invalid-email' =>
      'رقم الهاتف أو كلمة السر غير صحيحة. راجعهما وحاول مرة أخرى، أو اضغط "نسيت كلمة السر".',
    'email-already-in-use' || 'already-registered' =>
      'هذا الرقم لديه حساب بالفعل. ارجع وادخل برقمك وكلمة السر، أو اضغط "نسيت كلمة السر".',
    'no-account' => 'لا يوجد حساب بهذا الرقم. ارجع وأنشئ حساباً جديداً.',
    'bad-phone' => 'رقم موبايل مصري من 11 رقماً يبدأ بـ 010 أو 011 أو 012 أو 015',
    'wrong-code' => switch ((extra['attemptsLeft'] as num?)?.toInt()) {
        1 => 'الكود غير صحيح. باقية لك محاولة واحدة.',
        2 => 'الكود غير صحيح. باقية لك محاولتان.',
        final n? => 'الكود غير صحيح. باقية لك $n محاولات.',
        null => 'الكود غير صحيح. راجعه وحاول مرة أخرى.',
      },
    'bad-code' => 'اكتب الكود من 6 أرقام كما وصلك على واتساب.',
    'manual-reset' => 'لتغيير كلمة السر تواصل مع خدمة عملاء فيد تك على واتساب.',
    'not-sent' => 'لم يُرسل الكود بعد. سيصلك على واتساب من رقم فيد تك خلال دقائق.',
    'expired' => 'انتهت صلاحية الكود. اضغط "أعد إرسال الكود" لتصلك رسالة جديدة.',
    'too-many-attempts' => 'محاولات خاطئة كثيرة، فأوقفنا هذا الكود. اطلب كوداً جديداً.',
    'wait' => 'انتظر $wait ثانية ثم اطلب الكود مرة أخرى.',
    'too-many-sends' => 'طلبت الكود مرات كثيرة. حاول مرة أخرى بعد ${(wait / 60).ceil()} دقيقة.',
    'send-failed' => 'تعذّر إرسال الكود على واتساب. تأكد أن واتساب يعمل على هذا الرقم وحاول مرة أخرى.',
    'recipient-not-allowed' => 'التسجيل متاح الآن لأرقام التجربة فقط. حاول مرة أخرى قريباً.',
    'token-expired' || 'token-used' || 'bad-token' => 'انتهت مهلة التأكيد. ابدأ من جديد واطلب كوداً جديداً.',
    'weak-password' => 'كلمة السر 8 أحرف على الأقل، فيها حروف وأرقام',
    'requires-recent-login' => 'لحماية حسابك، اخرج وادخل مرة أخرى ثم غيّر كلمة السر.',
    'too-many-requests' => 'محاولات كثيرة. انتظر قليلاً ثم حاول مرة أخرى.',
    'network-request-failed' => 'الاتصال بالإنترنت ضعيف. تأكد منه وحاول مرة أخرى.',
    'operation-not-allowed' => 'الدخول غير متاح الآن. تواصل معنا وسنحل المشكلة سريعاً.',
    'apple-again' => 'لحماية حسابك، اخرج وادخل بـ Apple مرة أخرى، ثم كمّل من نفس المكان.',
    'google-again' => 'لحماية حسابك، اخرج وادخل بـ Google مرة أخرى، ثم كمّل من نفس المكان.',
    'methods-again' => 'لحماية حسابك، اخرج وادخل مرة أخرى، ثم غيّر طرق الدخول خلال 5 دقائق.',
    'credential-already-in-use' => 'الحساب ده مربوط بحساب تاني في فيد تك.',
    'provider-already-linked' => 'الطريقة دي مربوطة بحسابك بالفعل.',
    'account-exists-with-different-credential' => 'البريد ده عليه حساب تاني في فيد تك. ادخل برقمك وكلمة السر.',
    'popup-blocked' => 'المتصفح منع النافذة. اسمح بالنوافذ المنبثقة لفيد تك وحاول مرة أخرى.',
    'google-failed' => 'تعذّر الدخول بـ Google على الجهاز ده. ادخل برقمك وكلمة السر، أو حاول مرة أخرى بعد شوية.',
    'last-method' => 'دي الطريقة الوحيدة اللي بتدخل بيها. اربط طريقة تانية الأول.',
    _ => 'حدثت مشكلة. حاول مرة أخرى بعد دقيقة.',
  };
}

/// Closing Google's or Apple's sheet or page is not a problem to report.
bool signInCancelled(Object e) =>
    e is AuthFailure &&
    const {'canceled', 'popup-closed-by-user', 'cancelled-popup-request', 'web-context-canceled', 'web-context-cancelled'}
        .contains(e.code);

String idpName(String provider) => provider == 'google.com' ? 'Google' : 'Apple';

/// Sign in with Google or Apple, each in its maker's own look, as tall and round as the app's main buttons. Apple's
/// (Human Interface Guidelines): the Apple mark, black, white on a dark screen. Google's (Sign in with Google
/// branding): the four-colour G on white with a grey outline, on near-black on a dark screen. The tap reaches
/// [onPressed] at once, so a browser lets its popup open.
class IdpButton extends StatefulWidget {
  const IdpButton({super.key, required this.provider, required this.label, required this.onPressed});
  final String provider, label;
  final Future<void> Function() onPressed;
  @override
  State<IdpButton> createState() => _IdpButtonState();
}

class _IdpButtonState extends State<IdpButton> {
  var _running = false;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark, google = widget.provider == 'google.com';
    return FilledButton.icon(
      style: google
          ? FilledButton.styleFrom(
              backgroundColor: dark ? const Color(0xFF131314) : Colors.white,
              foregroundColor: dark ? const Color(0xFFE3E3E3) : const Color(0xFF1F1F1F),
              side: BorderSide(color: dark ? const Color(0xFF8E918F) : const Color(0xFF747775)))
          : FilledButton.styleFrom(
              backgroundColor: dark ? Colors.white : Colors.black, foregroundColor: dark ? Colors.black : Colors.white),
      onPressed: () async {
        if (_running) return;
        setState(() => _running = true);
        try {
          await widget.onPressed();
        } finally {
          if (mounted) setState(() => _running = false);
        }
      },
      icon: google ? const GoogleMark() : const FaIcon(FontAwesomeIcons.apple, size: 22),
      // One line, smaller on a narrow phone: two would make it taller than the main button.
      label: FittedBox(fit: BoxFit.scaleDown, child: Text(widget.label, maxLines: 1)),
    );
  }
}

/// Google's four-colour G, drawn from the paths of Google's own sign-in button (48 × 48).
class GoogleMark extends StatelessWidget {
  const GoogleMark({super.key, this.size = 20});
  final double size;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _GooglePainter());
}

class _GooglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48);
    void fill(int color, Path p) => canvas.drawPath(p, Paint()..color = Color(color));
    fill(
        0xFFEA4335,
        Path()
          ..moveTo(24, 9.5)
          ..relativeCubicTo(3.54, 0, 6.71, 1.22, 9.21, 3.6)
          ..relativeLineTo(6.85, -6.85)
          ..cubicTo(35.9, 2.38, 30.47, 0, 24, 0)
          ..cubicTo(14.62, 0, 6.51, 5.38, 2.56, 13.22)
          ..relativeLineTo(7.98, 6.19)
          ..cubicTo(12.43, 13.72, 17.74, 9.5, 24, 9.5)
          ..close());
    fill(
        0xFF4285F4,
        Path()
          ..moveTo(46.98, 24.55)
          ..relativeCubicTo(0, -1.57, -0.15, -3.09, -0.38, -4.55)
          ..lineTo(24, 20)
          ..relativeLineTo(0, 9.02)
          ..relativeLineTo(12.94, 0)
          ..relativeCubicTo(-0.58, 2.96, -2.26, 5.48, -4.78, 7.18)
          ..relativeLineTo(7.73, 6)
          ..relativeCubicTo(4.51, -4.18, 7.09, -10.36, 7.09, -17.65)
          ..close());
    fill(
        0xFFFBBC05,
        Path()
          ..moveTo(10.53, 28.59)
          ..relativeCubicTo(-0.48, -1.45, -0.76, -2.99, -0.76, -4.59)
          ..relativeCubicTo(0, -1.6, 0.27, -3.14, 0.76, -4.59)
          ..relativeLineTo(-7.98, -6.19)
          ..cubicTo(0.92, 16.46, 0, 20.12, 0, 24)
          ..relativeCubicTo(0, 3.88, 0.92, 7.54, 2.56, 10.78)
          ..relativeLineTo(7.97, -6.19)
          ..close());
    fill(
        0xFF34A853,
        Path()
          ..moveTo(24, 48)
          ..relativeCubicTo(6.48, 0, 11.93, -2.13, 15.89, -5.81)
          ..relativeLineTo(-7.73, -6)
          ..relativeCubicTo(-2.15, 1.45, -4.92, 2.3, -8.16, 2.3)
          ..relativeCubicTo(-6.26, 0, -11.57, -4.22, -13.47, -9.91)
          ..relativeLineTo(-7.98, 6.19)
          ..cubicTo(6.51, 42.62, 14.62, 48, 24, 48)
          ..close());
  }

  @override
  bool shouldRepaint(_GooglePainter old) => false;
}

/// "أو" between the phone form and the Google and Apple buttons.
class _Or extends StatelessWidget {
  const _Or();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(children: [
          const Expanded(child: Divider(color: C.line)),
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text('أو', style: tt(context).bodyMedium?.copyWith(color: C.muted))),
          const Expanded(child: Divider(color: C.line)),
        ]),
      );
}

/// The ways in to offer here, of those switched on in config/auth [on], in order: Apple's first on Apple's devices,
/// Google's first elsewhere. Android: Google only. The iPhone app: Apple only in a build with Apple's entitlement, and
/// such a build (the App Store's) shows Google only together with Apple (App Store guideline 4.8). Both prove their
/// phone with the codes sent by hand, so neither shows with the backend's codes.
List<String> offeredFor(Set<String> on) {
  if (!deps.otp.manual) return const [];
  final apple = on.contains('apple.com') && !AppEnv.android && (!AppEnv.ios || AppEnv.appleEntitlement);
  final google = on.contains('google.com') && !(AppEnv.ios && AppEnv.appleEntitlement && !apple);
  return [
    if (google && !AppEnv.appleDevice) 'google.com',
    if (apple) 'apple.com',
    if (google && AppEnv.appleDevice) 'google.com',
  ];
}

/// Read once per launch: the sign-in screen, the new-account screen and طرق الدخول share it.
Future<Set<String>>? _switchedOn;
Future<Set<String>> switchedOn() => _switchedOn ??= deps.auth.providers();

/// Tests show the screens again with other switches.
@visibleForTesting
void forgetSwitches() => _switchedOn = null;

/// "أو", then a button for each way in [offeredFor] gives; nothing when none.
class IdpButtons extends StatelessWidget {
  const IdpButtons({super.key, required this.place});
  final String place; // 'login' or 'signup', for the keys
  @override
  Widget build(BuildContext context) => FutureBuilder<Set<String>>(
        future: switchedOn(),
        builder: (context, s) {
          final ways = offeredFor(s.data ?? const {});
          if (ways.isEmpty) return const SizedBox.shrink();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const _Or(),
            for (final p in ways) ...[
              IdpButton(
                  key: Key('$place-${idpName(p).toLowerCase()}'),
                  provider: p,
                  label: 'المتابعة باستخدام ${idpName(p)}',
                  onPressed: () => _signInWith(context, p)),
              const SizedBox(height: 12),
            ],
          ]);
        },
      );
}

/// The account comes back signed in, and the gate asks for its phone if it has none yet (PhoneGate). Phones' and
/// Macs' browsers leave for Google's or Apple's page instead and come back.
Future<void> _signInWith(BuildContext context, String provider) async {
  try {
    await deps.auth.signInWith(provider);
    if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  } catch (e) {
    if (context.mounted && !signInCancelled(e)) showProblem(context, authMessage(e));
  }
}

/// [onChanged] clears the field's error as soon as the user corrects it. Without [onDone] the keyboard goes on to the
/// next field.
Widget _phoneField(BuildContext context, TextEditingController c, String? error,
        {required Key key,
        ValueChanged<String>? onChanged,
        VoidCallback? onDone,
        EdgeInsets scrollPadding = const EdgeInsets.all(20)}) =>
    TextField(
      key: key,
      controller: c,
      onChanged: onChanged,
      keyboardType: TextInputType.phone,
      textInputAction: onDone == null ? TextInputAction.next : TextInputAction.done,
      onEditingComplete: onDone == null ? nextField : null,
      scrollPadding: scrollPadding,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      autofillHints: const [AutofillHints.telephoneNumber],
      style: tt(context).headlineSmall?.copyWith(letterSpacing: 2),
      // Red outline only: the message itself is the FieldError under the field.
      decoration: InputDecoration(hintText: 'مثال: 01012345678', error: error == null ? null : const SizedBox.shrink()),
      onSubmitted: (_) => onDone?.call(),
    );

/// A password with an eye button to show or hide what was typed. Without [onDone] the keyboard goes on to the next
/// field.
class PasswordField extends StatefulWidget {
  const PasswordField(
      {super.key,
      required this.controller,
      this.error,
      this.onDone,
      this.onChanged,
      this.hint = '',
      this.newPassword = false,
      this.scrollPadding = const EdgeInsets.all(20)});
  final TextEditingController controller;
  final String? error;
  final VoidCallback? onDone;
  final ValueChanged<String>? onChanged;
  final String hint;
  final bool newPassword;
  final EdgeInsets scrollPadding;
  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _shown = false;
  @override
  Widget build(BuildContext context) => TextField(
        controller: widget.controller,
        onChanged: widget.onChanged,
        obscureText: !_shown,
        textInputAction: widget.onDone == null ? TextInputAction.next : TextInputAction.done,
        onEditingComplete: widget.onDone == null ? nextField : null,
        scrollPadding: widget.scrollPadding,
        enableSuggestions: false,
        autocorrect: false,
        textDirection: TextDirection.ltr,
        autofillHints: [widget.newPassword ? AutofillHints.newPassword : AutofillHints.password],
        style: tt(context).titleMedium,
        decoration: InputDecoration(
          hintText: widget.hint,
          error: widget.error == null ? null : const SizedBox.shrink(),
          suffixIcon: IconButton(
            tooltip: _shown ? 'إخفاء كلمة السر' : 'إظهار كلمة السر',
            icon: Icon(_shown ? Symbols.visibility_off_rounded : Symbols.visibility_rounded),
            onPressed: () => setState(() => _shown = !_shown),
          ),
        ),
        onSubmitted: (_) => widget.onDone?.call(),
      );
}

/// "By continuing you agree to the terms and the privacy policy", both opening in the browser.
class _LegalLinks extends StatelessWidget {
  const _LegalLinks(this.lead);
  final String lead;
  @override
  Widget build(BuildContext context) {
    Widget link(String label, Uri url) => TextButton(
          style:
              TextButton.styleFrom(minimumSize: const Size(48, 44), padding: const EdgeInsets.symmetric(horizontal: 6)),
          onPressed: () => launchUrl(url, mode: LaunchMode.inAppBrowserView),
          child: Text(label),
        );
    return Column(children: [
      Text(lead, style: tt(context).bodySmall?.copyWith(color: C.muted), textAlign: TextAlign.center),
      Wrap(alignment: WrapAlignment.center, children: [
        link('شروط الاستخدام', AppEnv.termsUrl),
        link('سياسة الخصوصية', AppEnv.privacyUrl),
      ]),
    ]);
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController(), _password = TextEditingController();
  String? _phoneError, _passwordError;
  int _tick = 0;

  Future<void> _login() async {
    final password = westernDigits(_password.text);
    setState(() {
      _phoneError = Validate.mobile(_phone.text);
      _passwordError = Validate.signInPassword(password);
      _tick++;
    });
    if (_phoneError != null || _passwordError != null) return Haptic.warn();
    try {
      // An account from before passwords signs in with its 6-digit PIN; it is asked once for a stronger one.
      Me.weakPassword = !Validate.strongPassword(password);
      await deps.auth.signIn(toE164(_phone.text)!, password);
    } catch (e) {
      if (mounted) setState(() => _passwordError = authMessage(e));
    }
  }

  /// With codes sent by hand there is no reset code: customer service sets a new password once the message comes
  /// from the account's own WhatsApp (docs/MANUAL_OTP.md, tool/reset-password.mjs).
  Future<void> _askSupport() async {
    final support = intlDigits((await deps.profiles.plan().catchError((Object _) => const Plan())).supportPhone);
    if (!mounted) return;
    if (support == null) return showProblem(context, 'تواصل مع خدمة عملاء فيد تك على واتساب لتغيير كلمة السر.');
    final phone = toE164(_phone.text);
    await launchUrl(
        whatsappWebUri(support, 'نسيت كلمة السر لحسابي في فيد تك${phone == null ? '' : ' برقم ${localPhone(phone)}'}'),
        mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: AutofillGroup(
            child: ListView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, padding: const EdgeInsets.all(24), children: [
              const SizedBox(height: 12),
              const Center(child: AppLogo(size: 88)),
              const SizedBox(height: 12),
              Text('مرحباً بك في فيد تك', style: tt(context).headlineMedium, textAlign: TextAlign.center),
              Text('سوق خامات الأعلاف في مكان واحد',
                  style: tt(context).bodyLarge?.copyWith(color: C.muted), textAlign: TextAlign.center),
              const SizedBox(height: 28),
              Text('رقم هاتفك المحمول', style: tt(context).titleLarge),
              const SizedBox(height: 8),
              _phoneField(context, _phone, _phoneError,
                  key: const Key('login-phone'),
                  scrollPadding: keepBelow(context, 300), // "دخول" stays above the keyboard
                  onChanged: (_) => setState(() => _phoneError = null)),
              FieldError(_phoneError, tick: _tick),
              const SizedBox(height: 16),
              Text('كلمة السر', style: tt(context).titleLarge),
              const SizedBox(height: 8),
              PasswordField(
                  key: const Key('login-password'),
                  controller: _password,
                  error: _passwordError,
                  onDone: _login,
                  scrollPadding: keepBelow(context, 180),
                  onChanged: (_) => setState(() => _passwordError = null)),
              FieldError(_passwordError, tick: _tick),
              if (AppEnv.otpEnabled)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    key: const Key('login-forgot'),
                    onPressed: deps.otp.manual ? _askSupport : () => open(context, const PhoneCodeFlow(purpose: 'reset')),
                    child: const Text('نسيت كلمة السر؟'),
                  ),
                ),
              const SizedBox(height: 12),
              ActionButton(key: const Key('login-submit'), onPressed: _login, icon: Symbols.login_rounded, label: 'دخول'),
              const IdpButtons(place: 'login'),
              const SizedBox(height: 28),
              Text('هل هذه أول مرة تستخدم فيد تك؟', style: tt(context).titleMedium, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('login-create'),
                onPressed: () => open(context, const PhoneCodeFlow(purpose: 'signup')),
                icon: const Icon(Symbols.person_add_rounded),
                label: const Text('أنشئ حساباً جديداً'),
              ),
              const SizedBox(height: 16),
              const _LegalLinks('باستخدامك فيد تك فأنت توافق على'),
            ]),
          ),
        ),
      );
}

/// Arabic or western digits, pasted with words around them ("الكود 123456") or typed: the first 6 digits.
final _sixDigits = TextInputFormatter.withFunction((old, now) {
  final d = westernDigits(now.text).replaceAll(RegExp('[^0-9]'), '');
  final t = d.length > 6 ? d.substring(0, 6) : d;
  return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
});

/// New account ([purpose] 'signup'), forgotten password ('reset'), or the phone a Google or Apple account must prove
/// before it can use the app ('idp', shown by PhoneGate, which [onDone] tells), one step each: the phone, the code
/// sent on WhatsApp, then the password (optional for Google and Apple). After sign-up the company details come next
/// (SignUpScreen).
class PhoneCodeFlow extends StatefulWidget {
  const PhoneCodeFlow({super.key, required this.purpose, this.onDone});
  final String purpose;
  final VoidCallback? onDone;
  @override
  State<PhoneCodeFlow> createState() => _PhoneCodeFlowState();
}

class _PhoneCodeFlowState extends State<PhoneCodeFlow> {
  final _phone = TextEditingController(), _code = TextEditingController();
  final _password = TextEditingController(), _password2 = TextEditingController();
  int _step = 1, _tick = 0, _wait = 0;
  String? _error, _e164, _request, _token;
  bool _busy = false;
  Timer? _timer;
  StreamSubscription<String>? _watch;
  String _status = 'pending'; // the request's, while a person sends the code
  String _failed = ''; // the last failure's code

  bool get _signup => widget.purpose == 'signup';
  bool get _forIdp => widget.purpose == 'idp';
  // Without OTP_ENABLED (emulator runs) sign-up skips the code; a Google or Apple account always proves its phone.
  bool get _withCode => AppEnv.otpEnabled || _forIdp;

  @override
  void dispose() {
    _timer?.cancel();
    _watch?.cancel();
    for (final c in [_phone, _code, _password, _password2]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fail(String? message) {
    setState(() {
      _error = message;
      _tick++;
    });
    if (message != null) Haptic.warn();
  }

  void _go(int step) => setState(() {
        _step = step;
        _error = null;
      });

  /// "أعد إرسال الكود" waits [seconds].
  void _countdown(int seconds) {
    _timer?.cancel();
    setState(() => _wait = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _wait <= 1) t.cancel();
      if (mounted) setState(() => _wait = _wait > 0 ? _wait - 1 : 0);
    });
  }

  Future<bool> _run(Future<void> Function() f) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await f();
      return true;
    } catch (e) {
      final code = _failed = e is AuthFailure ? e.code : '';
      if (code == 'wait') _countdown((e as AuthFailure).extra['retryAfter'] as int? ?? 60);
      // A used-up or late confirmation starts over from the phone number.
      if (code.startsWith('token-') || code == 'bad-token') _go(1);
      if (code == 'expired' || code == 'too-many-attempts') _code.clear();
      _fail(authMessage(e));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final e164 = toE164(_phone.text);
    if (e164 == null) return _fail(Validate.mobile(_phone.text));
    if (!_withCode) {
      _e164 = e164;
      return _go(3);
    }
    if (await _run(() async => _request = await deps.otp.request(e164, _forIdp ? 'signup' : widget.purpose))) {
      _e164 = e164;
      _code.clear();
      _countdown(deps.otp.resendAfter.inSeconds);
      _watch?.cancel();
      _status = 'pending';
      _watch = deps.otp.status(_request!).listen((s) => mounted ? setState(() => _status = s) : null, onError: (Object _) {});
      _go(2);
    } else if (_forIdp && _failed == 'already-registered' && mounted) {
      _fail(null); // no second account for the number: Google or Apple joins the one it has
      final provider = deps.auth.methods.firstWhere((m) => m != 'password', orElse: () => 'google.com');
      open(context, LinkAccountScreen(e164: e164, provider: provider));
    }
  }

  Future<void> _verify() async {
    if (_busy) return;
    final code = westernDigits(_code.text);
    if (code.length != 6) return _fail('اكتب الكود من 6 أرقام كما وصلك على واتساب.');
    String? token;
    if (await _run(() async => token = await deps.otp.verify(_request!, _e164!, code, widget.purpose))) {
      _token = token;
      _watch?.cancel(); // the request is used up: nothing more to hear about it
      _go(3);
    }
  }

  /// [skip]: a Google or Apple account goes on without a password.
  Future<void> _finish({bool skip = false}) async {
    final password = westernDigits(_password.text);
    final problem = skip
        ? null
        : Validate.password(password) ??
            (westernDigits(_password2.text) != password ? 'كلمتا السر غير متطابقتين. اكتبها مرة أخرى.' : null);
    if (problem != null) return _fail(problem);
    if (_forIdp) {
      if (skip || await _run(() => deps.auth.addPassword(_e164!, password))) widget.onDone?.call();
      return;
    }
    final ok = await _run(() async {
      if (!_withCode) return deps.auth.createAccountDirect(_e164!, password);
      if (_signup) return deps.otp.createAccount(_e164!, _token!, password);
      await deps.otp.resetPassword(_e164!, _token!, password);
    });
    if (!ok || !mounted) return;
    if (!_signup) showDone(context, 'تم حفظ كلمة السر الجديدة');
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  /// Where the code is: asked, then sent on WhatsApp by FeedTech staff (otpRequests/{id}.status).
  Widget _requestStatus(BuildContext context) {
    final (icon, text, color) = switch (_status) {
      'sent' => (Symbols.mark_chat_read_rounded, 'أرسلنا لك الكود على واتساب. اكتبه هنا.', C.green),
      'replaced' || 'expired' => (Symbols.schedule_rounded, 'انتهى هذا الطلب. اطلب كوداً جديداً.', C.red),
      _ => (Symbols.hourglass_top_rounded, 'وصل طلبك إلى فريق فيد تك، وسيصلك الكود قريباً.', C.muted),
    };
    return Row(key: const Key('code-status'), children: [
      Icon(icon, color: color, size: 20),
      const SizedBox(width: 8),
      Expanded(child: Text(text, style: tt(context).bodyMedium?.copyWith(color: color))),
    ]);
  }

  @override
  Widget build(BuildContext context) => StepFlow(
        title: _forIdp ? 'أكّد رقم موبايلك' : (_signup ? 'حساب جديد' : 'نسيت كلمة السر'),
        step: _withCode ? _step : (_step == 1 ? 1 : 2),
        total: _withCode ? 3 : 2,
        busy: _busy,
        error: _error,
        errorTick: _tick,
        nextLabel: switch (_step) {
          1 => !_withCode ? 'التالي' : (deps.otp.manual ? 'اطلب كود التفعيل' : 'أرسل الكود على واتساب'),
          2 => 'تأكيد الكود',
          _ => _forIdp ? 'احفظ وكمّل' : (_signup ? 'أنشئ الحساب' : 'احفظ وادخل'),
        },
        onNext: switch (_step) { 1 => _send, 2 => _verify, _ => _finish },
        extra: _forIdp && _step == 3
            ? TextButton(
                key: const Key('code-skip-password'),
                onPressed: _busy ? null : () => _finish(skip: true),
                child: const Text('تخطي الآن'))
            : null,
        // The phone step of a Google or Apple account is the first screen: back from it signs out.
        onBack: () => _step > 1
            ? _go(_step == 3 && _withCode ? 1 : _step - 1)
            : (_forIdp ? deps.auth.signOut() : Navigator.pop(context)),
        child: AutofillGroup(
          child: switch (_step) {
            1 => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Ask(_signup || _forIdp ? 'رقم موبايلك *' : 'رقم الموبايل الذي سجلت به',
                    hint: _forIdp
                        ? 'لازم تأكّد رقمك قبل ما تستخدم فيد تك. هيوصلك كود من 6 أرقام على واتساب على الرقم ده.'
                        : _withCode
                            ? 'سنرسل لك كوداً من 6 أرقام على واتساب على هذا الرقم.'
                            : 'ستدخل بهذا الرقم وكلمة سر تختارها.'),
                _phoneField(context, _phone, _error,
                    key: const Key('code-phone'), onChanged: (_) => setState(() => _error = null), onDone: _send),
                const SizedBox(height: 16),
                if (_signup || _forIdp) ...[
                  Text('بالمتابعة توافق على أن تصلك رسائل حسابك من فيد تك على واتساب.',
                      style: tt(context).bodySmall?.copyWith(color: C.muted), textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  const _LegalLinks('وبإنشاء الحساب فأنت توافق على'),
                ],
                if (_signup) const IdpButtons(place: 'signup'),
              ]),
            2 => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Ask('اكتب الكود',
                    hint: deps.otp.manual
                        ? 'هيوصلك كود التفعيل على واتساب من رقم فيد تك خلال دقائق، على ${localPhone(_e164)}. '
                            'صالح لمدة ${deps.otp.validity.inMinutes} دقيقة.'
                        : 'أرسلنا كوداً من 6 أرقام على واتساب إلى ${localPhone(_e164)}. صلاحيته 5 دقائق.'),
                if (deps.otp.manual) ...[_requestStatus(context), const SizedBox(height: 12)],
                TextField(
                  key: const Key('code-digits'),
                  controller: _code,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _verify(),
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [_sixDigits],
                  style: tt(context).headlineSmall?.copyWith(letterSpacing: 14),
                  decoration: InputDecoration(hintText: '••••••', error: _error == null ? null : const SizedBox.shrink()),
                  onChanged: (t) {
                    setState(() => _error = null);
                    if (t.length != 6) return;
                    closeKeyboard();
                    _verify(); // the 6th digit confirms, no button needed
                  },
                ),
                const SizedBox(height: 12),
                Center(
                  child: _wait > 0
                      ? Text('يمكنك طلب كود جديد بعد ${_wait ~/ 60}:${(_wait % 60).toString().padLeft(2, '0')}',
                          key: const Key('code-wait'), style: tt(context).bodyMedium?.copyWith(color: C.muted))
                      : TextButton.icon(
                          key: const Key('code-resend'),
                          onPressed: _busy ? null : _send,
                          icon: const Icon(Symbols.refresh_rounded),
                          label: const Text('أعد إرسال الكود'),
                        ),
                ),
                TextButton(onPressed: _busy ? null : () => _go(1), child: const Text('غيّر رقم الموبايل')),
              ]),
            _ => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _forIdp
                    ? const Ask('اعمل كلمة سر (اختياري)',
                        hint: 'اعمل كلمة سر عشان تقدر تدخل برقمك كمان. 8 أحرف على الأقل، فيها حروف وأرقام.')
                    : Ask(_signup ? 'اختر كلمة سر' : 'اختر كلمة سر جديدة',
                        hint: '8 أحرف على الأقل، فيها حروف وأرقام. ستدخل بها مع رقم موبايلك.'),
                PasswordField(
                    key: const Key('code-password'),
                    controller: _password,
                    newPassword: true,
                    error: _error,
                    hint: 'كلمة السر',
                    onChanged: (_) => setState(() => _error = null)),
                const SizedBox(height: 12),
                PasswordField(
                    key: const Key('code-password2'),
                    controller: _password2,
                    newPassword: true,
                    hint: 'اكتبها مرة أخرى',
                    onDone: _finish,
                    onChanged: (_) => setState(() => _error = null)),
              ]),
          },
        ),
      );
}

/// The phone a Google or Apple sign-in gave already has an account: no second one. Its phone + password sign in, and
/// [provider] joins that account (moveTo), so both ways open the same one.
class LinkAccountScreen extends StatefulWidget {
  const LinkAccountScreen({super.key, required this.e164, required this.provider});
  final String e164, provider;
  @override
  State<LinkAccountScreen> createState() => _LinkAccountScreenState();
}

class _LinkAccountScreenState extends State<LinkAccountScreen> {
  String get _name => idpName(widget.provider);

  final _password = TextEditingController();
  String? _error;
  int _tick = 0;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _link() async {
    final password = westernDigits(_password.text);
    final problem = Validate.signInPassword(password);
    setState(() {
      _error = problem;
      _tick++;
    });
    if (problem != null) return Haptic.warn();
    final nav = Navigator.of(context);
    try {
      await deps.auth.moveTo(widget.provider, widget.e164, password);
      if (mounted) showDone(context, 'تم ربط $_name بحسابك. تقدر تدخل بـ $_name أو برقمك.');
      nav.popUntil((r) => r.isFirst);
    } catch (e) {
      // Google's or Apple's sheet closed after the account signed in: it opens as usual, and the link can be made
      // from حسابي.
      if (signInCancelled(e)) return nav.popUntil((r) => r.isFirst);
      if (mounted) {
        setState(() {
          _error = authMessage(e);
          _tick++;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => IosPage(
        title: 'ربط $_name',
        large: false,
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        bottomBar: BottomActions(children: [
          ActionButton(
              key: const Key('link-submit'), onPressed: _link, icon: Symbols.login_rounded, label: 'ادخل واربط $_name'),
        ]),
        children: [
          AutofillGroup(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Ask('الرقم ده عليه حساب بالفعل', hint: 'ادخل برقم الموبايل وكلمة السر عشان نربط $_name بحسابك.'),
              Text(localPhone(widget.e164),
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                  style: tt(context).headlineSmall?.copyWith(letterSpacing: 2)),
              const SizedBox(height: 16),
              PasswordField(
                  key: const Key('link-password'),
                  controller: _password,
                  error: _error,
                  hint: 'كلمة السر',
                  onDone: _link,
                  onChanged: (_) => setState(() => _error = null)),
              FieldError(_error, tick: _tick),
            ]),
          ),
        ],
      );
}

/// A new password for the signed-in account (حسابي, and the one-time ask after signing in with an old PIN). [add]:
/// the first one, for a Google or Apple account, so it can also sign in with its phone.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, this.fromPin = false, this.add = false});
  final bool fromPin, add;
  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _password = TextEditingController(), _password2 = TextEditingController();
  String? _error;
  int _tick = 0;

  Future<void> _save() async {
    final password = westernDigits(_password.text);
    final problem = Validate.password(password) ??
        (westernDigits(_password2.text) != password ? 'كلمتا السر غير متطابقتين. اكتبها مرة أخرى.' : null);
    setState(() {
      _error = problem;
      _tick++;
    });
    if (problem != null) return Haptic.warn();
    try {
      await (widget.add ? deps.auth.addPassword(Me.phone, password) : deps.auth.changePassword(password));
      if (!mounted) return;
      showDone(context, 'تم حفظ كلمة السر الجديدة');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = authMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) => IosPage(
        title: 'كلمة السر',
        large: false,
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        bottomBar: BottomActions(children: [
          ActionButton(key: const Key('password-save'), onPressed: _save, label: 'احفظ كلمة السر'),
          if (widget.fromPin) TextButton(onPressed: () => Navigator.pop(context), child: const Text('لاحقاً')),
        ]),
        children: [
          AutofillGroup(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Ask(widget.fromPin ? 'اختر كلمة سر أقوى' : (widget.add ? 'اعمل كلمة سر' : 'كلمة سر جديدة'),
                  hint: widget.fromPin
                      ? 'تدخل الآن برقم سري من 6 أرقام. لحماية حسابك اختر كلمة سر من 8 أحرف على الأقل، فيها حروف وأرقام.'
                      : widget.add
                          ? 'عشان تقدر تدخل برقمك ${localPhone(Me.phone)} كمان. 8 أحرف على الأقل، فيها حروف وأرقام.'
                          : '8 أحرف على الأقل، فيها حروف وأرقام.'),
              PasswordField(
                  key: const Key('password-new'),
                  controller: _password,
                  newPassword: true,
                  error: _error,
                  hint: 'كلمة السر الجديدة',
                  onChanged: (_) => setState(() => _error = null)),
              const SizedBox(height: 12),
              PasswordField(
                  key: const Key('password-new2'),
                  controller: _password2,
                  newPassword: true,
                  hint: 'اكتبها مرة أخرى',
                  onDone: _save,
                  onChanged: (_) => setState(() => _error = null)),
              FieldError(_error, tick: _tick),
            ]),
          ),
        ],
      );
}

/// حسابي → طرق الدخول: phone + password, Google and Apple, each added or removed here, never the last one.
class SignInMethodsScreen extends StatefulWidget {
  const SignInMethodsScreen({super.key});
  @override
  State<SignInMethodsScreen> createState() => _SignInMethodsScreenState();
}

class _SignInMethodsScreenState extends State<SignInMethodsScreen> {
  Future<void> _run(Future<void> Function() change, String done) async {
    try {
      await change();
      if (!mounted) return;
      setState(() {});
      showDone(context, done);
    } catch (e) {
      if (mounted && !signInCancelled(e)) showProblem(context, authMessage(e));
    }
  }

  Future<void> _remove(String method, String what) async {
    if (await confirm(context, 'هتلغي الدخول بـ $what. تقدر تربطه تاني بعدين.', yes: 'ألغِ الربط', destructive: true)) {
      await _run(() => deps.auth.unlink(method), 'تم إلغاء الدخول بـ $what');
    }
  }

  /// Linked: who it is and, if another way in is left, a way to remove it. Not linked: its button, where offered.
  Widget _idp(String provider, List<String> offered, bool more) {
    final name = idpName(provider), key = name.toLowerCase();
    if (!deps.auth.methods.contains(provider)) {
      if (!offered.contains(provider)) return const SizedBox.shrink();
      return Section(header: name, inset: 66, children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: IdpButton(
              key: Key('methods-$key'),
              provider: provider,
              label: 'اربط حسابك بـ $name',
              onPressed: () => _run(() => deps.auth.link(provider), 'تم ربط $name بحسابك')),
        ),
      ]);
    }
    return Section(header: name, inset: 66, children: [
      IosTile(
          icon: provider == 'google.com' ? FontAwesomeIcons.google : FontAwesomeIcons.apple,
          title: '$name مربوط بحسابك',
          chevron: false),
      if (more)
        IosTile(
            key: Key('methods-$key-off'),
            icon: Symbols.link_off_rounded,
            title: 'ألغِ الدخول بـ $name',
            destructive: true,
            chevron: false,
            onTap: () => _remove(provider, name)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final m = deps.auth.methods, password = m.contains('password'), more = m.length > 1;
    return FutureBuilder<Set<String>>(
      future: switchedOn(),
      builder: (context, s) {
        final offered = offeredFor(s.data ?? const {});
        return IosPage(title: 'طرق الدخول', large: false, children: [
          Section(header: 'رقم الموبايل وكلمة السر', inset: 66, children: [
            if (password) ...[
              IosTile(
                  key: const Key('methods-password'),
                  icon: Symbols.password_rounded,
                  title: 'غيّر كلمة السر',
                  subtitle: localPhone(Me.phone),
                  onTap: () => open(context, const ChangePasswordScreen())),
              if (more)
                IosTile(
                    key: const Key('methods-password-off'),
                    icon: Symbols.link_off_rounded,
                    title: 'ألغِ الدخول بكلمة السر',
                    destructive: true,
                    chevron: false,
                    onTap: () => _remove('password', 'رقمك وكلمة السر')),
            ] else
              IosTile(
                  key: const Key('methods-password-add'),
                  icon: Symbols.password_rounded,
                  title: 'اعمل كلمة سر',
                  subtitle: 'عشان تقدر تدخل برقمك ${localPhone(Me.phone)} كمان',
                  onTap: () async {
                    await open(context, const ChangePasswordScreen(add: true));
                    if (mounted) setState(() {});
                  }),
          ]),
          // In the order of the sign-in screen.
          for (final p in AppEnv.appleDevice ? const ['apple.com', 'google.com'] : const ['google.com', 'apple.com'])
            _idp(p, offered, more),
        ]);
      },
    );
  }
}

/// Once per business, after it signs in with an old 6-digit PIN: offers a stronger password.
Future<void> askStrongerPassword(BuildContext context) async {
  if (!Me.weakPassword) return; // asked from the frame after each build: only the first one counts
  Me.weakPassword = false;
  final prefs = await SharedPreferences.getInstance();
  final key = 'strongerPasswordAsked:${Me.uid}';
  if (prefs.getBool(key) == true || !context.mounted) return;
  await prefs.setBool(key, true);
  if (context.mounted) await open(context, const ChangePasswordScreen(fromPin: true));
}

/// First-time profile, one question per step: name, who you are, business name, place,
/// then two optional steps: a profile photo or logo, and (FeatureFlags.papers) "وثّق نشاطك": the papers and their
/// numbers for the "موثّق" badge, which "تخطي الآن" leaves for later (the account works the same without them).
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});
  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> with DraftForm {
  final _steps = FeatureFlags.papers ? 6 : 5;
  bool _busy = false;
  Uint8List? _photo; // kept out of the draft: photos are too big for it
  late final _papers = PapersDraft()..addListener(_papersChanged); // kept out of the draft too
  void _papersChanged() => setState(() => error = null); // like set(): a fixed answer clears the message
  @override
  void dispose() {
    _papers.dispose();
    super.dispose();
  }

  @override
  String get draftKey => 'signup';
  // An Apple account starts with the name Apple gave.
  @override
  Map<String, dynamic> defaults() =>
      {'name': deps.auth.displayName, 'kinds': <String>[], 'company': '', 'area': null, 'gov': null};

  List<String> get _kinds => sortedKinds([for (final k in (v['kinds'] as List?) ?? const []) '$k']);
  String? get _kind => _kinds.isEmpty ? null : _kinds.first;
  bool get _factory => _kind == 'factory';

  Future<void> _next({bool sendPapers = true}) async {
    final missing = switch (step) {
      1 => Validate.text(v['name'] as String, required: 'اكتب اسمك', min: 2, max: Limits.name),
      2 => _kinds.isEmpty ? 'اختر واحداً على الأقل' : null,
      3 => Validate.text(v['company'] as String,
          required: _factory ? 'اكتب اسم المصنع' : 'اكتب اسم المحل أو الشركة', min: 2, max: Limits.company),
      4 => v['area'] == null ? 'اختر المحافظة والمدينة' : null,
      6 => sendPapers ? _papers.missing() : null,
      _ => null,
    };
    if (fail(missing)) return;
    if (step < _steps) return go(step + 1);
    setState(() => _busy = true);
    var papersFailed = false;
    final ok = await attempt(context, () async {
      final logo = _photo == null ? null : await savePhoto(_photo!, logo: true);
      // The papers go first (in one batch, verification_store.dart). If they fail, the account is
      // still created and the papers can be sent again from the profile.
      if (sendPapers) {
        try {
          await _papers.submit();
        } catch (e, st) {
          reportError(e, st, reason: 'papers upload at sign-up');
          papersFailed = true;
        }
      }
      await deps.profiles.create(BusinessInput(
        name: (v['name'] as String).trim(),
        company: (v['company'] as String).trim(),
        area: v['area'] as String,
        gov: v['gov'] as String? ?? '',
        kinds: _kinds,
        role: roleOf(_kinds),
        logo: logo,
        materials: const [],
      ));
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      Drafts.clear(draftKey);
      final hi = 'مرحباً بك يا ${(v['name'] as String).trim()}';
      papersFailed
          ? showProblem(context, '$hi. تعذّر رفع المستندات، أرسلها من حسابك ← توثيق الحساب')
          : showDone(context, '$hi${sendPapers ? '. وصلتنا مستنداتك وسنراجعها' : ''}');
    }
  }

  Widget _text(String key, String hint) => KeyedSubtree(
      key: ValueKey('signup-$key'),
      child: TextFormField(
        key: ValueKey('$key$restored'),
        initialValue: v[key] as String,
        autofocus: true,
        textInputAction: TextInputAction.done,
        maxLength: key == 'company' ? Limits.company : Limits.name,
        style: tt(context).titleMedium,
        decoration: InputDecoration(hintText: hint, counterText: ''),
        onChanged: (t) => set(key, t),
        onFieldSubmitted: (_) => _next(),
      ));

  @override
  Widget build(BuildContext context) {
    final last = step == _steps, anyPaper = _papers.started;
    return StepFlow(
      title: 'حساب جديد',
      step: step,
      total: _steps,
      busy: _busy,
      banner: restoredBanner,
      error: error,
      errorTick: errorTick,
      // The optional steps can always be skipped; the last one sends the papers only if some were added.
      nextLabel: switch (step) {
        5 when last => _photo == null ? 'ابدأ دون صورة' : 'ابدأ',
        5 => _photo == null ? 'تخطَّ هذه الخطوة' : 'التالي',
        6 => anyPaper ? 'أرسل للمراجعة وابدأ' : 'تخطي الآن',
        _ => 'التالي',
      },
      onNext: () => _next(sendPapers: anyPaper),
      extra: last && anyPaper
          ? TextButton(
              key: const Key('signup-skip-papers'),
              onPressed: _busy ? null : () => _next(sendPapers: false),
              child: const Text('تخطي الآن'))
          : null,
      onBack: step == 1 ? () => deps.auth.signOut() : back,
      child: switch (step) {
        1 => Column(children: [const Ask('ما اسمك؟ *'), _text('name', 'مثال: محمود عبد الله')]),
        2 => Column(children: [
            const Ask('من أنت؟ *', hint: 'اختر كل ما ينطبق عليك، واحداً أو أكثر. يمكنك تغييره لاحقاً من حسابك'),
            KindsPicker(selected: _kinds, onChanged: (l) => set('kinds', l)),
          ]),
        3 => Column(children: [
            Ask(_factory ? 'ما اسم المصنع؟ *' : 'ما اسم المحل أو الشركة؟ *',
                hint: 'هذا هو الاسم الذي تراه المصانع والتجار'),
            _text(
                'company',
                switch (_kind) {
                  'factory' => 'مثال: مصنع النور للأعلاف',
                  'supplier' => 'مثال: المتحدة للزيوت والأكساب',
                  _ => 'مثال: الشرق لتجارة الحبوب',
                }),
          ]),
        4 => Column(children: [
            Ask(_factory ? 'أين المصنع؟ *' : 'أين المخزن أو المحل؟ *', hint: 'يساعدنا على أن نعرض لك الأقرب إليك'),
            PlaceTile(
              city: v['area'] as String?,
              gov: v['gov'] as String?,
              onPick: (g, city) {
                set('gov', g);
                set('area', city);
              },
            ),
          ]),
        5 => Column(children: [
            const Ask('صورة الحساب (اختياري)',
                hint: 'شعار المصنع أو الشركة، أو صورتك الشخصية. تظهر في حسابك وعلى إعلاناتك.'),
            const SizedBox(height: 8),
            Center(
              child: Semantics(
                button: true,
                label: _photo == null ? 'أضف صورة' : 'غيّر الصورة',
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () async {
                    final b = await pickAvatar(context);
                    if (b != null) setState(() => _photo = b);
                  },
                  child: Container(
                    width: 150,
                    height: 150,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: C.greenBg,
                      border: Border.all(color: C.green, width: 3),
                      image: _photo == null ? null : DecorationImage(image: MemoryImage(_photo!), fit: BoxFit.cover),
                    ),
                    child: _photo == null
                        ? Icon(kinds[_kind]?.icon ?? Symbols.add_a_photo_rounded, size: 64, color: C.green)
                        : null,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              key: const Key('signup-photo'),
              onPressed: () async {
                final b = await pickAvatar(context);
                if (b != null) setState(() => _photo = b);
              },
              icon: const Icon(Symbols.add_a_photo_rounded),
              label: Text(_photo == null ? 'التقط صورة أو اختر من الصور' : 'غيّر الصورة'),
            ),
            if (_photo != null)
              TextButton(
                  key: const Key('signup-photo-remove'),
                  onPressed: () => setState(() => _photo = null),
                  child: const Text('احذف الصورة')),
          ]),
        _ => Column(children: [
            const Ask('وثّق نشاطك',
                hint: 'صوّر البطاقة الضريبية والسجل التجاري واكتب رقميهما. حسابك يعمل بدونها، ويمكنك إرسالها لاحقاً من حسابك.'),
            PapersForm(draft: _papers),
          ]),
      },
    );
  }
}

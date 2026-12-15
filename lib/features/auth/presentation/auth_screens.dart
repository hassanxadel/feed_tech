import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    _ => 'حدثت مشكلة. حاول مرة أخرى بعد دقيقة.',
  };
}

/// [onChanged] clears the field's error as soon as the user corrects it.
Widget _phoneField(BuildContext context, TextEditingController c, String? error,
        {required Key key, ValueChanged<String>? onChanged, VoidCallback? onDone}) =>
    TextField(
      key: key,
      controller: c,
      onChanged: onChanged,
      keyboardType: TextInputType.phone,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      autofillHints: const [AutofillHints.telephoneNumber],
      style: tt(context).headlineSmall?.copyWith(letterSpacing: 2),
      // Red outline only: the message itself is the FieldError under the field.
      decoration: InputDecoration(hintText: 'مثال: 01012345678', error: error == null ? null : const SizedBox.shrink()),
      onSubmitted: (_) => onDone?.call(),
    );

/// A password with an eye button to show or hide what was typed.
class PasswordField extends StatefulWidget {
  const PasswordField(
      {super.key, required this.controller, this.error, this.onDone, this.onChanged, this.hint = '', this.newPassword = false});
  final TextEditingController controller;
  final String? error;
  final VoidCallback? onDone;
  final ValueChanged<String>? onChanged;
  final String hint;
  final bool newPassword;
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
            child: ListView(padding: const EdgeInsets.all(24), children: [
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
                  key: const Key('login-phone'), onChanged: (_) => setState(() => _phoneError = null)),
              FieldError(_phoneError, tick: _tick),
              const SizedBox(height: 16),
              Text('كلمة السر', style: tt(context).titleLarge),
              const SizedBox(height: 8),
              PasswordField(
                  key: const Key('login-password'),
                  controller: _password,
                  error: _passwordError,
                  onDone: _login,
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

/// New account ([purpose] 'signup') or forgotten password ('reset'), one step each: the phone, the code sent
/// on WhatsApp, then the password. After sign-up the company details come next (SignUpScreen).
class PhoneCodeFlow extends StatefulWidget {
  const PhoneCodeFlow({super.key, required this.purpose});
  final String purpose;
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

  bool get _signup => widget.purpose == 'signup';
  // Without OTP_ENABLED (emulator runs) sign-up skips the code.
  bool get _withCode => AppEnv.otpEnabled;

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
      final code = e is AuthFailure ? e.code : '';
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
    if (await _run(() async => _request = await deps.otp.request(e164, widget.purpose))) {
      _e164 = e164;
      _code.clear();
      _countdown(deps.otp.resendAfter.inSeconds);
      _watch?.cancel();
      _status = 'pending';
      _watch = deps.otp.status(_request!).listen((s) => mounted ? setState(() => _status = s) : null, onError: (Object _) {});
      _go(2);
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

  Future<void> _finish() async {
    final password = westernDigits(_password.text);
    final problem = Validate.password(password) ??
        (westernDigits(_password2.text) != password ? 'كلمتا السر غير متطابقتين. اكتبها مرة أخرى.' : null);
    if (problem != null) return _fail(problem);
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
        title: _signup ? 'حساب جديد' : 'نسيت كلمة السر',
        step: _withCode ? _step : (_step == 1 ? 1 : 2),
        total: _withCode ? 3 : 2,
        busy: _busy,
        error: _error,
        errorTick: _tick,
        nextLabel: switch (_step) {
          1 => !_withCode ? 'التالي' : (deps.otp.manual ? 'اطلب كود التفعيل' : 'أرسل الكود على واتساب'),
          2 => 'تأكيد الكود',
          _ => _signup ? 'أنشئ الحساب' : 'احفظ وادخل',
        },
        onNext: switch (_step) { 1 => _send, 2 => _verify, _ => _finish },
        onBack: () => _step == 1 ? Navigator.pop(context) : _go(_step == 3 && _withCode ? 1 : _step - 1),
        child: AutofillGroup(
          child: switch (_step) {
            1 => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Ask(_signup ? 'رقم موبايلك *' : 'رقم الموبايل الذي سجلت به',
                    hint: _withCode
                        ? 'سنرسل لك كوداً من 6 أرقام على واتساب على هذا الرقم.'
                        : 'ستدخل بهذا الرقم وكلمة سر تختارها.'),
                _phoneField(context, _phone, _error,
                    key: const Key('code-phone'), onChanged: (_) => setState(() => _error = null), onDone: _send),
                const SizedBox(height: 16),
                if (_signup) ...[
                  Text('بالمتابعة توافق على أن تصلك رسائل حسابك من فيد تك على واتساب.',
                      style: tt(context).bodySmall?.copyWith(color: C.muted), textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  const _LegalLinks('وبإنشاء الحساب فأنت توافق على'),
                ],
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
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [_sixDigits],
                  style: tt(context).headlineSmall?.copyWith(letterSpacing: 14),
                  decoration: InputDecoration(hintText: '••••••', error: _error == null ? null : const SizedBox.shrink()),
                  onChanged: (t) {
                    setState(() => _error = null);
                    if (t.length == 6) _verify(); // the 6th digit confirms, no button needed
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
                Ask(_signup ? 'اختر كلمة سر' : 'اختر كلمة سر جديدة',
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

/// A new password for the signed-in account (حسابي, and the one-time ask after signing in with an old PIN).
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, this.fromPin = false});
  final bool fromPin;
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
      await deps.auth.changePassword(password);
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
              Ask(widget.fromPin ? 'اختر كلمة سر أقوى' : 'كلمة سر جديدة',
                  hint: widget.fromPin
                      ? 'تدخل الآن برقم سري من 6 أرقام. لحماية حسابك اختر كلمة سر من 8 أحرف على الأقل، فيها حروف وأرقام.'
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
  @override
  Map<String, dynamic> defaults() => {'name': '', 'kinds': <String>[], 'company': '', 'area': null, 'gov': null};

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

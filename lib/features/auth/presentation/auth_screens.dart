import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/constants/app_constants.dart';
import 'package:feedtech/core/data/drafts.dart';
import 'package:feedtech/core/data/photo_store.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/arabic.dart';
import 'package:feedtech/core/utils/validators.dart';
import 'package:feedtech/core/widgets/app_logo.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/core/widgets/photos.dart';
import 'package:feedtech/core/widgets/pickers.dart';
import 'package:feedtech/core/widgets/step_flow.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/presentation/verification_screens.dart';

// Sign-in is phone number + a 6-digit PIN the user chooses (no SMS: SMS sign-in needs the Blaze plan).
// Firebase email/password sign-in is used underneath; the phone becomes a hidden login name
// (lib/features/profile/data/firebase_profile_repository.dart).
// shortcut: phone numbers are not verified by SMS; switch to phone auth after upgrading to Blaze.

String _digits(String raw) => westernDigits(raw).trim();

String authMessage(Object e) {
  final code = e is AuthFailure ? e.code : '';
  return switch (code) {
    'invalid-credential' ||
    'invalid-login-credentials' ||
    'wrong-password' ||
    'user-not-found' ||
    'invalid-email' =>
      'رقم الهاتف أو الرقم السري غير صحيح. راجعهما وحاول مرة أخرى. إذا كانت هذه أول مرة، أنشئ حساباً جديداً.',
    'email-already-in-use' => 'هذا الرقم لديه حساب بالفعل. ارجع وادخل برقمك والرقم السري.',
    'too-many-requests' => 'محاولات كثيرة. انتظر قليلاً ثم حاول مرة أخرى.',
    'network-request-failed' => 'الاتصال بالإنترنت ضعيف. تأكد منه وحاول مرة أخرى.',
    'operation-not-allowed' => 'الدخول غير متاح الآن. تواصل معنا وسنحل المشكلة سريعاً.',
    _ => 'حدثت مشكلة. حاول مرة أخرى بعد دقيقة.',
  };
}

/// [onChanged] clears the field's error as soon as the user corrects it.
Widget _phoneField(BuildContext context, TextEditingController c, String? error,
        {required Key key, ValueChanged<String>? onChanged}) =>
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
    );

Widget _pinField(BuildContext context, TextEditingController c,
        {required Key key, String? error, VoidCallback? onDone, ValueChanged<String>? onChanged}) =>
    TextField(
      key: key,
      controller: c,
      onChanged: onChanged,
      keyboardType: TextInputType.number,
      obscureText: true,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      maxLength: 6,
      autofillHints: const [AutofillHints.password],
      style: tt(context).headlineSmall?.copyWith(letterSpacing: 10),
      decoration:
          InputDecoration(hintText: '••••••', counterText: '', error: error == null ? null : const SizedBox.shrink()),
      onSubmitted: (_) => onDone?.call(),
    );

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
  final _phone = TextEditingController(), _pin = TextEditingController();
  String? _phoneError, _pinError;
  int _tick = 0;

  Future<void> _login() async {
    setState(() {
      _phoneError = Validate.mobile(_phone.text);
      _pinError = Validate.pin(_pin.text);
      _tick++;
    });
    if (_phoneError != null || _pinError != null) return Haptic.warn();
    try {
      await deps.auth.signIn(toE164(_phone.text)!, _digits(_pin.text));
    } catch (e) {
      if (mounted) setState(() => _pinError = authMessage(e));
    }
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
              Text('الرقم السري (6 أرقام)', style: tt(context).titleLarge),
              const SizedBox(height: 8),
              _pinField(context, _pin,
                  key: const Key('login-pin'), error: _pinError, onDone: _login, onChanged: (_) => setState(() => _pinError = null)),
              FieldError(_pinError, tick: _tick),
              const SizedBox(height: 20),
              ActionButton(key: const Key('login-submit'), onPressed: _login, icon: Symbols.login_rounded, label: 'دخول'),
              const SizedBox(height: 28),
              Text('هل هذه أول مرة تستخدم فيد تك؟', style: tt(context).titleMedium, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('login-create'),
                onPressed: () => open(context, const CreateAccountScreen()),
                icon: const Icon(Symbols.person_add_rounded),
                label: const Text('أنشئ حساباً جديداً'),
              ),
              const SizedBox(height: 12),
              Text('نسيت الرقم السري؟ تواصل معنا وسنساعدك في استعادته.',
                  style: tt(context).bodySmall?.copyWith(color: C.muted), textAlign: TextAlign.center),
              const SizedBox(height: 16),
              const _LegalLinks('باستخدامك فيد تك فأنت توافق على'),
            ]),
          ),
        ),
      );
}

/// New account: phone + a PIN typed twice. The company details come next (SignUpScreen).
class CreateAccountScreen extends StatefulWidget {
  const CreateAccountScreen({super.key});
  @override
  State<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends State<CreateAccountScreen> {
  final _phone = TextEditingController(), _pin = TextEditingController(), _pin2 = TextEditingController();
  String? _phoneError, _pinError, _pin2Error;
  int _tick = 0;

  Future<void> _create() async {
    setState(() {
      _phoneError = Validate.mobile(_phone.text);
      _pinError = Validate.pin(_pin.text) == null ? null : 'اختر 6 أرقام تتذكرها';
      _pin2Error = _pinError == null && _digits(_pin2.text) != _digits(_pin.text)
          ? 'الرقمان غير متطابقين. اكتبه مرة أخرى.'
          : null;
      _tick++;
    });
    if (_phoneError != null || _pinError != null || _pin2Error != null) return Haptic.warn();
    try {
      await deps.auth.createAccount(toE164(_phone.text)!, _digits(_pin.text));
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) setState(() => _phoneError = authMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) => IosPage(
        title: 'حساب جديد',
        large: false,
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        bottomBar: BottomActions(children: [ActionButton(key: const Key('create-submit'), onPressed: _create, label: 'التالي')]),
        children: [
          AutofillGroup(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('رقم هاتفك المحمول *', style: tt(context).titleLarge),
              const SizedBox(height: 8),
              _phoneField(context, _phone, _phoneError,
                  key: const Key('create-phone'), onChanged: (_) => setState(() => _phoneError = null)),
              FieldError(_phoneError, tick: _tick),
              const SizedBox(height: 20),
              Text('اختر رقماً سرياً من 6 أرقام', style: tt(context).titleLarge),
              Text('ستدخل به كل مرة. اختر رقماً سهلاً تتذكره ولا يعرفه غيرك.',
                  style: tt(context).bodyMedium?.copyWith(color: C.muted)),
              const SizedBox(height: 8),
              _pinField(context, _pin, key: const Key('create-pin'), error: _pinError, onChanged: (_) => setState(() => _pinError = null)),
              FieldError(_pinError, tick: _tick),
              const SizedBox(height: 20),
              Text('اكتب الرقم السري مرة أخرى', style: tt(context).titleLarge),
              const SizedBox(height: 8),
              _pinField(context, _pin2,
                  key: const Key('create-pin2'), error: _pin2Error, onDone: _create, onChanged: (_) => setState(() => _pin2Error = null)),
              FieldError(_pin2Error, tick: _tick),
              const SizedBox(height: 20),
              const _LegalLinks('بإنشاء الحساب فأنت توافق على'),
            ]),
          ),
        ],
      );
}

/// First-time profile, one question per step: name, who you are, business name, place,
/// then two optional steps: a profile photo or logo, and (FeatureFlags.papers) the papers for the "موثّق" badge.
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});
  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> with DraftForm {
  final _steps = FeatureFlags.papers ? 6 : 5;
  bool _busy = false;
  Uint8List? _photo; // kept out of the draft: photos are too big for it
  final _papers = <String, PaperFile>{};
  @override
  String get draftKey => 'signup';
  @override
  Map<String, dynamic> defaults() => {'name': '', 'kind': null, 'company': '', 'area': null, 'gov': null};

  String? get _kind => v['kind'] as String?;
  bool get _factory => _kind == 'factory';

  Future<void> _next({bool sendPapers = true}) async {
    final missing = switch (step) {
      1 => Validate.text(v['name'] as String, required: 'اكتب اسمك', min: 2, max: Limits.name),
      2 => _kind == null ? 'اختر من أنت' : null,
      3 => Validate.text(v['company'] as String,
          required: _factory ? 'اكتب اسم المصنع' : 'اكتب اسم المحل أو الشركة', min: 2, max: Limits.company),
      4 => v['area'] == null ? 'اختر المحافظة والمدينة' : null,
      6 => sendPapers && missingPaper(_papers) != null ? 'أضف ${missingPaper(_papers)} أيضاً' : null,
      _ => null,
    };
    if (fail(missing)) return;
    if (step < _steps) return go(step + 1);
    setState(() => _busy = true);
    var papersFailed = false;
    final ok = await attempt(context, () async {
      final logo = _photo == null ? null : await savePhoto(_photo!, logo: true);
      // The papers go first, so the new profile can say they were sent. If they fail, the account is
      // still created and the papers can be sent again from the profile.
      var sent = false;
      if (sendPapers) {
        try {
          await deps.profiles.uploadPapers(_papers);
          sent = true;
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
        kind: _kind!,
        role: kinds[_kind]!.role,
        logo: logo,
        materials: const [],
      ));
      if (sent) await deps.profiles.sendPapers();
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
    final last = step == _steps, anyPaper = _papers.isNotEmpty;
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
        6 => anyPaper ? 'أرسل الأوراق وابدأ' : 'ابدأ دون توثيق',
        _ => 'التالي',
      },
      onNext: () => _next(sendPapers: anyPaper),
      extra: last && anyPaper
          ? TextButton(
              key: const Key('signup-skip-papers'),
              onPressed: _busy ? null : () => _next(sendPapers: false),
              child: const Text('ابدأ دون توثيق'))
          : null,
      onBack: step == 1 ? () => deps.auth.signOut() : back,
      child: switch (step) {
        1 => Column(children: [const Ask('ما اسمك؟ *'), _text('name', 'مثال: محمود عبد الله')]),
        2 => Column(children: [
            const Ask('من أنت؟ *', hint: 'يمكنك الشراء والبيع في أي وقت، وتغيير هذا لاحقاً من حسابك'),
            Options<String>(
              items: [for (final k in kinds.entries) Opt(k.key, k.value.label, sub: k.value.sub, icon: k.value.icon)],
              selected: _kind,
              onSelect: (k) => set('kind', k),
            ),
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
            const Ask('وثّق حسابك (اختياري)',
                hint: 'السجل التجاري والبطاقة الضريبية، صورة أو PDF. يمكنك إرسالهما لاحقاً من حسابك.'),
            PapersPicker(files: _papers, onPick: (k, f) => setState(() => _papers[k] = f)),
          ]),
      },
    );
  }
}

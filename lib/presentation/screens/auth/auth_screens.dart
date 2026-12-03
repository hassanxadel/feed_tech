import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:feedtech/domain/market_rules.dart';
import 'package:feedtech/models/me.dart';
import 'package:feedtech/presentation/screens/verification/verification_screens.dart';
import 'package:feedtech/presentation/widgets/app_logo.dart';
import 'package:feedtech/presentation/widgets/feedback.dart';
import 'package:feedtech/presentation/widgets/ios.dart';
import 'package:feedtech/presentation/widgets/photos.dart';
import 'package:feedtech/presentation/widgets/pickers.dart';
import 'package:feedtech/presentation/widgets/step_flow.dart';
import 'package:feedtech/services/app_services.dart';
import 'package:feedtech/services/drafts_service.dart';
import 'package:feedtech/services/firebase_service.dart';
import 'package:feedtech/services/photo_service.dart';
import 'package:feedtech/services/verification_service.dart';
import 'package:feedtech/shared/constants/app_constants.dart';
import 'package:feedtech/shared/constants/app_theme.dart';

// Sign-in is phone number + a 6-digit PIN the user chooses (no SMS: SMS sign-in needs the Blaze plan).
// Firebase email/password sign-in is used underneath; the phone becomes a hidden login name.
// shortcut: phone numbers are not verified by SMS; switch to phone auth after upgrading to Blaze.

/// "01012345678" / "+20 10 1234 5678" / Arabic digits → "+201012345678", or null if not an Egyptian mobile.
String? toE164(String raw) {
  var d = westernDigits(raw).replaceAll(RegExp(r'[^0-9]'), '');
  if (d.startsWith('20') && d.length == 12) d = '0${d.substring(2)}';
  return RegExp(r'^01[0125]\d{8}$').hasMatch(d) ? '+2$d' : null;
}

String loginName(String e164) => '${e164.substring(1)}@phone.feedtech.app';

String? _pinOf(String raw) {
  final p = westernDigits(raw).trim();
  return RegExp(r'^\d{6}$').hasMatch(p) ? p : null;
}

String authMessage(Object e) {
  final code = e is FirebaseAuthException ? e.code : '';
  return switch (code) {
    'invalid-credential' ||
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

Widget _phoneField(BuildContext context, TextEditingController c, String? error) => TextField(
      controller: c,
      keyboardType: TextInputType.phone,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      autofillHints: const [AutofillHints.telephoneNumber],
      style: tt(context).headlineSmall?.copyWith(letterSpacing: 2),
      decoration: InputDecoration(hintText: 'مثال: 01012345678', errorText: error, errorMaxLines: 3),
    );

Widget _pinField(BuildContext context, TextEditingController c, {String? error, VoidCallback? onDone}) => TextField(
      controller: c,
      keyboardType: TextInputType.number,
      obscureText: true,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      maxLength: 6,
      autofillHints: const [AutofillHints.password],
      style: tt(context).headlineSmall?.copyWith(letterSpacing: 10),
      decoration: InputDecoration(hintText: '••••••', counterText: '', errorText: error, errorMaxLines: 3),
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
  bool _busy = false;

  Future<void> _login() async {
    final e164 = toE164(_phone.text), pin = _pinOf(_pin.text);
    setState(() {
      _phoneError = e164 == null ? 'اكتب رقم هاتف محمول مصري صحيحاً، 11 رقماً يبدأ بـ 01' : null;
      _pinError = pin == null ? 'الرقم السري 6 أرقام' : null;
    });
    if (e164 == null || pin == null) return;
    setState(() => _busy = true);
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(email: loginName(e164), password: pin);
    } catch (e) {
      if (mounted) setState(() => _pinError = authMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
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
              _phoneField(context, _phone, _phoneError),
              const SizedBox(height: 16),
              Text('الرقم السري (6 أرقام)', style: tt(context).titleLarge),
              const SizedBox(height: 8),
              _pinField(context, _pin, error: _pinError, onDone: _login),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _busy ? null : _login,
                icon: _busy
                    ? const SizedBox.square(dimension: 24, child: CupertinoActivityIndicator())
                    : const Icon(Symbols.login_rounded),
                label: Text(_busy ? 'جارٍ الدخول…' : 'دخول'),
              ),
              const SizedBox(height: 28),
              Text('هل هذه أول مرة تستخدم فيد تك؟', style: tt(context).titleMedium, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () =>
                    Navigator.of(context).push(CupertinoPageRoute(builder: (_) => const CreateAccountScreen())),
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
  bool _busy = false;

  Future<void> _create() async {
    final e164 = toE164(_phone.text), pin = _pinOf(_pin.text);
    setState(() {
      _phoneError = e164 == null ? 'اكتب رقم هاتف محمول مصري صحيحاً، 11 رقماً يبدأ بـ 01' : null;
      _pinError = pin == null ? 'اختر 6 أرقام تتذكرها' : null;
      _pin2Error = pin != null && _pinOf(_pin2.text) != pin ? 'الرقمان غير متطابقين. اكتبه مرة أخرى.' : null;
    });
    if (e164 == null || pin == null || _pin2Error != null) return;
    setState(() => _busy = true);
    try {
      await FirebaseAuth.instance.createUserWithEmailAndPassword(email: loginName(e164), password: pin);
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) setState(() => _phoneError = authMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => IosPage(
        title: 'حساب جديد',
        large: false,
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        bottomBar: BottomActions(children: [
          FilledButton(
            onPressed: _busy ? null : _create,
            child: _busy ? const CupertinoActivityIndicator(color: Colors.white) : const Text('التالي'),
          ),
        ]),
        children: [
          AutofillGroup(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('رقم هاتفك المحمول', style: tt(context).titleLarge),
              const SizedBox(height: 8),
              _phoneField(context, _phone, _phoneError),
              const SizedBox(height: 20),
              Text('اختر رقماً سرياً من 6 أرقام', style: tt(context).titleLarge),
              Text('ستدخل به كل مرة. اختر رقماً سهلاً تتذكره ولا يعرفه غيرك.',
                  style: tt(context).bodyMedium?.copyWith(color: C.muted)),
              const SizedBox(height: 8),
              _pinField(context, _pin, error: _pinError),
              const SizedBox(height: 20),
              Text('اكتب الرقم السري مرة أخرى', style: tt(context).titleLarge),
              const SizedBox(height: 8),
              _pinField(context, _pin2, error: _pin2Error, onDone: _create),
              const SizedBox(height: 20),
              const _LegalLinks('بإنشاء الحساب فأنت توافق على'),
            ]),
          ),
        ],
      );
}

/// First-time profile, one question per step: name, who you are, business name, place,
/// then two optional steps: a profile photo or logo, and the papers for the "موثّق" badge.
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});
  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> with DraftForm {
  static const _steps = 6;
  bool _busy = false;
  Uint8List? _photo; // kept out of the draft: photos are too big for it
  final _papers = <String, PaperFile>{};
  @override
  String get draftKey => 'signup';
  @override
  Json defaults() => {'name': '', 'kind': null, 'company': '', 'area': null, 'gov': null};

  String? get _kind => v['kind'] as String?;
  bool get _factory => _kind == 'factory';

  Future<void> _next({bool sendPapers = true}) async {
    final missing = switch (step) {
      1 => (v['name'] as String).trim().length < 2 ? 'اكتب اسمك' : null,
      2 => _kind == null ? 'اختر من أنت' : null,
      3 =>
        (v['company'] as String).trim().length < 2 ? (_factory ? 'اكتب اسم المصنع' : 'اكتب اسم المحل أو الشركة') : null,
      4 => v['area'] == null ? 'اختر المحافظة والمدينة' : null,
      6 => sendPapers && missingPaper(_papers) != null ? 'أضف ${missingPaper(_papers)} أيضاً' : null,
      _ => null,
    };
    if (missing != null) return showProblem(context, missing);
    if (step < _steps) return go(step + 1);
    setState(() => _busy = true);
    var papersFailed = false;
    final ok = await attempt(context, () async {
      final logo = _photo == null ? null : await savePhoto(_photo!);
      // The papers go first, so the new profile can say they were sent. If they fail, the account is
      // still created and the papers can be sent again from the profile.
      var sent = false;
      if (sendPapers) {
        try {
          await uploadPapers(_papers);
          sent = true;
        } catch (e, st) {
          reportError(e, st, reason: 'papers upload at sign-up');
          papersFailed = true;
        }
      }
      final b = db.batch()
        ..set(db.doc('users/$myUid'), {
          'name': (v['name'] as String).trim(),
          'company': (v['company'] as String).trim(),
          'area': v['area'],
          'gov': v['gov'],
          'kind': _kind,
          'role': kinds[_kind]!.role,
          if (logo != null) 'logo': logo,
          'materials': <String>[],
          'gallery': <String>[],
          'about': '',
          'years': 0,
          'createdAt': FieldValue.serverTimestamp(),
        })
        ..set(db.doc('users/$myUid/private/contact'), {'phone': Me.phone});
      if (sent) b.set(moderationOf(myUid), papersSent(), SetOptions(merge: true));
      await b.commit();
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

  Widget _text(String key, String hint) => TextFormField(
        key: ValueKey('$key$restored'),
        initialValue: v[key] as String,
        autofocus: true,
        style: tt(context).titleMedium,
        decoration: InputDecoration(hintText: hint),
        onChanged: (t) => set(key, t),
        onFieldSubmitted: (_) => _next(),
      );

  @override
  Widget build(BuildContext context) {
    final last = step == _steps, anyPaper = _papers.isNotEmpty;
    return StepFlow(
      title: 'حساب جديد',
      step: step,
      total: _steps,
      busy: _busy,
      banner: restoredBanner,
      // The optional steps can always be skipped; the last one sends the papers only if some were added.
      nextLabel: switch (step) {
        5 => _photo == null ? 'تخطَّ هذه الخطوة' : 'التالي',
        _steps => anyPaper ? 'أرسل الأوراق وابدأ' : 'ابدأ دون توثيق',
        _ => 'التالي',
      },
      onNext: () => _next(sendPapers: anyPaper),
      extra: last && anyPaper
          ? TextButton(onPressed: _busy ? null : () => _next(sendPapers: false), child: const Text('ابدأ دون توثيق'))
          : null,
      onBack: step == 1 ? () => FirebaseAuth.instance.signOut() : back,
      child: switch (step) {
        1 => Column(children: [const Ask('ما اسمك؟'), _text('name', 'مثال: محمود عبد الله')]),
        2 => Column(children: [
            const Ask('من أنت؟', hint: 'يمكنك الشراء والبيع في أي وقت، وتغيير هذا لاحقاً من حسابك'),
            Options<String>(
              items: [for (final k in kinds.entries) Opt(k.key, k.value.label, sub: k.value.sub, icon: k.value.icon)],
              selected: _kind,
              onSelect: (k) => set('kind', k),
            ),
          ]),
        3 => Column(children: [
            Ask(_factory ? 'ما اسم المصنع؟' : 'ما اسم المحل أو الشركة؟',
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
            Ask(_factory ? 'أين المصنع؟' : 'أين المخزن أو المحل؟', hint: 'يساعدنا على أن نعرض لك الأقرب إليك'),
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
              onPressed: () async {
                final b = await pickAvatar(context);
                if (b != null) setState(() => _photo = b);
              },
              icon: const Icon(Symbols.add_a_photo_rounded),
              label: Text(_photo == null ? 'التقط صورة أو اختر من الصور' : 'غيّر الصورة'),
            ),
            if (_photo != null)
              TextButton(onPressed: () => setState(() => _photo = null), child: const Text('احذف الصورة')),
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

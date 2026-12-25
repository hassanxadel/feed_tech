// The dashboard's sign-in, its forced password change and signing out. Apart from the frame (shell.dart), whose code
// runs only in a browser, so the forms' keyboard is tested (test/widget/keyboard_test.dart).

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/admin/data.dart';
import 'package:feedtech/admin/stats.dart';
import 'package:feedtech/admin/ui.dart';
import 'package:feedtech/core/widgets/app_logo.dart';
import 'package:feedtech/core/widgets/keyboard.dart';

/// Why the last session ended, shown on the sign-in page.
final staffNotice = ValueNotifier<String?>(null);

Future<void> signOutStaff([String? why]) async {
  staffNotice.value = why;
  Staff.current = null;
  Snapshot.forget();
  await FirebaseAuth.instance.signOut();
}

/// Centres a form card on the white page (sign-in and password pages).
class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.surface,
        body: Center(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Box(
                padding: const EdgeInsets.all(28),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
              ),
            ),
          ),
        ),
      );
}

class StaffSignIn extends StatefulWidget {
  const StaffSignIn({super.key});
  @override
  State<StaffSignIn> createState() => _SignInState();
}

class _SignInState extends State<StaffSignIn> {
  final _email = TextEditingController(), _password = TextEditingController();
  bool _busy = false, _show = false;
  String? _error;

  Future<void> _submit() async {
    if (_busy) return;
    final email = _email.text.trim();
    if (!email.contains('@') || _password.text.isEmpty) {
      return setState(() => _error = 'اكتب البريد الإلكتروني وكلمة المرور');
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    staffNotice.value = null;
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: _password.text);
      TextInput.finishAutofillContext();
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        setState(() => _error = switch (e.code) {
              'invalid-credential' ||
              'wrong-password' ||
              'user-not-found' ||
              'invalid-email' =>
                'البريد الإلكتروني أو كلمة المرور غير صحيحة.',
              'user-disabled' => 'تم إيقاف هذا الحساب. تواصل مع صاحب التطبيق.',
              'too-many-requests' => 'محاولات خاطئة كثيرة. انتظر بضع دقائق ثم حاول مرة أخرى.',
              'network-request-failed' => 'لا يوجد اتصال بالإنترنت.',
              _ => 'تعذّر تسجيل الدخول (${e.code}). حاول مرة أخرى.',
            });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _Card(children: [
        const Center(child: AppLogo(size: 64)),
        const SizedBox(height: 12),
        Text('لوحة تحكم فيد تك', style: tt(context).headlineSmall, textAlign: TextAlign.center),
        Text('للإدارة فقط', style: tt(context).bodySmall, textAlign: TextAlign.center),
        const SizedBox(height: 20),
        ValueListenableBuilder(
          valueListenable: staffNotice,
          builder: (context, n, _) => n == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: _Note(n, icon: Symbols.info_rounded),
                ),
        ),
        AutofillGroup(
          child: Column(children: [
            TextField(
              controller: _email,
              scrollPadding: keepBelow(context, 210),
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              autofillHints: const [AutofillHints.email, AutofillHints.username],
              decoration: const InputDecoration(labelText: 'البريد الإلكتروني', prefixIcon: Icon(Symbols.mail_rounded)),
              textInputAction: TextInputAction.next,
              onEditingComplete: nextField,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              scrollPadding: keepBelow(context, 140),
              obscureText: !_show,
              textInputAction: TextInputAction.done,
              textDirection: TextDirection.ltr,
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(
                labelText: 'كلمة المرور',
                prefixIcon: const Icon(Symbols.lock_rounded),
                suffixIcon: IconButton(
                  tooltip: _show ? 'إخفاء كلمة المرور' : 'إظهار كلمة المرور',
                  onPressed: () => setState(() => _show = !_show),
                  icon: Icon(_show ? Symbols.visibility_off_rounded : Symbols.visibility_rounded),
                ),
              ),
              onSubmitted: (_) => _submit(),
            ),
          ]),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: tt(context).labelMedium?.copyWith(color: C.red)),
        ],
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
              : const Text('تسجيل الدخول'),
        ),
        const SizedBox(height: 14),
        Text('نسيت كلمة المرور؟ اطلب من صاحب التطبيق كلمة مرور مؤقتة جديدة.',
            style: tt(context).bodySmall, textAlign: TextAlign.center),
      ]);
}

class _Note extends StatelessWidget {
  const _Note(this.text, {required this.icon});
  final String text;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: C.goldBg, borderRadius: BorderRadius.circular(10)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: C.goldInk, size: 20, fill: 1),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: tt(context).bodyMedium?.copyWith(color: C.goldInk))),
        ]),
      );
}

/// Choosing a new password: forced after a temporary one (first sign-in, or after a reset), or by choice.
class PasswordPage extends StatefulWidget {
  const PasswordPage({super.key, required this.forced, required this.onDone});
  final bool forced;
  final VoidCallback onDone;
  @override
  State<PasswordPage> createState() => _PasswordPageState();
}

class _PasswordPageState extends State<PasswordPage> {
  final _current = TextEditingController(), _new = TextEditingController(), _again = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    if (_busy) return;
    final u = FirebaseAuth.instance.currentUser!;
    final problem = passwordProblem(_new.text, email: u.email ?? '', current: _current.text);
    if (_current.text.isEmpty) return setState(() => _error = 'اكتب كلمة المرور الحالية');
    if (problem != null) return setState(() => _error = problem);
    if (_new.text != _again.text) return setState(() => _error = 'كلمتا المرور الجديدتان غير متطابقتين');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await u.reauthenticateWithCredential(EmailAuthProvider.credential(email: u.email!, password: _current.text));
      await u.updatePassword(_new.text);
      await db
          .doc('admins/${u.uid}')
          .update({'mustChangePassword': false, 'passwordChangedAt': FieldValue.serverTimestamp()});
      if (!mounted) return;
      toast(context, 'تم تغيير كلمة المرور');
      widget.onDone();
    } on FirebaseAuthException catch (e) {
      setState(() => _error = switch (e.code) {
            'invalid-credential' || 'wrong-password' => 'كلمة المرور الحالية غير صحيحة.',
            'too-many-requests' => 'محاولات خاطئة كثيرة. انتظر بضع دقائق ثم حاول مرة أخرى.',
            'weak-password' || 'password-does-not-meet-requirements' => 'كلمة المرور ضعيفة. اختر كلمة أطول.',
            _ => 'تعذّر تغيير كلمة المرور (${e.code}).',
          });
    } catch (e) {
      debugPrint('password: $e');
      setState(() => _error = 'تعذّر الحفظ. تأكد من الاتصال ثم حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(TextEditingController c, String label, List<String> hints, {required double below, bool last = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          scrollPadding: keepBelow(context, below),
          obscureText: true,
          textDirection: TextDirection.ltr,
          autofillHints: hints,
          decoration: InputDecoration(labelText: label),
          textInputAction: last ? TextInputAction.done : TextInputAction.next,
          onEditingComplete: last ? null : nextField,
          onSubmitted: last ? (_) => _save() : null,
        ),
      );

  @override
  Widget build(BuildContext context) => _Card(children: [
        const Icon(Symbols.password_rounded, size: 44, color: C.green),
        const SizedBox(height: 8),
        Text(widget.forced ? 'اختر كلمة مرور خاصة بك' : 'تغيير كلمة المرور',
            style: tt(context).headlineSmall, textAlign: TextAlign.center),
        if (widget.forced)
          Text('دخلت بكلمة مرور مؤقتة. اختر كلمة مرور جديدة لا يعرفها أحد غيرك.',
              style: tt(context).bodySmall, textAlign: TextAlign.center),
        const SizedBox(height: 16),
        Text('12 حرفاً على الأقل، وفيها حرف إنجليزي ورقم ورمز مثل ! أو @.', style: tt(context).bodySmall),
        const SizedBox(height: 12),
        AutofillGroup(
          child: Column(children: [
            _field(_current, widget.forced ? 'كلمة المرور المؤقتة' : 'كلمة المرور الحالية',
                const [AutofillHints.password], below: 255),
            _field(_new, 'كلمة المرور الجديدة', const [AutofillHints.newPassword], below: 220),
            _field(_again, 'أعد كتابة كلمة المرور الجديدة', const [AutofillHints.newPassword], below: 150, last: true),
          ]),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: tt(context).labelMedium?.copyWith(color: C.red)),
        ],
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'جارٍ الحفظ…' : 'حفظ كلمة المرور')),
        const SizedBox(height: 8),
        widget.forced
            ? TextButton(onPressed: () => signOutStaff(), child: const Text('تسجيل الخروج'))
            : TextButton(onPressed: () => Navigator.pop(context), child: const Text('رجوع')),
      ]);
}

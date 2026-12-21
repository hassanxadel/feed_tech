// The dashboard's frame: sign-in (staff accounts only), the forced password change, the sidebar and
// top bar, the automatic sign-out after 30 minutes without activity (not in the app installed on a staff phone,
// which waits for sign-up code requests), and the alert for each new request (lib/admin/alerts.dart).

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/admin/alerts.dart';
import 'package:feedtech/admin/data.dart';
import 'package:feedtech/admin/pages/accounts.dart';
import 'package:feedtech/admin/pages/otp_requests.dart';
import 'package:feedtech/admin/pages/activity.dart';
import 'package:feedtech/admin/pages/overview.dart';
import 'package:feedtech/admin/pages/reports.dart';
import 'package:feedtech/admin/pages/settings.dart';
import 'package:feedtech/admin/pages/staff.dart';
import 'package:feedtech/admin/pages/subscribers.dart';
import 'package:feedtech/admin/pages/users.dart';
import 'package:feedtech/admin/pages/verification.dart';
import 'package:feedtech/admin/stats.dart';
import 'package:feedtech/admin/ui.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/core/widgets/app_logo.dart';

class AdminApp extends StatelessWidget {
  const AdminApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'لوحة تحكم فيد تك',
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: adminTheme(),
        home: const _Gate(),
      );
}

/// Why the last session ended, shown on the sign-in page.
final _notice = ValueNotifier<String?>(null);

Future<void> signOutStaff([String? why]) async {
  _notice.value = why;
  Staff.current = null;
  Snapshot.forget();
  await FirebaseAuth.instance.signOut();
}

// ── Who may enter ───────────────────────────────────────────────────────────

class _Gate extends StatefulWidget {
  const _Gate();
  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  StreamSubscription<User?>? _sub;
  bool _loading = true;
  Staff? _staff;

  @override
  void initState() {
    super.initState();
    _sub = FirebaseAuth.instance.authStateChanges().listen(_check);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _check(User? u) async {
    if (u == null) {
      setState(() {
        _staff = null;
        _loading = false;
      });
      return;
    }
    setState(() => _loading = true);
    Staff? s;
    try {
      s = await Staff.load(u);
    } catch (e) {
      debugPrint('staff check: $e');
      return signOutStaff('تعذّر التحقق من الحساب. تأكد من الاتصال ثم سجّل الدخول مرة أخرى.');
    }
    if (s == null) return signOutStaff('هذا الحساب ليست له صلاحية الدخول إلى لوحة التحكم.');
    Staff.current = s;
    _notice.value = null;
    if (mounted) {
      setState(() {
        _staff = s;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: LoadingBox(text: 'جارٍ التحقق من الحساب…'));
    final s = _staff;
    if (s == null) return const _SignIn();
    if (s.mustChangePassword) {
      return PasswordPage(forced: true, onDone: () => _check(FirebaseAuth.instance.currentUser));
    }
    return const _Shell();
  }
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

class _SignIn extends StatefulWidget {
  const _SignIn();
  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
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
    _notice.value = null;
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
          valueListenable: _notice,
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
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              autofillHints: const [AutofillHints.email, AutofillHints.username],
              decoration: const InputDecoration(labelText: 'البريد الإلكتروني', prefixIcon: Icon(Symbols.mail_rounded)),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: !_show,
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

  Widget _field(TextEditingController c, String label, List<String> hints) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          obscureText: true,
          textDirection: TextDirection.ltr,
          autofillHints: hints,
          decoration: InputDecoration(labelText: label),
          onSubmitted: (_) => _save(),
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
        AutofillGroup(
          child: Column(children: [
            _field(_current, widget.forced ? 'كلمة المرور المؤقتة' : 'كلمة المرور الحالية',
                const [AutofillHints.password]),
            _field(_new, 'كلمة المرور الجديدة', const [AutofillHints.newPassword]),
            _field(_again, 'أعد كتابة كلمة المرور الجديدة', const [AutofillHints.newPassword]),
          ]),
        ),
        Text('12 حرفاً على الأقل، وفيها حرف إنجليزي ورقم ورمز مثل ! أو @.', style: tt(context).bodySmall),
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

// ── The frame ───────────────────────────────────────────────────────────────

enum Section {
  overview('نظرة عامة', Symbols.dashboard_rounded),
  otp('طلبات التفعيل', Symbols.sms_rounded),
  subscribers('المشتركون', Symbols.workspace_premium_rounded),
  activation('تفعيل الحسابات', Symbols.how_to_reg_rounded),
  verification('طلبات التوثيق', Symbols.verified_user_rounded),
  users('الحسابات', Symbols.group_rounded),
  reports('البلاغات', Symbols.flag_rounded),
  activity('سجل النشاط', Symbols.history_rounded, ownerOnly: true),
  staff('المشرفون', Symbols.admin_panel_settings_rounded, ownerOnly: true),
  settings('الإعدادات', Symbols.settings_rounded, ownerOnly: true);

  const Section(this.label, this.icon, {this.ownerOnly = false});
  final String label;
  final IconData icon;
  final bool ownerOnly;

  /// Whether this build and this staff member have it.
  bool get shown =>
      (!ownerOnly || Staff.me.isOwner) &&
      switch (this) {
        subscribers => FeatureFlags.subscriptions,
        verification => FeatureFlags.papers,
        otp => !AppEnv.usesBackend, // with the backend, codes go out by themselves
        _ => true,
      };
}

/// Opens a sidebar section from inside a page (for example the "waiting" card → the queue).
void Function(Section)? goTo;

class _Shell extends StatefulWidget {
  const _Shell();
  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  Section _at = Section.overview;
  final _navs = {for (final s in Section.values) s: GlobalKey<NavigatorState>()};
  int _waiting = 0, _pending = 0, _codes = 0;
  StreamSubscription<QuerySnapshot<Json>>? _waitingSub, _pendingSub;
  StreamSubscription<List<OtpReq>>? _codesSub;
  StreamSubscription<String>? _opens;
  Set<String>? _seen; // requests already listed, so only new ones ring
  var _lastActive = DateTime.now();
  Timer? _idle;
  StreamSubscription<Doc>? _me;
  final _switch = watchAppNotifies().listen((on) => FeatureFlags.appNotifies = on);

  @override
  void initState() {
    super.initState();
    goTo = _go;
    if (Section.verification.shown) {
      _waitingSub = db
          .collection('verification')
          .where('status', isEqualTo: 'pending')
          .snapshots()
          .listen((q) => setState(() => _waiting = q.size), onError: (Object e) => debugPrint('queue badge: $e'));
    }
    // New sign-ups waiting for activation (the badge), and accounts past their end marked expired.
    _pendingSub = db
        .collection('accounts')
        .where('accountStatus', isEqualTo: 'pending')
        .snapshots()
        .listen((q) => setState(() => _pending = q.size), onError: (Object e) => debugPrint('activation badge: $e'));
    if (Section.otp.shown) {
      _codesSub = watchOtpRequests().listen(_codeRequests, onError: (Object e) => debugPrint('code requests: $e'));
      _opens = requestsFromNotifications().listen(_openRequest);
      final start = takeStartRequest();
      if (start != null) WidgetsBinding.instance.addPostFrameCallback((_) => _openRequest(start));
    }
    sweepExpired().ignore();
    HardwareKeyboard.instance.addHandler(_key);
    _idle = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!installedApp && DateTime.now().difference(_lastActive) > idleLimit) {
        signOutStaff('تم تسجيل خروجك تلقائياً بعد ${idleLimit.inMinutes} دقيقة دون نشاط.');
      }
    });
    // A disabled account is signed out at once, not when its token expires.
    _me = db.doc('admins/${Staff.me.uid}').snapshots().listen(
      (d) {
        if (!d.exists || d.data()?['disabled'] == true) signOutStaff('تم إيقاف هذا الحساب.');
      },
      onError: (Object e) => signOutStaff('انتهت صلاحية الدخول. سجّل الدخول مرة أخرى.'),
    );
  }

  @override
  void dispose() {
    goTo = null;
    HardwareKeyboard.instance.removeHandler(_key);
    _idle?.cancel();
    _me?.cancel();
    _waitingSub?.cancel();
    _pendingSub?.cancel();
    _codesSub?.cancel();
    _opens?.cancel();
    _switch.cancel();
    super.dispose();
  }

  bool _key(KeyEvent e) {
    _lastActive = DateTime.now();
    return false;
  }

  void _active([Object? _]) => _lastActive = DateTime.now();

  /// The badge, and for each new request a sound, a message here and, when this tab is not in view, a notification.
  void _codeRequests(List<OtpReq> list) {
    setState(() => _codes = list.where((r) => r.waiting).length);
    final fresh = _seen == null ? const <OtpReq>[] : [for (final r in list) if (!_seen!.contains(r.id) && r.waiting) r];
    _seen = {...?_seen, for (final r in list) r.id};
    if (fresh.isEmpty) return;
    beep();
    final r = fresh.first, text = 'طلب تفعيل جديد: ${localPhone(r.phone)}';
    notifyRequest(r.id, 'طلب تفعيل جديد', '${localPhone(r.phone)} · ${dmyHm(r.createdAt ?? DateTime.now())}');
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        backgroundColor: C.green,
        behavior: SnackBarBehavior.floating,
        width: 520,
        duration: const Duration(seconds: 20),
        content: Row(children: [
          const Icon(Symbols.sms_rounded, color: Colors.white, fill: 1),
          const SizedBox(width: 10),
          Expanded(child: Text(fresh.length > 1 ? '$text (+${fresh.length - 1})' : text)),
        ]),
        action: SnackBarAction(label: 'افتح', textColor: Colors.white, onPressed: () => _openRequest(r.id)),
      ));
  }

  /// A request's page, from a tapped notification or the message above.
  void _openRequest(String id) {
    _go(Section.otp);
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => _navs[Section.otp]!.currentState?.push(MaterialPageRoute(builder: (_) => OtpRequestPage(id: id))));
  }

  void _go(Section s) {
    if (!s.shown) return;
    if (s == _at) {
      _navs[s]!.currentState?.popUntil((r) => r.isFirst);
    } else {
      setState(() => _at = s);
    }
  }

  Widget _page(Section s) => switch (s) {
        Section.overview => const OverviewPage(),
        Section.otp => const OtpRequestsPage(),
        Section.subscribers => const SubscribersPage(),
        Section.activation => const AccountsPage(),
        Section.verification => const QueuePage(),
        Section.users => const UsersPage(),
        Section.reports => const ReportsPage(),
        Section.activity => const ActivityPage(),
        Section.staff => const StaffPage(),
        Section.settings => const SettingsPage(),
      };

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: _active,
        onPointerHover: _active,
        onPointerSignal: _active,
        child: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth >= 900;
          return Scaffold(
            backgroundColor: C.surface,
            drawer: wide
                ? null
                : Drawer(
                    width: 280,
                    backgroundColor: Colors.white,
                    child: _Sidebar(
                        at: _at,
                        waiting: _waiting,
                        pending: _pending,
                        codes: _codes,
                        onPick: (s) {
                          Navigator.pop(context);
                          _go(s);
                        }),
                  ),
            body: Row(children: [
              if (wide)
                SizedBox(
                    width: 264,
                    child: _Sidebar(at: _at, waiting: _waiting, pending: _pending, codes: _codes, onPick: _go)),
              if (wide) const VerticalDivider(width: 1, color: C.line),
              Expanded(
                child: Column(children: [
                  _TopBar(wide: wide),
                  Expanded(
                    child: Navigator(
                      key: _navs[_at],
                      onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => _page(_at)),
                    ),
                  ),
                ]),
              ),
            ]),
          );
        }),
      );
}

class _Sidebar extends StatelessWidget {
  const _Sidebar(
      {required this.at, required this.waiting, required this.pending, required this.codes, required this.onPick});
  final Section at;
  final int waiting, pending, codes;
  final ValueChanged<Section> onPick;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        child: SafeArea(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
              child: Row(children: [
                const AppLogo(size: 40),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('فيد تك', style: tt(context).titleMedium),
                    Text('لوحة التحكم', style: tt(context).bodySmall),
                  ]),
                ),
              ]),
            ),
            Expanded(
              child: ListView(padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                for (final s in Section.values)
                  if (s.shown)
                    _NavItem(
                      section: s,
                      selected: s == at,
                      onTap: () => onPick(s),
                      badge: switch (s) {
                        Section.otp when codes > 0 => _Badge(codes),
                        Section.verification when waiting > 0 => _Badge(waiting),
                        Section.activation when pending > 0 => _Badge(pending),
                        _ => null,
                      },
                    ),
              ]),
            ),
          ]),
        ),
      );
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.section, required this.selected, required this.onTap, this.badge});
  final Section section;
  final bool selected;
  final VoidCallback onTap;
  final Widget? badge;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Material(
          color: selected ? C.greenBg : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(children: [
                Icon(section.icon, color: selected ? C.green : C.muted, fill: selected ? 1 : 0),
                const SizedBox(width: 12),
                Expanded(
                  child:
                      Text(section.label, style: tt(context).labelLarge?.copyWith(color: selected ? C.green : C.ink)),
                ),
                if (badge != null) badge!,
              ]),
            ),
          ),
        ),
      );
}

class _Badge extends StatelessWidget {
  const _Badge(this.n);
  final int n;
  @override
  Widget build(BuildContext context) => Semantics(
        label: '$n بانتظار المراجعة',
        child: Container(
          constraints: const BoxConstraints(minWidth: 26),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
          decoration: BoxDecoration(color: C.gold, borderRadius: BorderRadius.circular(20)),
          child: Text(n > 99 ? '99+' : '$n', textAlign: TextAlign.center, style: tt(context).labelSmall),
        ),
      );
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.wide});
  final bool wide;
  @override
  Widget build(BuildContext context) {
    final me = Staff.me;
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: C.line))),
      child: Row(children: [
        if (!wide)
          IconButton(
            tooltip: 'القائمة',
            onPressed: () => Scaffold.of(context).openDrawer(),
            icon: const Icon(Symbols.menu_rounded),
          ),
        const Spacer(),
        ValueListenableBuilder(
          valueListenable: dataVersion,
          builder: (context, _, __) => Tooltip(
            message: 'قراءة الأرقام من جديد',
            child: TextButton.icon(
              onPressed: refreshData,
              icon: const Icon(Symbols.refresh_rounded, size: 20),
              label: Text(wide ? 'تحديث البيانات' : 'تحديث'),
            ),
          ),
        ),
        const SizedBox(width: 8),
        const SizedBox(height: 28, child: VerticalDivider(color: C.line)),
        const SizedBox(width: 8),
        CircleAvatar(
          radius: 17,
          backgroundColor: C.greenBg,
          child: Text(me.name.isEmpty ? '؟' : me.name.characters.first,
              style: tt(context).labelLarge?.copyWith(color: C.green)),
        ),
        const SizedBox(width: 10),
        if (wide)
          Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(me.name, style: tt(context).labelLarge),
            Text(me.roleLabel, style: tt(context).bodySmall),
          ]),
        PopupMenuButton<int>(
          tooltip: 'الحساب',
          icon: const Icon(Symbols.expand_more_rounded),
          onSelected: (v) => v == 0
              ? Navigator.of(context, rootNavigator: true)
                  .push(MaterialPageRoute(builder: (c) => PasswordPage(forced: false, onDone: () => Navigator.pop(c))))
              : signOutStaff(),
          itemBuilder: (_) => [
            PopupMenuItem(enabled: false, child: Text(me.email, textDirection: TextDirection.ltr)),
            const PopupMenuItem(value: 0, child: Text('تغيير كلمة المرور')),
            const PopupMenuItem(value: 1, child: Text('تسجيل الخروج')),
          ],
        ),
        TextButton.icon(
          onPressed: () => signOutStaff(),
          icon: const Icon(Symbols.logout_rounded, size: 20, color: C.red),
          label: Text('خروج', style: tt(context).labelMedium?.copyWith(color: C.red)),
        ),
      ]),
    );
  }
}

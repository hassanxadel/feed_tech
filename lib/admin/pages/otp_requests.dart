// طلبات التفعيل: sign-up codes sent by hand (docs/MANUAL_OTP.md). Every request from the app waits here, newest
// first, live. Staff make its code, send it on WhatsApp from FeedTech's WhatsApp Business, and mark it sent, which
// the person sees in the app at once. The request page (also where a phone notification leads) gets the code as
// soon as it opens, so one tap on its button opens WhatsApp. Codes are made here or by the Apps Script
// (tool/apps-script/otp-mailer.gs), never in the app.
//
// Why the button is a real link (url_launcher's Link, an <a href> on the web): phones and installed web apps open
// another app only from inside the tap itself. Opening it after waiting for Firestore is blocked without a word.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/link.dart';

import 'package:feedtech/admin/alerts.dart';
import 'package:feedtech/admin/data.dart';
import 'package:feedtech/admin/ui.dart';
import 'package:feedtech/core/utils/phone.dart';

Widget otpTag(OtpReq r) {
  final name = otpStatusNames[r.shown] ?? r.shown;
  return switch (r.shown) {
    'pending' => Tag.gold(name, icon: Symbols.fiber_new_rounded),
    'emailed' || 'coded' => Tag.gold(name, icon: Symbols.pin_rounded),
    'sent' => Tag(name, icon: Symbols.send_rounded),
    'verified' => Tag(name, icon: Symbols.check_circle_rounded),
    _ => Tag.grey(name),
  };
}

class OtpRequestsPage extends StatefulWidget {
  const OtpRequestsPage({super.key});
  @override
  State<OtpRequestsPage> createState() => _OtpRequestsPageState();
}

class _OtpRequestsPageState extends State<OtpRequestsPage> {
  late var _requests = watchOtpRequests();

  Future<void> _refresh() {
    final (requests, first) = watched(watchOtpRequests());
    setState(() => _requests = requests);
    return first;
  }
  bool _history = false;

  Future<void> _cleanUp() async {
    if (!await confirmDialog(context,
        title: 'تنظيف الطلبات القديمة؟',
        text: 'تُحذف الطلبات التي انتهت (تم التفعيل، أو طلب أحدث، أو انتهى الكود) ومرّ عليها يوم، مع أكوادها. '
            'لا يتأثر أي حساب.',
        yes: 'تنظيف')) {
      return;
    }
    var n = 0;
    if (!mounted || !await act(context, () async => n = await cleanUpOtp(), done: 'تم التنظيف')) return;
    if (mounted) toast(context, n == 0 ? 'لا توجد طلبات قديمة' : 'حُذف $n طلب قديم');
  }

  @override
  Widget build(BuildContext context) => AdminPage(
        title: 'طلبات التفعيل',
        onRefresh: _refresh,
        subtitle: 'أكواد التسجيل: ولّد الكود وأرسله على واتساب من رقم فيد تك',
        actions: [
          OutlinedButton.icon(
              onPressed: _cleanUp, icon: const Icon(Symbols.cleaning_services_rounded), label: const Text('تنظيف')),
        ],
        children: [
          const PushCard(),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('بانتظار الكود'), icon: Icon(Symbols.hourglass_top_rounded)),
              ButtonSegment(value: true, label: Text('السجل'), icon: Icon(Symbols.history_rounded)),
            ],
            selected: {_history},
            onSelectionChanged: (s) => setState(() => _history = s.first),
          ),
          StreamBuilder<List<OtpReq>>(
            stream: _requests,
            builder: (context, s) {
              if (s.hasError) return const Box(child: ErrorBox());
              if (!s.hasData) return const Box(child: LoadingBox());
              final list = [for (final r in s.data!) if (r.open != _history) r];
              if (list.isEmpty) {
                return Box(
                    child: EmptyBox(
                        icon: _history ? Symbols.history_rounded : Symbols.task_alt_rounded,
                        title: _history ? 'لا يوجد سجل بعد' : 'لا توجد طلبات تنتظر',
                        text: _history ? null : 'كل طلب جديد يظهر هنا فوراً مع صوت وتنبيه.'));
              }
              return Box(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(children: [
                  for (final (i, r) in list.indexed) ...[
                    if (i > 0) const Divider(height: 1, color: C.line),
                    _Row(r),
                  ],
                ]),
              );
            },
          ),
        ],
      );
}

class _Row extends StatelessWidget {
  const _Row(this.r);
  final OtpReq r;
  void _open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => OtpRequestPage(id: r.id)));
  @override
  Widget build(BuildContext context) => InkWell(
        key: ValueKey('otp-${r.id}'),
        onTap: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              SizedBox(
                width: 170,
                child: Text(localPhone(r.phone), textDirection: TextDirection.ltr, style: tt(context).titleMedium),
              ),
              SizedBox(width: 170, child: Text('${dmyHm(r.createdAt)}\n${sinceText(r.createdAt)}', style: tt(context).bodySmall)),
              otpTag(r),
              if (r.open) ...[
                // Sending is on the request's page, where the code is ready before the tap (see the top of the file).
                TextButton.icon(
                    onPressed: () => _open(context),
                    icon: const FaIcon(FontAwesomeIcons.whatsapp, size: 18, color: C.green),
                    label: const Text('أرسل الكود')),
                IconButton(
                    tooltip: 'اتبعت',
                    onPressed: r.status == 'sent'
                        ? null
                        : () => act(context, () => markOtpSent(r.id), done: 'تم تعليم الطلب "اتبعت"'),
                    icon: const Icon(Symbols.done_all_rounded)),
              ],
            ],
          ),
        ),
      );
}

/// One request: the number, its code (got as soon as the page opens, and again if it runs out while the page is
/// open), and one big button that opens WhatsApp with the message from inside the tap. If a phone still refuses:
/// copying, and the same link as plain text.
class OtpRequestPage extends StatefulWidget {
  const OtpRequestPage({super.key, required this.id});
  final String id;
  @override
  State<OtpRequestPage> createState() => _OtpRequestPageState();
}

class _OtpRequestPageState extends State<OtpRequestPage> {
  late final StreamSubscription<OtpReq?> _sub;
  late final Timer _tick;
  OtpReq? _r;
  bool _loaded = false, _failed = false;
  bool _sawOpen = false; // seen waiting here: a code that runs out while the page is open is made again
  ({String code, DateTime ends})? _code;
  bool _making = false;
  DateTime? _retryAt; // after a failed try to get the code
  int _taps = 0; // the messages belong to the latest tap only

  @override
  void initState() {
    super.initState();
    _sub = watchOtpRequest(widget.id).listen((r) {
      _r = r;
      _loaded = true;
      if (r != null && r.open) _sawOpen = true;
      _getCode();
      if (mounted) setState(() {});
    }, onError: (Object e) {
      debugPrint('otp request: $e');
      if (mounted) setState(() => _failed = true);
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      _getCode(); // one that just ran out
      setState(() {}); // the countdown
    });
  }

  @override
  void dispose() {
    _tick.cancel();
    _sub.cancel();
    super.dispose();
  }

  /// The code before any tap: the one still good, or a new one (codeFor: one transaction, never two codes).
  void _getCode() {
    final r = _r;
    if (r == null || _making || !needsCode(r, _code?.ends, renew: _sawOpen)) return;
    if (_retryAt != null && DateTime.now().isBefore(_retryAt!)) return;
    _making = true;
    codeFor(r).then<void>((c) {
      _code = c;
      _retryAt = null;
    }, onError: (Object e) {
      debugPrint('otp code: $e');
      _retryAt = DateTime.now().add(const Duration(seconds: 10));
    }).whenComplete(() {
      _making = false;
      if (mounted) setState(() {});
    });
  }

  bool get _live => _r != null && otpLive(_r!, renew: _sawOpen);

  /// The code held, when it is the request's current one: only then may the button open WhatsApp.
  String? get _ready => _live && _code != null && !needsCode(_r!, _code!.ends, renew: _sawOpen) ? _code!.code : null;

  /// Copies at once, inside the tap (phones allow the clipboard only there).
  void _copy(String text, String done) => act(context, () => Clipboard.setData(ClipboardData(text: text)), done: done);

  /// After a tap on the link: only the page going out of view shows that WhatsApp opened. Then, and never before,
  /// the request becomes "اتبعت". If it stays in view, the way to do it by hand.
  void _afterOpen(OtpReq r) {
    final tap = ++_taps;
    toast(context, 'جاري فتح واتساب…');
    final hint = Timer(const Duration(seconds: 4), () {
      if (mounted && tap == _taps) toast(context, 'لو واتساب ما اتفتحش، دوس فتح واتساب يدوياً', error: true);
    });
    pageHiddenWithin(const Duration(minutes: 2)).then((opened) async {
      if (!opened) return;
      hint.cancel();
      final saved = markOtpSent(r.id).then((_) => true, onError: (Object e) {
        debugPrint('otp sent: $e');
        return false;
      });
      await pageShown();
      final ok = await saved;
      if (mounted && tap == _taps) {
        toast(context, ok ? 'فُتح واتساب، وتم تعليم الطلب "اتبعت"' : 'فُتح واتساب، لكن لم يُحفظ "اتبعت". دوس اتبعت بعد الإرسال.',
            error: !ok);
      }
    });
  }

  String _left(OtpReq r) {
    final end = r.expiresAt;
    if (end == null) return 'لم يُصنع الكود بعد';
    final left = end.difference(DateTime.now());
    if (left <= Duration.zero) return 'انتهت صلاحية الكود: نجهّز كوداً جديداً';
    return 'ينتهي الكود بعد ${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return AdminPage(
      title: 'طلب تفعيل',
      children: [
        if (_failed)
          const Box(child: ErrorBox())
        else if (!_loaded)
          const Box(child: LoadingBox())
        else if (r == null)
          const Box(child: EmptyBox(icon: Symbols.search_off_rounded, title: 'هذا الطلب لم يعد موجوداً'))
        else
          Box(child: _details(context, r)),
      ],
    );
  }

  Widget _details(BuildContext context, OtpReq r) {
    final code = _ready;
    final link = code == null ? null : otpWhatsApp(r, code);
    Widget linkButton(Widget Function(VoidCallback? onPressed) button) => Link(
          uri: link,
          target: LinkTarget.blank,
          builder: (context, follow) => button(follow == null
              ? null
              : () {
                  follow(); // the browser follows the <a> in this same tap
                  _afterOpen(r);
                }),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(localPhone(r.phone),
          key: const Key('otp-phone'),
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          style: tt(context).headlineMedium),
      const SizedBox(height: 4),
      Text('${dmyHm(r.createdAt)} · ${sinceText(r.createdAt)}', textAlign: TextAlign.center, style: tt(context).bodySmall),
      const SizedBox(height: 10),
      Center(child: otpTag(r)),
      const SizedBox(height: 6),
      Text(_live ? _left(r) : _closed(r),
          key: const Key('otp-left'), textAlign: TextAlign.center, style: tt(context).titleSmall),
      if (_live) ...[
        const SizedBox(height: 16),
        Text(
          code != null
              ? '${code.substring(0, 3)} ${code.substring(3)}'
              : (_retryAt != null ? 'تعذّر تجهيز الكود. نحاول مرة أخرى بعد ثوانٍ…' : 'جاري تجهيز الكود…'),
          key: const Key('otp-code'),
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          style: code != null
              ? tt(context).displaySmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: 4)
              : tt(context).bodyMedium?.copyWith(color: _retryAt != null ? C.red : C.muted),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 60,
          child: linkButton(
            (onPressed) => FilledButton.icon(
              key: const Key('otp-send'),
              onPressed: onPressed,
              icon: const FaIcon(FontAwesomeIcons.whatsapp, color: Colors.white),
              label: Text('افتح واتساب بالكود', style: tt(context).titleMedium?.copyWith(color: Colors.white)),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
              onPressed: code == null ? null : () => _copy(otpMessage(code), 'نُسخت الرسالة'),
              icon: const Icon(Symbols.content_copy_rounded),
              label: const Text('انسخ الرسالة')),
          OutlinedButton.icon(
              onPressed: () => _copy(r.phone, 'نُسخ الرقم'),
              icon: const Icon(Symbols.call_rounded),
              label: const Text('انسخ الرقم')),
          OutlinedButton.icon(
              onPressed: code == null ? null : () => _copy(code, 'نُسخ الكود'),
              icon: const Icon(Symbols.pin_rounded),
              label: const Text('انسخ الكود')),
          TextButton.icon(
              onPressed: r.status != 'sent'
                  ? () => act(context, () => markOtpSent(r.id), done: 'تم تعليم الطلب "اتبعت"')
                  : null,
              icon: const Icon(Symbols.done_all_rounded),
              label: const Text('اتبعت')),
        ]),
        const SizedBox(height: 10),
        // The same link as a plain one, if a phone still refuses the button.
        Center(
          child: linkButton(
            (onPressed) => TextButton(
              key: const Key('otp-manual'),
              onPressed: onPressed,
              child: const Text('فتح واتساب يدوياً', style: TextStyle(decoration: TextDecoration.underline)),
            ),
          ),
        ),
        Text('wa.me/${intlDigits(r.phone)}?text=…',
            key: const Key('otp-link'),
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            style: tt(context).bodySmall?.copyWith(color: C.muted)),
      ],
      const SizedBox(height: 14),
      Text('أرسل الرسالة من واتساب بيزنس على رقم فيد تك فقط، ولهذا الرقم فقط.',
          textAlign: TextAlign.center, style: tt(context).bodySmall),
    ]);
  }

  String _closed(OtpReq r) => switch (r.shown) {
        'verified' => 'أكمل صاحب الرقم التفعيل',
        'replaced' => 'صاحب الرقم طلب كوداً أحدث: استخدم الطلب الأحدث',
        _ => 'انتهى هذا الطلب. يطلب صاحب الرقم كوداً جديداً من التطبيق.',
      };
}

/// "فعّل الإشعارات على الموبايل": a push for each new request on this device, even locked or with the dashboard
/// closed (the Apps Script sends it). Here and not in الإعدادات, which only the owner opens.
class PushCard extends StatefulWidget {
  const PushCard({super.key});
  @override
  State<PushCard> createState() => _PushCardState();
}

class _PushCardState extends State<PushCard> {
  bool _busy = false;

  Future<void> _run(Future<String?> Function() f, String done) async {
    setState(() => _busy = true);
    try {
      final problem = await f();
      if (mounted) toast(context, problem ?? done, error: problem != null);
    } catch (e) {
      debugPrint('push: $e');
      if (mounted) toast(context, 'تعذّر الحفظ. تأكد من الاتصال ثم حاول مرة أخرى.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final on = pushToken != null;
    return Box(
      title: on ? 'الإشعارات مفعّلة على هذا الجهاز' : 'إشعار على موبايلك مع كل طلب',
      subtitle: on
          ? 'يصلك إشعار بصوت مع كل طلب جديد، حتى والموبايل مقفول.'
          : 'على أندرويد: افتح اللوحة في Chrome ← أضفها إلى الشاشة الرئيسية ← افتحها من الأيقونة ← فعّل الإشعارات.',
      actions: [
        on
            ? TextButton(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                          await disablePush();
                          return null;
                        }, 'أوقفنا الإشعارات على هذا الجهاز'),
                child: const Text('أوقفها'))
            : FilledButton.icon(
                key: const Key('push-on'),
                onPressed: _busy ? null : () => _run(enablePush, 'تم تفعيل الإشعارات على هذا الجهاز'),
                icon: const Icon(Symbols.notifications_active_rounded),
                label: const Text('فعّل الإشعارات على الموبايل')),
      ],
      child: const SizedBox.shrink(),
    );
  }
}

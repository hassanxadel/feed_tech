// طلبات التفعيل: sign-up codes sent by hand (docs/MANUAL_OTP.md). Every request from the app waits here, newest
// first, live. Staff make its code, send it on WhatsApp from FeedTech's WhatsApp Business, and mark it sent, which
// the person sees in the app at once. The request page (also where a phone notification leads) does all three
// with one button. Codes are made here or by the Apps Script (tools/apps-script/otp-mailer.gs), never in the app.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/admin/alerts.dart';
import 'package:feedtech/admin/data.dart';
import 'package:feedtech/admin/download.dart';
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

/// The code (made now, or the one still good), then WhatsApp with the message, then "اتبعت".
Future<void> sendOnWhatsApp(BuildContext context, OtpReq r) => act(context, () async {
      final code = await codeFor(r);
      openTab(whatsappWebUri(intlDigits(r.phone)!, otpMessage(code)).toString());
      await markOtpSent(r.id);
    }, done: 'فُتح واتساب بالرسالة، وتم تعليم الطلب "اتبعت"');

Future<void> _copy(BuildContext context, OtpReq r, {required bool message}) => act(context, () async {
      final code = await codeFor(r);
      await Clipboard.setData(ClipboardData(text: message ? otpMessage(code) : code));
    }, done: message ? 'نُسخت الرسالة' : 'نُسخ الكود');

class OtpRequestsPage extends StatefulWidget {
  const OtpRequestsPage({super.key});
  @override
  State<OtpRequestsPage> createState() => _OtpRequestsPageState();
}

class _OtpRequestsPageState extends State<OtpRequestsPage> {
  late final _requests = watchOtpRequests();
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
  @override
  Widget build(BuildContext context) => InkWell(
        key: ValueKey('otp-${r.id}'),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => OtpRequestPage(id: r.id))),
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
                IconButton(
                    tooltip: 'ولّد الكود',
                    onPressed: () => act(context, () async => await codeFor(r), done: 'الكود جاهز'),
                    icon: const Icon(Symbols.pin_rounded)),
                IconButton(
                    tooltip: 'انسخ الرسالة',
                    onPressed: () => _copy(context, r, message: true),
                    icon: const Icon(Symbols.content_copy_rounded)),
                IconButton(
                    tooltip: 'افتح واتساب',
                    onPressed: () => sendOnWhatsApp(context, r),
                    icon: const FaIcon(FontAwesomeIcons.whatsapp, size: 20, color: C.green)),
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

/// One request: phone, time, status and the code's time left, and one big button.
class OtpRequestPage extends StatefulWidget {
  const OtpRequestPage({super.key, required this.id});
  final String id;
  @override
  State<OtpRequestPage> createState() => _OtpRequestPageState();
}

class _OtpRequestPageState extends State<OtpRequestPage> {
  late final _request = watchOtpRequest(widget.id);
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {})); // the countdown
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  String _left(OtpReq r) {
    final end = r.expiresAt;
    if (end == null) return 'لم يُصنع الكود بعد';
    final left = end.difference(DateTime.now());
    if (left <= Duration.zero) return 'انتهت صلاحية الكود';
    return 'ينتهي الكود بعد ${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<OtpReq?>(
        stream: _request,
        builder: (context, s) {
          final r = s.data;
          return AdminPage(
            title: 'طلب تفعيل',
            children: [
              if (s.hasError)
                const Box(child: ErrorBox())
              else if (!s.hasData && s.connectionState != ConnectionState.active)
                const Box(child: LoadingBox())
              else if (r == null)
                const Box(child: EmptyBox(icon: Symbols.search_off_rounded, title: 'هذا الطلب لم يعد موجوداً'))
              else
                Box(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(localPhone(r.phone),
                        key: const Key('otp-phone'),
                        textAlign: TextAlign.center,
                        textDirection: TextDirection.ltr,
                        style: tt(context).headlineMedium),
                    const SizedBox(height: 4),
                    Text('${dmyHm(r.createdAt)} · ${sinceText(r.createdAt)}',
                        textAlign: TextAlign.center, style: tt(context).bodySmall),
                    const SizedBox(height: 10),
                    Center(child: otpTag(r)),
                    const SizedBox(height: 6),
                    Text(r.open ? _left(r) : _closed(r),
                        key: const Key('otp-left'), textAlign: TextAlign.center, style: tt(context).titleSmall),
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 60,
                      child: FilledButton.icon(
                        key: const Key('otp-send'),
                        onPressed: r.open ? () => sendOnWhatsApp(context, r) : null,
                        icon: const FaIcon(FontAwesomeIcons.whatsapp, color: Colors.white),
                        label: Text('ولّد الكود وافتح واتساب', style: tt(context).titleMedium?.copyWith(color: Colors.white)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                      OutlinedButton.icon(
                          onPressed: r.open ? () => _copy(context, r, message: false) : null,
                          icon: const Icon(Symbols.pin_rounded),
                          label: const Text('انسخ الكود')),
                      OutlinedButton.icon(
                          onPressed: r.open ? () => _copy(context, r, message: true) : null,
                          icon: const Icon(Symbols.content_copy_rounded),
                          label: const Text('انسخ الرسالة')),
                      TextButton.icon(
                          onPressed: r.open && r.status != 'sent'
                              ? () => act(context, () => markOtpSent(r.id), done: 'تم تعليم الطلب "اتبعت"')
                              : null,
                          icon: const Icon(Symbols.done_all_rounded),
                          label: const Text('اتبعت')),
                    ]),
                    const SizedBox(height: 14),
                    Text('أرسل الرسالة من واتساب بيزنس على رقم فيد تك فقط، ولهذا الرقم فقط.',
                        textAlign: TextAlign.center, style: tt(context).bodySmall),
                  ]),
                ),
            ],
          );
        },
      );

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

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/domain/market_rules.dart';
import 'package:feedtech/presentation/screens/deals/deals_screens.dart';
import 'package:feedtech/presentation/screens/home/home_screens.dart';
import 'package:feedtech/presentation/screens/market/market_screens.dart';
import 'package:feedtech/presentation/screens/my_orders/my_orders_screen.dart';
import 'package:feedtech/presentation/screens/profile/profile_screens.dart';
import 'package:feedtech/presentation/screens/requests/requests_screens.dart';
import 'package:feedtech/presentation/widgets/feedback.dart';
import 'package:feedtech/presentation/widgets/info_widgets.dart';
import 'package:feedtech/presentation/widgets/ios.dart';
import 'package:feedtech/services/firebase_service.dart';
import 'package:feedtech/services/push_service.dart';
import 'package:feedtech/services/queries.dart';
import 'package:feedtech/shared/constants/app_theme.dart';
import 'package:feedtech/shared/utils/formatters.dart';

const _icons = {
  'request': Symbols.campaign_rounded,
  'offer': Symbols.local_offer_rounded,
  'counter': Symbols.price_change_rounded,
  'accept': Symbols.handshake_rounded,
  'decline': Symbols.block_rounded,
  'cancel': Symbols.cancel_rounded,
  'order': Symbols.receipt_long_rounded,
  'reminder': Symbols.alarm_rounded,
  'verified': Symbols.verified_rounded,
  'papers': Symbols.upload_file_rounded,
  'price-request': Symbols.request_quote_rounded,
  'price-reply': Symbols.price_check_rounded,
  'expiry': Symbols.timer_rounded,
};

/// The screen a notification points to (used for in-app notifications and tapped phone notifications).
Widget? screenFor(String? kind, String target) => switch (kind) {
      'request' when target.isNotEmpty => RequestScreen(id: target),
      'negotiation' when target.isNotEmpty => NegotiationScreen(id: target),
      'order' when target.isNotEmpty => OrderScreen(id: target),
      'myAds' => target.isEmpty ? const MyOrdersScreen(initialTab: 1) : AdScreen(id: target),
      'priceRequest' when target.isNotEmpty => PriceRequestScreen(id: target),
      'profile' => ProfileScreen(uid: myUid),
      _ => null,
    };

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  void _open(BuildContext context, QDoc n) {
    final d = n.data();
    if (d['read'] != true) n.reference.update({'read': true});
    final screen = screenFor(d['kind'] as String?, (d['target'] ?? '') as String);
    if (screen != null) open(context, screen);
  }

  @override
  Widget build(BuildContext context) => IosPage(
        title: 'التنبيهات',
        refreshable: true,
        children: [
          const _PushCard(),
          Live(myNotifications, builder: (context, docs) {
            final unread = docs.where((d) => d.data()['read'] != true).toList();
            // shortcut: loads all of a user's notifications; add paging when lists grow past a few hundred.
            final list = newest(docs, 'at');
            if (list.isEmpty) {
              return const MessageView(
                  icon: Symbols.notifications_rounded, title: 'لا توجد تنبيهات بعد', text: 'سنبلغك هنا بالعروض والطلبات الجديدة');
            }
            return Section(
              inset: 66,
              trailing: unread.isEmpty
                  ? null
                  : TextButton(
                      onPressed: () => attempt(context, () async {
                        final b = db.batch();
                        for (final d in unread) {
                          b.update(d.reference, {'read': true});
                        }
                        await b.commit();
                      }),
                      child: const Text('تحديد الكل كمقروء'),
                    ),
              header: unread.isEmpty ? 'كل التنبيهات' : 'جديد: ${unread.length}',
              children: [
                for (final n in list)
                  IosTile(
                    icon: _icons[(n.data()['type'] as String).replaceFirst(RegExp(r'^order-.*'), 'order')] ??
                        Symbols.notifications_rounded,
                    title: n.data()['text'] as String,
                    subtitle: ago(timeOf(n.data()['at'])),
                    selected: n.data()['read'] != true,
                    badge: n.data()['read'] != true ? 1 : 0,
                    onTap: () => _open(context, n),
                  ),
              ],
            );
          }),
        ],
      );
}

/// Offers to turn on phone notifications until the phone allows them.
class _PushCard extends StatefulWidget {
  const _PushCard();
  @override
  State<_PushCard> createState() => _PushCardState();
}

class _PushCardState extends State<_PushCard> {
  late final Future<bool> _allowed = Push.allowed().catchError((_) => true);
  bool _done = false;
  String? _message;
  bool _busy = false;

  Future<void> _enable() async {
    setState(() => _busy = true);
    String? m;
    try {
      m = await Push.enable();
    } catch (_) {
      m = 'تعذّر تفعيل التنبيهات الآن. حاول مرة أخرى لاحقاً.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = m;
      _done = m == null;
    });
    if (m == null) showDone(context, 'تم تفعيل التنبيهات');
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
        future: _allowed,
        builder: (context, s) {
          if (s.data != false || _done) return const SizedBox();
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Panel(
              color: C.goldBg,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const Icon(Symbols.notifications_active_rounded, color: C.goldInk, fill: 1),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('هل تريد أن تصلك التنبيهات على هاتفك حتى لو كان التطبيق مغلقاً؟', style: tt(context).titleSmall),
                  ),
                ]),
                const SizedBox(height: 10),
                if (_message != null) ...[Text(_message!, style: tt(context).bodyMedium), const SizedBox(height: 10)],
                FilledButton.icon(
                  onPressed: _busy ? null : _enable,
                  icon: const Icon(Symbols.notifications_active_rounded),
                  label: const Text('فعّل التنبيهات'),
                ),
              ]),
            ),
          );
        },
      );
}

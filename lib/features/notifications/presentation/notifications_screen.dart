import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/data/drafts.dart';
import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/dates.dart';
import 'package:feedtech/core/utils/formatters.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/core/widgets/skeleton.dart';
import 'package:feedtech/features/deals/presentation/deals_screens.dart';
import 'package:feedtech/features/deals/presentation/my_orders_screen.dart';
import 'package:feedtech/features/market/presentation/market_screens.dart';
import 'package:feedtech/features/notifications/domain/app_notification.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/profile_screens.dart';
import 'package:feedtech/features/reports/domain/report.dart';
import 'package:feedtech/features/reports/presentation/report_screens.dart';
import 'package:feedtech/features/requests/presentation/requests_screens.dart';

/// Icon per notification type.
IconData notificationIcon(String type) => switch (type) {
      'request' => Symbols.campaign_rounded,
      'offer' => Symbols.local_offer_rounded,
      'counter' => Symbols.price_change_rounded,
      'accept' => Symbols.handshake_rounded,
      'decline' || 'cancel' => Symbols.block_rounded,
      'reminder' || 'expiry' => Symbols.timer_rounded,
      'verified' => Symbols.verified_rounded,
      'papers' => Symbols.upload_file_rounded,
      'revoked' => Symbols.remove_moderator_rounded,
      'price-request' => Symbols.request_quote_rounded,
      'price-reply' => Symbols.price_check_rounded,
      'search' => Symbols.manage_search_rounded,
      'report' => Symbols.table_view_rounded,
      _ when type.startsWith('order') => Symbols.receipt_long_rounded,
      _ => Symbols.notifications_rounded,
    };

/// The screen a notification points to (in-app list, the top banner, and tapped phone notifications).
Widget? screenFor(String? kind, String target) => switch (kind) {
      'request' when target.isNotEmpty => RequestScreen(id: target),
      'negotiation' when target.isNotEmpty => NegotiationScreen(id: target),
      'order' when target.isNotEmpty => OrderScreen(id: target),
      'ad' when target.isNotEmpty => AdScreen(id: target),
      'myAds' => target.isEmpty ? const MyOrdersScreen(initialTab: 1) : AdScreen(id: target),
      'priceRequest' when target.isNotEmpty => PriceRequestScreen(id: target),
      'profile' || 'verification' => ProfileScreen(uid: Me.uid),
      'report' => ExportScreen(period: ReportPeriod.ofMonth(target)),
      _ => null,
    };

/// Opens what a notification is about and marks it read.
void openNotification(BuildContext context, AppNotification n) {
  if (!n.read) deps.notifications.markRead(n.id).ignore();
  final screen = screenFor(n.kind, n.target);
  if (screen != null) open(context, screen);
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) => IosPage(
        title: 'التنبيهات',
        refreshable: true,
        trailing: LabeledIcon(
          icon: Symbols.tune_rounded,
          label: 'الإعدادات',
          onTap: () => open(context, const NotificationSettingsScreen()),
        ),
        children: [
          const _PushCard(),
          Live<List<AppNotification>>(deps.notifications.watchMine(), loading: const SkeletonRows(count: 6),
              builder: (context, list) {
            if (list.isEmpty) {
              return const MessageView(
                  icon: Symbols.notifications_rounded, title: 'لا توجد تنبيهات بعد', text: 'سنبلغك هنا بالعروض والطلبات الجديدة');
            }
            final unread = [for (final n in list) if (!n.read) n.id];
            final today = startOfDay(DateTime.now());
            final groups = [
              ('اليوم', [for (final n in list) if (!n.at.isBefore(today)) n]),
              ('سابقاً', [for (final n in list) if (n.at.isBefore(today)) n]),
            ];
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (unread.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: ActionButton(
                    kind: ButtonKind.outlined,
                    icon: Symbols.done_all_rounded,
                    label: 'تحديد الكل كمقروء (${unread.length})',
                    onPressed: () async => attempt(context, () => deps.notifications.markAllRead(unread)),
                  ),
                ),
              for (final (title, items) in groups)
                if (items.isNotEmpty)
                  Section(header: title, inset: 66, children: [
                    for (final (i, n) in items.indexed)
                      EnterAnimation(key: ValueKey(n.id), index: i, child: _NotificationTile(n)),
                  ]),
            ]);
          }),
        ],
      );
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile(this.n);
  final AppNotification n;
  @override
  Widget build(BuildContext context) => IosTile(
        key: ValueKey('notification-${n.id}'),
        icon: notificationIcon(n.type),
        iconColor: n.read ? C.muted : C.green,
        title: n.title.isEmpty ? n.text : n.title,
        subtitle: n.title.isEmpty ? ago(n.at) : '${n.text}\n${ago(n.at)}',
        selected: !n.read,
        badge: n.read ? 0 : 1,
        onTap: () => openNotification(context, n),
      );
}

/// Phone notifications per kind. In-app notifications always stay in the list.
class NotificationSettingsScreen extends StatelessWidget {
  const NotificationSettingsScreen({super.key});
  @override
  Widget build(BuildContext context) => IosPage(title: 'إعدادات التنبيهات', large: false, children: [
        const _PushCard(always: true),
        Live<Set<String>>(deps.notifications.watchMuted(), loading: const SkeletonRows(count: 7), builder: (context, muted) {
          return Section(
            header: 'ما الذي يصلك على الهاتف؟',
            footer: 'كل التنبيهات تظهر دائماً داخل التطبيق. هذه الاختيارات للهاتف فقط.',
            inset: 66,
            children: [
              for (final MapEntry(key: topic, value: (title, sub)) in pushTopics.entries)
                SwitchTile(
                  icon: _topicIcons[topic] ?? Symbols.notifications_rounded,
                  title: title,
                  subtitle: sub,
                  value: !muted.contains(topic),
                  onChanged: (on) => attempt(context, () => deps.notifications.setMuted(topic, !on)),
                ),
            ],
          );
        }),
      ]);
}

const _topicIcons = {
  'requests': Symbols.campaign_rounded,
  'offers': Symbols.local_offer_rounded,
  'prices': Symbols.request_quote_rounded,
  'orders': Symbols.receipt_long_rounded,
  'ads': Symbols.timer_rounded,
  'searches': Symbols.manage_search_rounded,
  'account': Symbols.verified_user_rounded,
};

/// On the free plan the app shows its own phone notifications, which a browser cannot do.
bool get _phoneOnly => kIsWeb && FeatureFlags.appNotifies;

/// After the first thing a business publishes or asks for: explains why phone notifications help, then
/// lets the phone ask for permission. Asked once per phone; the notifications screen keeps the button.
Future<void> askForNotifications(BuildContext context) async {
  const key = 'push-asked';
  if (_phoneOnly || await Drafts.load(key) != null || await deps.push.allowed()) return;
  await Drafts.save(key, {'at': DateTime.now().millisecondsSinceEpoch});
  final ctx = appNavigator.currentContext;
  if (ctx == null || !ctx.mounted) return;
  final yes = await actionSheet<bool>(
    ctx,
    title: 'هل نرسل لك التنبيهات على الهاتف؟',
    message: 'نخبرك عندما يرد عليك تاجر بسعر أو عرض، أو تصلك طلبية، '
        '${FeatureFlags.appNotifies ? 'حتى وأنت تستخدم تطبيقاً آخر' : 'حتى لو كان التطبيق مغلقاً'}. '
        'سيسألك الهاتف الآن: اضغط "سماح".',
    actions: [
      (true, 'نعم، أرسلوا لي التنبيهات', Symbols.notifications_active_rounded),
      (false, 'ليس الآن', Symbols.schedule_rounded),
    ],
  );
  if (yes != true) return;
  final problem = await deps.push.enable().catchError((Object _) => 'تعذّر تفعيل التنبيهات الآن. حاول مرة أخرى لاحقاً.');
  final c = appNavigator.currentContext;
  if (c == null || !c.mounted) return;
  problem == null ? showDone(c, 'تم تفعيل التنبيهات') : showInfo(c, problem);
}

/// Offers to turn on phone notifications until the phone allows them.
class _PushCard extends StatefulWidget {
  const _PushCard({this.always = false});
  final bool always; // on the settings screen: also says when they are on
  @override
  State<_PushCard> createState() => _PushCardState();
}

class _PushCardState extends State<_PushCard> {
  late final Future<bool> _allowed = deps.push.allowed().catchError((Object _) => true);
  bool _done = false;
  String? _message;

  Future<void> _enable() async {
    String? m;
    try {
      m = await deps.push.enable();
    } catch (_) {
      m = 'تعذّر تفعيل التنبيهات الآن. حاول مرة أخرى لاحقاً.';
    }
    if (!mounted) return;
    setState(() {
      _message = m;
      _done = m == null;
    });
    if (m == null) showDone(context, 'تم تفعيل التنبيهات');
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
        future: _allowed,
        builder: (context, s) {
          if (s.data == null || _phoneOnly) return const SizedBox();
          if (s.data! || _done) {
            return widget.always
                ? const Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: Pill('التنبيهات مفعّلة على هذا الهاتف', icon: Symbols.check_rounded, color: C.green, bg: C.greenBg),
                  )
                : const SizedBox();
          }
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Panel(
              color: C.goldBg,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const Icon(Symbols.notifications_active_rounded, color: C.goldInk, fill: 1),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                        FeatureFlags.appNotifies
                            ? 'هل تريد أن تظهر لك التنبيهات على هاتفك وأنت خارج التطبيق؟'
                            : 'هل تريد أن تصلك التنبيهات على هاتفك حتى لو كان التطبيق مغلقاً؟',
                        style: tt(context).titleSmall),
                  ),
                ]),
                const SizedBox(height: 10),
                if (_message != null) ...[Text(_message!, style: tt(context).bodyMedium), const SizedBox(height: 10)],
                ActionButton(onPressed: _enable, icon: Symbols.notifications_active_rounded, label: 'فعّل التنبيهات'),
              ]),
            ),
          );
        },
      );
}

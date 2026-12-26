import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/data/drafts.dart';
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
import 'package:feedtech/features/notifications/domain/reminders.dart';
import 'package:feedtech/features/profile/domain/completeness.dart';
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
      'profile' => Symbols.person_edit_rounded,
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
      // "كمّل بياناتك" names what is missing; anything else about the account opens حسابي.
      'profile' when ProfileItem.values.asNameMap()[target] != null => profileItemScreen(ProfileItem.values.byName(target)),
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
  Widget build(BuildContext context) => DecoratedBox(
        // Unread: a red bar at the side reading starts, a light tint and a red dot.
        decoration: BoxDecoration(
          color: n.read ? null : C.alertBg,
          border: n.read ? null : const BorderDirectional(start: BorderSide(color: C.alert, width: 4)),
        ),
        child: IosTile(
          key: ValueKey('notification-${n.id}'),
          icon: notificationIcon(n.type),
          iconColor: n.read ? C.muted : C.green,
          title: n.title.isEmpty ? n.text : n.title,
          subtitle: n.title.isEmpty ? ago(n.at) : '${n.text}\n${ago(n.at)}',
          trailing: n.read
              ? null
              : Semantics(
                  label: 'غير مقروء',
                  child: const SizedBox.square(
                    dimension: 11,
                    child: DecoratedBox(decoration: BoxDecoration(color: C.alert, shape: BoxShape.circle)),
                  ),
                ),
          chevron: true,
          onTap: () => openNotification(context, n),
        ),
      );
}

/// Phone notifications per kind. In-app notifications always stay in the list.
class NotificationSettingsScreen extends StatelessWidget {
  const NotificationSettingsScreen({super.key});
  @override
  Widget build(BuildContext context) => IosPage(title: 'إعدادات التنبيهات', large: false, children: [
        const _PushCard(settings: true),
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

String get _device => kIsWeb ? 'هذا المتصفح' : 'هذا الهاتف';
const _failed = 'تعذّر تفعيل التنبيهات الآن. تأكد من الإنترنت ثم حاول مرة أخرى.';

/// What the user can do when the app cannot ask by itself.
String _help(PushStatus s) => switch (s) {
      PushStatus.blocked when kIsWeb =>
        'رفضت التنبيهات من قبل، فلن يسألك المتصفح مرة أخرى. افتح إعدادات هذا الموقع في المتصفح ← التنبيهات، واختر "سماح".',
      PushStatus.blocked => 'افتح إعدادات الهاتف ← التطبيقات ← فيد تك ← التنبيهات، وفعّلها ثم ارجع هنا.',
      PushStatus.addToHome => 'على الآيفون: اضغط زر المشاركة في الأسفل، واختر "إضافة إلى الشاشة الرئيسية". افتح التطبيق من '
          'الأيقونة الجديدة ثم ارجع هنا وفعّل التنبيهات.',
      _ => 'هذا الجهاز لا يدعم تنبيهات الهاتف. ستظل التنبيهات تظهر لك هنا داخل التطبيق.',
    };

/// After the first thing a business publishes or asks for: explains why phone notifications help, then
/// lets the phone ask for permission. Asked once per phone; the notifications screen keeps the button.
Future<void> askForNotifications(BuildContext context) async {
  const key = 'push-asked';
  if (await Drafts.load(key) != null) return;
  final status = await deps.push.status();
  if (status != PushStatus.off && status != PushStatus.addToHome) return;
  await Drafts.save(key, {'at': DateTime.now().millisecondsSinceEpoch});
  final ctx = appNavigator.currentContext;
  if (ctx == null || !ctx.mounted) return;
  final yes = await actionSheet<bool>(
    ctx,
    title: 'هل نرسل لك التنبيهات على الهاتف؟',
    message: 'نخبرك عندما يرد عليك تاجر بسعر أو عرض، أو تصلك طلبية، حتى لو كان التطبيق مغلقاً. '
        'سيسألك الهاتف الآن: اضغط "سماح".',
    actions: [
      (true, 'نعم، أرسلوا لي التنبيهات', Symbols.notifications_active_rounded),
      (false, 'ليس الآن', Symbols.schedule_rounded),
    ],
  );
  if (yes != true) return;
  String? problem;
  try {
    final s = await deps.push.enable();
    if (s != PushStatus.on) problem = _help(s);
  } catch (_) {
    problem = _failed;
  }
  final c = appNavigator.currentContext;
  if (c == null || !c.mounted) return;
  problem == null ? showDone(c, 'تم تفعيل التنبيهات') : showInfo(c, problem);
}

/// The notifications of this phone or browser. The list offers to turn them on; the settings screen always says how
/// they are, and can send a test.
class _PushCard extends StatefulWidget {
  const _PushCard({this.settings = false});
  final bool settings;
  @override
  State<_PushCard> createState() => _PushCardState();
}

class _PushCardState extends State<_PushCard> with WidgetsBindingObserver {
  PushStatus? _status;
  bool _refused = false; // Android tells "refused" from "not asked yet" only when asked
  String? _problem;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _read();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back from the phone's settings, where they may have been switched on or off.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _read();
  }

  Future<void> _read() async {
    final s = await deps.push.status().catchError((Object _) => PushStatus.unsupported);
    if (mounted) setState(() => _status = s == PushStatus.off && _refused ? PushStatus.blocked : s);
  }

  Future<void> _enable() async {
    PushStatus? s;
    try {
      s = await deps.push.enable();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _refused = s == PushStatus.blocked;
      _status = s ?? _status;
      _problem = s == null ? _failed : null;
    });
    if (s == PushStatus.on) showDone(context, 'تم تفعيل التنبيهات');
  }

  /// A real one, sent the way every other is: from the server to this account's devices.
  Future<void> _test() async {
    final sent = await attempt(context, () => deps.notifications.remind(testNotification(DateTime.now())));
    if (!sent || !mounted) return;
    showInfo(context, 'أرسلنا لك تنبيهاً تجريبياً. اخرج من التطبيق الآن، وسيظهر على $_device خلال دقيقة تقريباً.');
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;
    if (s == null || (!widget.settings && s != PushStatus.off && s != PushStatus.addToHome)) return const SizedBox();
    final state = switch (s) {
      PushStatus.on => 'التنبيهات مفعّلة على $_device',
      PushStatus.off => 'التنبيهات غير مفعّلة على $_device',
      PushStatus.blocked => 'التنبيهات مغلقة على $_device',
      PushStatus.addToHome || PushStatus.unsupported => 'التنبيهات غير متاحة على $_device',
    };
    final text = tt(context).bodyMedium;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Panel(
        color: s == PushStatus.on ? C.greenBg : C.goldBg,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(s == PushStatus.on ? Symbols.notifications_active_rounded : Symbols.notifications_off_rounded,
                color: s == PushStatus.on ? C.green : C.goldInk, fill: 1),
            const SizedBox(width: 10),
            Expanded(child: Text(state, key: const Key('push-status'), style: tt(context).titleSmall)),
          ]),
          const SizedBox(height: 10),
          if (s == PushStatus.on)
            ActionButton(
              key: const Key('push-test'),
              kind: ButtonKind.outlined,
              onPressed: _test,
              icon: Symbols.send_rounded,
              label: 'جرّب التنبيه',
            )
          else if (s == PushStatus.off) ...[
            Text(_problem ?? 'فعّلها لتصلك العروض والطلبيات والردود حتى لو كان التطبيق مغلقاً.', style: text),
            const SizedBox(height: 10),
            ActionButton(
              key: const Key('push-on'),
              onPressed: _enable,
              icon: Symbols.notifications_active_rounded,
              label: 'فعّل التنبيهات',
            ),
          ] else
            Text(_help(s), style: text),
        ]),
      ),
    );
  }
}

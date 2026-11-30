import 'package:flutter/material.dart';

import 'package:feedtech/domain/market_rules.dart';
import 'package:feedtech/models/me.dart';
import 'package:feedtech/presentation/screens/ads/ads_screens.dart';
import 'package:feedtech/presentation/screens/home/banners.dart';
import 'package:feedtech/presentation/screens/main_shell.dart';
import 'package:feedtech/presentation/screens/market/market_screens.dart';
import 'package:feedtech/presentation/screens/notifications/notifications_screen.dart';
import 'package:feedtech/presentation/screens/prices/prices_screens.dart';
import 'package:feedtech/presentation/screens/requests/requests_screens.dart';
import 'package:feedtech/presentation/widgets/app_logo.dart';
import 'package:feedtech/presentation/widgets/feedback.dart';
import 'package:feedtech/presentation/widgets/info_widgets.dart';
import 'package:feedtech/services/firebase_service.dart';
import 'package:feedtech/services/market_service.dart';
import 'package:feedtech/services/queries.dart';
import 'package:feedtech/shared/constants/app_theme.dart';

void open(BuildContext context, Widget screen) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.profile});
  final Json profile; // passed so the screen rebuilds when the profile changes
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    if (Me.sells) remindExpiringAds().catchError((_) {/* try again next time the app opens */});
  }

  @override
  Widget build(BuildContext context) {
    final buy = BigButton(
      icon: Icons.shopping_cart_outlined,
      title: 'اطلب بضاعة',
      color: C.green,
      onColor: Colors.white,
      onTap: () => open(context, const RequestFlow()),
    );
    final sell = BigButton(
      icon: Icons.storefront_outlined,
      title: 'اعرض بضاعتك',
      color: C.gold,
      onColor: C.ink, // dark text on gold: white on gold fails contrast
      onTap: () => open(context, const AdFlow()),
    );
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        toolbarHeight: 72,
        titleSpacing: 12,
        // Right to left: the logo and name on the right, notifications on the left.
        title: Row(children: [
          const AppLogo(size: 40),
          const SizedBox(width: 10),
          Text('FeedTech',
              textDirection: TextDirection.ltr,
              style: tt(context).titleLarge?.copyWith(color: C.green, fontWeight: FontWeight.w800)),
          const Spacer(),
          Live(
            myNotifications.where('read', isEqualTo: false),
            loading: LabeledIcon(icon: Icons.notifications_none, label: 'التنبيهات', onTap: () {}),
            builder: (context, docs) => LabeledIcon(
              icon: Icons.notifications_none,
              label: 'التنبيهات',
              badge: docs.length,
              onTap: () => open(context, const NotificationsScreen()),
            ),
          ),
        ]),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 24), children: [
        // The two main actions stay at the top (compact) so nobody has to look for them.
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: Me.sells && !Me.buys ? sell : buy),
            const SizedBox(width: 10),
            Expanded(child: Me.sells && !Me.buys ? buy : sell),
          ]),
        ),
        const _NeedsReply(),
        const SizedBox(height: 12),
        const TodayPricesSection(),
        const SizedBox(height: 22),
        const BannerCarousel(),
        const SizedBox(height: 18),
        const _LatestAds(),
        const SizedBox(height: 14),
        const SectionTitle('خدماتنا'),
        const _Services(),
      ]),
    );
  }
}

/// One line when something waits for this user's answer; it opens "طلباتي".
class _NeedsReply extends StatelessWidget {
  const _NeedsReply();
  @override
  Widget build(BuildContext context) => Live(myNegotiations, loading: const SizedBox(), builder: (context, negos) {
        return Live(myOrders, loading: const SizedBox(), builder: (context, orders) {
          return Live(myPriceRequests, loading: const SizedBox(), builder: (context, quotes) {
            final n = negos.where((d) => myTurn(d.data())).length +
                negos
                    .where((d) =>
                        d.data()['status'] == 'agreed' && d.data()['orderId'] == null && d.data()['buyerId'] == myUid)
                    .length +
                orders.where((o) => o.data()['status'] == 'new' && o.data()['sellerId'] == myUid).length +
                quotes.where((q) => waitingForMyPrice(q.data())).length;
            if (n == 0) return const SizedBox();
            return Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Material(
                color: C.goldBg,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16), side: const BorderSide(color: C.gold, width: 1.5)),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => shellTab.value = 2,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 60),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Row(children: [
                        const Icon(Icons.notifications_active_outlined, color: C.goldInk, size: 30),
                        const SizedBox(width: 10),
                        Expanded(child: Text('بانتظار ردك: $n', style: tt(context).titleSmall)),
                        Text('افتح', style: tt(context).labelMedium?.copyWith(color: C.goldInk)),
                        const Icon(Icons.chevron_right, color: C.goldInk),
                      ]),
                    ),
                  ),
                ),
              ),
            );
          });
        });
      });
}

/// The three newest live ads, with "عرض الكل" opening the market.
class _LatestAds extends StatelessWidget {
  const _LatestAds();
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SectionTitle('أحدث الإعلانات', action: 'عرض الكل', onAction: () => shellTab.value = 1),
        Live(liveAdsQuery, loading: const SizedBox(height: 200, child: LoadingView()), builder: (context, all) {
          final ads = liveOnly(all)..sort((a, b) => publishedOf(b.data()).compareTo(publishedOf(a.data())));
          if (ads.isEmpty) {
            return Text('لا توجد إعلانات اليوم بعد', style: tt(context).bodyMedium?.copyWith(color: C.muted));
          }
          return Column(children: [for (final a in ads.take(3)) AdCard(id: a.id, ad: a.data())]);
        }),
      ]);
}

class _Services extends StatelessWidget {
  const _Services();
  static const _items = [
    (Icons.trending_up, 'أسعار السوق يومياً', 'متوسط سعر كل منتج والتغير عن اليوم السابق'),
    (Icons.campaign_outlined, 'اطلب مرة واحدة', 'بدلاً من الاتصال بثلاثين تاجراً، اكتب طلبك وتصلك العروض'),
    (Icons.handshake_outlined, 'تفاوض على السعر', 'أرسل سعرك واتفق دون مكالمات كثيرة'),
    (Icons.local_shipping_outlined, 'تابع طلبيتك', 'من التأكيد حتى وصول البضاعة'),
    (Icons.verified_outlined, 'تعامل مع جهات موثّقة', 'علامة "موثّق" تعني أننا راجعنا البطاقة الضريبية والسجل التجاري'),
  ];
  @override
  Widget build(BuildContext context) => Column(children: [
        for (final (icon, title, sub) in _items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              IconCircle(icon, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: tt(context).titleSmall),
                  Text(sub, style: tt(context).bodyMedium?.copyWith(color: C.muted)),
                ]),
              ),
            ]),
          ),
      ]);
}

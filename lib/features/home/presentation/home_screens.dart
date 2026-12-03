import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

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
import 'package:feedtech/presentation/widgets/ios.dart';
import 'package:feedtech/services/firebase_service.dart';
import 'package:feedtech/services/market_service.dart';
import 'package:feedtech/services/queries.dart';
import 'package:feedtech/shared/constants/app_theme.dart';

/// Opens a screen with the iOS slide and swipe-back.
void open(BuildContext context, Widget screen) =>
    Navigator.of(context).push(CupertinoPageRoute(builder: (_) => screen));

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
      icon: Symbols.shopping_cart_rounded,
      title: 'اطلب بضاعة',
      color: C.green,
      onColor: Colors.white,
      onTap: () => open(context, const RequestFlow()),
    );
    final sell = BigButton(
      icon: Symbols.storefront_rounded,
      title: 'اعرض بضاعتك',
      color: C.gold,
      onColor: C.ink, // dark text on gold: white on gold fails contrast
      onTap: () => open(context, const AdFlow()),
    );
    return IosPage(
      title: 'FeedTech',
      refreshable: true,
      // Right to left: the logo and name on the right, notifications on the left.
      titleWidget: const Row(mainAxisSize: MainAxisSize.min, children: [
        AppLogo(size: 34),
        SizedBox(width: 10),
        Text('FeedTech', textDirection: TextDirection.ltr, style: TextStyle(color: C.green)),
      ]),
      trailing: Live(
        myNotifications.where('read', isEqualTo: false),
        loading: LabeledIcon(icon: Symbols.notifications_rounded, label: 'التنبيهات', onTap: () {}),
        builder: (context, docs) => LabeledIcon(
          icon: Symbols.notifications_rounded,
          label: 'التنبيهات',
          badge: docs.length,
          onTap: () => open(context, const NotificationsScreen()),
        ),
      ),
      children: [
        // The two main actions stay at the top so nobody has to look for them.
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: Me.sells && !Me.buys ? sell : buy),
            const SizedBox(width: 12),
            Expanded(child: Me.sells && !Me.buys ? buy : sell),
          ]),
        ),
        const _NeedsReply(),
        const SizedBox(height: 20),
        const TodayPricesSection(),
        const SizedBox(height: 24),
        const BannerCarousel(),
        const SizedBox(height: 20),
        const _LatestAds(),
        const SizedBox(height: 8),
        const _Services(),
      ],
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
              padding: const EdgeInsets.only(top: 14),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(R.card),
                child: ColoredBox(
                  color: C.goldBg,
                  child: IosTile(
                    icon: Symbols.notifications_active_rounded,
                    iconColor: C.goldInk,
                    title: 'بانتظار ردك: $n',
                    subtitle: 'عروض أو طلبيات تحتاج قرارك',
                    onTap: () => shellTab.value = 2,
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
            return const MessageView(icon: Symbols.storefront_rounded, title: 'لا توجد إعلانات اليوم بعد');
          }
          return Column(children: [for (final a in ads.take(3)) AdCard(id: a.id, ad: a.data())]);
        }),
      ]);
}

class _Services extends StatelessWidget {
  const _Services();
  static const _items = [
    (Symbols.trending_up_rounded, 'أسعار السوق يومياً', 'متوسط سعر كل منتج والتغير عن اليوم السابق'),
    (Symbols.campaign_rounded, 'اطلب مرة واحدة', 'بدلاً من الاتصال بثلاثين تاجراً، اكتب طلبك وتصلك العروض'),
    (Symbols.handshake_rounded, 'تفاوض على السعر', 'أرسل سعرك واتفق دون مكالمات كثيرة'),
    (Symbols.local_shipping_rounded, 'تابع طلبيتك', 'من التأكيد حتى وصول البضاعة'),
    (Symbols.verified_rounded, 'تعامل مع جهات موثّقة', 'علامة "موثّق" تعني أننا راجعنا البطاقة الضريبية والسجل التجاري'),
  ];
  @override
  Widget build(BuildContext context) => Section(header: 'خدماتنا', inset: 66, children: [
        for (final (icon, title, sub) in _items) IosTile(icon: icon, title: title, subtitle: sub),
      ]);
}

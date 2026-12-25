import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/app/activity.dart';
import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/core/widgets/skeleton.dart';
import 'package:feedtech/features/market/domain/ad.dart';
import 'package:feedtech/features/profile/domain/account.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/activation.dart';
import 'package:feedtech/features/market/presentation/my_ads_screens.dart';
import 'package:feedtech/features/home/presentation/banners.dart';
import 'package:feedtech/app/main_shell.dart';
import 'package:feedtech/features/market/presentation/market_screens.dart';
import 'package:feedtech/features/notifications/presentation/notifications_screen.dart';
import 'package:feedtech/features/prices/presentation/prices_screens.dart';
import 'package:feedtech/features/requests/presentation/requests_screens.dart';
import 'package:feedtech/core/widgets/app_logo.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/theme/app_theme.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.profile});
  final Business profile; // passed so the screen rebuilds when the profile changes

  @override
  Widget build(BuildContext context) {
    final buy = BigButton(
      key: const Key('home-request'),
      icon: Symbols.shopping_cart_rounded,
      title: 'اطلب بضاعة',
      color: C.green,
      onColor: Colors.white,
      onTap: () => open(context, const RequestFlow()),
    );
    final sell = BigButton(
      key: const Key('home-sell'),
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
      trailing: LabeledIcon(
        key: const Key('home-notifications'),
        icon: Symbols.notifications_rounded,
        label: 'التنبيهات',
        badge: ActivityScope.of(context).unread,
        onTap: () => open(context, const NotificationsScreen()),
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
        // Sellers' ads are for activated accounts: the others see what activation opens instead.
        ValueListenableBuilder<Access>(
          valueListenable: Membership.access,
          builder: (context, _, __) => Membership.active ? const _LatestAds() : const _LockedAds(),
        ),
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
  Widget build(BuildContext context) {
    final n = ActivityScope.of(context).waiting;
    return GrowSize(
      child: n == 0
          ? const SizedBox(width: double.infinity)
          : Padding(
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
                    onTap: () => goToTab(context, 2),
                  ),
                ),
              ),
            ),
    );
  }
}

/// The three newest live ads, with "عرض الكل" opening the market.
class _LatestAds extends StatelessWidget {
  const _LatestAds();
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SectionTitle('أحدث الإعلانات', action: 'عرض الكل', onAction: () => goToTab(context, 1)),
        Live<List<Ad>>(deps.ads.watchLive(limit: 3), loading: const SkeletonList(count: 2), builder: (context, ads) {
          if (ads.isEmpty) {
            return const MessageView(icon: Symbols.storefront_rounded, title: 'لا توجد إعلانات اليوم بعد');
          }
          return Column(children: [
            for (final (i, a) in ads.indexed) EnterAnimation(key: ValueKey(a.id), index: i, child: AdCard(ad: a)),
          ]);
        }),
      ]);
}

/// In place of the newest ads while the account is not active: a lock and what activation opens. It reads no ad.
class _LockedAds extends StatelessWidget {
  const _LockedAds();
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SectionTitle('أحدث الإعلانات'),
        Semantics(
          button: true,
          child: Material(
            color: C.goldBg,
            borderRadius: BorderRadius.circular(R.card),
            child: InkWell(
              key: const Key('home-locked-ads'),
              borderRadius: BorderRadius.circular(R.card),
              onTap: () => showActivation(context),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  const IconCircle(Symbols.lock_rounded, color: C.goldInk, bg: Colors.white),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('إعلانات المصانع والتجار وأسعارهم', style: tt(context).titleMedium),
                      Text('متاحة للحسابات المفعّلة. اضغط لتعرف إزاي تفعّل حسابك.', style: tt(context).bodyMedium),
                    ]),
                  ),
                  Icon(forwardIcon(context), color: C.goldInk),
                ]),
              ),
            ),
          ),
        ),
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

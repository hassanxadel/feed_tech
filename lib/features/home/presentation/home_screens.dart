import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/app/activity.dart';
import 'package:feedtech/app/di.dart';
import 'package:feedtech/app/main_shell.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/arabic.dart';
import 'package:feedtech/core/widgets/app_logo.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/core/widgets/photos.dart';
import 'package:feedtech/core/widgets/skeleton.dart';
import 'package:feedtech/features/home/presentation/about_screen.dart';
import 'package:feedtech/features/home/presentation/banners.dart';
import 'package:feedtech/features/home/presentation/home_actions.dart';
import 'package:feedtech/features/market/domain/ad.dart';
import 'package:feedtech/features/market/presentation/market_screens.dart';
import 'package:feedtech/features/market/presentation/my_ads_screens.dart';
import 'package:feedtech/features/notifications/presentation/notifications_screen.dart';
import 'package:feedtech/features/prices/presentation/prices_screens.dart';
import 'package:feedtech/features/profile/domain/account.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/completeness.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/activation.dart';
import 'package:feedtech/features/profile/presentation/completeness_card.dart';
import 'package:feedtech/features/profile/presentation/profile_screens.dart';
import 'package:feedtech/features/requests/presentation/requests_screens.dart';

/// Home, from the top: the fixed bar, the greeting, the two main actions (pinned as pills once scrolled), what waits
/// for the user, the banners, the prices, the newest ads and a word about FeedTech.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.profile});
  final Business profile; // passed so the screen rebuilds when the profile changes

  @override
  Widget build(BuildContext context) {
    // On tablets and computers the content keeps a readable width, in the middle.
    final side = math.max(16.0, (MediaQuery.sizeOf(context).width - 840) / 2);
    final buy = HomeAction(
      key: const Key('home-request'),
      icon: Symbols.shopping_cart_rounded,
      title: 'اطلب بضاعتك',
      text: 'اطلب الخامة اللي محتاجها والمصانع تبعتلك عروض',
      colors: const [Color(0xFF1F8549), Color(0xFF145C33)],
      onColor: Colors.white,
      chip: const Color(0x33FFFFFF),
      onChip: Colors.white,
      onTap: () => open(context, const RequestFlow()),
    );
    final sell = HomeAction(
      key: const Key('home-sell'),
      icon: Symbols.storefront_rounded,
      title: 'اعرض بضاعتك',
      text: 'اعرض بضاعتك لكل المصانع والتجار',
      colors: const [Color(0xFFE6C24A), C.gold],
      onColor: C.ink, // dark text on gold: white on gold fails contrast
      chip: C.ink,
      onChip: const Color(0xFFF0CF5E),
      onTap: () => open(context, const AdFlow()),
    );
    return IosPage(
      title: 'فيد تك',
      large: false, // the bar never moves: the logo and name on the right, notifications on the left
      refreshable: true,
      leading: const _Brand(),
      titleWidget: const SizedBox.shrink(),
      trailing: LabeledIcon(
        key: const Key('home-notifications'),
        icon: Symbols.notifications_rounded,
        label: 'التنبيهات',
        badge: ActivityScope.of(context).unread,
        onTap: () => open(context, const NotificationsScreen()),
      ),
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, 12, side, 6),
          sliver: SliverToBoxAdapter(child: _Greeting(profile)),
        ),
        HomeActions(side: side, actions: Me.sells && !Me.buys ? [sell, buy] : [buy, sell]),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, 10, side, 24),
          // One piece: scrolling back up finds everything as it was, never a skeleton again.
          sliver: SliverToBoxAdapter(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const _NeedsReply(),
              CompletenessCard(profile: profile, hideable: true),
              const BannerCarousel(),
              const TodayPricesSection(),
              const SizedBox(height: 16),
              // Sellers' ads are for activated accounts: the others see what activation opens instead.
              ValueListenableBuilder<Access>(
                valueListenable: Membership.access,
                builder: (context, _, __) => Membership.active ? const _LatestAds() : const _LockedAds(),
              ),
              const SizedBox(height: 16),
              const _Services(),
            ]),
          ),
        ),
      ],
    );
  }
}

/// The logo and the name, in the bar.
class _Brand extends StatelessWidget {
  const _Brand();
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        const ExcludeSemantics(child: AppLogo(size: 32)),
        const SizedBox(width: 10),
        // Beside the bell on the narrowest phones too: the name grows a little with the phone's text, not all the way.
        MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.1,
          child: Text('فيد تك',
              style: tt(context).titleLarge?.copyWith(color: C.green, fontWeight: FontWeight.w800, height: 1.2)),
        ),
      ]);
}

/// "صباح الخير، محمود", the business and its photo; a tap on the photo changes it.
class _Greeting extends StatelessWidget {
  const _Greeting(this.b);
  final Business b;

  @override
  Widget build(BuildContext context) {
    final hello = DateTime.now().hour < 12 ? 'صباح الخير' : 'مساء الخير';
    final name = firstName(b.name);
    final none = (b.logo ?? '').isEmpty;
    return Row(children: [
      Semantics(
        button: true,
        label: none ? photoLabel : 'غيّر صورة الشركة',
        excludeSemantics: true,
        child: InkWell(
          key: const Key('home-avatar'),
          customBorder: const CircleBorder(),
          onTap: () => open(context, profileItemScreen(ProfileItem.photo)),
          child: Stack(clipBehavior: Clip.none, children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(color: C.green, shape: BoxShape.circle),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: Avatar(b.logo, size: 52, kind: b.kind, name: b.company),
              ),
            ),
            if (none)
              PositionedDirectional(
                end: -2,
                bottom: -2,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                      color: C.gold, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                  child: const Icon(Symbols.photo_camera_rounded, size: 14, color: C.ink, fill: 1),
                ),
              ),
          ]),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name.isEmpty ? hello : '$hello، $name',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: tt(context).titleLarge?.copyWith(fontWeight: FontWeight.w800, height: 1.35)),
          Row(children: [
            Flexible(
              child: Text(b.company, maxLines: 1, overflow: TextOverflow.ellipsis, style: tt(context).bodySmall),
            ),
            if (b.verified) ...[const SizedBox(width: 8), const VerifiedBadge()],
          ]),
        ]),
      ),
    ]);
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
              padding: const EdgeInsets.only(bottom: 16),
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

/// What FeedTech does, in four words; the whole story is in [AboutScreen].
class _Services extends StatelessWidget {
  const _Services();
  static const _items = [
    (Symbols.storefront_rounded, 'سوق'),
    (Symbols.assignment_rounded, 'طلبات'),
    (Symbols.handshake_rounded, 'تفاوض'),
    (Symbols.query_stats_rounded, 'أسعار'),
  ];
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SectionTitle('خدماتنا'),
        Panel(
          key: const Key('home-services'),
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 4),
          child: Column(children: [
            Row(children: [
              for (final (icon, label) in _items)
                Expanded(
                  child: Column(children: [
                    IconCircle(icon, size: 44),
                    const SizedBox(height: 6),
                    FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: tt(context).labelSmall)),
                  ]),
                ),
            ]),
            const SizedBox(height: 12),
            Text('المصانع والتجار والموردين في مكان واحد', textAlign: TextAlign.center, style: tt(context).bodySmall),
            TextButton(
              key: const Key('home-about'),
              onPressed: () => open(context, const AboutScreen()),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Flexible(child: Text('اعرف أكتر عن فيد تك')),
                Icon(forwardIcon(context), size: 24),
              ]),
            ),
          ]),
        ),
      ]);
}

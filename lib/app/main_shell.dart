import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/app/activity.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/features/deals/presentation/my_orders_screen.dart';
import 'package:feedtech/features/home/presentation/home_screens.dart';
import 'package:feedtech/features/market/presentation/market_screens.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/profile_screens.dart';

/// The open tab (0 home, 1 market, 2 طلباتي, 3 حسابي). Home links ("عرض الكل") switch tabs through it.
final shellTab = ValueNotifier<int>(0);

/// The signed-in app: four tabs in an iOS tab bar. Detail screens slide over it, with swipe-back.
class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.profile});
  final Business profile; // passed so the tabs rebuild when the profile changes

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: shellTab,
        builder: (context, tab, _) => PopScope(
          // The phone's back button on another tab goes to the home tab first, like most apps.
          canPop: tab == 0,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) shellTab.value = 0;
          },
          child: Scaffold(
            extendBody: true,
            // Every tab stays alive, but only the visible one may fly its navigation bar into the next screen:
            // four bars with the same hero tag in one route break the push animation.
            body: IndexedStack(index: tab, children: [
              for (final (i, page) in [
                HomeScreen(profile: profile),
                const MarketScreen(),
                const MyOrdersScreen(),
                ProfileScreen(uid: Me.uid),
              ].indexed)
                HeroMode(enabled: i == tab, child: page),
            ]),
            bottomNavigationBar: _TabBar(tab: tab, onTap: (i) {
              Haptic.select();
              shellTab.value = i;
            }),
          ),
        ),
      );
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.tab, required this.onTap});
  final int tab;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => ClipRect(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: Color(0xF0FFFFFF),
              border: Border(top: BorderSide(color: C.line, width: 0.6)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(children: [
                  _Item(
                      key: const Key('tab-0'),
                      icon: Symbols.home_rounded,
                      label: 'الرئيسية',
                      selected: tab == 0,
                      onTap: () => onTap(0),
                      badge: const _Count(unread: true)),
                  _Item(key: const Key('tab-1'), icon: Symbols.storefront_rounded, label: 'السوق', selected: tab == 1, onTap: () => onTap(1)),
                  _Item(
                      key: const Key('tab-2'),
                      icon: Symbols.receipt_long_rounded,
                      label: 'طلباتي',
                      selected: tab == 2,
                      onTap: () => onTap(2),
                      badge: const _Count(unread: false)),
                  _Item(key: const Key('tab-3'), icon: Symbols.person_rounded, label: 'حسابي', selected: tab == 3, onTap: () => onTap(3)),
                ]),
              ),
            ),
          ),
        ),
      );
}

class _Item extends StatelessWidget {
  const _Item({super.key, required this.icon, required this.label, required this.selected, required this.onTap, this.badge});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final color = selected ? C.green : C.muted;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        label: label,
        child: InkWell(
          onTap: onTap,
          highlightColor: Colors.transparent,
          child: ExcludeSemantics(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 58),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
                Stack(clipBehavior: Clip.none, children: [
                  AnimatedScale(
                    scale: selected ? 1.08 : 1,
                    duration: Motion.of(context, Motion.fast),
                    curve: Motion.curve,
                    child: Icon(icon, size: 30, color: color, fill: selected ? 1 : 0, weight: selected ? 600 : 400),
                  ),
                  if (badge != null) PositionedDirectional(top: -4, start: 18, child: badge!),
                ]),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label,
                      style: tt(context).labelSmall?.copyWith(
                          color: color, fontWeight: selected ? FontWeight.w800 : FontWeight.w600, height: 1.3)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Unread notifications (home tab) or what waits for this user's decision (طلباتي), kept live.
class _Count extends StatelessWidget {
  const _Count({required this.unread});
  final bool unread;
  @override
  Widget build(BuildContext context) {
    final a = ActivityScope.of(context);
    final n = unread ? a.unread : a.waiting;
    return AnimatedSwitcher(
      duration: Motion.of(context, Motion.fast),
      transitionBuilder: (c, anim) => ScaleTransition(scale: anim, child: c),
      child: n == 0 ? const SizedBox(key: ValueKey(0)) : CountBadge(n, key: ValueKey(n)),
    );
  }
}

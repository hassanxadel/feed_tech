import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/app/activity.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/features/deals/presentation/my_orders_screen.dart';
import 'package:feedtech/features/home/presentation/home_screens.dart';
import 'package:feedtech/features/market/presentation/market_screens.dart';
import 'package:feedtech/features/profile/domain/account.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/activation.dart';
import 'package:feedtech/features/profile/presentation/profile_screens.dart';

/// The open tab (0 home, 1 market, 2 طلباتي, 3 حسابي). Switch it with [goToTab].
final shellTab = ValueNotifier<int>(0);

/// The market (1) and طلباتي (2) are for activated accounts: the activation popup instead, while not active.
void goToTab(BuildContext context, int tab) {
  if ((tab == 1 || tab == 2) && !Membership.active) {
    showActivation(context);
    return;
  }
  shellTab.value = tab;
}

/// The signed-in app: four tabs in an iOS tab bar. Detail screens slide over it, with swipe-back.
class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.profile});
  final Business profile; // passed so the tabs rebuild when the profile changes

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Access>(
        valueListenable: Membership.access,
        builder: (context, access, _) => ValueListenableBuilder<int>(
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
            // four bars with the same hero tag in one route break the push animation. The market and طلباتي are not
            // even built before activation: they would only meet refused reads.
            body: IndexedStack(index: tab, children: [
              for (final (i, page) in [
                HomeScreen(profile: profile),
                Membership.active ? const MarketScreen() : const _Locked('السوق'),
                Membership.active ? const MyOrdersScreen() : const _Locked('طلباتي'),
                ProfileScreen(uid: Me.uid),
              ].indexed)
                HeroMode(enabled: i == tab, child: page),
            ]),
            bottomNavigationBar: _TabBar(tab: tab, locked: !Membership.active, onTap: (i) {
              Haptic.select();
              goToTab(context, i);
            }),
          ),
        ),
      ),
      );
}

/// A locked tab, should one ever show (the tab bar opens the popup instead): the activation panel, never a blank page.
class _Locked extends StatelessWidget {
  const _Locked(this.title);
  final String title;
  @override
  Widget build(BuildContext context) => IosPage(title: title, children: const [Panel(child: ActivationPanel())]);
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.tab, required this.locked, required this.onTap});
  final int tab;
  final bool locked; // the market and طلباتي carry a small lock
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
                  _Item(
                      key: const Key('tab-1'),
                      icon: Symbols.storefront_rounded,
                      label: 'السوق',
                      selected: tab == 1,
                      onTap: () => onTap(1),
                      badge: locked ? const _Lock(key: Key('tab-1-lock')) : null),
                  _Item(
                      key: const Key('tab-2'),
                      icon: Symbols.receipt_long_rounded,
                      label: 'طلباتي',
                      selected: tab == 2,
                      onTap: () => onTap(2),
                      badge: locked ? const _Lock(key: Key('tab-2-lock')) : const _Count(unread: false)),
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
        label: badge is _Lock ? '$label، للحسابات المفعّلة' : label,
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

/// The small gold lock on a tab that needs an activated account.
class _Lock extends StatelessWidget {
  const _Lock({super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(color: C.goldBg, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)),
        child: const Icon(Symbols.lock_rounded, size: 14, color: C.goldInk, fill: 1),
      );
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

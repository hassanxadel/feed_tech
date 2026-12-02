import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/presentation/screens/home/home_screens.dart';
import 'package:feedtech/presentation/screens/market/market_screens.dart';
import 'package:feedtech/presentation/screens/my_orders/my_orders_screen.dart';
import 'package:feedtech/presentation/screens/profile/profile_screens.dart';
import 'package:feedtech/presentation/widgets/feedback.dart';
import 'package:feedtech/presentation/widgets/ios.dart';
import 'package:feedtech/services/firebase_service.dart';
import 'package:feedtech/services/queries.dart';
import 'package:feedtech/shared/constants/app_theme.dart';

/// The open tab (0 home, 1 market, 2 طلباتي, 3 حسابي). Home links ("عرض الكل") switch tabs through it.
final shellTab = ValueNotifier<int>(0);

/// The signed-in app: four tabs in an iOS tab bar. Detail screens slide over it, with swipe-back.
class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.profile});
  final Json profile; // passed so the tabs rebuild when the profile changes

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
            body: IndexedStack(index: tab, children: [
              HomeScreen(profile: profile),
              const MarketScreen(),
              const MyOrdersScreen(),
              ProfileScreen(uid: myUid),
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
                  _Item(icon: Symbols.home_rounded, label: 'الرئيسية', selected: tab == 0, onTap: () => onTap(0)),
                  _Item(icon: Symbols.storefront_rounded, label: 'السوق', selected: tab == 1, onTap: () => onTap(1)),
                  _Item(
                      icon: Symbols.receipt_long_rounded,
                      label: 'طلباتي',
                      selected: tab == 2,
                      onTap: () => onTap(2),
                      badge: const _WaitingCount()),
                  _Item(icon: Symbols.person_rounded, label: 'حسابي', selected: tab == 3, onTap: () => onTap(3)),
                ]),
              ),
            ),
          ),
        ),
      );
}

class _Item extends StatelessWidget {
  const _Item({required this.icon, required this.label, required this.selected, required this.onTap, this.badge});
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
                  Icon(icon, size: 30, color: color, fill: selected ? 1 : 0, weight: selected ? 600 : 400),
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

/// What waits for this user: offers to answer, orders to confirm, prices to send.
class _WaitingCount extends StatelessWidget {
  const _WaitingCount();
  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: myNegotiations.snapshots(),
        builder: (context, negos) => StreamBuilder(
          stream: myOrders.snapshots(),
          builder: (context, orders) => StreamBuilder(
            stream: myPriceRequests.snapshots(),
            builder: (context, quotes) {
              final n = (negos.data?.docs ?? const []).where((d) => myTurn(d.data())).length +
                  (orders.data?.docs ?? const [])
                      .where((o) => o.data()['status'] == 'new' && o.data()['sellerId'] == myUid)
                      .length +
                  (quotes.data?.docs ?? const []).where((q) => waitingForMyPrice(q.data())).length;
              if (n == 0) return const SizedBox();
              return CountBadge(n);
            },
          ),
        ),
      );
}

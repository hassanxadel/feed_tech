import 'package:flutter/material.dart';

import 'package:feedtech/presentation/screens/home/home_screens.dart';
import 'package:feedtech/presentation/screens/market/market_screens.dart';
import 'package:feedtech/presentation/screens/my_orders/my_orders_screen.dart';
import 'package:feedtech/presentation/screens/profile/profile_screens.dart';
import 'package:feedtech/presentation/widgets/feedback.dart';
import 'package:feedtech/services/firebase_service.dart';
import 'package:feedtech/services/queries.dart';
import 'package:feedtech/shared/constants/app_theme.dart';

/// The open tab (0 home, 1 market, 2 طلباتي, 3 حسابي). Home links ("عرض الكل") switch tabs through it.
final shellTab = ValueNotifier<int>(0);

/// The signed-in app: four tabs in a floating bottom bar. Detail screens open over it, full screen.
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
            body: IndexedStack(index: tab, children: [
              HomeScreen(profile: profile),
              const MarketScreen(),
              const MyOrdersScreen(),
              ProfileScreen(uid: myUid),
            ]),
            bottomNavigationBar: _NavBar(tab: tab, onTap: (i) => shellTab.value = i),
          ),
        ),
      );
}

class _NavBar extends StatelessWidget {
  const _NavBar({required this.tab, required this.onTap});
  final int tab;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: C.line),
            boxShadow: const [BoxShadow(color: Color(0x261F2933), blurRadius: 18, offset: Offset(0, 6))],
          ),
          child: Row(children: [
            _Item(icon: Icons.home_outlined, on: Icons.home, label: 'الرئيسية', selected: tab == 0, onTap: () => onTap(0)),
            _Item(
                icon: Icons.storefront_outlined, on: Icons.storefront, label: 'السوق', selected: tab == 1, onTap: () => onTap(1)),
            _Item(
              icon: Icons.receipt_long_outlined,
              on: Icons.receipt_long,
              label: 'طلباتي',
              selected: tab == 2,
              onTap: () => onTap(2),
              badge: const _WaitingCount(),
            ),
            _Item(icon: Icons.person_outline, on: Icons.person, label: 'حسابي', selected: tab == 3, onTap: () => onTap(3)),
          ]),
        ),
      );
}

class _Item extends StatelessWidget {
  const _Item(
      {required this.icon, required this.on, required this.label, required this.selected, required this.onTap, this.badge});
  final IconData icon, on;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? badge;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Semantics(
          selected: selected,
          button: true,
          label: label,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(18),
            child: ExcludeSemantics(
              child: SizedBox(
                height: 66,
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 60,
                    height: 34,
                    decoration: BoxDecoration(
                      color: selected ? C.green : Colors.transparent,
                      borderRadius: BorderRadius.circular(17),
                    ),
                    child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                      Icon(selected ? on : icon, size: 26, color: selected ? Colors.white : C.muted),
                      if (badge != null) PositionedDirectional(top: -6, end: 2, child: badge!),
                    ]),
                  ),
                  const SizedBox(height: 4),
                  Text(label,
                      style: tt(context).labelSmall?.copyWith(
                          color: selected ? C.green : C.muted, fontWeight: selected ? FontWeight.w800 : FontWeight.w700)),
                ]),
              ),
            ),
          ),
        ),
      );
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
              return Badge(label: Text('$n'));
            },
          ),
        ),
      );
}

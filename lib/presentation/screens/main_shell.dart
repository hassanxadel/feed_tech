import 'package:flutter/material.dart';

import 'package:feedtech/presentation/screens/home/home_screens.dart';
import 'package:feedtech/presentation/screens/market/market_screens.dart';
import 'package:feedtech/presentation/screens/profile/profile_screens.dart';
import 'package:feedtech/services/firebase_service.dart';
import 'package:feedtech/services/queries.dart';
import 'package:feedtech/shared/constants/app_theme.dart';

/// The signed-in app: four tabs in a bottom bar. Detail screens open over it, full screen, with a back button.
class MainShell extends StatefulWidget {
  const MainShell({super.key, required this.profile});
  final Json profile; // passed so the tabs rebuild when the profile changes
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  var _tab = 0;

  @override
  Widget build(BuildContext context) => PopScope(
        // The phone's back button on another tab goes to the home tab first, like most apps.
        canPop: _tab == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _tab = 0);
        },
        child: Scaffold(
          body: IndexedStack(index: _tab, children: [
            HomeScreen(profile: widget.profile),
            const MarketScreen(),
            const MyWorkScreen(),
            ProfileScreen(uid: myUid),
          ]),
          bottomNavigationBar: DecoratedBox(
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.line))),
            child: NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'الرئيسية'),
                NavigationDestination(
                    icon: Icon(Icons.storefront_outlined), selectedIcon: Icon(Icons.storefront), label: 'السوق'),
                NavigationDestination(icon: _WorkIcon(), label: 'شغلي'),
                NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'حسابي'),
              ],
            ),
          ),
        ),
      );
}

/// "شغلي" with a badge counting what waits for this user: offers to answer and orders to confirm.
class _WorkIcon extends StatelessWidget {
  const _WorkIcon();
  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: myNegotiations.snapshots(),
        builder: (context, negos) => StreamBuilder(
          stream: myOrders.snapshots(),
          builder: (context, orders) {
            final n = (negos.data?.docs ?? const []).where((d) => myTurn(d.data())).length +
                (orders.data?.docs ?? const [])
                    .where((o) => o.data()['status'] == 'new' && o.data()['sellerId'] == myUid)
                    .length;
            return Badge(isLabelVisible: n > 0, label: Text('$n'), child: const Icon(Icons.work_outline));
          },
        ),
      );
}

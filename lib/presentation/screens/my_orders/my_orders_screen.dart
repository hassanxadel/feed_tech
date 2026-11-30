import 'package:flutter/material.dart';

import 'package:feedtech/models/me.dart';
import 'package:feedtech/presentation/screens/ads/ads_screens.dart';
import 'package:feedtech/presentation/screens/deals/deals_screens.dart';
import 'package:feedtech/presentation/screens/home/home_screens.dart';
import 'package:feedtech/presentation/screens/requests/requests_screens.dart';
import 'package:feedtech/presentation/widgets/feedback.dart';
import 'package:feedtech/presentation/widgets/info_widgets.dart';
import 'package:feedtech/services/firebase_service.dart';
import 'package:feedtech/services/queries.dart';
import 'package:feedtech/shared/constants/app_theme.dart';
import 'package:feedtech/shared/utils/formatters.dart';

/// "طلباتي": requests, offers, negotiations and orders in one tab; the seller's own ads in "إعلاناتي".
class MyOrdersScreen extends StatelessWidget {
  const MyOrdersScreen({super.key, this.initialTab = 0});
  final int initialTab;
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        initialIndex: initialTab,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('طلباتي'), // a back button only when opened from elsewhere
            bottom: TabBar(
              labelStyle: tt(context).labelMedium,
              unselectedLabelStyle: tt(context).labelMedium,
              labelColor: C.green,
              unselectedLabelColor: C.muted,
              indicatorColor: C.green,
              indicatorWeight: 4,
              indicatorSize: TabBarIndicatorSize.tab,
              tabs: const [
                Tab(height: 56, text: 'الطلبات'),
                Tab(height: 56, text: 'إعلاناتي'),
              ],
            ),
          ),
          body: const TabBarView(children: [_Deals(), MyAdsTab()]),
        ),
      );
}

class _Deals extends StatelessWidget {
  const _Deals();
  @override
  Widget build(BuildContext context) => Live(myNegotiations, builder: (context, negos) {
        return Live(myOrders, builder: (context, orders) {
          final talks = negos.where((n) => n.data()['status'] == 'negotiating');
          final waiting = talks.where((n) => myTurn(n.data())).length;
          final active = orders.where((o) => ['new', 'confirmed'].contains(o.data()['status']));
          final toConfirm = orders.where((o) => o.data()['status'] == 'new' && o.data()['sellerId'] == myUid).length;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 24), children: [
            Text('طلبات الشراء والعروض والمفاوضات والطلبيات في مكان واحد',
                style: tt(context).bodyMedium?.copyWith(color: C.muted)),
            const SizedBox(height: 12),
            if (Me.buys)
              Live(myRequestsQuery, loading: const SizedBox(), builder: (context, reqs) {
                final openCount = reqs.where((r) => r.data()['open'] == true).length;
                final offers =
                    negos.where((n) => n.data()['requestId'] != null && n.data()['buyerId'] == myUid && myTurn(n.data())).length;
                return ActionRow(
                  icon: Icons.assignment_outlined,
                  title: 'طلبات الشراء',
                  sub: openCount == 0 ? 'لا توجد لديك طلبات مفتوحة' : 'مفتوح: ${count(openCount, requestsN)}',
                  badge: offers,
                  onTap: () => open(context, const MyRequestsScreen()),
                );
              }),
            if (Me.sells)
              Live(openRequests, loading: const SizedBox(), builder: (context, reqs) {
                final mats = Me.materials;
                final quoted = {for (final n in negos) n.data()['requestId']};
                final fresh = reqs
                    .where((r) =>
                        r.data()['buyerId'] != myUid &&
                        (mats.isEmpty || mats.contains(r.data()['materialId'])) &&
                        !quoted.contains(r.id))
                    .length;
                return ActionRow(
                  icon: Icons.campaign_outlined,
                  title: 'طلبات المصانع',
                  sub: fresh == 0 ? 'لا توجد طلبات جديدة على منتجاتك' : 'جديد على منتجاتك: ${count(fresh, requestsN)}',
                  onTap: () => open(context, const SellerRequestsScreen()),
                );
              }),
            ActionRow(
              icon: Icons.handshake_outlined,
              title: 'المفاوضات',
              sub: talks.isEmpty ? 'لا توجد مفاوضات جارية' : 'جارية: ${count(talks.length, talksN)}',
              badge: waiting,
              onTap: () => open(context, const NegotiationsScreen()),
            ),
            ActionRow(
              icon: Icons.local_shipping_outlined,
              title: 'الطلبيات',
              sub: active.isEmpty ? 'لا توجد طلبيات جارية' : 'جارية: ${count(active.length, ordersN)}',
              badge: toConfirm,
              onTap: () => open(context, const OrdersScreen()),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => open(context, const RequestFlow()),
              icon: const Icon(Icons.add_shopping_cart),
              label: const Text('طلب شراء جديد'),
            ),
          ]);
        });
      });
}

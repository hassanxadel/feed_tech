import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/market/presentation/my_ads_screens.dart';
import 'package:feedtech/features/deals/presentation/deals_screens.dart';
import 'package:feedtech/features/home/presentation/home_screens.dart';
import 'package:feedtech/features/requests/presentation/requests_screens.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/core/data/queries.dart';
import 'package:feedtech/core/utils/formatters.dart';

/// "طلباتي": requests, offers, negotiations and orders in one place; the seller's own ads in "إعلاناتي".
class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key, this.initialTab = 0});
  final int initialTab;
  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  late int _tab = widget.initialTab;

  @override
  Widget build(BuildContext context) => IosPage(
        title: 'طلباتي',
        refreshable: true,
        children: [
          Segments<int>(
            items: const [(0, 'الطلبات', Symbols.receipt_long_rounded), (1, 'إعلاناتي', Symbols.sell_rounded)],
            selected: _tab,
            onSelect: (t) => setState(() => _tab = t),
          ),
          const SizedBox(height: 16),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: _tab == 0 ? const _Deals(key: ValueKey(0)) : const MyAdsTab(key: ValueKey(1)),
          ),
        ],
      );
}

class _Deals extends StatelessWidget {
  const _Deals({super.key});
  @override
  Widget build(BuildContext context) => Live(myNegotiations, builder: (context, negos) {
        return Live(myOrders, builder: (context, orders) {
          final talks = negos.where((n) => n.data()['status'] == 'negotiating');
          final waiting = talks.where((n) => myTurn(n.data())).length;
          final active = orders.where((o) => ['new', 'confirmed'].contains(o.data()['status']));
          final toConfirm = orders.where((o) => o.data()['status'] == 'new' && o.data()['sellerId'] == myUid).length;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Section(
              footer: 'طلبات الشراء والعروض والمفاوضات والطلبيات في مكان واحد',
              inset: 66,
              children: [
                if (Me.buys)
                  Live(myRequestsQuery, loading: const SizedBox(), builder: (context, reqs) {
                    final openCount = reqs.where((r) => r.data()['open'] == true).length;
                    final offers = negos
                        .where((n) => n.data()['requestId'] != null && n.data()['buyerId'] == myUid && myTurn(n.data()))
                        .length;
                    return IosTile(
                      icon: Symbols.assignment_rounded,
                      title: 'طلبات الشراء',
                      subtitle: openCount == 0 ? 'لا توجد لديك طلبات مفتوحة' : 'مفتوح: ${count(openCount, requestsN)}',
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
                    return IosTile(
                      icon: Symbols.campaign_rounded,
                      title: 'طلبات المصانع',
                      subtitle: fresh == 0 ? 'لا توجد طلبات جديدة على منتجاتك' : 'جديد على منتجاتك: ${count(fresh, requestsN)}',
                      onTap: () => open(context, const SellerRequestsScreen()),
                    );
                  }),
                IosTile(
                  icon: Symbols.handshake_rounded,
                  title: 'المفاوضات',
                  subtitle: talks.isEmpty ? 'لا توجد مفاوضات جارية' : 'جارية: ${count(talks.length, talksN)}',
                  badge: waiting,
                  onTap: () => open(context, const NegotiationsScreen()),
                ),
                IosTile(
                  icon: Symbols.local_shipping_rounded,
                  title: 'الطلبيات',
                  subtitle: active.isEmpty ? 'لا توجد طلبيات جارية' : 'جارية: ${count(active.length, ordersN)}',
                  badge: toConfirm,
                  onTap: () => open(context, const OrdersScreen()),
                ),
              ],
            ),
            if (Me.buys) ...[
              const SizedBox(height: 4),
              OutlinedButton.icon(
                onPressed: () => open(context, const RequestFlow()),
                icon: const Icon(Symbols.add_shopping_cart_rounded),
                label: const Text('طلب شراء جديد'),
              ),
            ],
          ]);
        });
      });
}

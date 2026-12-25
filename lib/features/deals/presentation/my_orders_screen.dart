import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/utils/formatters.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/core/widgets/skeleton.dart';
import 'package:feedtech/features/deals/domain/deal.dart';
import 'package:feedtech/features/deals/domain/deal_rules.dart';
import 'package:feedtech/features/deals/presentation/deals_screens.dart';
import 'package:feedtech/features/market/presentation/my_ads_screens.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/requests/domain/buy_request.dart';
import 'package:feedtech/features/requests/presentation/requests_screens.dart';
import 'package:feedtech/features/profile/presentation/activation.dart';

/// "طلباتي": requests, offers, negotiations and orders in one place; the seller's own ads in "إعلاناتي".
class MyOrdersScreen extends StatefulWidget with MembersOnly {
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
  Widget build(BuildContext context) =>
      Live<List<Deal>>(deps.deals.watchMine(), loading: const SkeletonRows(), builder: (context, deals) {
        return Live<List<Order>>(deps.deals.watchOrders(), loading: const SkeletonRows(), builder: (context, orders) {
          final uid = Me.uid;
          final talks = deals.where((d) => d.status == DealStatus.negotiating);
          final waiting = talks.where((d) => d.turnOf(uid)).length;
          final active = orders.where((o) => o.open);
          final toConfirm = orders.where((o) => o.status == 'new' && o.isSeller(uid)).length;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Section(
              footer: 'طلبات الشراء والعروض والمفاوضات والطلبيات في مكان واحد',
              inset: 66,
              children: [
                if (Me.buys)
                  Live<List<BuyRequest>>(deps.requests.watchMine(), loading: const SizedBox(), builder: (context, reqs) {
                    final openCount = reqs.where((r) => r.open).length;
                    final offers = deals.where((d) => d.requestId != null && d.isBuyer(uid) && d.turnOf(uid)).length;
                    return IosTile(
                      key: const Key('orders-my-requests'),
                      icon: Symbols.assignment_rounded,
                      title: 'طلبات الشراء',
                      subtitle: openCount == 0 ? 'لا توجد لديك طلبات مفتوحة' : 'مفتوح: ${count(openCount, requestsN)}',
                      badge: offers,
                      onTap: () => open(context, const MyRequestsScreen()),
                    );
                  }),
                if (Me.sells)
                  Live<List<BuyRequest>>(deps.requests.watchOpen(), loading: const SizedBox(), builder: (context, reqs) {
                    final mats = Me.materials;
                    final quoted = {for (final d in deals) d.requestId};
                    final fresh = reqs
                        .where((r) => r.buyerId != uid && (mats.isEmpty || mats.contains(r.materialId)) && !quoted.contains(r.id))
                        .length;
                    return IosTile(
                      key: const Key('orders-seller-requests'),
                      icon: Symbols.campaign_rounded,
                      title: 'طلبات المصانع',
                      subtitle: fresh == 0 ? 'لا توجد طلبات جديدة على منتجاتك' : 'جديد على منتجاتك: ${count(fresh, requestsN)}',
                      badge: fresh,
                      onTap: () => open(context, const SellerRequestsScreen()),
                    );
                  }),
                IosTile(
                  key: const Key('orders-negotiations'),
                  icon: Symbols.handshake_rounded,
                  title: 'المفاوضات',
                  subtitle: talks.isEmpty ? 'لا توجد مفاوضات جارية' : 'جارية: ${count(talks.length, talksN)}',
                  badge: waiting,
                  onTap: () => open(context, const NegotiationsScreen()),
                ),
                IosTile(
                  key: const Key('orders-orders'),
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
              ActionButton(
                kind: ButtonKind.outlined,
                onPressed: () async {
                  open(context, const RequestFlow()); // not awaited: the button must not spin while the form is open
                },
                icon: Symbols.add_shopping_cart_rounded,
                label: 'طلب شراء جديد',
              ),
            ],
          ]);
        });
      });
}

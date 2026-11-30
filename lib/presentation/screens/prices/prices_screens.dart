// Market prices, shown like a stock market: today's average per product (from live ads that show a
// price), the change since the previous day, 30-day charts, and the average by origin.

import 'package:flutter/material.dart';

import 'package:feedtech/domain/market_rules.dart';
import 'package:feedtech/models/commodity.dart';
import 'package:feedtech/presentation/screens/home/home_screens.dart';
import 'package:feedtech/presentation/screens/market/market_screens.dart';
import 'package:feedtech/presentation/widgets/charts.dart';
import 'package:feedtech/presentation/widgets/feedback.dart';
import 'package:feedtech/presentation/widgets/info_widgets.dart';
import 'package:feedtech/presentation/widgets/pickers.dart';
import 'package:feedtech/services/firebase_service.dart';
import 'package:feedtech/services/price_service.dart';
import 'package:feedtech/services/queries.dart';
import 'package:feedtech/shared/constants/app_theme.dart';
import 'package:feedtech/shared/utils/formatters.dart';

/// Everything the price views need, built from the live ads and the saved daily averages.
class _Market {
  _Market(List<QDoc> ads, List<QDoc> saved) {
    final now = DateTime.now();
    final live = [for (final a in ads) a.data()];
    today = statsByProduct(live, now);
    saveTodayPrices(today);
    history = {for (final d in saved) d.id: d.data()};
    for (final a in live) {
      if (isLive(a, now)) count[a['materialId'] as String] = (count[a['materialId']] ?? 0) + 1;
    }
    _live = live.where((a) => isLive(a, now)).toList();
  }
  late final Map<String, Stats> today;
  late final Map<String, Json> history;
  final count = <String, int>{};
  late final List<Json> _live;

  Series series(String id) => priceSeries(history[id], today: today[id]?.avg);
  int? previous(String id) => previousAverage(history[id]);
  int? change(String id) {
    final t = today[id]?.avg, p = previous(id);
    return t == null || p == null ? null : t - p;
  }

  /// Today's average by origin or type, from the live ads that show a price.
  Map<String, Stats> byOrigin(String id) {
    final prices = <String, List<int>>{};
    for (final a in _live) {
      final p = priceOf(a);
      if (a['materialId'] == id && p != null && a['origin'] != null) (prices[a['origin'] as String] ??= []).add(p);
    }
    return {for (final e in prices.entries) e.key: statsOf(e.value)!};
  }
}

Widget _withMarket(Widget Function(BuildContext, _Market) builder, {Widget loading = const LoadingView()}) =>
    Live(liveAdsQuery,
        loading: loading,
        builder: (context, ads) =>
            Live(pricesQuery, loading: loading, builder: (context, saved) => builder(context, _Market(ads, saved))));

/// Home section "أسعار اليوم": one big chart with a product selector, then the most traded products.
class TodayPricesSection extends StatefulWidget {
  const TodayPricesSection({super.key});
  @override
  State<TodayPricesSection> createState() => _TodayPricesSectionState();
}

class _TodayPricesSectionState extends State<TodayPricesSection> {
  String? _picked;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SectionTitle('أسعار اليوم',
            sub: 'متوسط سعر الطن من إعلانات اليوم',
            action: 'عرض الكل',
            onAction: () => open(context, const PriceAnalysisScreen())),
        _withMarket(loading: const SizedBox(height: 420, child: LoadingView()), (context, m) {
          // Most traded first, so the rows show what moves the market today.
          final ranked = [...Catalog.all]..sort((a, b) => (m.count[b.id] ?? 0).compareTo(m.count[a.id] ?? 0));
          if (ranked.isEmpty) return const SizedBox();
          final sel = Catalog.byId(_picked ?? ranked.first.id);
          final s = m.today[sel.id];
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _ProductButton(c: sel, onTap: () async {
                      final id = await pickProduct(context, sel.id);
                      if (id != null && id.isNotEmpty) setState(() => _picked = id);
                    }),
                  ),
                  const SizedBox(height: 10),
                  _Headline(s: s, change: m.change(sel.id), previous: m.previous(sel.id)),
                  const SizedBox(height: 12),
                  PriceChart(m.series(sel.id), height: 140, color: changeColor(m.change(sel.id)) == C.red ? C.red : C.green),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                for (final (i, c) in ranked.take(5).indexed) ...[
                  if (i > 0) const Divider(height: 1),
                  _PriceRow(c: c, m: m, onTap: () => open(context, PriceAnalysisScreen(focus: c.id))),
                ],
              ]),
            ),
          ]);
        }),
      ]);
}

/// "كسب صويا 46% ▾": opens the product list.
class _ProductButton extends StatelessWidget {
  const _ProductButton({required this.c, required this.onTap});
  final Commodity c;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final (fg, bg) = commodityColors(c.icon);
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14), side: const BorderSide(color: C.edge, width: 1.5)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              IconCircle(commodityIcon(c.icon), size: 34, color: fg, bg: bg),
              const SizedBox(width: 8),
              Flexible(child: Text(c.name, style: tt(context).titleMedium)),
              const SizedBox(width: 4),
              const Icon(Icons.expand_more, size: 28),
              const SizedBox(width: 2),
              Text('تغيير', style: tt(context).labelSmall?.copyWith(color: C.green)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Today's average, its change, and the day's range.
class _Headline extends StatelessWidget {
  const _Headline({required this.s, required this.change, required this.previous});
  final Stats? s;
  final int? change, previous;
  @override
  Widget build(BuildContext context) {
    if (s == null) return Text('لا توجد أسعار معلنة اليوم', style: tt(context).titleSmall?.copyWith(color: C.muted));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 10, children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: fmt(s!.avg), style: tt(context).headlineMedium),
          TextSpan(text: ' جنيه للطن', style: tt(context).bodyMedium),
        ])),
        ChangeText(change, previous, big: true),
      ]),
      Text('أقل ${fmt(s!.min)} · أعلى ${fmt(s!.max)} · من ${count(s!.count, adsN)}', style: tt(context).bodySmall),
    ]);
  }
}

/// One product in a compact row: name, 30-day sparkline, today's average and its change.
class _PriceRow extends StatelessWidget {
  const _PriceRow({required this.c, required this.m, required this.onTap});
  final Commodity c;
  final _Market m;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final s = m.today[c.id];
    final (fg, bg) = commodityColors(c.icon);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 68),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(children: [
            IconCircle(commodityIcon(c.icon), size: 38, color: fg, bg: bg),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.name, style: tt(context).titleSmall, maxLines: 2),
                Text(s == null ? 'لا أسعار اليوم' : count(s.count, adsN), style: tt(context).bodySmall),
              ]),
            ),
            Sparkline(m.series(c.id), color: changeColor(m.change(c.id)) == C.red ? C.red : C.green, width: 56),
            const SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(s == null ? '—' : fmt(s.avg), style: tt(context).titleMedium),
              ChangeText(m.change(c.id), m.previous(c.id)),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// All products: 30-day chart, today's average, lowest and highest, and the average by origin.
class PriceAnalysisScreen extends StatefulWidget {
  const PriceAnalysisScreen({super.key, this.focus});
  final String? focus;
  @override
  State<PriceAnalysisScreen> createState() => _PriceAnalysisScreenState();
}

class _PriceAnalysisScreenState extends State<PriceAnalysisScreen> {
  final _keys = {for (final c in Catalog.all) c.id: GlobalKey()};
  bool _scrolled = false;

  void _show(String id) {
    final ctx = _keys[id]?.currentContext;
    if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('تحليل الأسعار')),
        body: _withMarket((context, m) {
          if (!_scrolled && widget.focus != null) {
            _scrolled = true;
            WidgetsBinding.instance.addPostFrameCallback((_) => _show(widget.focus!));
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('متوسط سعر الطن اليوم من إعلانات البائعين التي تُظهر السعر، ومقارنته بآخر يوم سابق.',
                  style: tt(context).bodyMedium?.copyWith(color: C.muted)),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  final id = await pickProduct(context, null);
                  if (id != null && id.isNotEmpty) _show(id);
                },
                icon: const Icon(Icons.search),
                label: const Text('انتقل إلى منتج'),
              ),
              const SizedBox(height: 12),
              for (final c in Catalog.all) ...[
                _ProductCard(key: _keys[c.id], c: c, m: m),
                const SizedBox(height: 14),
              ],
            ]),
          );
        }),
      );
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({super.key, required this.c, required this.m});
  final Commodity c;
  final _Market m;
  @override
  Widget build(BuildContext context) {
    final s = m.today[c.id];
    final origins = m.byOrigin(c.id);
    final (fg, bg) = commodityColors(c.icon);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            IconCircle(commodityIcon(c.icon), size: 44, color: fg, bg: bg),
            const SizedBox(width: 10),
            Expanded(child: Text(c.name, style: tt(context).titleLarge)),
          ]),
          const SizedBox(height: 8),
          _Headline(s: s, change: m.change(c.id), previous: m.previous(c.id)),
          if (s != null) ...[
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: _MiniStat('أقل سعر اليوم', s.min, C.green)),
              const SizedBox(width: 10),
              Expanded(child: _MiniStat('أعلى سعر اليوم', s.max, C.ink)),
            ]),
          ],
          const SizedBox(height: 12),
          Text('آخر 30 يوماً', style: tt(context).titleSmall),
          const SizedBox(height: 6),
          PriceChart(m.series(c.id), height: 120, color: changeColor(m.change(c.id)) == C.red ? C.red : C.green),
          if (origins.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('المتوسط حسب المنشأ أو النوع', style: tt(context).titleSmall),
            for (final e in origins.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Expanded(child: Text(e.key, style: tt(context).bodyMedium)),
                  Text(perTon(e.value.avg), style: tt(context).titleSmall),
                  Text('  (${e.value.count})', style: tt(context).bodySmall),
                ]),
              ),
          ],
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => open(context, MarketScreen(materialId: c.id)),
            icon: const Icon(Icons.storefront_outlined),
            label: const Text('عروض المنتج في السوق'),
          ),
        ]),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.label, this.value, this.color);
  final String label;
  final int value;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: tt(context).bodySmall),
          FittedBox(child: Text(fmt(value), style: tt(context).titleLarge?.copyWith(color: color))),
        ]),
      );
}

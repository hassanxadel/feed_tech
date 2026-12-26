// البورصة: market prices shown like a stock market, from the saved daily averages only (prices/{id}): the latest
// average per product, its change since the day before, and 30-day charts. It reads no ad, no seller and no seller's
// price, so it is open to every account, activated or not (firestore.rules); active businesses' apps save the figures
// (lib/app/auth_gate.dart).

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/dates.dart';
import 'package:feedtech/core/utils/formatters.dart';
import 'package:feedtech/core/widgets/charts.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/core/widgets/pickers.dart';
import 'package:feedtech/core/widgets/skeleton.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/catalog/presentation/product_style.dart';
import 'package:feedtech/features/market/presentation/market_screens.dart';
import 'package:feedtech/features/prices/domain/prices.dart';

/// Everything the price views need, from the saved daily averages.
class _Market {
  _Market(this.history);
  final Map<String, Map<String, int>> history;

  Series series(String id) => priceSeries(history[id]);

  /// The newest day with an average (today's once an active business's app saved it), within 30 days.
  (DateTime, int)? latest(String id) {
    final s = series(id);
    return s.isEmpty ? null : s.last;
  }

  int? previous(String id) {
    final l = latest(id);
    return l == null ? null : previousAverage(history[id], now: l.$1);
  }

  int? change(String id) {
    final l = latest(id), p = previous(id);
    return l == null || p == null ? null : l.$2 - p;
  }
}

Widget _withMarket(Widget Function(BuildContext, _Market) builder, {Widget loading = const SkeletonRows()}) =>
    Live<Map<String, Map<String, int>>>(deps.prices.watchDays(),
        loading: loading, builder: (context, saved) => builder(context, _Market(saved)));

/// "متوسط اليوم" or the day of the last average.
String _dayLabel((DateTime, int) l) =>
    dayKey(l.$1) == dayKey(DateTime.now()) ? 'متوسط اليوم' : 'آخر متوسط: ${dateText(l.$1)}';

/// Home section "أسعار اليوم": one big chart with a product selector, then a grid of the most traded products.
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
            sub: 'متوسط سعر الطن في السوق',
            action: 'عرض الكل',
            onAction: () => open(context, const PriceAnalysisScreen())),
        _withMarket(loading: const SkeletonPrices(), (context, m) {
          // Products with an average first, in the catalogue's order.
          final ranked = [...Catalog.all.where((c) => m.latest(c.id) != null), ...Catalog.all.where((c) => m.latest(c.id) == null)];
          if (ranked.isEmpty) return const SizedBox();
          final sel = Catalog.byId(_picked ?? ranked.first.id);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _ProductButton(c: sel, onTap: () async {
                      final id = await pickProduct(context, sel.id);
                      if (id != null && id.isNotEmpty) setState(() => _picked = id);
                    }),
                  ),
                  const SizedBox(height: 10),
                  _Headline(latest: m.latest(sel.id), change: m.change(sel.id), previous: m.previous(sel.id)),
                  const SizedBox(height: 12),
                  PriceChart(m.series(sel.id), height: 140, color: changeColor(m.change(sel.id)) == C.red ? C.red : C.green),
                ]),
            ),
            const SizedBox(height: 12),
            _PriceGrid([
              for (final c in ranked.take(5))
                _PriceBox(
                    key: ValueKey('price-${c.id}'),
                    c: c,
                    m: m,
                    onTap: () => open(context, PriceAnalysisScreen(focus: c.id))),
              const _AllPrices(),
            ]),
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
      color: C.group,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.button)),
      child: InkWell(
        onTap: onTap,
        highlightColor: C.pressed,
        borderRadius: BorderRadius.circular(R.button),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              IconCircle(commodityIcon(c.icon), size: 34, color: fg, bg: bg),
              const SizedBox(width: 8),
              Flexible(child: Text(c.name, style: tt(context).titleMedium)),
              const SizedBox(width: 4),
              const Icon(Symbols.expand_more_rounded, size: 28, color: C.green),
              const SizedBox(width: 2),
              Text('تغيير', style: tt(context).labelSmall?.copyWith(color: C.green)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The latest average, its change, and its day.
class _Headline extends StatelessWidget {
  const _Headline({required this.latest, required this.change, required this.previous});
  final (DateTime, int)? latest;
  final int? change, previous;
  @override
  Widget build(BuildContext context) {
    final l = latest;
    if (l == null) return Text('لا توجد أسعار مسجلة بعد', style: tt(context).titleSmall?.copyWith(color: C.muted));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 10, children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: fmt(l.$2), style: tt(context).headlineMedium),
          TextSpan(text: ' جنيه للطن', style: tt(context).bodyMedium),
        ])),
        ChangeText(change, previous, big: true),
      ]),
      Text(_dayLabel(l), style: tt(context).bodySmall),
    ]);
  }
}

/// Two boxes a row, three on wide screens, one when the phone's text is very large; the last one takes what is left of
/// its row, so there is never a hole.
class _PriceGrid extends StatelessWidget {
  const _PriceGrid(this.boxes);
  final List<Widget> boxes;
  static const _gap = 12.0;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final room = box.maxWidth / (MediaQuery.textScalerOf(context).scale(16) / 16);
        final cols = room >= 600 ? 3 : (room >= 250 ? 2 : 1);
        final one = (box.maxWidth - _gap * (cols - 1)) / cols;
        return Column(children: [
          for (var i = 0; i < boxes.length; i += cols) ...[
            if (i > 0) const SizedBox(height: _gap),
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (var j = i; j < i + cols && j < boxes.length; j++) ...[
                  if (j > i) const SizedBox(width: _gap),
                  j == boxes.length - 1 ? Expanded(child: boxes[j]) : SizedBox(width: one, child: boxes[j]),
                ],
              ]),
            ),
          ],
        ]);
      });
}

/// A white box of the grid that opens something.
class _Box extends StatelessWidget {
  const _Box({super.key, required this.onTap, required this.child, this.color = Colors.white});
  final VoidCallback onTap;
  final Widget child;
  final Color color;
  @override
  Widget build(BuildContext context) => PressScale(
        child: Panel(
          padding: EdgeInsets.zero,
          color: color,
          child: Semantics(
            button: true,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: () {
                  Haptic.tap();
                  onTap();
                },
                borderRadius: BorderRadius.circular(R.card),
                highlightColor: C.pressed,
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12), child: child),
              ),
            ),
          ),
        ),
      );
}

/// One product: its icon and name, the latest average with its 30-day sparkline, the change, and the average's day.
/// Every line keeps its height whatever is in it, so all the boxes are equally tall.
class _PriceBox extends StatelessWidget {
  const _PriceBox({super.key, required this.c, required this.m, required this.onTap});
  final Commodity c;
  final _Market m;
  final VoidCallback onTap;

  // On one line, smaller when the box is narrow: a number is never cut or broken.
  static Widget _line(Widget child) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: FittedBox(fit: BoxFit.scaleDown, child: child),
      );

  @override
  Widget build(BuildContext context) {
    final l = m.latest(c.id);
    final (fg, bg) = commodityColors(c.icon);
    final name = tt(context).labelMedium!.copyWith(fontSize: 16, height: 1.3);
    return _Box(
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ConstrainedBox(
          // Room for a name of two lines; a third, on the narrowest phones, rather than losing the grade ("36%").
          constraints: BoxConstraints(minHeight: MediaQuery.textScalerOf(context).scale(16 * 1.3) * 2 + 2),
          child: Row(children: [
            IconCircle(commodityIcon(c.icon), size: 30, color: fg, bg: bg),
            const SizedBox(width: 6),
            Expanded(child: Text(c.name, maxLines: 3, style: name)),
          ]),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: _line(Text(l == null ? '—' : fmt(l.$2), maxLines: 1,
                style: tt(context).titleLarge?.copyWith(fontWeight: FontWeight.w800, height: 1.3))),
          ),
          const SizedBox(width: 6),
          Sparkline(m.series(c.id), color: changeColor(m.change(c.id)) == C.red ? C.red : C.green, width: 52, height: 28),
        ]),
        SizedBox(
          height: math.max(24, MediaQuery.textScalerOf(context).scale(21)),
          child: _line(ChangeText(m.change(c.id), m.previous(c.id))),
        ),
        const SizedBox(height: 2),
        _line(Text(l == null ? 'لا أسعار بعد' : _dayLabel(l), maxLines: 1, style: tt(context).bodySmall)),
      ]),
    );
  }
}

/// The grid's last box: every product's prices.
class _AllPrices extends StatelessWidget {
  const _AllPrices();
  @override
  Widget build(BuildContext context) => _Box(
        key: const Key('price-all'),
        color: C.greenBg,
        onTap: () => open(context, const PriceAnalysisScreen()),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const IconCircle(Symbols.query_stats_rounded, size: 44, bg: Colors.white),
          const SizedBox(height: 8),
          Text('عرض كل الأسعار',
              textAlign: TextAlign.center, style: tt(context).labelMedium?.copyWith(color: C.green, height: 1.3)),
        ]),
      );
}

/// All products: the latest average, its change and a 30-day chart.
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
  Widget build(BuildContext context) => IosPage(title: 'تحليل الأسعار', refreshable: true, children: [
        _withMarket((context, m) {
          if (!_scrolled && widget.focus != null) {
            _scrolled = true;
            WidgetsBinding.instance.addPostFrameCallback((_) => _show(widget.focus!));
          }
          // One column, so every product is built and "انتقل إلى منتج" can scroll to it.
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('متوسط سعر الطن في السوق كل يوم، ومقارنته باليوم السابق. متوسطات فقط، بدون أسعار أي مصنع أو تاجر.',
                  style: tt(context).bodyMedium?.copyWith(color: C.muted)),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  final id = await pickProduct(context, null);
                  if (id != null && id.isNotEmpty) _show(id);
                },
                icon: const Icon(Symbols.search_rounded),
                label: const Text('انتقل إلى منتج'),
              ),
              const SizedBox(height: 12),
              for (final c in Catalog.all) ...[
                _ProductCard(key: _keys[c.id], c: c, m: m),
                const SizedBox(height: 14),
              ],
          ]);
        }),
      ]);
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({super.key, required this.c, required this.m});
  final Commodity c;
  final _Market m;
  @override
  Widget build(BuildContext context) {
    final (fg, bg) = commodityColors(c.icon);
    return Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            IconCircle(commodityIcon(c.icon), size: 44, color: fg, bg: bg),
            const SizedBox(width: 10),
            Expanded(child: Text(c.name, style: tt(context).titleLarge)),
          ]),
          const SizedBox(height: 8),
          _Headline(latest: m.latest(c.id), change: m.change(c.id), previous: m.previous(c.id)),
          const SizedBox(height: 12),
          Text('آخر 30 يوماً', style: tt(context).titleSmall),
          const SizedBox(height: 6),
          PriceChart(m.series(c.id), height: 120, color: changeColor(m.change(c.id)) == C.red ? C.red : C.green),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => open(context, MarketScreen(materialId: c.id)),
            icon: const Icon(Symbols.storefront_rounded),
            label: const Text('عروض المنتج في السوق'),
          ),
        ]),
    );
  }
}

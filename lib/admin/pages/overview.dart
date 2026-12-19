// نظرة عامة: subscribers and revenue, accounts, the marketplace, and where the activity comes from,
// for a chosen period compared with the period before it. Exports everything as a CSV for Excel.

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/admin/data.dart';
import 'package:feedtech/admin/download.dart';
import 'package:feedtech/admin/export.dart';
import 'package:feedtech/admin/shell.dart';
import 'package:feedtech/admin/stats.dart';
import 'package:feedtech/admin/ui.dart';
import 'package:feedtech/core/constants/app_constants.dart';
import 'package:feedtech/core/constants/egypt_places.dart';
import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/core/utils/spreadsheet.dart';
import 'package:feedtech/features/deals/domain/deal_rules.dart';
import 'package:feedtech/features/reports/domain/report.dart';

class OverviewPage extends StatefulWidget {
  const OverviewPage({super.key});
  @override
  State<OverviewPage> createState() => _OverviewPageState();
}

/// One counted thing for the period cards, the monthly chart and the export.
typedef _Series = ({String label, IconData icon, List<DateTime?> times});

class _OverviewPageState extends State<OverviewPage> {
  int _range = 0; // this month, last month, last 3 months, custom
  Period? _custom;
  int _metric = 0;

  Period _period(DateTime now) => switch (_range) {
        1 => Period.lastMonth(now),
        2 => Period.last3Months(now),
        3 => _custom!,
        _ => Period.thisMonth(now),
      };

  String _periodText(Period p) => '${dmy(p.start)} – ${dmy(p.end.subtract(const Duration(days: 1)))}';

  Future<void> _pickDays() async {
    final now = DateTime.now();
    final c = _custom;
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: now,
      initialDateRange: c == null ? null : DateTimeRange(start: c.start, end: c.end.subtract(const Duration(days: 1))),
      helpText: 'اختر بداية الفترة ونهايتها',
      saveText: 'عرض',
      builder: (context, child) =>
          Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460, maxHeight: 680), child: child)),
    );
    if (r != null) {
      setState(() {
        _custom = Period.days(r.start, r.end);
        _range = 3;
      });
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: dataVersion,
        builder: (context, _, __) => Loader(
          future: Snapshot.get(),
          onRetry: refreshData,
          builder: (context, s) => _body(s),
        ),
      );

  Widget _body(Snapshot s) {
    final now = DateTime.now();
    final subsOn = FeatureFlags.subscriptions;
    final p = _period(now), before = p.previous;
    final months = lastMonths(p.months.last);
    final labels = [for (final m in months) monthLabel(m)];
    final users = s.users.values.toList();
    List<DateTime?> times(List<QDoc> docs, [String field = 'createdAt', bool Function(Json)? only]) => [
          for (final d in docs)
            if (only == null || only(d.data())) timeOrNull(d.data()[field])
        ];

    final series = <_Series>[
      (
        label: 'حسابات جديدة',
        icon: Symbols.person_add_rounded,
        times: [for (final u in users) timeOrNull(u['createdAt'])]
      ),
      (label: 'إعلانات جديدة', icon: Symbols.campaign_rounded, times: times(s.ads)),
      (label: 'طلبات شراء جديدة', icon: Symbols.shopping_cart_rounded, times: times(s.requests)),
      (label: 'عروض أسعار مرسلة', icon: Symbols.handshake_rounded, times: times(s.negotiations)),
      (
        label: 'طلبيات تم تسليمها',
        icon: Symbols.local_shipping_rounded,
        times: times(s.orders, 'updatedAt', (o) => o['status'] == 'delivered')
      ),
    ];
    final liveAds = s.ads.where((a) => timeOrNull(a.data()['expiresAt'])?.isAfter(now) ?? false).length;
    final verified = users.where((u) => u['verified'] == true).length;
    final waiting = s.users.keys.where((uid) => s.reviewOf(uid)['status'] == 'pending').length;
    final newSubs = newSubscribersIn(s.subs, p.months), newSubsBefore = newSubscribersIn(s.subs, before.months);
    final revenue = revenueIn(s.subs, p.months), revenueBefore = revenueIn(s.subs, before.months);
    final paying = subscribersIn(s.subs, p.months).length;
    final govs = tally([for (final u in users) govName(u)]);
    final products = tally([
      for (final list in [s.ads, s.requests, s.negotiations])
        for (final d in list)
          if (p.has(timeOrNull(d.data()['createdAt']))) materialName(d.data()['materialId']),
    ]);

    StatCard periodCard(_Series x, {Color color = C.green}) {
      final n = countIn(x.times, p), was = countIn(x.times, before);
      return StatCard(
          icon: x.icon,
          label: x.label,
          value: fmt(n),
          change: change(n, was),
          note: 'السابقة: ${fmt(was)}',
          color: color);
    }

    void export() {
      final rows = <List<Object?>>[
        ['تقرير لوحة تحكم فيد تك'],
        ['الفترة', _periodText(p)],
        ['الفترة السابقة', _periodText(before)],
        ['تاريخ التصدير', dmyHm(now)],
        [],
        ['المؤشر', 'الفترة', 'الفترة السابقة'],
        if (subsOn) ...[
          ['مشتركون جدد', newSubs, newSubsBefore],
          ['الإيراد (جنيه)', revenue, revenueBefore],
        ],
        for (final x in series) [x.label, countIn(x.times, p), countIn(x.times, before)],
        [],
        ['الوضع الآن', 'العدد'],
        if (subsOn) ['المشتركون النشطون', activeSubscribers(s.subs, now)],
        ['إجمالي الحسابات', users.length],
        ['حسابات موثقة', verified],
        ['حسابات غير موثقة', users.length - verified],
        if (FeatureFlags.papers) ['في انتظار التوثيق', waiting],
        ['إعلانات نشطة', liveAds],
        [],
        [
          'الشهر',
          if (subsOn) ...['مشتركون جدد', 'مشتركون', 'الإيراد (جنيه)'],
          for (final x in series) x.label,
        ],
        for (var i = 0; i < months.length; i++)
          [
            labels[i],
            if (subsOn) ...[
              newSubscribersIn(s.subs, [months[i]]),
              subscribersIn(s.subs, [months[i]]).length,
              revenueIn(s.subs, [months[i]]),
            ],
            for (final x in series) perMonth(x.times, [months[i]]).first,
          ],
        [],
        ['المحافظة', 'عدد الحسابات'],
        for (final g in govs) [g.key, g.value],
        [],
        ['الخامة', 'إعلانات وطلبات وعروض في الفترة'],
        for (final m in products) [m.key, m.value],
      ];
      saveCsv(csvName('report'), toCsv(rows));
    }

    final m = series[_metric];
    return AdminPage(
      title: 'نظرة عامة',
      subtitle: 'آخر تحديث للبيانات ${sinceText(s.at)}',
      actions: [
        OutlinedButton.icon(
            key: const Key('orders-export'),
            onPressed: () => exportXlsx(context, 'orders', (p) => ordersSheet(s, p)),
            icon: const Icon(Symbols.local_shipping_rounded),
            label: const Text('تصدير الطلبيات')),
        OutlinedButton.icon(
            onPressed: export, icon: const Icon(Symbols.download_rounded), label: const Text('تصدير Excel')),
      ],
      children: [
        _RangeBar(
          range: _range,
          text: _periodText(p),
          onPick: (i) => i == 3 ? _pickDays() : setState(() => _range = i),
        ),
        if (subsOn) ...[
          if (!p.wholeMonths)
            Text('الاشتراكات والإيراد تُحسب بالشهور الكاملة التي تشملها الفترة.', style: tt(context).bodySmall),
          const SectionTitle('الاشتراكات والإيراد'),
          CardGrid(children: [
            StatCard(
              icon: Symbols.workspace_premium_rounded,
              label: 'المشتركون النشطون الآن',
              value: fmt(activeSubscribers(s.subs, now)),
              note: '${fmt(paying)} مشترك في الفترة',
            ),
            StatCard(
              icon: Symbols.person_add_rounded,
              label: 'مشتركون جدد',
              value: fmt(newSubs),
              change: change(newSubs, newSubsBefore),
              note: 'السابقة: ${fmt(newSubsBefore)}',
            ),
            StatCard(
              icon: Symbols.payments_rounded,
              label: 'الإيراد',
              value: egp(revenue),
              change: change(revenue, revenueBefore),
              note: 'السابقة: ${egp(revenueBefore)}',
              color: C.goldInk,
            ),
          ]),
          LayoutBuilder(
            builder: (context, box) {
              final charts = [
                Box(
                  title: 'المشتركون الجدد شهرياً',
                  subtitle: 'أول اشتراك لكل نشاط (التجديد لا يُحسب جديداً)',
                  child: BarChart(values: [
                    for (final mo in months) newSubscribersIn(s.subs, [mo])
                  ], labels: labels),
                ),
                Box(
                  title: 'الإيراد الشهري',
                  subtitle: 'عدد المشتركين في الشهر × الرسوم الشهرية التي دفعوها',
                  child: BarChart(
                    values: [
                      for (final mo in months) revenueIn(s.subs, [mo])
                    ],
                    labels: labels,
                    format: egp,
                    color: C.gold,
                  ),
                ),
              ];
              if (box.maxWidth < 1000) return Column(children: [charts[0], const SizedBox(height: 16), charts[1]]);
              return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: charts[0]),
                const SizedBox(width: 16),
                Expanded(child: charts[1]),
              ]);
            },
          ),
        ],
        const SectionTitle('الحسابات'),
        CardGrid(children: [
          StatCard(
              icon: Symbols.group_rounded,
              label: 'إجمالي الحسابات',
              value: fmt(users.length),
              note: 'كل الحسابات المسجلة'),
          periodCard(series[0]),
          StatCard(
            icon: Symbols.verified_rounded,
            label: 'موثّقة',
            value: fmt(verified),
            note: '${fmt(users.length - verified)} غير موثّق',
          ),
          if (FeatureFlags.papers)
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => goTo?.call(Section.verification),
              child: StatCard(
                icon: Symbols.pending_actions_rounded,
                label: 'في انتظار التوثيق',
                value: fmt(waiting),
                note: 'اضغط لفتح الطلبات',
                color: C.goldInk,
              ),
            ),
        ]),
        const SectionTitle('السوق'),
        CardGrid(children: [
          StatCard(
            icon: Symbols.storefront_rounded,
            label: 'إعلانات نشطة الآن',
            value: fmt(liveAds),
            note: '${fmt(countIn(series[1].times, p))} إعلان جديد في الفترة',
          ),
          periodCard(series[2]),
          periodCard(series[3]),
          periodCard(series[4]),
        ]),
        Box(
          title: 'النشاط شهرياً',
          actions: [
            Flexible(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: [
                    for (var i = 0; i < series.length; i++) ButtonSegment(value: i, label: Text(series[i].label)),
                  ],
                  selected: {_metric},
                  onSelectionChanged: (v) => setState(() => _metric = v.first),
                ),
              ),
            ),
          ],
          child: BarChart(values: perMonth(m.times, months), labels: labels),
        ),
        LayoutBuilder(builder: (context, box) {
          final boxes = [
            Box(title: 'الحسابات حسب المحافظة', child: HBars(entries: govs)),
            Box(
              title: 'أكثر الخامات نشاطاً في الفترة',
              subtitle: 'عدد الإعلانات وطلبات الشراء والعروض لكل خامة',
              child: HBars(entries: products, color: C.gold),
            ),
          ];
          if (box.maxWidth < 1000) return Column(children: [boxes[0], const SizedBox(height: 16), boxes[1]]);
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: boxes[0]),
            const SizedBox(width: 16),
            Expanded(child: boxes[1]),
          ]);
        }),
      ],
    );
  }
}

class _RangeBar extends StatelessWidget {
  const _RangeBar({required this.range, required this.text, required this.onPick});
  final int range;
  final String text;
  final ValueChanged<int> onPick;
  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 0, label: Text('هذا الشهر')),
              ButtonSegment(value: 1, label: Text('الشهر الماضي')),
              ButtonSegment(value: 2, label: Text('آخر 3 أشهر')),
              ButtonSegment(value: 3, label: Text('فترة أخرى…'), icon: Icon(Symbols.calendar_month_rounded)),
            ],
            selected: {range},
            onSelectionChanged: (v) => onPick(v.first),
          ),
          // A selected segment does not react to a second tap, so the custom range gets its own button.
          if (range == 3) TextButton(onPressed: () => onPick(3), child: const Text('تغيير الفترة')),
          Text(text, style: tt(context).labelMedium?.copyWith(color: C.muted)),
        ],
      );
}

/// Every order placed in [p], for "تصدير الطلبيات".
XSheet ordersSheet(Snapshot s, ReportPeriod p) => XSheet('الطلبيات', const [
      XCol('رقم الطلبية', width: 11),
      XCol('تاريخ الطلب', kind: Kind.date, width: 12),
      XCol('البائع', width: 22),
      XCol('المشتري', width: 22),
      XCol('المنتج', width: 18),
      XCol('الكمية', kind: Kind.tons, width: 11),
      XCol('السعر للطن', kind: Kind.money, width: 14),
      XCol('الإجمالي', kind: Kind.money, width: 16),
      XCol('السداد المتفق عليه', width: 14),
      XCol('يوم التسليم', kind: Kind.date, width: 12),
      XCol('مكان التسليم', width: 18),
      XCol('الحالة', width: 12),
    ], [
      for (final d in s.orders)
        if (timeOrNull(d.data()['createdAt']) case final at? when p.has(at))
          [
            (d.id.length > 6 ? d.id.substring(0, 6) : d.id).toUpperCase(),
            at,
            d.data()['sellerCompany'] ?? '',
            d.data()['buyerCompany'] ?? '',
            materialName(d.data()['materialId']),
            d.data()['qty'],
            d.data()['price'],
            d.data()['total'],
            payments[d.data()['payment']] ?? '',
            timeOrNull(d.data()['deliveryDate']),
            placeLabel(d.data()['place'] as String?),
            orderLabels[d.data()['status']] ?? '${d.data()['status'] ?? ''}',
          ],
    ]);

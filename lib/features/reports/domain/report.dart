// "تقاريري وصادراتي": a business's own orders, negotiations, ads and requests for a period, its summary, and the
// Excel workbook built from them on the phone. Pure Dart: no Flutter, no Firebase (test/unit/report_test.dart).

import 'package:feedtech/core/constants/app_constants.dart';
import 'package:feedtech/core/constants/egypt_places.dart';
import 'package:feedtech/core/utils/formatters.dart';
import 'package:feedtech/core/utils/spreadsheet.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/deals/domain/deal.dart';
import 'package:feedtech/features/deals/domain/deal_rules.dart';
import 'package:feedtech/features/deals/domain/payment.dart';

/// From [start] up to, not including, [end] (both at midnight, phone time).
class ReportPeriod {
  const ReportPeriod(this.start, this.end);
  factory ReportPeriod.month(int year, int month) => ReportPeriod(DateTime(year, month), DateTime(year, month + 1));
  factory ReportPeriod.thisMonth([DateTime? now]) {
    final n = now ?? DateTime.now();
    return ReportPeriod.month(n.year, n.month);
  }
  factory ReportPeriod.lastMonth([DateTime? now]) {
    final n = now ?? DateTime.now();
    return ReportPeriod.month(n.year, n.month - 1);
  }

  /// [first] to [last], both days included.
  factory ReportPeriod.days(DateTime first, DateTime last) =>
      ReportPeriod(DateTime(first.year, first.month, first.day), DateTime(last.year, last.month, last.day + 1));

  final DateTime start, end;

  /// The month of a key like 2026-11 (the monthly reminder's target); null for anything else.
  static ReportPeriod? ofMonth(String key) {
    final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(key);
    final month = m == null ? 0 : int.parse(m[2]!);
    return month < 1 || month > 12 ? null : ReportPeriod.month(int.parse(m![1]!), month);
  }

  bool get wholeMonth => start.day == 1 && end == DateTime(start.year, start.month + 1);
  DateTime get lastDay => DateTime(end.year, end.month, end.day - 1);
  bool has(DateTime t) => !t.isBefore(start) && t.isBefore(end);

  /// "نوفمبر 2026", or "1 نوفمبر 2026 – 15 ديسمبر 2026".
  String get label => wholeMonth ? monthText(start) : '${dateText(start)} ${start.year} – ${dateText(lastDay)} ${lastDay.year}';

  /// YYYY-MM for the file name; a range over several months gives both ends.
  String get key {
    String ym(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';
    return ym(start) == ym(lastDay) ? ym(start) : '${ym(start)}_${ym(lastDay)}';
  }

  @override
  bool operator ==(Object other) => other is ReportPeriod && other.start == start && other.end == end;
  @override
  int get hashCode => Object.hash(start, end);
}

/// FeedTech_<business>_<YYYY-MM>.xlsx, with what a file name cannot hold taken out.
String reportFileName(String business, ReportPeriod p, {String ext = 'xlsx', String? sheet}) {
  final name = business.trim().replaceAll(RegExp(r'[\\/:*?"<>|\u0000-\u001F]'), '').replaceAll(RegExp(r'\s+'), '_');
  return 'FeedTech_${name.isEmpty ? 'report' : name}_${p.key}${sheet == null ? '' : '_$sheet'}.$ext';
}

/// One of my orders with what the export adds to it.
class ReportOrder {
  const ReportOrder({
    required this.order,
    required this.asBuyer,
    this.otherName = '',
    this.otherGov = '',
    this.phone = '',
    this.origin = '',
    this.packaging = '',
    this.pay,
  });
  final Order order;
  final bool asBuyer;
  final String otherName, otherGov, origin, packaging;

  /// Only for an order the seller confirmed, as the app shows it on the contact card; else empty.
  final String phone;
  final PaymentRecord? pay;

  bool get counts => order.status != 'cancelled';
  int get paid => pay?.paid ?? 0;
  int get remaining => pay?.remaining(order) ?? (counts ? order.total : 0);
  String get payStatus => payStatusNames[pay?.status(order) ?? 'unpaid']!;

  /// Older orders kept no confirmation time; while still "confirmed", their last change was the confirmation.
  DateTime? get confirmedAt => order.confirmedAt ?? (order.status == 'confirmed' ? order.updatedAt : null);
}

/// A negotiation that did not become an order, with how many offers and answers it had.
class ReportDeal {
  const ReportDeal(this.deal, this.steps);
  final Deal deal;
  final int steps;
}

/// An ad or a buy request created in the period.
class ReportListing {
  const ReportListing({
    required this.isAd,
    required this.materialId,
    required this.qty,
    required this.createdAt,
    required this.open,
    this.price,
    this.origin = '',
    this.packaging = '',
    this.offers = 0,
  });
  final bool isAd, open;
  final String materialId, origin, packaging;
  final int qty, offers;
  final int? price; // an ad's price (null = on request) or a request's budget
  final DateTime createdAt;
}

class ReportData {
  const ReportData({
    required this.business,
    required this.period,
    required this.at,
    this.orders = const [],
    this.deals = const [],
    this.listings = const [],
  });
  final String business;
  final ReportPeriod period;
  final DateTime at; // when it was exported
  final List<ReportOrder> orders;
  final List<ReportDeal> deals;
  final List<ReportListing> listings;

  List<ReportOrder> get purchases => [for (final o in orders) if (o.asBuyer) o];
  List<ReportOrder> get sales => [for (final o in orders) if (!o.asBuyer) o];
  bool get isEmpty => orders.isEmpty && deals.isEmpty && listings.isEmpty;
}

class Totals {
  Totals([this.count = 0, this.value = 0, this.tons = 0]);
  int count, value, tons;
  void add(Order o) {
    count++;
    value += o.total;
    tons += o.qty;
  }
}

/// One day of the per-day table.
class DayTotals {
  DayTotals(this.day);
  final DateTime day;
  final bought = Totals(), sold = Totals();
}

/// The figures of the summary sheet and of "ملخص الشهر". Cancelled orders are counted only under "ملغاة".
class Summary {
  Summary.of(ReportData d, {DateTime? today}) {
    final products = <String, Totals>{}, parties = <String, Totals>{};
    final last = today == null ? d.period.lastDay : _min(d.period.lastDay, today);
    for (var t = d.period.start; !t.isAfter(last); t = DateTime(t.year, t.month, t.day + 1)) {
      days.add(DayTotals(t));
    }
    for (final r in d.orders) {
      final o = r.order;
      if (r.asBuyer) {
        paid += r.paid;
        owe += r.remaining;
      } else {
        received += r.paid;
        owed += r.remaining;
      }
      (byStatus[_group(o.status)] ??= Totals()).add(o);
      if (!r.counts) continue;
      (r.asBuyer ? bought : sold).add(o);
      (products[o.materialId] ??= Totals()).add(o);
      (parties[r.asBuyer ? o.sellerCompany : o.buyerCompany] ??= Totals()).add(o);
      final i = DateTime(o.createdAt.year, o.createdAt.month, o.createdAt.day).difference(d.period.start).inDays;
      if (i >= 0 && i < days.length) (r.asBuyer ? days[i].bought : days[i].sold).add(o);
    }
    topProducts = _top(products);
    topParties = _top(parties);
  }

  final bought = Totals(), sold = Totals();
  int paid = 0, owe = 0, received = 0, owed = 0;
  final byStatus = <String, Totals>{};
  late final List<(String, Totals)> topProducts, topParties; // product id / company
  final days = <DayTotals>[];

  int get net => sold.value - bought.value;
  Totals status(String group) => byStatus[group] ?? Totals();

  static DateTime _min(DateTime a, DateTime b) => a.isBefore(b) ? a : DateTime(b.year, b.month, b.day);
  static String _group(String status) => switch (status) { 'delivered' => 'done', 'cancelled' => 'cancelled', _ => 'open' };
  static List<(String, Totals)> _top(Map<String, Totals> m) =>
      (m.entries.toList()..sort((a, b) => b.value.value != a.value.value ? b.value.value.compareTo(a.value.value) : a.key.compareTo(b.key)))
          .take(5)
          .map((e) => (e.key, e.value))
          .toList();
}

const statusGroups = {'done': 'مكتملة (تم التسليم)', 'open': 'جارية (جديدة أو مؤكدة)', 'cancelled': 'ملغاة'};

String deliveryWay(String packaging) => switch (packaging) {
      'delivered' => 'توصيل من البائع',
      'bulk' || 'bagged' => 'استلام من مخزن البائع',
      _ => '',
    };

String dealStatusText(Deal d) => switch (d.status) {
      DealStatus.negotiating => 'جارية',
      DealStatus.agreed => 'تم الاتفاق بدون طلبية',
      DealStatus.declined => 'مرفوضة',
      DealStatus.cancelled => 'ملغاة',
    };

DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

// ── The workbook ────────────────────────────────────────────────────────────

const _orderStatusCol = 16; // "حالة الطلبية": the SUMIF of the totals row leaves out "ملغاة"

List<XCol> _orderCols(bool purchases) {
  final who = purchases ? 'البائع' : 'المشتري';
  return [
    const XCol('رقم الطلبية', width: 12),
    const XCol('تاريخ الطلبية', kind: Kind.date, width: 13),
    const XCol('تاريخ التأكيد', kind: Kind.date, width: 13),
    XCol('اسم $who', width: 18),
    XCol('شركة $who', width: 24),
    const XCol('المحافظة', width: 13),
    XCol('هاتف $who', width: 15),
    const XCol('المنتج', width: 22),
    const XCol('المنشأ / النوع', width: 14),
    const XCol('التعبئة', width: 12),
    const XCol('الكمية', kind: Kind.tons, width: 12),
    const XCol('السعر للطن', kind: Kind.money, width: 14),
    const XCol('الإجمالي', kind: Kind.money, width: 16),
    const XCol('طريقة التسليم', width: 18),
    const XCol('مكان التسليم', width: 20),
    const XCol('تاريخ التسليم', kind: Kind.date, width: 13),
    const XCol('حالة الطلبية', width: 12),
    const XCol('شروط السداد', width: 12),
    const XCol('حالة الدفع', width: 14),
    const XCol('المدفوع', kind: Kind.money, width: 15),
    const XCol('المتبقي', kind: Kind.money, width: 15),
    const XCol('ملاحظاتي', width: 24),
    const XCol('الطلبية في التطبيق', width: 18),
  ];
}

XSheet _orderSheet(String name, List<ReportOrder> list, bool purchases, String Function(String id) link) {
  final cols = _orderCols(purchases);
  final rows = <List<Object?>>[
    for (final r in list)
      [
        r.order.ref,
        _day(r.order.createdAt),
        r.confirmedAt == null ? null : _day(r.confirmedAt!),
        r.otherName,
        purchases ? r.order.sellerCompany : r.order.buyerCompany,
        r.otherGov,
        r.phone.isEmpty ? null : r.phone,
        [Catalog.nameOf(r.order.materialId), specsText(r.order.specs)].where((s) => s.isNotEmpty).join(' · '),
        r.origin,
        packagingLabel(r.packaging),
        r.order.qty,
        r.order.price,
        r.order.total,
        deliveryWay(r.packaging),
        placeLabel(r.order.place),
        _day(r.order.deliveryDate),
        orderLabels[r.order.status] ?? r.order.status,
        payments[r.order.payment] ?? r.order.payment,
        r.payStatus,
        r.paid,
        r.remaining,
        r.pay?.note ?? '',
        linkCell(link(r.order.id), 'افتح الطلبية'),
      ],
  ];
  final n = list.length + 1; // the last data row
  if (list.isNotEmpty) {
    String range(int c) => '${colName(c)}2:${colName(c)}$n';
    final st = range(_orderStatusCol);
    XCell lessCancelled(int c, int value, Look look) =>
        XCell(value, look: look, formula: 'SUM(${range(c)})-SUMIF($st,"${orderLabels['cancelled']}",${range(c)})');
    final counted = [for (final r in list) if (r.counts) r.order];
    rows.add([
      const XCell('الإجمالي (بدون الملغاة)', look: Look.bold),
      for (var c = 1; c < 10; c++) null,
      lessCancelled(10, counted.fold(0, (s, o) => s + o.qty), Look.boldTons),
      null,
      lessCancelled(12, counted.fold(0, (s, o) => s + o.total), Look.boldMoney),
      for (var c = 13; c < 19; c++) null,
      XCell(list.fold<int>(0, (s, r) => s + r.paid), look: Look.boldMoney, formula: 'SUM(${range(19)})'),
      XCell(list.fold<int>(0, (s, r) => s + r.remaining), look: Look.boldMoney, formula: 'SUM(${range(20)})'),
    ]);
  } else {
    rows.add([purchases ? 'لا توجد طلبيات شراء في هذه الفترة' : 'لا توجد طلبيات بيع في هذه الفترة']);
  }
  return XSheet(name, cols, rows, filter: 'A1:${colName(cols.length - 1)}${list.isEmpty ? 1 : n}');
}

XSheet _summarySheet(ReportData d, Summary s) {
  XCell money(int v) => XCell(v, look: Look.money);
  XCell n(int v) => XCell(v, look: Look.count);
  XCell t(int v) => XCell(v, look: Look.tons);
  XCell b(String v) => XCell(v, look: Look.bold);
  final rows = <List<Object?>>[
    ['اسم النشاط', d.business],
    ['الفترة', d.period.label],
    ['تاريخ التصدير', XCell(d.at, look: Look.dateTime)],
    [],
    [b('الطلبيات'), b('العدد'), b('القيمة'), b('الأطنان')],
    ['طلبيات الشراء', n(s.bought.count), money(s.bought.value), t(s.bought.tons)],
    ['طلبيات البيع', n(s.sold.count), money(s.sold.value), t(s.sold.tons)],
    [b('الصافي (المبيعات − المشتريات)'), null, XCell(s.net, look: Look.boldMoney)],
    [],
    [b('حسب الحالة'), b('العدد'), b('القيمة'), b('الأطنان')],
    for (final e in statusGroups.entries)
      [e.value, n(s.status(e.key).count), money(s.status(e.key).value), t(s.status(e.key).tons)],
    [],
    [b('المدفوعات (من سجلي)'), null, b('المبلغ')],
    ['ما دفعته للموردين', null, money(s.paid)],
    ['ما تبقى عليّ للموردين', null, money(s.owe)],
    ['ما حصّلته من العملاء', null, money(s.received)],
    ['ما تبقى لي عند العملاء', null, money(s.owed)],
    [],
    [b('أعلى 5 منتجات'), b('العدد'), b('القيمة'), b('الأطنان')],
    for (final (id, x) in s.topProducts) [Catalog.nameOf(id), n(x.count), money(x.value), t(x.tons)],
    if (s.topProducts.isEmpty) ['لا توجد طلبيات'],
    [],
    [b('أعلى 5 عملاء وموردين'), b('العدد'), b('القيمة'), b('الأطنان')],
    for (final (who, x) in s.topParties) [who, n(x.count), money(x.value), t(x.tons)],
    if (s.topParties.isEmpty) ['لا توجد طلبيات'],
    [],
  ];
  final dayHeader = rows.length + 2; // its row number (the sheet's header is row 1)
  rows.add([b('اليوم'), b('عدد المشتريات'), b('قيمة المشتريات'), b('عدد المبيعات'), b('قيمة المبيعات')]);
  for (final x in s.days) {
    rows.add([x.day, n(x.bought.count), money(x.bought.value), n(x.sold.count), money(x.sold.value)]);
  }
  return XSheet(
    'ملخص',
    const [
      XCol('البيان', width: 34),
      XCol('العدد', kind: Kind.count, width: 16),
      XCol('القيمة', kind: Kind.money, width: 18),
      XCol('الأطنان', kind: Kind.tons, width: 16),
      XCol('', kind: Kind.money, width: 18),
    ],
    rows,
    filter: 'A$dayHeader:E${dayHeader + s.days.length}',
  );
}

XSheet _dealSheet(List<ReportDeal> deals, String uid) => XSheet(
      'التفاوضات',
      const [
        XCol('المنتج', width: 22),
        XCol('الطرف الآخر', width: 24),
        XCol('دوري', width: 10),
        XCol('آخر سعر للطن', kind: Kind.money, width: 15),
        XCol('الكمية', kind: Kind.tons, width: 12),
        XCol('عدد الخطوات', kind: Kind.count, width: 12),
        XCol('الحالة', width: 20),
        XCol('تاريخ البدء', kind: Kind.date, width: 13),
        XCol('آخر تحديث', kind: Kind.date, width: 13),
      ],
      [
        for (final r in deals)
          [
            Catalog.nameOf(r.deal.materialId),
            r.deal.otherCompany(uid),
            r.deal.isBuyer(uid) ? 'مشترٍ' : 'بائع',
            r.deal.price,
            r.deal.qty,
            r.steps,
            dealStatusText(r.deal),
            _day(r.deal.createdAt),
            _day(r.deal.updatedAt),
          ],
        if (deals.isEmpty) ['لا توجد مفاوضات بدون طلبية في هذه الفترة'],
      ],
      filter: 'A1:I${deals.isEmpty ? 1 : deals.length + 1}',
    );

XSheet _listingSheet(List<ReportListing> list) => XSheet(
      'إعلاناتي وطلباتي',
      const [
        XCol('النوع', width: 12),
        XCol('المنتج', width: 22),
        XCol('المنشأ / النوع', width: 14),
        XCol('التعبئة', width: 12),
        XCol('السعر أو الميزانية للطن', kind: Kind.money, width: 18),
        XCol('الكمية', kind: Kind.tons, width: 12),
        XCol('الحالة', width: 12),
        XCol('تاريخ الإنشاء', kind: Kind.date, width: 13),
        XCol('العروض', kind: Kind.count, width: 10),
      ],
      [
        for (final l in list)
          [
            l.isAd ? 'إعلان' : 'طلب شراء',
            Catalog.nameOf(l.materialId),
            l.origin,
            packagingLabel(l.packaging),
            l.price ?? 'السعر عند الطلب',
            l.qty,
            l.isAd ? (l.open ? 'ظاهر في السوق' : 'منتهٍ') : (l.open ? 'مفتوح' : 'مغلق'),
            _day(l.createdAt),
            l.offers,
          ],
        if (list.isEmpty) ['لا توجد إعلانات أو طلبات في هذه الفترة'],
      ],
      filter: 'A1:I${list.isEmpty ? 1 : list.length + 1}',
    );

/// The five sheets: ملخص, المشتريات, المبيعات, التفاوضات, إعلاناتي وطلباتي. [uid] is the exporting business,
/// [link] the address of an order in the app.
List<XSheet> reportSheets(ReportData d, {required String uid, required String Function(String orderId) link, DateTime? today}) {
  final s = Summary.of(d, today: today);
  return [
    _summarySheet(d, s),
    _orderSheet('المشتريات', d.purchases, true, link),
    _orderSheet('المبيعات', d.sales, false, link),
    _dealSheet(d.deals, uid),
    _listingSheet(d.listings),
  ];
}

// ── عملائي ومورديني ─────────────────────────────────────────────────────────

/// Everything with one other business: what I bought from it and sold to it, and what is still open either way.
class Party {
  Party(this.uid, this.company);
  final String uid;
  String company;
  int boughtFrom = 0, soldTo = 0, iOwe = 0, theyOwe = 0, orders = 0;
  DateTime? last;
}

/// One [Party] per other business in [orders], the most recent first. Cancelled orders count for nothing.
List<Party> partiesOf(Iterable<ReportOrder> orders) {
  final m = <String, Party>{};
  for (final r in orders) {
    final o = r.order;
    final uid = r.asBuyer ? o.sellerId : o.buyerId;
    final p = m[uid] ??= Party(uid, r.asBuyer ? o.sellerCompany : o.buyerCompany);
    if (p.last == null || o.createdAt.isAfter(p.last!)) {
      p.last = o.createdAt;
      p.company = r.asBuyer ? o.sellerCompany : o.buyerCompany; // the name on the newest order
    }
    if (!r.counts) continue;
    p.orders++;
    if (r.asBuyer) {
      p.boughtFrom += o.total;
      p.iOwe += r.remaining;
    } else {
      p.soldTo += o.total;
      p.theyOwe += r.remaining;
    }
  }
  return m.values.toList()..sort((a, b) => (b.last ?? DateTime(2000)).compareTo(a.last ?? DateTime(2000)));
}

XSheet partiesSheet(List<Party> parties) => XSheet(
      'عملائي ومورديني',
      const [
        XCol('الشركة', width: 26),
        XCol('عدد الطلبيات', kind: Kind.count, width: 12),
        XCol('اشتريت منه', kind: Kind.money, width: 16),
        XCol('بعت له', kind: Kind.money, width: 16),
        XCol('متبقٍ عليّ له', kind: Kind.money, width: 16),
        XCol('متبقٍ لي عنده', kind: Kind.money, width: 16),
        XCol('آخر طلبية', kind: Kind.date, width: 13),
      ],
      [
        for (final p in parties)
          [p.company, p.orders, p.boughtFrom, p.soldTo, p.iOwe, p.theyOwe, p.last == null ? null : _day(p.last!)],
      ],
    );

/// Where the export reads this business's own records.
abstract class ReportRepository {
  /// Orders placed, negotiations started, and ads and requests created in [p]. [progress] goes from 0 to 1.
  /// Without [full], only what the summary needs: no names, phones, origins or offer counts.
  Future<ReportData> load(ReportPeriod p, {bool full = true, void Function(double)? progress});

  /// Every order of mine with my payment record of it.
  Future<List<ReportOrder>> allOrders();
}

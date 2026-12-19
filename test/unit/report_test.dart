import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/admin/export.dart';
import 'package:feedtech/core/utils/spreadsheet.dart';
import 'package:feedtech/features/deals/domain/deal.dart';
import 'package:feedtech/features/deals/domain/payment.dart';
import 'package:feedtech/features/reports/domain/report.dart';

import '../support/fakes.dart';

const me = 'me';

Order order(String id, {required bool buying, required String other, required String company, String material = 'yellow_corn',
        required int qty, required int price, required String status, required DateTime at}) =>
    Order(
      id: id,
      negotiationId: 'n$id',
      buyerId: buying ? me : other,
      sellerId: buying ? other : me,
      buyerCompany: buying ? 'مصنع الأمل' : company,
      sellerCompany: buying ? company : 'مصنع الأمل',
      materialId: material,
      qty: qty,
      price: price,
      total: qty * price,
      payment: 'cash',
      deliveryDate: at.add(const Duration(days: 3)),
      place: 'السادات',
      status: status,
      createdAt: at,
      updatedAt: at.add(const Duration(hours: 2)),
    );

PaymentRecord paid(String id, List<int> amounts) => PaymentRecord(orderId: id, entries: [
      for (final (i, a) in amounts.indexed) PaymentEntry(amount: a, at: DateTime(2026, 11, 5 + i), method: 'cash'),
    ]);

/// November 2026: two purchases (one paid in part, one in full), a sale not yet paid and a cancelled sale.
ReportData november() {
  final o1 = order('o1', buying: true, other: 'a', company: 'شركة النور', qty: 10, price: 25000, status: 'confirmed', at: DateTime(2026, 11, 3, 10));
  final o2 = order('o2', buying: true, other: 'b', company: 'مصنع الفجر', material: 'soy_46', qty: 5, price: 20000, status: 'delivered', at: DateTime(2026, 11, 10));
  final o3 = order('o3', buying: false, other: 'c', company: 'مزرعة السلام', qty: 20, price: 26000, status: 'new', at: DateTime(2026, 11, 12));
  final o4 = order('o4', buying: false, other: 'a', company: 'شركة النور', material: 'soy_46', qty: 2, price: 21000, status: 'cancelled', at: DateTime(2026, 11, 15));
  return ReportData(business: 'مصنع الأمل', period: ReportPeriod.month(2026, 11), at: DateTime(2026, 12, 1, 9, 30), orders: [
    ReportOrder(order: o1, asBuyer: true, otherName: 'أحمد', otherGov: 'المنوفية', phone: '01011112222', pay: paid('o1', [100000])),
    ReportOrder(order: o2, asBuyer: true, otherName: 'سعيد', pay: paid('o2', [60000, 40000])),
    ReportOrder(order: o3, asBuyer: false, otherName: 'منى'),
    ReportOrder(order: o4, asBuyer: false),
  ]);
}

/// Works out "SUM(K2:K3)-SUMIF(Q2:Q3,"ملغاة",K2:K3)" or "SUM(T2:T3)" on the sheet's own rows, as Excel would.
num evaluate(String formula, XSheet s) {
  int col(String letters) => letters.codeUnits.fold(0, (n, c) => n * 26 + c - 64) - 1;
  num cell(List<Object?> row, int c) => switch (row[c]) { final num n => n, XCell(value: final num n) => n, _ => 0 };
  final m = RegExp(r'^SUM\(([A-Z]+)(\d+):[A-Z]+(\d+)\)(?:-SUMIF\(([A-Z]+)\d+:[A-Z]+\d+,"([^"]+)",[A-Z]+\d+:[A-Z]+\d+\))?$').firstMatch(formula)!;
  final rows = s.rows.sublist(int.parse(m[2]!) - 2, int.parse(m[3]!) - 1); // sheet row 2 is rows[0]
  return rows.fold<num>(0, (sum, r) => m[4] != null && r[col(m[4]!)] == m[5] ? sum : sum + cell(r, col(m[1]!)));
}

void main() {
  setUp(useFakes); // the product names

  test('TC-UNIT-095 periods: this and last month across the new year, a chosen range, the reminder key and file names', () {
    final jan = DateTime(2027, 1, 5);
    expect(ReportPeriod.lastMonth(jan), ReportPeriod.month(2026, 12));
    expect(ReportPeriod.thisMonth(jan).label, 'يناير 2027');
    expect(ReportPeriod.lastMonth(jan).key, '2026-12');
    final range = ReportPeriod.days(DateTime(2026, 11, 3), DateTime(2026, 12, 2));
    expect([range.key, range.wholeMonth, range.has(DateTime(2026, 12, 2, 23, 59)), range.has(DateTime(2026, 12, 3))],
        ['2026-11_2026-12', false, true, false]);
    expect(range.label, '3 نوفمبر 2026 – 2 ديسمبر 2026');
    expect(ReportPeriod.ofMonth('2026-11'), ReportPeriod.month(2026, 11));
    expect([ReportPeriod.ofMonth('2026-13'), ReportPeriod.ofMonth('report')], [null, null]);
    expect(reportFileName(' مصنع الأمل: للأعلاف ', ReportPeriod.month(2026, 11)), 'FeedTech_مصنع_الأمل_للأعلاف_2026-11.xlsx');
    expect(reportFileName('', ReportPeriod.month(2026, 11), ext: 'csv', sheet: 'المبيعات'), 'FeedTech_report_2026-11_المبيعات.csv');
    expect(exportName('orders', ReportPeriod.month(2026, 11)), 'feedtech-orders-2026-11.xlsx');
    expect(exportName('accounts', allTime), 'feedtech-accounts-all.xlsx');
  });

  test('TC-UNIT-096 the summary: bought, sold, net and tons without cancelled orders; status, payments, tops and days', () {
    final s = Summary.of(november(), today: DateTime(2026, 11, 20, 15));
    expect([s.bought.count, s.bought.value, s.bought.tons], [2, 350000, 15]);
    expect([s.sold.count, s.sold.value, s.sold.tons], [1, 520000, 20]);
    expect(s.net, 170000);
    expect([s.status('done').count, s.status('open').count, s.status('open').value, s.status('cancelled').value], [1, 2, 770000, 42000]);
    expect([s.paid, s.owe, s.received, s.owed], [200000, 150000, 0, 520000]);
    expect([for (final (id, t) in s.topProducts) (id, t.value)], [('yellow_corn', 770000), ('soy_46', 100000)]);
    expect([for (final (who, _) in s.topParties) who], ['مزرعة السلام', 'شركة النور', 'مصنع الفجر']);
    expect(s.days.length, 20); // up to today, not the end of the month
    expect([s.days[2].day, s.days[2].bought.count, s.days[2].bought.value], [DateTime(2026, 11, 3), 1, 250000]);
    expect(s.days[11].sold.value, 520000);
  });

  test('TC-UNIT-097 the workbook: five sheets, phones only where given, and SUM rows that match the summary', () {
    final d = november();
    final sheets = reportSheets(d, uid: me, link: (id) => 'https://app/?order=$id', today: DateTime(2026, 11, 30));
    expect([for (final s in sheets) s.name], ['ملخص', 'المشتريات', 'المبيعات', 'التفاوضات', 'إعلاناتي وطلباتي']);
    final buys = sheets[1], sells = sheets[2];
    expect(buys.columns[6].header, 'هاتف البائع');
    expect(sells.columns[6].header, 'هاتف المشتري');
    expect([for (final r in buys.rows.take(2)) r[6]], ['01011112222', null]);
    expect([for (final r in sells.rows.take(2)) r[6]], [null, null]);
    expect(buys.rows[0][2], DateTime(2026, 11, 3)); // still "confirmed": its last change was the confirmation
    expect([buys.rows[0][18], buys.rows[0][19], buys.rows[0][20]], ['مدفوع جزئياً', 100000, 150000]);
    expect((buys.rows[0][22] as XCell).formula, startsWith('HYPERLINK("https://app/?order=o1"'));
    final s = Summary.of(d, today: DateTime(2026, 11, 30));
    for (final (sheet, t, pay, left) in [(buys, s.bought, s.paid, s.owe), (sells, s.sold, s.received, s.owed)]) {
      final total = sheet.rows.last;
      expect(total.length, 21);
      expect((total[10] as XCell).formula, 'SUM(K2:K3)-SUMIF(Q2:Q3,"ملغاة",K2:K3)');
      expect([for (final c in [10, 12, 19, 20]) evaluate((total[c] as XCell).formula!, sheet)], [t.tons, t.value, pay, left]);
      expect([for (final c in [10, 12, 19, 20]) (total[c] as XCell).value], [t.tons, t.value, pay, left]);
      expect(sheet.filter, 'A1:W3'); // the totals row stays out of the filter
    }
    expect(sheets[3].rows.single.single, 'لا توجد مفاوضات بدون طلبية في هذه الفترة');
  });

  test('TC-UNIT-098 customers and suppliers: totals both ways, what is still open, newest first', () {
    final parties = partiesOf(november().orders);
    expect([for (final p in parties) p.company], ['شركة النور', 'مزرعة السلام', 'مصنع الفجر']);
    final nour = parties.first;
    expect([nour.boughtFrom, nour.soldTo, nour.iOwe, nour.theyOwe, nour.orders, nour.last], [250000, 0, 150000, 0, 1, DateTime(2026, 11, 15)]);
    expect([parties[1].soldTo, parties[1].theyOwe], [520000, 520000]);
    expect(partiesSheet(parties).rows.first, ['شركة النور', 1, 250000, 0, 150000, 0, DateTime(2026, 11, 15)]);
  });
}

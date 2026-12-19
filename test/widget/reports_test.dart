import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:feedtech/core/utils/spreadsheet.dart';
import 'package:feedtech/core/widgets/charts.dart';
import 'package:feedtech/features/deals/presentation/payment_widgets.dart';
import 'package:feedtech/features/market/domain/ad_import.dart';
import 'package:feedtech/features/market/presentation/import_ads_screen.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/reports/domain/report.dart';
import 'package:feedtech/features/reports/presentation/report_screens.dart';

import '../support/fakes.dart';
import '../support/screens.dart';
import '../unit/report_test.dart' show november, order;

Finder within(String key, String text) => find.descendant(of: byKey(key), matching: find.textContaining(text));

void main() {
  late ({
    FakeAds ads,
    FakeRequests requests,
    FakeDeals deals,
    FakeAuth auth,
    FakeProfiles profiles,
    FakeManualOtp otp,
    FakePayments payments,
    FakeReports reports,
  }) f;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    f = useFakes();
    Me.uid = 'me';
    Me.profile = const Business(id: 'me', company: 'مصنع الأمل', area: 'السادات', gov: 'المنوفية', role: 'both');
  });

  /// November's orders, as read for [p].
  ReportData dataFor(ReportPeriod p) => ReportData(business: 'مصنع الأمل', period: p, at: DateTime(2026, 12, 1), orders: november().orders);

  testWidgets('TC-WIDGET-064 export: this month by default, a clear message when the period has nothing, last month on tap',
      (tester) async {
    await show(tester, const ExportScreen());
    expect(find.text('هذا الشهر'), findsOneWidget);
    expect(find.text('FeedTech_\u200Bمصنع_\u200Bالأمل_\u200B\u200E${ReportPeriod.thisMonth().key}.xlsx'), findsOneWidget);
    await tapKey(tester, 'export-excel');
    expect(f.reports.asked, [ReportPeriod.thisMonth()]);
    expect(byKey('export-empty'), findsOneWidget);
    expect(find.text('لا توجد بيانات في هذه الفترة'), findsOneWidget);
    expect(savedFiles, isEmpty);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 1000)); // back up to the periods
    await settle(tester);
    await tapKey(tester, 'opt-1');
    expect(byKey('export-empty'), findsNothing);
    await tapKey(tester, 'export-excel');
    expect(f.reports.asked.last, ReportPeriod.lastMonth());
    await messageLeaves(tester);
  });

  testWidgets('TC-WIDGET-065 export: the Excel file and a CSV of one sheet, read once; the reminder opens last month',
      (tester) async {
    f.reports.data = dataFor(ReportPeriod.thisMonth());
    await show(tester, const ExportScreen());
    await tapKey(tester, 'export-excel');
    expect(savedFiles.single.$1, reportFileName('مصنع الأمل', ReportPeriod.thisMonth()));
    final buys = readXlsx(savedFiles.single.$2, sheet: 'المشتريات');
    expect(buys.first.take(2), ['رقم الطلبية', 'تاريخ الطلبية']);
    expect(buys[1][4], 'شركة النور');
    await messageLeaves(tester);
    await tapKey(tester, 'export-csv-1');
    expect(savedFiles.last.$1, reportFileName('مصنع الأمل', ReportPeriod.thisMonth(), ext: 'csv', sheet: 'المشتريات'));
    expect(String.fromCharCodes(savedFiles.last.$2), isNotEmpty);
    expect(f.reports.asked.length, 1); // the CSV uses what the Excel file read
    await messageLeaves(tester);

    await show(tester, ExportScreen(key: UniqueKey(), period: ReportPeriod.lastMonth()));
    f.reports.data = null;
    await tapKey(tester, 'export-excel');
    expect(f.reports.asked.last, ReportPeriod.lastMonth());
    await messageLeaves(tester);
  });

  testWidgets('TC-WIDGET-066 payments: record one, see what is left, delete it, add a private note', (tester) async {
    final o = order('o1', buying: true, other: 'a', company: 'شركة النور', qty: 10, price: 25000, status: 'confirmed', at: DateTime(2026, 11, 3));
    await show(tester, Scaffold(body: ListView(children: [PaymentPanel(order: o)])));
    expect(within('payment-panel', 'لم يُدفع'), findsOneWidget);
    expect(within('payment-panel', '250,000 جنيه'), findsNWidgets(1));
    expect(find.textContaining('لا يراه شركة النور'), findsOneWidget);

    await tapKey(tester, 'payment-add');
    await setNumber(tester, '100000');
    await tapKey(tester, 'chip-instapay');
    await tapKey(tester, 'payment-save');
    final (saved, record) = f.payments.saved.single;
    expect([saved.id, record.entries.single.amount, record.entries.single.method], ['o1', 100000, 'instapay']);
    expect(within('payment-panel', 'مدفوع جزئياً'), findsOneWidget);
    expect(within('payment-panel', '150,000 جنيه'), findsOneWidget);
    await messageLeaves(tester);

    await tapKey(tester, 'payment-delete-0');
    await tester.tap(find.text('احذف'));
    await settle(tester);
    expect(f.payments.records['o1']!.entries, isEmpty);
    expect(within('payment-panel', 'لم يُدفع'), findsOneWidget);

    await tapKey(tester, 'payment-note');
    await typeIn(tester, 'payment-note-field', 'شيك رقم 12 يستحق أول الشهر');
    await tapKey(tester, 'payment-note-save');
    expect(f.payments.records['o1']!.note, 'شيك رقم 12 يستحق أول الشهر');
    expect(within('payment-panel', 'شيك رقم 12'), findsOneWidget);
  });

  testWidgets('TC-WIDGET-067 month summary: bought, sold, net, paid and what is left, the chart, and other months',
      (tester) async {
    await show(tester, const MonthSummaryScreen());
    expect(byKey('month-empty'), findsOneWidget);
    f.reports.data = dataFor(ReportPeriod.thisMonth());
    await tapKey(tester, 'month-prev');
    expect(f.reports.asked.last, ReportPeriod.month(DateTime.now().year, DateTime.now().month - 1));
    expect(within('month-bought', '350,000'), findsOneWidget);
    expect(within('month-sold', '520,000'), findsOneWidget);
    expect(within('month-net', '170,000'), findsOneWidget);
    expect(within('month-paid', '200,000'), findsOneWidget);
    expect(within('month-owe', '150,000'), findsOneWidget);
    expect(within('month-owed', '520,000'), findsOneWidget);
    expect(find.byType(DayBars), findsOneWidget);
    await tapKey(tester, 'month-export');
    expect(savedFiles.single.$1, endsWith('.xlsx'));
    await messageLeaves(tester);
  });

  testWidgets('TC-WIDGET-068 customers and suppliers: each with totals and balance, searchable, to Excel', (tester) async {
    f.reports.orders = november().orders;
    await show(tester, const PartiesScreen());
    expect([byKey('party-a'), byKey('party-b'), byKey('party-c')].map((k) => k.evaluate().length), [1, 1, 1]);
    expect(within('party-a', 'عليك 150,000'), findsOneWidget);
    expect(within('party-c', 'لك 520,000'), findsOneWidget);
    await typeIn(tester, 'parties-search', 'النور');
    expect([byKey('party-a'), byKey('party-b'), byKey('party-c')].map((k) => k.evaluate().length), [1, 0, 0]);
    await tester.tap(find.text('إكسل'));
    await settle(tester);
    expect(savedFiles.single.$1, contains('عملائي_ومورديني'));
    expect(readXlsx(savedFiles.single.$2).length, 2); // the header and the one company shown
    await messageLeaves(tester);
  });

  testWidgets('TC-WIDGET-069 import ads: the template, each row checked with its errors, then the valid ones in one go',
      (tester) async {
    final file = writeXlsx([
      XSheet('الإعلانات', [for (final c in importColumns) XCol(c)], [
        ['ذرة صفراء', 'برازيلي', 'صب أرضه', 100, 10, 24000, 'كاش'],
        ['قمح', '', 'صب أرضه', 100, 10, 9000, 'كاش'],
      ]),
    ]);
    await show(tester, ImportAdsScreen(pick: () async => file));
    await tapKey(tester, 'import-template');
    expect(savedFiles.single.$1, importTemplateName);
    await messageLeaves(tester);
    await tapKey(tester, 'import-pick');
    expect(within('import-row-2', 'ذرة صفراء'), findsOneWidget);
    expect(within('import-row-3', 'المنتج "قمح" غير موجود'), findsOneWidget);
    expect(find.text('انشر الصالح فقط (1)'), findsOneWidget);
    await tapKey(tester, 'import-publish');
    await tester.tap(find.text('انشر'));
    await settle(tester);
    expect([for (final a in f.ads.published) (a.materialId, a.origin, a.area)], [('yellow_corn', 'برازيلي', 'السادات')]);
    await messageLeaves(tester);
  });
}

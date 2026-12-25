// The market: an ad card, the filters sheet, today's prices, and what shows when there is nothing or no connection.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/utils/dates.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/skeleton.dart';
import 'package:feedtech/features/market/domain/ad.dart';
import 'package:feedtech/features/market/domain/ad_search.dart';
import 'package:feedtech/features/market/presentation/market_screens.dart';
import 'package:feedtech/features/prices/presentation/prices_screens.dart';
import 'package:feedtech/features/profile/domain/me.dart';

import '../support/fakes.dart';
import '../support/screens.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    Me.clear();
    Verified.ids = {};
  });

  Ad live({String id = 'a', int? price = 25000, String sellerId = 'seller', Duration age = const Duration(hours: 3)}) =>
      testAd(id: id, price: price, sellerId: sellerId, age: age, at: DateTime.now());

  group('ad card', () {
    Future<void> card(WidgetTester t, Ad ad) => show(t, Scaffold(body: ListView(children: [AdCard(ad: ad)])));

    testWidgets('TC-WIDGET-025 shows the product, price, origin, packaging, seller, place, quantity and time', (t) async {
      useFakes();
      await card(t, live());
      for (final text in ['ذرة صفراء', '25,000 جنيه للطن', 'أرجنتيني', 'صب أرضه', 'المتحدة للحبوب', 'السادات، المنوفية · متاح 200 طن', 'نُشر منذ 3 ساعات']) {
        expect(find.text(text, findRichText: true), findsOneWidget, reason: text);
      }
      expect(find.byType(VerifiedBadge), findsNothing);
    });

    testWidgets('TC-WIDGET-026 a hidden price says "السعر عند الطلب"; a verified seller has the badge', (t) async {
      useFakes();
      Verified.ids = {'seller'};
      await card(t, live(price: null));
      expect(find.text('السعر عند الطلب'), findsOneWidget);
      expect(find.byType(VerifiedBadge), findsOneWidget);
    });

    testWidgets('TC-WIDGET-027 its owner sees how long it stays, and when it has ended', (t) async {
      useFakes();
      Me.uid = 'seller';
      await card(t, live(age: const Duration(hours: 21, minutes: 30)));
      expect(find.text('نشط · باقي ساعتين'), findsOneWidget);
      await card(t, live(age: const Duration(hours: 25)));
      expect(find.text('منتهي · لا يظهر في السوق'), findsOneWidget);
    });
  });

  group('filters sheet', () {
    late Future<AdFilters?> result;
    Future<void> sheet(WidgetTester t, AdFilters start) async {
      useFakes();
      await show(t, Scaffold(body: Builder(
          builder: (c) => TextButton(onPressed: () => result = showFilterSheet(c, start), child: const Text('open')))));
      await t.tap(find.text('open'));
      await settle(t);
    }

    testWidgets('TC-WIDGET-028 "تطبيق" returns what was chosen', (t) async {
      await sheet(t, const AdFilters(materialId: 'yellow_corn'));
      await tapKey(t, 'filter-gov');
      await tapKey(t, 'opt-الشرقية');
      await tapKey(t, 'filter-verified');
      await tapKey(t, 'filter-visible-price');
      await tapKey(t, 'range-جنيه-max');
      await tapKey(t, 'chip-برازيلي');
      await tapKey(t, 'chip-bulk');
      await tapKey(t, 'filter-apply');
      expect(await result, const AdFilters(
          materialId: 'yellow_corn', gov: 'الشرقية', verifiedOnly: true, visiblePriceOnly: true, maxPrice: 22000,
          origin: 'برازيلي', packaging: 'bulk'));
    });

    testWidgets('TC-WIDGET-029 "مسح الكل" keeps only the product; closing changes nothing', (t) async {
      const start = AdFilters(materialId: 'yellow_corn', origin: 'برازيلي', verifiedOnly: true);
      await sheet(t, start);
      await tapKey(t, 'filter-clear');
      expect(await result, const AdFilters(materialId: 'yellow_corn'));
      await t.tap(find.text('open'));
      await settle(t);
      await tapKey(t, 'sheet-close');
      expect(await result, isNull);
    });

    testWidgets('TC-WIDGET-030 closing the governorate list without choosing keeps the place', (t) async {
      const start = AdFilters(gov: 'الشرقية', area: 'العاشر من رمضان');
      await sheet(t, start);
      await tapKey(t, 'filter-gov');
      await t.tap(byKey('sheet-close').last); // the list, not the filters under it
      await settle(t);
      await tapKey(t, 'filter-apply');
      expect(await result, start);
    });

    testWidgets('TC-WIDGET-031 "كل المحافظات" clears the place', (t) async {
      await sheet(t, const AdFilters(gov: 'الشرقية', area: 'العاشر من رمضان'));
      await tapKey(t, 'filter-gov');
      await tapKey(t, 'opt-');
      await tapKey(t, 'filter-apply');
      expect(await result, const AdFilters());
    });

    testWidgets('TC-WIDGET-032 a range that ends below its start is explained and not applied until it is corrected', (t) async {
      await sheet(t, const AdFilters(minPrice: 25000, maxPrice: 20000));
      await tapKey(t, 'filter-apply');
      expect(find.text('الحد الأدنى أكبر من الحد الأعلى'), findsOneWidget); // still open
      await tapKey(t, 'range-جنيه-min'); // off
      await tapKey(t, 'filter-apply');
      expect(await result, const AdFilters(maxPrice: 20000));
    });
  });

  group('empty and error states', () {
    testWidgets('TC-WIDGET-033 a market without ads suggests posting a request', (t) async {
      useFakes();
      await show(t, const MarketScreen());
      expect(find.text('لا توجد عروض بهذه الشروط'), findsOneWidget);
      expect(find.text('اطلب بضاعة'), findsOneWidget);
    });

    testWidgets('TC-WIDGET-034 filters that hide every ad can be removed from the same place', (t) async {
      final f = useFakes()..ads.live = [live()];
      (deps.searches as FakeSearches).last = const AdFilters(origin: 'برازيلي');
      await show(t, const MarketScreen());
      expect(byKey('ad-a'), findsNothing);
      await t.tap(find.text('إزالة الفلاتر'));
      await settle(t);
      expect(byKey('ad-a'), findsOneWidget);
      expect(f.ads.published, isEmpty);
    });

    testWidgets('TC-WIDGET-035 no connection: says so, and "حاول مرة أخرى" loads the ads', (t) async {
      final f = useFakes()
        ..ads.live = [live()]
        ..ads.offline = true;
      await show(t, const MarketScreen());
      expect(find.text('تعذّر تحميل البيانات'), findsOneWidget);
      f.ads.offline = false;
      await t.tap(find.text('حاول مرة أخرى'));
      await settle(t);
      expect(find.text('تعذّر تحميل البيانات'), findsNothing);
      expect(byKey('ad-a'), findsOneWidget);
    });

    testWidgets('TC-WIDGET-036 one item: a skeleton while loading, a message when it no longer exists or fails', (t) async {
      Widget one(Stream<Ad?> s) => LiveOne<Ad>(s, key: UniqueKey(), builder: (_, a) => Text(a.id));
      await show(t, one(Stream.fromFuture(Completer<Ad?>().future)));
      expect(find.byType(SkeletonRows), findsOneWidget);
      await show(t, one(Stream.value(null)));
      expect(find.text('هذا العنصر لم يعد موجوداً'), findsOneWidget);
      await show(t, one(Stream.error('x')));
      expect(find.text('تعذّر تحميل البيانات'), findsOneWidget);
    });
  });

  group("today's prices", () {
    testWidgets('TC-WIDGET-037 the latest saved average and its change: no seller\'s price, and no ad is read', (t) async {
      final f = useFakes()..ads.live = [live(price: 21000), live(price: 29000)];
      (deps.prices as FakePrices).days = {
        'yellow_corn': {dayKey(dayFromToday(-1)): 24000, dayKey(dayFromToday(0)): 25000},
      };
      await show(t, Scaffold(body: ListView(children: const [TodayPricesSection()])));
      expect(find.text('25,000 جنيه للطن', findRichText: true), findsOneWidget);
      expect(find.text('1,000 (4.2%)'), findsNWidgets(2)); // the big figure and the product's row
      expect(find.text('متوسط اليوم'), findsNWidgets(2));
      // Single sellers' prices (the lowest and highest ad) never show; the chart's range is of daily averages.
      expect(find.textContaining('21,000'), findsNothing);
      expect(find.textContaining('29,000'), findsNothing);
      expect(find.textContaining('إعلان'), findsNothing);
      expect(f.ads.watched, isEmpty, reason: 'the free price index reads only prices/{id}');
    });

    testWidgets('TC-WIDGET-038 no saved average yet', (t) async {
      useFakes();
      await show(t, Scaffold(body: ListView(children: const [TodayPricesSection()])));
      expect(find.text('لا توجد أسعار مسجلة بعد'), findsOneWidget);
    });
  });
}

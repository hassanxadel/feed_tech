// "اعرض بضاعتك", step by step, with and without showing the price.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:feedtech/features/market/presentation/my_ads_screens.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/me.dart';

import '../support/fakes.dart';
import '../support/screens.dart';

/// From the first step to the price step.
Future<void> toPrice(WidgetTester t) async {
  await show(t, const AdFlow());
  await tapKey(t, 'product-yellow_corn');
  await next(t);
  await tapKey(t, 'opt-برازيلي');
  await next(t);
  await next(t); // specifications are optional
  await next(t); // 100 tons
  await next(t); // at least 10 tons
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Me.profile = Business.empty;
  });
  tearDown(Me.clear);

  Future<void> pickPlaceAndPublish(WidgetTester t) async {
    await tapKey(t, 'place-tile');
    await typeIn(t, 'place-search', 'السادات');
    await tapKey(t, 'city-المنوفية-السادات');
    await next(t);
    expect(find.text('انشر الإعلان'), findsOneWidget);
    await next(t);
  }

  testWidgets('TC-WIDGET-020 every step, then the ad is published with the answers', (t) async {
    final f = useFakes();
    await show(t, const AdFlow());
    expect(find.text('خطوة 1 من 9'), findsOneWidget);
    await tapKey(t, 'product-yellow_corn');
    await next(t);
    await next(t);
    expect(find.text('اختر المنشأ أو النوع'), findsOneWidget);
    await tapKey(t, 'opt-برازيلي');
    await next(t);
    await typeIn(t, 'ad-specs', 'رطوبة 13%');
    await next(t);
    await setNumber(t, '5');
    await next(t);
    await next(t);
    expect(find.text('خطوة 5 من 9'), findsOneWidget); // 10 tons at least, of only 5: refused
    await setNumber(t, '2');
    await next(t);
    await setNumber(t, '24,750');
    await next(t);
    await tapKey(t, 'opt-delivered');
    await tapKey(t, 'chip-3');
    await tapKey(t, 'pay-cash'); // the only one chosen: off
    await next(t);
    expect(find.text('اختر طريقة سداد واحدة على الأقل'), findsOneWidget);
    await tapKey(t, 'pay-transfer');
    await tapKey(t, 'pay-deferred');
    await next(t);
    await next(t);
    expect(find.text('اختر مكان البضاعة'), findsOneWidget);
    await pickPlaceAndPublish(t);

    final a = f.ads.published.single;
    expect([a.materialId, a.origin, a.specs, a.qty, a.minOrder, a.price], ['yellow_corn', 'برازيلي', 'رطوبة 13%', 5, 2, 24750]);
    expect([a.packaging, a.deliveryDays, a.area, a.gov], ['delivered', 3, 'السادات', 'المنوفية']);
    expect(a.payments, ['transfer', 'deferred']);
    expect(find.text('تم نشر إعلانك'), findsOneWidget);
  });

  testWidgets('TC-WIDGET-021 hiding the price: asked first, shown as "السعر عند الطلب", saved without a price', (t) async {
    final f = useFakes();
    await toPrice(t);
    await tapKey(t, 'ad-hide-price');
    await tapKey(t, 'action-false'); // "أظهر السعر": nothing changes
    expect(byKey('stepper-value'), findsOneWidget);

    await tapKey(t, 'ad-hide-price');
    await tapKey(t, 'action-true');
    expect(byKey('stepper-value'), findsNothing);
    await next(t);
    await next(t);
    await tapKey(t, 'place-tile');
    await typeIn(t, 'place-search', 'السادات');
    await tapKey(t, 'city-المنوفية-السادات');
    await next(t);
    expect(find.text('السعر عند الطلب'), findsOneWidget);
    await next(t);
    expect(f.ads.published.single.price, isNull);
  });

  testWidgets('TC-WIDGET-022 a hidden price can be shown again', (t) async {
    useFakes();
    await toPrice(t);
    await tapKey(t, 'ad-hide-price');
    await tapKey(t, 'action-true');
    await tapKey(t, 'ad-hide-price');
    expect(byKey('stepper-value'), findsOneWidget);
    expect(find.text('20,000'), findsOneWidget);
  });

  testWidgets('TC-WIDGET-023 two quick taps on "التالي" do not skip the origin', (t) async {
    useFakes().ads.delay = const Duration(milliseconds: 300);
    await show(t, const AdFlow());
    await tapKey(t, 'product-yellow_corn');
    await t.tap(byKey('step-next'));
    await t.tap(byKey('step-next'));
    await settle(t);
    expect(find.text('خطوة 2 من 9'), findsOneWidget);
  });

  testWidgets('TC-WIDGET-024 editing starts from the saved ad and keeps its id', (t) async {
    final f = useFakes();
    await show(t, AdFlow(edit: testAd(id: 'mine', price: 23000, qty: 150)));
    for (var i = 0; i < 8; i++) {
      await next(t);
    }
    expect(find.text('احفظ التعديلات'), findsOneWidget);
    await next(t);
    final a = f.ads.published.single;
    expect([a.price, a.qty, a.origin, a.area], [23000, 150, 'أرجنتيني', 'السادات']);
    await messageLeaves(t);
  });
}

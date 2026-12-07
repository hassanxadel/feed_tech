// "اطلب بضاعة", step by step: what each step asks, what it refuses, and what is sent at the end.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:feedtech/core/data/drafts.dart';
import 'package:feedtech/core/utils/dates.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/requests/presentation/requests_screens.dart';

import '../support/fakes.dart';
import '../support/screens.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(Me.clear);

  testWidgets('TC-WIDGET-014 every step, then the request is published with the answers', (t) async {
    final f = useFakes()
      ..ads.live = [testAd(id: 'a', at: DateTime.now(), price: 24000), testAd(id: 'b', at: DateTime.now(), price: 25000)];
    await show(t, const RequestFlow());
    expect(find.text('خطوة 1 من 10'), findsOneWidget);
    await tapKey(t, 'product-yellow_corn');
    await next(t);
    expect(find.text('إظهار الكل'), findsOneWidget); // any origin, chosen until another is picked
    await tapKey(t, 'opt-برازيلي');
    await tapKey(t, 'opt-null');
    await next(t);
    await setNumber(t, '١٢٠'); // Arabic digits
    await next(t);
    await typeIn(t, 'request-specs', 'رطوبة 14%');
    await next(t);
    await next(t);
    expect(find.text('اختر طريقة التعبئة والتسليم'), findsOneWidget);
    await tapKey(t, 'opt-bulk');
    await next(t);
    expect(find.textContaining('متوسط سعر ذرة صفراء اليوم 24,500'), findsOneWidget);
    await tapKey(t, 'stepper-quick-500'); // starts at today's average
    await next(t);
    await tapKey(t, 'day-7');
    await next(t);
    await next(t);
    expect(find.text('اختر المكان'), findsOneWidget); // no place in the profile
    await tapKey(t, 'place-tile');
    await typeIn(t, 'place-search', 'السادات');
    await tapKey(t, 'city-المنوفية-السادات');
    await next(t);
    await tapKey(t, 'opt-transfer');
    await next(t);
    for (final text in ['120 طن ذرة صفراء', 'أي منشأ', 'رطوبة 14%', 'صب أرضه', '25,000 جنيه للطن', 'تحويل بنكي']) {
      expect(find.text(text), findsOneWidget, reason: text); // the review shows every answer
    }
    expect(f.requests.published, isEmpty);
    await next(t);

    final r = f.requests.published.single;
    expect([r.materialId, r.origin, r.qty, r.specs], ['yellow_corn', null, 120, 'رطوبة 14%']);
    expect([r.packaging, r.budget, r.payment, r.area, r.gov], ['bulk', 25000, 'transfer', 'السادات', 'المنوفية']);
    expect(dayKey(r.deliveryDate), dayKey(dayFromToday(7)));
    expect(find.text('تم نشر طلبك'), findsOneWidget);
    expect(await Drafts.load('request'), isNull);
  });

  testWidgets('TC-WIDGET-015 a product with one origin does not ask for it', (t) async {
    useFakes();
    await show(t, const RequestFlow());
    await tapKey(t, 'product-soy_46');
    await next(t);
    expect(find.text('خطوة 2 من 9'), findsOneWidget);
    expect(find.textContaining('كم طناً تحتاج'), findsOneWidget);
  });

  testWidgets('TC-WIDGET-016 two quick taps on "التالي" move one step, not two', (t) async {
    useFakes().ads.delay = const Duration(milliseconds: 300);
    await show(t, const RequestFlow());
    await tapKey(t, 'product-yellow_corn');
    await t.tap(byKey('step-next'));
    await t.tap(byKey('step-next'));
    await settle(t);
    expect(find.text('خطوة 2 من 10'), findsOneWidget);
  });

  testWidgets('TC-WIDGET-017 when the market average cannot be read, the form still goes on', (t) async {
    final f = useFakes()..ads.offline = true;
    await show(t, const RequestFlow());
    await tapKey(t, 'product-yellow_corn');
    await next(t);
    expect(find.text('خطوة 2 من 10'), findsOneWidget);
    expect(f.requests.published, isEmpty);
  });

  void leftDaysAgo({required int step}) => SharedPreferences.setMockInitialValues({
        'draft:request': jsonEncode({
          'materialId': 'yellow_corn', 'packaging': 'bulk', 'budget': 24000, //
          'date': dayFromToday(-3).millisecondsSinceEpoch, '_step': step,
        })
      });

  testWidgets('TC-WIDGET-018 a form left days ago at the origin goes on: later answers are checked at their own step', (t) async {
    leftDaysAgo(step: 2);
    useFakes();
    await show(t, const RequestFlow());
    await next(t);
    expect(find.text('خطوة 3 من 10'), findsOneWidget);
  });

  testWidgets('TC-WIDGET-019 a form left days ago comes back; its past delivery day is refused and can be changed', (t) async {
    leftDaysAgo(step: 7);
    useFakes();
    await show(t, const RequestFlow());
    expect(find.text('استرجعنا ما كتبته سابقاً'), findsOneWidget);
    await next(t);
    expect(find.text('خطوة 7 من 10'), findsOneWidget); // refused
    await tapKey(t, 'day-custom'); // the date wheel opens on a day that can be chosen
    expect(t.takeException(), isNull);
    await tapKey(t, 'day-done');
    await next(t);
    expect(find.text('خطوة 8 من 10'), findsOneWidget);
  });
}

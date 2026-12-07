// Buyers: post a request ("اطلب بضاعة") and find goods in the market (search, filter, sort).

import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

void buyerFlows() {
  flow('TC-INT-002', 'a buyer posts a request through every step and matching sellers are told', (t) async {
    final buyer = await createUser(kind: 'factory', company: 'مصنع ${uniqueTag()}');
    final seller = await createUser(kind: 'supplier', company: 'مورد ${uniqueTag()}', materials: ['yellow_corn']);
    await launch(t);
    await signIn(t, buyer);
    final asks = await pushWillAsk();

    await tap(t, 'home-request');
    await tap(t, 'product-yellow_corn');
    await next(t);
    await tap(t, 'opt-null'); // "إظهار الكل": any origin
    await next(t);
    await setNumber(t, 120); // tons
    await next(t);
    await type(t, 'request-specs', 'رطوبة أقل من 14%');
    await next(t);
    await tap(t, 'opt-bulk');
    await next(t);
    await setNumber(t, 21000); // target price per ton
    await next(t);
    await tap(t, 'day-7');
    await next(t);
    await next(t); // place: the factory's own city, already filled in
    await tap(t, 'opt-transfer');
    await next(t);
    await next(t); // review → publish
    await answerPush(t, asks);
    await pumpUntil(t, byKey('done-primary'));

    final saved = await emu.where('requests', 'buyerId', buyer.uid);
    expect(saved, hasLength(1));
    final r = saved.single.$2;
    expect(r['materialId'], 'yellow_corn');
    expect(r['origin'], isNull);
    expect(r['qty'], 120);
    expect(r['specs'], 'رطوبة أقل من 14%');
    expect(r['packaging'], 'bulk');
    expect(r['budget'], 21000);
    expect(r['payment'], 'transfer');
    expect((r['area'], r['gov']), ('السادات', 'المنوفية'));
    final day = r['deliveryDate'] as DateTime, today = DateTime.now();
    expect(day.toLocal().difference(DateTime(today.year, today.month, today.day)).inDays, 7);

    // A seller of yellow corn gets a notification about it (Cloud Functions).
    final requestId = saved.single.$1.split('/').last;
    await eventually(t, () async {
      final got = await emu.where('notifications', 'to', seller.uid);
      return got.any((n) => n.$2['target'] == requestId) ? true : null;
    }, why: 'the seller to be notified of the new request');

    await tap(t, 'done-primary'); // "عرض طلبك والعروض" opens the request
    await pumpUntilGone(t, byKey('done-primary'));
  });

  flow('TC-INT-005', 'a buyer searches the market, hides "price on request" ads, and sorts by price and by nearest',
      (t) async {
    final tag = uniqueTag();
    final buyer = await createUser(kind: 'factory', company: 'مصنع $tag'); // in السادات, المنوفية
    final cairo = await createUser(kind: 'supplier', company: 'سوق $tag القاهرة', area: 'مدينة نصر', gov: 'القاهرة');
    final menofia = await createUser(kind: 'supplier', company: 'سوق $tag المنوفية');
    final hidden = await createUser(kind: 'supplier', company: 'سوق $tag سعر مخفي');
    final cheapFar = await createAd(cairo, price: 19000);
    final dearNear = await createAd(menofia, price: 21000);
    final onRequest = await createAd(hidden, price: null);

    await launch(t);
    await signIn(t, buyer);
    await tap(t, 'tab-1');
    await type(t, 'market-search', tag);
    // Cheapest first (the default), "price on request" after every priced ad. Cards are built as they come
    // near the screen, so each pair is compared once the lower card is reached.
    await waitAbove(t, 'ad-$cheapFar', 'ad-$dearNear', why: 'the cheaper ad first');
    await waitAbove(t, 'ad-$dearNear', 'ad-$onRequest', why: 'the hidden price after the priced ads');

    await tap(t, 'market-filter');
    await tap(t, 'filter-visible-price');
    await tap(t, 'filter-apply');
    await pumpUntilGone(t, byKey('ad-$onRequest'));
    await reveal(t, byKey('ad-$cheapFar'));
    await reveal(t, byKey('ad-$dearNear'));

    // Nearest: the seller in the buyer's own city comes before the cheaper one in Cairo.
    await tap(t, 'seg-near');
    await waitAbove(t, 'ad-$dearNear', 'ad-$cheapFar', why: 'the nearer seller to move up');
    await tap(t, 'seg-price');
    await waitAbove(t, 'ad-$cheapFar', 'ad-$dearNear', why: 'the cheaper seller to move up');
  });
}

// Sellers: post an ad ("اعرض بضاعتك") with a photo, update its price, and renew an expired ad.

import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

void sellerFlows() {
  flow('TC-INT-003', 'a seller posts an ad through every step, with a photo', (t) async {
    final seller = await createUser(kind: 'supplier', company: 'مورد ${uniqueTag()}');
    await launch(t);
    await signIn(t, seller);
    final asks = await pushWillAsk();

    await tap(t, 'home-sell');
    await tap(t, 'product-yellow_corn');
    await next(t);
    await tap(t, 'opt-برازيلي');
    await next(t);
    await type(t, 'ad-specs', 'بروتين 8%، رطوبة 13%');
    await next(t);
    await setNumber(t, 300); // tons for sale
    await next(t);
    await setNumber(t, 20); // smallest order
    await next(t);
    await setNumber(t, 19750); // price per ton
    await next(t);
    await tap(t, 'opt-delivered');
    await tap(t, 'chip-3'); // arrives within 3 days
    await next(t);
    await next(t); // place: the seller's own city
    await tap(t, 'ad-add-photo');
    await tap(t, 'action-ImageSource.gallery');
    await pumpUntil(t, byKeyPrefix('ad-photo-'));
    await next(t); // publish
    await answerPush(t, asks);
    await tap(t, 'done-primary'); // "عرض إعلانك"
    await pumpUntil(t, byKey('ad-owner-action'));

    final ads = await emu.where('ads', 'sellerId', seller.uid);
    expect(ads, hasLength(1));
    final (path, a) = ads.single;
    expect(a['materialId'], 'yellow_corn');
    expect(a['origin'], 'برازيلي');
    expect(a['specs'], 'بروتين 8%، رطوبة 13%');
    expect((a['qty'], a['minOrder'], a['price']), (300, 20, 19750));
    expect(a['hidePrice'], false);
    expect((a['packaging'], a['deliveryDays']), ('delivered', 3));
    expect(a['payments'], ['cash']);
    expect((a['area'], a['gov']), ('السادات', 'المنوفية'));
    expect(a['active'], true);
    final photos = a['photos'] as List;
    expect(photos, hasLength(1));
    expect((await emu.get('photos/${(photos.single as String).split('.').first}'))?['owner'], seller.uid);
    final life = (a['expiresAt'] as DateTime).difference(a['publishedAt'] as DateTime);
    expect(life.inMinutes, closeTo(24 * 60, 1), reason: 'an ad lasts 24 hours');
    final history = await emu.where('priceHistory', 'adId', path.split('/').last);
    expect([for (final h in history) h.$2['price']], [19750]);
  });

  flow('TC-INT-004', 'a seller updates an ad price (which renews it) and renews an expired ad', (t) async {
    final seller = await createUser(kind: 'supplier', company: 'مورد ${uniqueTag()}');
    final live = await createAd(seller, price: 20000, age: const Duration(hours: 5));
    final expired = await createAd(seller, price: 18000, age: const Duration(hours: 30));
    await launch(t);
    await signIn(t, seller);
    await tap(t, 'tab-2');
    await tap(t, 'seg-1'); // "إعلاناتي"

    final before = DateTime.now();
    await tap(t, 'my-ad-update-$live');
    await tap(t, 'stepper-quick-500'); // 20,000 → 20,500
    await tap(t, 'price-sheet-save');
    final updated = await eventually(t, () async {
      final a = await emu.get('ads/$live');
      return a?['price'] == 20500 ? a : null;
    }, why: 'the new price to be saved');
    expect((updated['expiresAt'] as DateTime).isAfter(before.add(const Duration(hours: 23))), isTrue,
        reason: 'a price update shows the ad for another 24 hours');
    final history = await emu.where('priceHistory', 'adId', live);
    expect([for (final h in history) h.$2['price']], contains(20500));

    // The expired ad offers "تجديد" (not a price update) until it is renewed.
    expect(byKey('my-ad-update-$expired'), findsNothing);
    await tap(t, 'my-ad-renew-$expired');
    final renewed = await eventually(t, () async {
      final a = await emu.get('ads/$expired');
      return (a?['expiresAt'] as DateTime?)?.isAfter(before.add(const Duration(hours: 23))) == true ? a : null;
    }, why: 'the expired ad to be renewed');
    expect(renewed['price'], 18000, reason: 'renewing keeps the price');
    await pumpUntil(t, byKey('my-ad-update-$expired')); // live again
  });
}

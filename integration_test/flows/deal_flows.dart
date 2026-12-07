// Deals: an offer on an ad, a counter-offer, agreement and the order; and the hidden-price question.

import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

/// Opens the ad [adId] the way a buyer finds it: market → search the seller's name → the ad card.
Future<void> openAdFromMarket(WidgetTester t, String search, String adId) async {
  await tap(t, 'tab-1');
  await type(t, 'market-search', search);
  await tap(t, 'ad-$adId');
}

/// Opens a negotiation from "طلباتي" → "المفاوضات".
Future<void> openDeal(WidgetTester t, String dealId) async {
  await tap(t, 'tab-2');
  await tap(t, 'orders-negotiations');
  await tap(t, 'deal-$dealId');
}

void dealFlows() {
  flow('TC-INT-006', 'offer, counter-offer, accept: the buyer completes the order and the seller confirms it', (t) async {
    final tag = uniqueTag();
    final buyer = await createUser(kind: 'factory', company: 'مصنع $tag');
    final seller = await createUser(kind: 'supplier', company: 'مورد $tag');
    final ad = await createAd(seller, price: 20000, qty: 200, minOrder: 10);

    // Buyer: "اعرض سعرك" on the ad.
    await launch(t);
    await signIn(t, buyer);
    final asks = await pushWillAsk();
    await openAdFromMarket(t, 'مورد $tag', ad);
    await tap(t, 'ad-make-offer');
    await setNumber(t, 19500);
    await next(t);
    await setNumber(t, 50);
    await next(t);
    await tap(t, 'day-2');
    await next(t);
    await next(t); // send
    await answerPush(t, asks);
    await pumpUntil(t, byKey('done-primary'));
    final (dealPath, deal) = (await eventually(t, () async {
      final l = await emu.where('negotiations', 'buyerId', buyer.uid);
      return l.isEmpty ? null : l.single;
    }, why: 'the offer to be saved'));
    final dealId = dealPath.split('/').last;
    expect((deal['sellerId'], deal['adId'], deal['status']), (seller.uid, ad, 'negotiating'));
    expect((deal['price'], deal['qty'], deal['lastBy']), (19500, 50, buyer.uid));

    // Seller: answers with another price.
    await signIn(t, seller);
    await openDeal(t, dealId);
    await tap(t, 'deal-counter');
    await setNumber(t, 19800);
    await tap(t, 'counter-send');
    await eventually(t, () async {
      final d = await emu.get(dealPath);
      return d?['price'] == 19800 && d?['lastBy'] == seller.uid ? true : null;
    }, why: 'the counter-offer to be saved');

    // Buyer: accepts the seller's price and sends the order.
    await signIn(t, buyer);
    await openDeal(t, dealId);
    await tap(t, 'deal-accept');
    await tap(t, 'confirm-yes');
    await eventually(t, () async => (await emu.get(dealPath))?['status'] == 'agreed' ? true : null,
        why: 'the deal to be agreed');
    await tap(t, 'deal-complete-order');
    await tap(t, 'order-send');
    final (orderPath, order) = await eventually(t, () async {
      final l = await emu.where('orders', 'parties', buyer.uid, op: 'ARRAY_CONTAINS');
      return l.isEmpty ? null : l.single;
    }, why: 'the order to be created');
    await pumpUntilGone(t, byKey('order-send')); // the app has finished saving and shows the order
    expect((order['negotiationId'], order['status']), (dealId, 'new'));
    expect((order['price'], order['qty']), (19800, 50));
    expect((await emu.get(dealPath))?['orderId'], orderPath.split('/').last);

    // Seller: confirms the order (after which each side sees the other's phone).
    await signIn(t, seller);
    await tap(t, 'tab-2');
    await tap(t, 'orders-orders');
    await tap(t, 'order-${orderPath.split('/').last}');
    await tap(t, 'order-move-confirmed');
    await eventually(t, () async => (await emu.get(orderPath))?['status'] == 'confirmed' ? true : null,
        why: 'the order to be confirmed');
  });

  flow('TC-INT-007', 'a buyer asks for a hidden price; only that buyer gets the seller\'s answer', (t) async {
    final tag = uniqueTag();
    final buyer = await createUser(kind: 'factory', company: 'مصنع $tag');
    final seller = await createUser(kind: 'supplier', company: 'مورد $tag');
    final ad = await createAd(seller, price: null); // "السعر عند الطلب"
    final requestId = '${ad}_${buyer.uid}';

    await launch(t);
    await signIn(t, buyer);
    final asks = await pushWillAsk();
    await openAdFromMarket(t, 'مورد $tag', ad);
    await tap(t, 'ad-ask-price');
    await answerPush(t, asks);
    await pumpUntil(t, byKey('ad-waiting-price'));
    final asked = (await emu.get('priceRequests/$requestId'))!;
    expect((asked['status'], asked['sellerId'], asked['buyerId']), ('asked', seller.uid, buyer.uid));

    // Seller: answers from "إعلاناتي".
    await signIn(t, seller);
    await tap(t, 'tab-2');
    await tap(t, 'seg-1');
    await tap(t, 'price-request-$requestId');
    await setNumber(t, 18350);
    await tap(t, 'price-answer-send');
    await eventually(t, () async => (await emu.get('priceRequests/$requestId'))?['status'] == 'answered' ? true : null,
        why: 'the answer to be saved');
    expect((await emu.get('priceRequests/$requestId'))?['price'], 18350);
    final stored = (await emu.get('ads/$ad'))!;
    expect((stored['price'], stored['hidePrice']), (null, true), reason: 'the answer never goes into the public ad');

    // Buyer: sees the answer and can make an offer at that price.
    await signIn(t, buyer);
    await openAdFromMarket(t, 'مورد $tag', ad);
    await tap(t, 'ad-offer-quote');
    await next(t); // the price step starts at the seller's answer
    await next(t);
    await next(t);
    final asksAgain = await pushWillAsk(); // signing in again starts the phone's questions afresh
    await next(t); // send
    await answerPush(t, asksAgain);
    final offer = await eventually(t, () async {
      final l = await emu.where('negotiations', 'buyerId', buyer.uid);
      return l.isEmpty ? null : l.single.$2;
    }, why: 'the offer at the quoted price');
    expect(offer['price'], 18350);
  });
}

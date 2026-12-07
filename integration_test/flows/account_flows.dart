// The notifications list, and the business's own profile and verification papers.

import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

void accountFlows() {
  flow('TC-INT-008', 'new offers and price requests show in the notifications list and open what they are about',
      (t) async {
    final tag = uniqueTag();
    final buyer = await createUser(kind: 'factory', company: 'مصنع $tag');
    final seller = await createUser(kind: 'supplier', company: 'مورد $tag');
    final ad = await createAd(seller, price: 20000);
    final hiddenAd = await createAd(seller, price: null);

    // Another business acts: an offer on one ad, a price request on the other (as the app writes them).
    final now = DateTime.now(), parties = [buyer.uid, seller.uid];
    final dealId = 'deal_$tag';
    await emu.set('negotiations/$dealId', {
      'buyerId': buyer.uid, 'sellerId': seller.uid, 'parties': parties, 'buyerCompany': buyer.company,
      'sellerCompany': seller.company, 'materialId': 'yellow_corn', 'specs': '', 'price': 19000, 'qty': 40,
      'deliveryDate': now.add(const Duration(days: 2)), 'payment': 'cash', 'place': buyer.area, 'note': '',
      'adId': ad, 'status': 'negotiating', 'lastBy': buyer.uid, 'createdAt': now, 'updatedAt': now,
    });
    await emu.set('negotiations/$dealId/steps/first',
        {'by': buyer.uid, 'kind': 'offer', 'price': 19000, 'qty': 40, 'note': '', 'at': now});
    final requestId = '${hiddenAd}_${buyer.uid}';
    await emu.set('priceRequests/$requestId', {
      'adId': hiddenAd, 'sellerId': seller.uid, 'buyerId': buyer.uid, 'parties': parties,
      'buyerCompany': buyer.company, 'sellerCompany': seller.company, 'materialId': 'yellow_corn',
      'status': 'asked', 'askedAt': now,
    });

    // Cloud Functions turn both into notifications for the seller.
    final notes = await eventually(t, () async {
      final l = await emu.where('notifications', 'to', seller.uid);
      return l.length >= 2 ? l : null;
    }, timeout: const Duration(seconds: 60), why: 'two notifications for the seller');
    String idOf(String target) => notes.firstWhere((n) => n.$2['target'] == target).$1.split('/').last;
    final offerNote = idOf(dealId), priceNote = idOf(requestId);
    expect(notes.every((n) => n.$2['read'] == false), isTrue);
    // One saved by an older version: words, but no title.
    final oldWords = 'تم تسليم طلبية $tag';
    await emu.set('notifications/old_$tag', {
      'to': seller.uid, 'type': 'order-delivered', 'text': oldWords, 'kind': 'order', 'target': '', 'read': true, 'at': now,
    });

    await launch(t);
    await signIn(t, seller);
    await tap(t, 'home-notifications');
    await pumpUntil(t, byKey('notification-$offerNote'));
    await pumpUntil(t, byKey('notification-$priceNote'));
    await pumpUntil(t, find.text(oldWords));

    await tap(t, 'notification-$offerNote'); // opens the negotiation, where the seller can answer
    await pumpUntil(t, byKey('deal-accept'));
    await eventually(t, () async => (await emu.get('notifications/$offerNote'))?['read'] == true ? true : null,
        why: 'the opened notification to be marked read');
    expect((await emu.get('notifications/$priceNote'))?['read'], false);
  });

  flow('TC-INT-009', 'a business edits its profile and sends its papers for verification', (t) async {
    final tag = uniqueTag();
    final u = await createUser(kind: 'trader', company: 'تاجر $tag');
    await launch(t);
    await signIn(t, u);

    await tap(t, 'tab-3');
    await tap(t, 'profile-edit');
    await type(t, 'profile-company', 'تاجر $tag للحبوب');
    await type(t, 'profile-about', 'نورد الذرة الصفراء وكسب الصويا');
    await tap(t, 'profile-save');
    await eventually(t, () async {
      final p = await emu.get('users/${u.uid}');
      return p?['company'] == 'تاجر $tag للحبوب' ? p : null;
    }, why: 'the profile to be saved');
    expect((await emu.get('users/${u.uid}'))?['about'], 'نورد الذرة الصفراء وكسب الصويا');

    await tap(t, 'profile-verify');
    await tap(t, 'paper-register');
    await tap(t, 'action-gallery');
    await tap(t, 'paper-taxCard');
    await tap(t, 'action-gallery');
    await tap(t, 'papers-send');
    await eventually(t, () async => (await emu.get('moderation/${u.uid}'))?['papers'] == 'sent' ? true : null,
        timeout: const Duration(seconds: 60), why: 'the papers to reach review');
    final files = await emu.files('verification/${u.uid}/');
    expect(files.toSet(), {'verification/${u.uid}/register', 'verification/${u.uid}/taxCard'});
  });
}

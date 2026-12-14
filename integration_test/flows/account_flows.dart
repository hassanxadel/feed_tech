// The notifications list, and the business's own profile and verification papers.

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/core/widgets/info_widgets.dart';

import '../../test/support/paper_photos.dart';
import '../support/harness.dart';

/// Adds a page on the open papers form as a user does: gallery, frame (as it is), wait while it is prepared.
Future<void> addPage(WidgetTester t, String slot, Uint8List photo) async {
  FakePhotoPicker.queue.add(photo);
  await tap(t, slot);
  await tap(t, 'action-gallery');
  final done = byKey('paper-frame-done');
  await pumpUntil(t, done);
  await waitFor(t, () => t.widget<FilledButton>(done).onPressed != null, why: 'the photo to open', timeout: const Duration(seconds: 60));
  await tap(t, 'paper-frame-done');
  await pumpUntil(t, find.descendant(of: byKey(slot), matching: find.textContaining('KB')), timeout: const Duration(seconds: 120));
}

/// The pages stored for [uid]: {id: (KB, width × height)}.
Future<Map<String, String>> storedPages(String uid) async => {
      for (final p in await emu.list('verification/$uid/files'))
        p.split('/').last: await emu.get(p).then((d) => '${((d!['sizeBytes'] as int) / 1024).round()} KB, ${d['width']}×${d['height']}'),
    };

/// Staff decide, writing what the dashboard writes (lib/admin/data.dart, decidePapers; the rules: tool/rules.test.mjs).
Future<void> decidePapers(String uid, {String? refuse}) async {
  final now = DateTime.now();
  await emu.patch('verification/$uid', {
    'status': refuse == null ? 'approved' : 'rejected', 'decidedAt': now, 'decidedBy': 'staff',
    if (refuse != null) 'rejectReason': refuse,
  });
  await emu.patch('users/$uid', {'verified': refuse == null, if (refuse == null) 'verifiedAt': now});
}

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
    await addPage(t, 'paper-taxCard-1', paperJpeg(1400, 1000, seed: 2));
    await addPage(t, 'paper-commercialRegister-1', paperJpeg(1000, 1400, seed: 3));
    await type(t, 'paper-number-taxCard', '١٢٣-٤٥٦-٧٨٩');
    await type(t, 'paper-number-commercialRegister', '40213');
    await tap(t, 'papers-send');
    final v = await eventually(t, () async {
      final v = await emu.get('verification/${u.uid}');
      return v?['status'] == 'pending' ? v : null;
    }, timeout: const Duration(seconds: 60), why: 'the papers to reach review');
    expect((v['taxNumber'], v['registerNumber']), ('123-456-789', '40213'));
    expect((await storedPages(u.uid)).keys.toSet(), {'taxCard_1', 'commercialRegister_1'});
  });

  flow('TC-INT-013', 'papers with a large photo: under review, refused with a reason, sent again, approved, '
      'and the badge everywhere', (t) async {
    final tag = uniqueTag();
    final seller = await createUser(kind: 'supplier', company: 'مورد $tag', materials: ['yellow_corn']);
    final buyer = await createUser(kind: 'factory', company: 'مصنع $tag');
    final ad = await createAd(seller, price: 20000);
    // A negotiation that ended in a confirmed order, so the badge can be seen on both and on the contact card.
    final now = DateTime.now(), parties = [buyer.uid, seller.uid], deal = 'deal_$tag', order = 'order_$tag';
    final both = {'buyerId': buyer.uid, 'sellerId': seller.uid, 'parties': parties, 'buyerCompany': buyer.company,
      'sellerCompany': seller.company, 'materialId': 'yellow_corn', 'specs': '', 'price': 19000, 'qty': 40,
      'deliveryDate': now.add(const Duration(days: 2)), 'payment': 'cash', 'place': buyer.area, 'createdAt': now, 'updatedAt': now};
    await emu.set('negotiations/$deal', {...both, 'note': '', 'adId': ad, 'status': 'agreed', 'lastBy': buyer.uid, 'orderId': order});
    await emu.set('orders/$order', {...both, 'negotiationId': deal, 'total': 760000, 'status': 'confirmed', 'updatedBy': seller.uid});
    await emu.set('orders/$order/contacts/${seller.uid}', {'phone': seller.e164});
    // A phone photo as the picker hands it over (3200 px, its largest), and a smaller one.
    final big = paperJpeg(3200, 2400, seed: 5), small = paperJpeg(1200, 1700, seed: 6);
    debugPrint('FEEDTECH_SIZE photo from the phone: ${(big.length / 1024).round()} KB, 3200×2400');

    await launch(t);
    await signIn(t, seller);
    await tap(t, 'tab-3');
    await pumpUntil(t, byKey('papers-status-none'));
    await shot(t, 'profile-not-sent');
    await tap(t, 'profile-verify');
    await shot(t, 'papers-form');
    await tap(t, 'papers-send'); // nothing yet: says what is missing
    await pumpUntil(t, find.text('أضف صورة البطاقة الضريبية'));
    await addPage(t, 'paper-taxCard-1', big);
    await addPage(t, 'paper-taxCard-2', small);
    await addPage(t, 'paper-commercialRegister-1', small);
    await type(t, 'paper-number-taxCard', '٢٢٠-٤١٥-٩٠٣');
    await type(t, 'paper-number-commercialRegister', '18452');
    await shot(t, 'papers-filled');
    await tap(t, 'papers-send');
    await pumpUntil(t, byKey('papers-status-review'), timeout: const Duration(seconds: 60));
    await shot(t, 'profile-under-review');
    final first = await storedPages(seller.uid);
    debugPrint('FEEDTECH_SIZE stored: $first');
    expect(first.keys.toSet(), {'taxCard_1', 'taxCard_2', 'commercialRegister_1'});
    expect(first['taxCard_1'], endsWith('1600×1200'));

    await decidePapers(seller.uid, refuse: 'صورة غير واضحة');
    await pumpUntil(t, find.text('السبب: صورة غير واضحة'));
    await t.ensureVisible(byKey('papers-status-rejected'));
    await t.pump(const Duration(milliseconds: 300)); // not pumpAndSettle: live lists never settle on a device
    await shot(t, 'profile-refused');
    await reveal(t, find.text(seller.company)); // the header, which a long page stops building once scrolled away
    expect(find.byType(VerifiedBadge), findsNothing);

    // Sent again, without the back this time: the old pages are replaced, not kept.
    await tap(t, 'profile-verify');
    await addPage(t, 'paper-taxCard-1', small);
    await addPage(t, 'paper-commercialRegister-1', small);
    await type(t, 'paper-number-taxCard', '220-415-903');
    await type(t, 'paper-number-commercialRegister', '18452');
    await tap(t, 'papers-send');
    await pumpUntil(t, byKey('papers-status-review'), timeout: const Duration(seconds: 60));
    expect((await storedPages(seller.uid)).keys.toSet(), {'taxCard_1', 'commercialRegister_1'});
    expect((await emu.get('verification/${seller.uid}'))?.containsKey('rejectReason'), isFalse);

    await decidePapers(seller.uid);
    await pumpUntil(t, byKey('papers-status-verified'));
    await reveal(t, find.byType(VerifiedBadge)); // under the name at the top of حسابي
    await shot(t, 'profile-verified');

    // Others see the badge from their next start: on the market card, the ad, the negotiation, the order, the number.
    await launch(t);
    await signIn(t, buyer);
    await tap(t, 'tab-1');
    await type(t, 'market-search', tag);
    await reveal(t, byKey('ad-$ad'));
    expect(find.descendant(of: byKey('ad-$ad'), matching: find.byType(VerifiedBadge)), findsOneWidget);
    await shot(t, 'market-badge');
    await tap(t, 'ad-$ad');
    await pumpUntil(t, find.byType(VerifiedBadge));
    await backToTabs(t);
    await tap(t, 'tab-2');
    await tap(t, 'orders-negotiations');
    await reveal(t, byKey('deal-$deal'));
    expect(find.descendant(of: byKey('deal-$deal'), matching: find.byType(VerifiedBadge)), findsOneWidget);
    await tap(t, 'deal-$deal');
    await pumpUntil(t, find.byType(VerifiedBadge));
    await backToTabs(t);
    await tap(t, 'tab-2');
    await tap(t, 'orders-orders');
    await reveal(t, byKey('order-$order'));
    expect(find.descendant(of: byKey('order-$order'), matching: find.byType(VerifiedBadge)), findsOneWidget);
    await tap(t, 'order-$order');
    await pumpUntil(t, find.text('رقم ${seller.company}'));
    expect(find.byType(VerifiedBadge), findsWidgets); // on the contact card too
    await shot(t, 'order-contact-badge');
  });
}

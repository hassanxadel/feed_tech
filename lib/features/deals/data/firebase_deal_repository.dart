// Negotiations and orders in Firestore: every write keeps the full history. The other side is told in the same
// batch, or by the Cloud Functions on Blaze (features/notifications/data/notify.dart).

import 'package:cloud_firestore/cloud_firestore.dart' hide Order;

import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/features/deals/domain/deal.dart';
import 'package:feedtech/features/deals/domain/deal_rules.dart';
import 'package:feedtech/features/notifications/data/notify.dart';
import 'package:feedtech/features/profile/domain/me.dart';

Deal dealFromDoc(Doc d) {
  final n = d.data()!;
  return Deal(
    id: d.id,
    buyerId: strOf(n['buyerId']),
    sellerId: strOf(n['sellerId']),
    buyerCompany: strOf(n['buyerCompany']),
    sellerCompany: strOf(n['sellerCompany']),
    materialId: strOf(n['materialId']),
    specs: n['specs'] is String ? n['specs'] as String : '',
    price: intOf(n['price']),
    qty: intOf(n['qty']),
    deliveryDate: timeOf(n['deliveryDate']),
    payment: strOf(n['payment']),
    place: strOf(n['place']),
    note: strOf(n['note']),
    requestId: n['requestId'] as String?,
    adId: n['adId'] as String?,
    orderId: n['orderId'] as String?,
    status: DealStatus.values.asNameMap()[n['status']] ?? DealStatus.negotiating,
    lastBy: strOf(n['lastBy']),
    updatedAt: timeOf(n['updatedAt'] ?? n['createdAt']),
    createdAt: timeOrNull(n['createdAt']),
  );
}

Order orderFromDoc(Doc d) {
  final o = d.data()!;
  return Order(
    id: d.id,
    negotiationId: strOf(o['negotiationId']),
    buyerId: strOf(o['buyerId']),
    sellerId: strOf(o['sellerId']),
    buyerCompany: strOf(o['buyerCompany']),
    sellerCompany: strOf(o['sellerCompany']),
    materialId: strOf(o['materialId']),
    specs: o['specs'] is String ? o['specs'] as String : '',
    qty: intOf(o['qty']),
    price: intOf(o['price']),
    total: intOf(o['total']),
    payment: strOf(o['payment']),
    deliveryDate: timeOf(o['deliveryDate']),
    place: strOf(o['place']),
    status: strOf(o['status']),
    createdAt: timeOf(o['createdAt']),
    updatedAt: timeOf(o['updatedAt'] ?? o['createdAt']),
    confirmedAt: timeOrNull(o['confirmedAt']),
  );
}

class FirebaseDealRepository implements DealRepository {
  final _deals = db.collection('negotiations');
  final _orders = db.collection('orders');

  @override
  Stream<List<Deal>> watchMine() => liveList(_deals.where('parties', arrayContains: authUid), dealFromDoc)
      .map((l) => l..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)));

  @override
  Stream<Deal?> watch(String id) => liveOne(_deals.doc(id), dealFromDoc);

  @override
  Stream<List<DealStep>> watchSteps(String dealId) => liveList(_deals.doc(dealId).collection('steps').orderBy('at'), (d) {
        final s = d.data();
        return DealStep(
          by: strOf(s['by']),
          kind: strOf(s['kind']),
          price: intOf(s['price']),
          qty: intOf(s['qty']),
          note: strOf(s['note']),
          at: timeOf(s['at']),
        );
      });

  /// Tells the other side what this batch changes, with the figures as it leaves them.
  void _tell(WriteBatch b, String id, String type, String kind, String target,
      {required (String, String) buyer, required (String, String) seller, required String materialId, required int price, required int qty}) {
    final byBuyer = authUid == buyer.$1; // (uid, company)
    addNotification(b, id, to: byBuyer ? seller.$1 : buyer.$1, type: type, kind: kind, target: target, figures: {
      'company': byBuyer ? buyer.$2 : seller.$2,
      'materialId': materialId,
      'price': price,
      'qty': qty,
      'toBuyer': !byBuyer,
    });
  }

  void _tellDeal(WriteBatch b, Deal d, String step, String type, int price, int qty) =>
      _tell(b, '${d.id}_$step', type, 'negotiation', d.id,
          buyer: (d.buyerId, d.buyerCompany), seller: (d.sellerId, d.sellerCompany), materialId: d.materialId, price: price, qty: qty);

  @override
  Future<String> start(DealInput v) async {
    final ref = _deals.doc(), step = ref.collection('steps').doc();
    final b = db.batch()
      ..set(ref, {
        'buyerId': v.buyerId,
        'sellerId': v.sellerId,
        'parties': [v.buyerId, v.sellerId],
        'buyerCompany': v.buyerCompany,
        'sellerCompany': v.sellerCompany,
        'materialId': v.materialId,
        'specs': v.specs,
        'price': v.price,
        'qty': v.qty,
        'deliveryDate': Timestamp.fromDate(v.deliveryDate),
        'payment': v.payment,
        'place': v.place,
        'note': v.note.trim(),
        if (v.requestId != null) 'requestId': v.requestId,
        if (v.adId != null) 'adId': v.adId,
        'status': 'negotiating',
        'lastBy': authUid,
        if (FeatureFlags.appNotifies) 'lastStep': step.id, // gives the notification its id
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      })
      ..set(step, {
        'by': authUid,
        'kind': 'offer',
        'price': v.price,
        'qty': v.qty,
        'note': v.note.trim(),
        'at': FieldValue.serverTimestamp(),
      });
    _tell(b, '${ref.id}_${step.id}', 'offer', 'negotiation', ref.id,
        buyer: (v.buyerId, v.buyerCompany), seller: (v.sellerId, v.sellerCompany), materialId: v.materialId, price: v.price, qty: v.qty);
    await b.commit();
    return ref.id;
  }

  @override
  Future<void> respond(Deal deal, DealAction action, {int? price, int? qty}) async {
    final status = nextStatus(deal.status, action, actorMadeLastOffer: deal.lastBy == authUid);
    if (status == null) throw StateError('not allowed: ${action.name} on ${deal.status.name}');
    final p = price ?? deal.price, q = qty ?? deal.qty;
    final ref = _deals.doc(deal.id), step = ref.collection('steps').doc();
    final b = db.batch()
      ..update(ref, {
        'status': status.name,
        'updatedAt': FieldValue.serverTimestamp(),
        if (FeatureFlags.appNotifies) 'lastStep': step.id,
        if (action == DealAction.counter) ...{'price': p, 'qty': q, 'lastBy': authUid},
      })
      ..set(step, {'by': authUid, 'kind': action.name, 'price': p, 'qty': q, 'at': FieldValue.serverTimestamp()});
    _tellDeal(b, deal, step.id, action.name, p, q);
    await b.commit();
  }

  /// The number the other side gets: the one in this account's contact record, saved at sign-up.
  Future<String> _myContact() async =>
      (await db.doc('users/$authUid/private/contact').get()).data()?['phone'] as String? ?? Me.phone;

  @override
  Future<String> placeOrder(Deal d, {required String payment, required DateTime deliveryDate, required String place}) async {
    final ref = _orders.doc(), phone = await _myContact();
    final b = db.batch()
      ..set(ref, {
        'negotiationId': d.id,
        'buyerId': d.buyerId,
        'sellerId': d.sellerId,
        'parties': [d.buyerId, d.sellerId],
        'buyerCompany': d.buyerCompany,
        'sellerCompany': d.sellerCompany,
        'materialId': d.materialId,
        'specs': d.specs,
        'qty': d.qty,
        'price': d.price,
        'total': d.qty * d.price,
        'payment': payment,
        'deliveryDate': Timestamp.fromDate(deliveryDate),
        'place': place.trim(),
        'status': 'new',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      })
      ..update(_deals.doc(d.id), {'orderId': ref.id, 'updatedAt': FieldValue.serverTimestamp()})
      // Each side's phone is shown to the other only after the seller confirms (see firestore.rules).
      ..set(ref.collection('contacts').doc(authUid), {'phone': phone});
    _tell(b, '${ref.id}_new', 'order-new', 'order', ref.id,
        buyer: (d.buyerId, d.buyerCompany), seller: (d.sellerId, d.sellerCompany), materialId: d.materialId, price: d.price, qty: d.qty);
    await b.commit();
    return ref.id;
  }

  @override
  Stream<List<Order>> watchOrders() => liveList(_orders.where('parties', arrayContains: authUid), orderFromDoc)
      .map((l) => l..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)));

  @override
  Stream<Order?> watchOrder(String id) => liveOne(_orders.doc(id), orderFromDoc);

  @override
  Future<void> moveOrder(Order o, String to) async {
    final ref = _orders.doc(o.id);
    // updatedBy: who moved it, for the other side's notification.
    final b = db.batch()..update(ref, {'status': to, 'updatedBy': authUid, 'updatedAt': FieldValue.serverTimestamp()});
    if (to == 'confirmed') b.set(ref.collection('contacts').doc(authUid), {'phone': await _myContact()});
    _tell(b, '${o.id}_$to', 'order-$to', 'order', o.id,
        buyer: (o.buyerId, o.buyerCompany), seller: (o.sellerId, o.sellerCompany), materialId: o.materialId, price: o.price, qty: o.qty);
    await b.commit();
    // The confirmation day, for reports and the order PDF. Apart from the batch, so that confirming still works under
    // rules that do not know the field yet; orders without it fall back to updatedAt.
    if (to == 'confirmed') ref.update({'confirmedAt': FieldValue.serverTimestamp()}).ignore();
  }

  @override
  Future<String?> contactOf(Order o, String uid) async =>
      (await _orders.doc(o.id).collection('contacts').doc(o.otherId(uid)).get()).data()?['phone'] as String?;
}

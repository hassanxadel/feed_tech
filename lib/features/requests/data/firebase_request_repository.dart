// Buyer requests in Firestore.

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/features/moderation/domain/moderation.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/requests/domain/buy_request.dart';

BuyRequest requestFromDoc(Doc d) {
  final r = d.data()!;
  return BuyRequest(
    id: d.id,
    buyerId: strOf(r['buyerId']),
    company: strOf(r['company']),
    area: strOf(r['area']),
    gov: strOf(r['gov']),
    materialId: strOf(r['materialId']),
    origin: r['origin'] as String?,
    qty: intOf(r['qty']),
    specs: r['specs'] is String ? r['specs'] as String : '',
    packaging: r['packaging'] as String?,
    budget: intOf(r['budget']),
    deliveryDate: timeOf(r['deliveryDate']),
    payment: strOf(r['payment']),
    notes: strOf(r['notes']),
    open: r['open'] == true,
    hidden: r['hidden'] == true,
    createdAt: timeOf(r['createdAt']),
  );
}

List<BuyRequest> _newest(List<BuyRequest> l) => l..sort((a, b) => b.createdAt.compareTo(a.createdAt));

/// Others' requests without the ones FeedTech hid or a business I blocked posted.
Stream<List<BuyRequest>> _visible(Stream<List<BuyRequest>> s) =>
    visibleOnly(s, owner: (r) => r.buyerId, hidden: (r) => r.hidden);

class FirebaseRequestRepository implements RequestRepository {
  final _requests = db.collection('requests');

  @override
  Stream<List<BuyRequest>> watchOpen() =>
      _visible(liveList(_requests.where('open', isEqualTo: true), requestFromDoc).map(_newest));

  @override
  Stream<List<BuyRequest>> watchMine() =>
      liveList(_requests.where('buyerId', isEqualTo: authUid), requestFromDoc).map(_newest);

  @override
  Stream<BuyRequest?> watch(String id) => liveOne(_requests.doc(id), requestFromDoc);

  @override
  Stream<List<BuyRequest>> watchSince(DateTime since) => _visible(liveList(
      _requests.where('createdAt', isGreaterThan: Timestamp.fromDate(since)).orderBy('createdAt', descending: true).limit(100),
      requestFromDoc));

  @override
  Future<String> publish(RequestInput v) async {
    final ref = _requests.doc();
    await ref.set({
      'buyerId': authUid,
      'company': Me.company,
      'area': v.area,
      'gov': v.gov,
      'materialId': v.materialId,
      'origin': v.origin, // null = any origin
      'qty': v.qty,
      'specs': v.specs.trim(),
      'packaging': v.packaging,
      'budget': v.budget,
      'deliveryDate': Timestamp.fromDate(v.deliveryDate),
      'payment': v.payment,
      'notes': v.notes.trim(),
      'open': true,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  @override
  Future<void> close(BuyRequest r) => _requests.doc(r.id).update({'open': false});

  @override
  Future<int> sellersOf(String materialId) async {
    final s = await db.collection('users').where('materials', arrayContains: materialId).get();
    return s.docs.where((d) => d.id != authUid && d.data()['role'] != 'buy').length;
  }
}

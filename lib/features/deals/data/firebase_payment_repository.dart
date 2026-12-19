// Each side's private payment record of an order: orderPayments/{orderId}_{uid}, readable and writable only by
// that uid (firestore.rules). orderAt is the order's date, so an export reads only the period's records.

import 'package:cloud_firestore/cloud_firestore.dart' hide Order;

import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/features/deals/domain/deal.dart';
import 'package:feedtech/features/deals/domain/payment.dart';

PaymentRecord paymentFromDoc(Doc d) {
  final p = d.data()!;
  return PaymentRecord(
    orderId: strOf(p['orderId']),
    note: strOf(p['note']),
    entries: [
      for (final e in (p['entries'] as List?) ?? const [])
        if (e is Map) PaymentEntry(amount: intOf(e['amount']), at: timeOf(e['at']), method: strOf(e['method'])),
    ]..sort((a, b) => a.at.compareTo(b.at)),
  );
}

class FirebasePaymentRepository implements PaymentRepository {
  final _all = db.collection('orderPayments');

  @override
  Stream<PaymentRecord?> watch(String orderId) => liveOne(_all.doc('${orderId}_$authUid'), paymentFromDoc);

  @override
  Future<void> save(Order o, PaymentRecord r) => _all.doc('${o.id}_$authUid').set({
        'owner': authUid,
        'orderId': o.id,
        'orderAt': Timestamp.fromDate(o.createdAt),
        'status': r.status(o),
        'paid': r.paid,
        'entries': [
          for (final e in r.entries) {'amount': e.amount, 'at': Timestamp.fromDate(e.at), 'method': e.method},
        ],
        'note': r.note.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

  @override
  Future<List<PaymentRecord>> mine({DateTime? from, DateTime? to}) async {
    Query<Json> q = _all.where('owner', isEqualTo: authUid);
    if (from != null) q = q.where('orderAt', isGreaterThanOrEqualTo: Timestamp.fromDate(from));
    if (to != null) q = q.where('orderAt', isLessThan: Timestamp.fromDate(to));
    return [for (final d in (await q.get()).docs) paymentFromDoc(d)];
  }
}

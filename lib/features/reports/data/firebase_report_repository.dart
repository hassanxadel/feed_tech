// What an export reads: only this business's own records, each query limited to the period and served by an index
// (firestore.indexes.json), never a whole collection. What it adds to each order (the other side's name and
// governorate, origin and packaging from the ad or request, the phone of a confirmed order) is one read per
// document, made once per export.

import 'package:cloud_firestore/cloud_firestore.dart' hide Order;

import 'package:feedtech/core/constants/egypt_places.dart';
import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/features/deals/data/firebase_deal_repository.dart';
import 'package:feedtech/features/deals/data/firebase_payment_repository.dart';
import 'package:feedtech/features/deals/domain/deal.dart';
import 'package:feedtech/features/deals/domain/payment.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/reports/domain/report.dart';

class FirebaseReportRepository implements ReportRepository {
  final _payments = FirebasePaymentRepository();

  @override
  Future<ReportData> load(ReportPeriod p, {bool full = true, void Function(double)? progress}) async {
    final uid = authUid;
    Query<Json> inPeriod(Query<Json> q) => q
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(p.start))
        .where('createdAt', isLessThan: Timestamp.fromDate(p.end));
    final r = await Future.wait([
      inPeriod(db.collection('orders').where('parties', arrayContains: uid)).get(),
      inPeriod(db.collection('negotiations').where('parties', arrayContains: uid)).get(),
      inPeriod(db.collection('ads').where('sellerId', isEqualTo: uid)).get(),
      inPeriod(db.collection('requests').where('buyerId', isEqualTo: uid)).get(),
    ]);
    progress?.call(0.3);
    final orders = r[0].docs.map(orderFromDoc).toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final deals = r[1].docs.map(dealFromDoc).toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final pays = await _paysOf(from: p.start, to: p.end);
    progress?.call(0.45);
    final rows = full
        ? await _enrich(orders, pays, {for (final d in deals) d.id: d})
        : [for (final o in orders) ReportOrder(order: o, asBuyer: o.buyerId == uid, pay: pays[o.id])];
    progress?.call(0.8);
    final open = [for (final d in deals) if (d.orderId == null) d];
    final steps = full ? await Future.wait([for (final d in open) _count('negotiations/${d.id}/steps')]) : [for (final _ in open) 0];
    int offers(String field, String id) => deals.where((d) => (field == 'ad' ? d.adId : d.requestId) == id).length;
    final now = DateTime.now();
    final listings = [
      for (final d in r[2].docs)
        ReportListing(
          isAd: true,
          materialId: strOf(d['materialId']),
          origin: strOf(d.data()['origin']),
          packaging: strOf(d.data()['packaging']),
          price: d.data()['hidePrice'] == true ? null : (d.data()['price'] as num?)?.toInt(),
          qty: intOf(d['qty']),
          open: d.data()['active'] != false && timeOf(d.data()['expiresAt']).isAfter(now),
          createdAt: timeOf(d['createdAt']),
          offers: offers('ad', d.id),
        ),
      for (final d in r[3].docs)
        ReportListing(
          isAd: false,
          materialId: strOf(d['materialId']),
          origin: strOf(d.data()['origin']),
          packaging: strOf(d.data()['packaging']),
          price: (d.data()['budget'] as num?)?.toInt(),
          qty: intOf(d['qty']),
          open: d.data()['open'] != false,
          createdAt: timeOf(d['createdAt']),
          offers: offers('request', d.id),
        ),
    ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    progress?.call(1);
    return ReportData(
      business: Me.company,
      period: p,
      at: now,
      orders: rows,
      deals: [for (final (i, d) in open.indexed) ReportDeal(d, steps[i])],
      listings: listings,
    );
  }

  @override
  Future<List<ReportOrder>> allOrders() async {
    final uid = authUid;
    final docs = (await db.collection('orders').where('parties', arrayContains: uid).get()).docs;
    final pays = await _paysOf();
    return [
      for (final d in docs)
        if (orderFromDoc(d) case final o) ReportOrder(order: o, asBuyer: o.buyerId == uid, pay: pays[o.id]),
    ];
  }

  /// My payment records by order. Without them (rules not yet published) the export still works, as unpaid.
  Future<Map<String, PaymentRecord>> _paysOf({DateTime? from, DateTime? to}) async {
    try {
      return {for (final x in await _payments.mine(from: from, to: to)) x.orderId: x};
    } on FirebaseException {
      return const {};
    }
  }

  Future<List<ReportOrder>> _enrich(List<Order> orders, Map<String, PaymentRecord> pays, Map<String, Deal> deals) async {
    final cache = <String, Future<Json?>>{};
    // A document that is gone or not readable leaves its columns empty rather than stopping the export.
    Future<Json?> read(String path) => cache[path] ??= db.doc(path).get().then((d) => d.data(), onError: (Object _) => null);
    final uid = authUid;
    return Future.wait([
      for (final o in orders)
        () async {
          final other = o.otherId(uid);
          final deal = deals[o.negotiationId];
          final nego = deal == null ? await read('negotiations/${o.negotiationId}') : null;
          final adId = deal?.adId ?? nego?['adId'] as String?, requestId = deal?.requestId ?? nego?['requestId'] as String?;
          final from = adId != null ? await read('ads/$adId') : (requestId != null ? await read('requests/$requestId') : null);
          final profile = await read('users/$other');
          // The rules show the other side's number only once the seller has confirmed, as on the order screen.
          final contact = o.status == 'confirmed' || o.status == 'delivered' ? await read('orders/${o.id}/contacts/$other') : null;
          return ReportOrder(
            order: o,
            asBuyer: o.buyerId == uid,
            otherName: strOf(profile?['name']),
            otherGov: strOf(profile?['gov']).isNotEmpty ? strOf(profile?['gov']) : govOf(strOf(profile?['area'])),
            phone: strOf(contact?['phone']),
            origin: strOf(from?['origin']),
            packaging: strOf(from?['packaging']),
            pay: pays[o.id],
          );
        }(),
    ]);
  }

  Future<int> _count(String path) async {
    try {
      return (await db.collection(path).count().get()).count ?? 0;
    } on FirebaseException {
      return 0;
    }
  }
}

// Firestore queries and small helpers for reading deals.

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:feedtech/features/market/domain/market_rules.dart';
import 'package:feedtech/core/data/firebase.dart';

/// Ads that have not expired. The cut-off is the start of the current hour, so the query stays the same
/// (and shares one listener) for an hour; screens drop the last few expired ones with [isLive].
Query<Json> get liveAdsQuery {
  final n = DateTime.now();
  return db.collection('ads').where('expiresAt', isGreaterThan: Timestamp.fromDate(DateTime(n.year, n.month, n.day, n.hour)));
}

List<QDoc> liveOnly(Iterable<QDoc> ads) {
  final now = DateTime.now();
  return ads.where((a) => isLive(a.data(), now)).toList();
}

Query<Json> get myAdsQuery => db.collection('ads').where('sellerId', isEqualTo: myUid);
Query<Json> get openRequests => db.collection('requests').where('open', isEqualTo: true);
Query<Json> get myRequestsQuery => db.collection('requests').where('buyerId', isEqualTo: myUid);
Query<Json> get myNegotiations => db.collection('negotiations').where('parties', arrayContains: myUid);
Query<Json> get myOrders => db.collection('orders').where('parties', arrayContains: myUid);
Query<Json> get myNotifications => db.collection('notifications').where('to', isEqualTo: myUid);
Query<Json> get myPriceRequests => db.collection('priceRequests').where('parties', arrayContains: myUid);

/// Newest first by a timestamp field (pending server times count as now).
List<QDoc> newest(Iterable<QDoc> docs, [String field = 'createdAt']) =>
    docs.toList()..sort((a, b) => timeOf(b.data()[field]).compareTo(timeOf(a.data()[field])));

bool myTurn(Json n) => n['status'] == 'negotiating' && n['lastBy'] != myUid;
String otherCompany(Json d) => d['buyerId'] == myUid ? d['sellerCompany'] as String : d['buyerCompany'] as String;
String otherId(Json d) => (d['buyerId'] == myUid ? d['sellerId'] : d['buyerId']) as String;

/// Price requests on my hidden-price ads that still need my answer.
bool waitingForMyPrice(Json r) => r['sellerId'] == myUid && r['status'] == 'asked';

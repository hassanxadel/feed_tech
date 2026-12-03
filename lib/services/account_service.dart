// Deleting an account and the data that belongs to it (required by the App Store and Google Play).

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:feedtech/services/drafts_service.dart';
import 'package:feedtech/services/firebase_service.dart';
import 'package:feedtech/services/verification_service.dart';

/// Thrown when the PIN typed to confirm the deletion is wrong.
class WrongPin implements Exception {}

/// True while an account is being deleted, so the app does not offer sign-up for the vanished profile.
bool deletingAccount = false;

/// Deletes everything this user owns, then the sign-in itself.
///
/// Kept on purpose: negotiations and orders, because they are also the other company's records.
/// The user's phone number is removed from those orders, and the profile they point to is deleted.
Future<void> deleteMyAccount(String pin) async {
  final user = FirebaseAuth.instance.currentUser!;
  try {
    // Firebase only deletes a sign-in that was confirmed recently, and it proves this is the owner.
    await user.reauthenticateWithCredential(EmailAuthProvider.credential(email: user.email!, password: pin));
  } on FirebaseAuthException catch (e) {
    if (e.code == 'wrong-password' || e.code == 'invalid-credential' || e.code == 'invalid-login-credentials') {
      throw WrongPin();
    }
    rethrow;
  }
  deletingAccount = true;
  try {
    await _deleteData(user.uid);
    await deletePapers(user.uid); // the commercial register and tax card in Cloud Storage
    await Drafts.clearAll();
    await user.delete();
  } finally {
    deletingAccount = false;
  }
}

Future<void> _deleteData(String uid) async {
  Future<List<DocumentReference<Json>>> refs(Query<Json> q) async =>
      [for (final d in (await q.get()).docs) d.reference];
  final orders = await db.collection('orders').where('parties', arrayContains: uid).get();
  final doomed = <DocumentReference<Json>>[
    ...await refs(db.collection('ads').where('sellerId', isEqualTo: uid)),
    ...await refs(db.collection('priceHistory').where('sellerId', isEqualTo: uid)),
    ...await refs(db.collection('requests').where('buyerId', isEqualTo: uid)),
    ...await refs(db.collection('priceRequests').where('parties', arrayContains: uid)),
    ...await refs(db.collection('notifications').where('to', isEqualTo: uid)),
    ...await refs(db.collection('photos').where('owner', isEqualTo: uid)),
    ...await refs(db.collection('users/$uid/private')),
    moderationOf(uid), // papers status and staff reasons
    for (final o in orders.docs) o.reference.collection('contacts').doc(uid),
    db.doc('users/$uid'),
  ];
  // A batch holds at most 500 writes.
  for (var i = 0; i < doomed.length; i += 450) {
    final b = db.batch();
    for (final r in doomed.skip(i).take(450)) {
      b.delete(r);
    }
    await b.commit();
  }
}

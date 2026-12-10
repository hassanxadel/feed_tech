// Sign-in, the public profile, the papers sent for verification, and account deletion.
//
// Sign-in is phone number + a 6-digit PIN the user chooses (no SMS: SMS sign-in needs the Blaze plan).
// Firebase email/password sign-in is used underneath; the phone becomes a hidden login name.
// shortcut: phone numbers are not verified by SMS; switch to phone auth after upgrading to Blaze.
//
// Verification: the commercial register and the tax card (a photo or a PDF) go to Cloud Storage under
// verification/{uid}/, which only the business and FeedTech staff can open (storage.rules). Staff decide in
// the admin dashboard (lib/admin). moderation/{uid} (business + staff only): papers = sent | approved |
// rejected, papersAt, papersReason, suspendReason. users/{uid} (public) has only verified and suspended.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'package:feedtech/core/data/drafts.dart';
import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/core/data/photo_store.dart';
import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/features/profile/domain/account.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/me.dart';

/// Nobody can own a `.invalid` domain (RFC 2606), so a password reset for this name can reach no one.
String loginName(String e164) => '${e164.substring(1)}@phone.feedtech.invalid';

class FirebaseAuthRepository implements AuthRepository {
  final _auth = FirebaseAuth.instance;

  Future<void> _wrap(Future<void> Function() f) async {
    try {
      await f();
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(e.code);
    }
  }

  @override
  Stream<String?> watchUser() => _auth.authStateChanges().map((u) => u?.uid);

  @override
  String? get uid => _auth.currentUser?.uid;

  @override
  String get phone {
    final u = _auth.currentUser;
    final login = u?.email ?? '';
    return u?.phoneNumber ?? (login.contains('@') ? '+${login.split('@').first}' : '');
  }

  @override
  Future<void> signIn(String e164, String pin) =>
      _wrap(() => _auth.signInWithEmailAndPassword(email: loginName(e164), password: pin));

  @override
  Future<void> createAccount(String e164, String pin) =>
      _wrap(() => _auth.createUserWithEmailAndPassword(email: loginName(e164), password: pin));

  @override
  Future<void> signOut() async {
    await Drafts.clearAll();
    await _auth.signOut();
  }
}

Business businessFromDoc(Doc d) {
  final m = d.data()!;
  final role = (m['role'] ?? 'both') as String;
  return Business(
    id: d.id,
    company: strOf(m['company']),
    name: strOf(m['name']),
    area: strOf(m['area']),
    gov: strOf(m['gov']),
    logo: m['logo'] as String?,
    // Profiles made before `kind` existed only have `role`.
    kind: (m['kind'] as String?) ?? switch (role) { 'buy' => 'factory', 'sell' => 'supplier', _ => 'trader' },
    role: role,
    verified: m['verified'] == true,
    suspended: m['suspended'] == true,
    materials: strings(m['materials']),
    gallery: strings(m['gallery']),
    years: intOf(m['years']),
    about: strOf(m['about']),
  );
}

class FirebaseProfileRepository implements ProfileRepository {
  @override
  bool deleting = false;

  DocumentReference<Json> get _me => db.doc('users/$authUid');
  DocumentReference<Json> _review(String uid) => db.doc('moderation/$uid');
  Reference _paper(String uid, String key) => FirebaseStorage.instance.ref('verification/$uid/$key');

  Json _fields(BusinessInput v) => {
        'company': v.company.trim(),
        'name': v.name.trim(),
        'area': v.area,
        'gov': v.gov,
        'kind': v.kind,
        'role': v.role,
        'years': v.years,
        'about': v.about.trim(),
        'materials': v.materials,
        'logo': v.logo,
      };

  @override
  Stream<Business?> watch(String uid) => liveOne(db.doc('users/$uid'), businessFromDoc);

  /// Sign-up also asks for activation: the account waits as pending until staff activate it.
  @override
  Future<void> create(BusinessInput v) => (db.batch()
        ..set(_me, {..._fields(v), 'gallery': <String>[], 'createdAt': FieldValue.serverTimestamp()})
        ..set(db.doc('users/$authUid/private/contact'), {'phone': Me.phone})
        ..set(db.doc('accounts/$authUid'), {
          'accountStatus': AccountStatus.pending.name,
          'createdAt': FieldValue.serverTimestamp(),
          'statusUpdatedAt': FieldValue.serverTimestamp(),
        }))
      .commit();

  @override
  Future<List<String>> supportContacts() async {
    final d = (await db.doc('config/app').get()).data() ?? const {};
    return [
      for (final k in ['supportPhone', 'supportEmail'])
        if ((d[k] as String? ?? '').trim().isNotEmpty) (d[k] as String).trim(),
    ];
  }

  @override
  Stream<Account?> watchAccount(String uid) => db
      .doc('accounts/$uid')
      .snapshots(includeMetadataChanges: true)
      .where((s) => !s.metadata.isFromCache) // only what the server says, never a copy kept on the phone
      .map((s) => s.exists
          ? Account(Account.statusOf(s.data()!['accountStatus']),
              expiresAt: (s.data()!['expiresAt'] as Timestamp?)?.toDate())
          : null);

  @override
  Future<void> update(BusinessInput v) => _me.update(_fields(v));

  @override
  Future<void> addToGallery(String photoId) => _me.update({
        'gallery': FieldValue.arrayUnion([photoId])
      });

  @override
  Future<void> removeFromGallery(String photoId) async {
    await _me.update({
      'gallery': FieldValue.arrayRemove([photoId])
    });
    deletePhotos([photoId]);
  }

  @override
  Stream<Review?> watchReview() => liveOne(_review(authUid), (d) {
        final r = d.data()!;
        return Review(
          papers: r['papers'] as String?,
          papersReason: r['papersReason'] as String?,
          suspendReason: r['suspendReason'] as String?,
        );
      });

  @override
  Future<void> uploadPapers(Map<String, PaperFile> files, {void Function(double)? onProgress}) async {
    final total = files.values.fold<int>(0, (n, f) => n + f.bytes.length);
    var done = 0;
    for (final e in files.entries) {
      final task = _paper(authUid, e.key).putData(e.value.bytes, SettableMetadata(contentType: e.value.type));
      final sub = task.snapshotEvents.listen((s) => onProgress?.call((done + s.bytesTransferred) / total));
      try {
        await task;
      } finally {
        await sub.cancel();
      }
      done += e.value.bytes.length;
    }
  }

  /// Puts the business in the review queue; a new sending clears an old refusal reason.
  @override
  Future<void> sendPapers() => _review(authUid).set(
      {'papers': 'sent', 'papersAt': FieldValue.serverTimestamp(), 'papersReason': FieldValue.delete()},
      SetOptions(merge: true));

  /// Badges are extra: if the read fails, the app still opens, just without them.
  @override
  Future<Set<String>> verifiedIds() => db
      .collection('users')
      .where('verified', isEqualTo: true)
      .get()
      .then((s) => {for (final d in s.docs) d.id}, onError: (Object _) => <String>{});

  /// Kept on purpose: negotiations and orders, because they are also the other company's records.
  /// The user's phone number is removed from those orders, and the profile they point to is deleted.
  @override
  Future<void> deleteAccount(String pin) async {
    final user = FirebaseAuth.instance.currentUser!;
    try {
      // Firebase only deletes a sign-in that was confirmed recently, and it proves this is the owner.
      await user.reauthenticateWithCredential(EmailAuthProvider.credential(email: user.email!, password: pin));
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(e.code);
    }
    deleting = true;
    try {
      await _deleteData(user.uid);
      // The papers in Cloud Storage. A missing file is not an error.
      if (FeatureFlags.papers) {
        await Future.wait([for (final k in papers.keys) _paper(user.uid, k).delete().then((_) {}, onError: (Object _) {})]);
      }
      await Drafts.clearAll();
      await user.delete();
    } finally {
      deleting = false;
    }
  }

  Future<void> _deleteData(String uid) async {
    Future<List<DocumentReference<Json>>> refs(Query<Json> q) async => [for (final d in (await q.get()).docs) d.reference];
    final orders = await db.collection('orders').where('parties', arrayContains: uid).get();
    final doomed = <DocumentReference<Json>>[
      ...await refs(db.collection('ads').where('sellerId', isEqualTo: uid)),
      ...await refs(db.collection('priceHistory').where('sellerId', isEqualTo: uid)),
      ...await refs(db.collection('requests').where('buyerId', isEqualTo: uid)),
      ...await refs(db.collection('priceRequests').where('parties', arrayContains: uid)),
      ...await refs(db.collection('notifications').where('to', isEqualTo: uid)),
      ...await refs(db.collection('photos').where('owner', isEqualTo: uid)),
      ...await refs(db.collection('users/$uid/private')),
      ...await refs(db.collection('users/$uid/searches')),
      _review(uid),
      for (final o in orders.docs) o.reference.collection('contacts').doc(uid),
      db.doc('users/$uid'),
      db.doc('accounts/$uid'),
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
}

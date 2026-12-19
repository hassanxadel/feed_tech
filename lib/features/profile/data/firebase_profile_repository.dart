// Sign-in, the public profile, the papers sent for verification, and account deletion.
//
// Sign-in is phone number + password. Firebase email/password sign-in is used underneath; the phone becomes a
// hidden login name. New accounts are made by the backend (backend/) after a WhatsApp code proves the phone:
// it gives them the phoneVerified claim the security rules require. Accounts made before keep their 6-digit PIN.
//
// Verification: photos of the tax card and commercial register (verification_store.dart) and the review in
// verification/{uid}: status none | pending | approved | rejected, the two numbers, rejectReason, decidedBy.
// Only the business and FeedTech's owner and head manager can read them; staff decide in the admin dashboard
// (lib/admin). users/{uid} (public) has only verified, verifiedAt and suspended; moderation/{uid} the suspension.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:feedtech/core/data/backend.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/features/profile/data/verification_store.dart';
import 'package:feedtech/core/data/drafts.dart';
import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/core/constants/app_constants.dart';
import 'package:feedtech/core/data/photo_store.dart';
import 'package:feedtech/features/profile/domain/account.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/me.dart';

/// Nobody can own a `.invalid` domain (RFC 2606), so a password reset for this name can reach no one.
String loginName(String e164) => '${e164.substring(1)}@phone.feedtech.invalid';

class FirebaseAuthRepository implements AuthRepository {
  final _auth = FirebaseAuth.instance;
  final _backend = Backend();

  Future<void> _wrap(Future<void> Function() f) async {
    try {
      await f();
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(e.code);
    }
  }

  /// An anonymous sign-in (asking for a code, manual_otp_service.dart) counts as signed out; userChanges, not
  /// authStateChanges, so the same uid becoming the phone's account is seen.
  @override
  Stream<String?> watchUser() =>
      _auth.userChanges().map((u) => u == null || u.isAnonymous ? null : u.uid).distinct();

  @override
  String? get uid => _auth.currentUser?.uid;

  @override
  String get phone {
    final u = _auth.currentUser;
    final login = u?.email ?? '';
    return u?.phoneNumber ?? (login.contains('@') ? '+${login.split('@').first}' : '');
  }

  @override
  Future<void> signIn(String e164, String password) =>
      _wrap(() => _auth.signInWithEmailAndPassword(email: loginName(e164), password: password));

  @override
  Future<void> sendCode(String e164, String purpose) => _backend.post('/otp/send', {'phone': e164, 'purpose': purpose});

  @override
  Future<String> verifyCode(String e164, String code, String purpose) async =>
      (await _backend.post('/otp/verify', {'phone': e164, 'code': code, 'purpose': purpose}))['otpToken']! as String;

  @override
  Future<void> createAccount(String otpToken, String password) async {
    final r = await _backend.post('/account/create', {'otpToken': otpToken, 'password': password});
    await _wrap(() => _auth.signInWithCustomToken(r['customToken']! as String));
  }

  @override
  Future<void> createAccountDirect(String e164, String password) =>
      _wrap(() => _auth.createUserWithEmailAndPassword(email: loginName(e164), password: password));

  @override
  Future<void> resetPassword(String otpToken, String password) =>
      _backend.post('/account/reset-password', {'otpToken': otpToken, 'newPassword': password});

  @override
  Future<void> changePassword(String password) => _wrap(() => _auth.currentUser!.updatePassword(password));

  @override
  Future<void> signOut() async {
    await Drafts.clearAll();
    await _auth.signOut();
  }
}

Business businessFromDoc(Doc d) {
  final m = d.data()!;
  return Business(
    id: d.id,
    company: strOf(m['company']),
    name: strOf(m['name']),
    area: strOf(m['area']),
    gov: strOf(m['gov']),
    logo: m['logo'] as String?,
    kinds: kindsOf(m),
    role: (m['role'] ?? 'both') as String,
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
  final _store = VerificationFileStore.current;

  Json _fields(BusinessInput v) => {
        'company': v.company.trim(),
        'name': v.name.trim(),
        'area': v.area,
        'gov': v.gov,
        'kinds': v.kinds,
        'kind': v.kind, // the first one, for app versions that know a single kind
        'role': v.role,
        'years': v.years,
        'about': v.about.trim(),
        'materials': v.materials,
        'logo': v.logo,
      };

  @override
  Stream<Business?> watch(String uid) => liveOne(db.doc('users/$uid'), businessFromDoc);

  /// The phone is claimed in phoneIndex with the profile (one account per phone, firestore.rules). The account
  /// record (pending) comes with the sign-in from the backend; with codes sent by hand there is none, so it is made here.
  @override
  Future<void> create(BusinessInput v) {
    final b = db.batch()
      ..set(_me, {..._fields(v), 'gallery': <String>[], 'createdAt': FieldValue.serverTimestamp()})
      ..set(db.doc('users/$authUid/private/contact'), {'phone': Me.phone})
      ..set(db.doc('phoneIndex/${Me.phone}'), {'uid': authUid, 'at': FieldValue.serverTimestamp()});
    if (!AppEnv.usesBackend) {
      b.set(db.doc('accounts/$authUid'), {
        'accountStatus': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
        'statusUpdatedAt': FieldValue.serverTimestamp(),
      });
    }
    return b.commit();
  }

  @override
  Future<Plan> plan() async => Plan.fromMap((await db.doc('config/subscription').get()).data() ?? const {});

  @override
  Future<void> claimPaid() =>
      db.doc('accounts/$authUid').update({'paymentClaimedAt': FieldValue.serverTimestamp()});

  @override
  Future<void> askWelcome() async {
    if (!AppEnv.usesBackend) return; // no backend with codes sent by hand: staff write on WhatsApp themselves
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (token != null) await Backend().post('/account/welcome', const {}, idToken: token);
  }

  @override
  Stream<Account?> watchAccount(String uid) => db
      .doc('accounts/$uid')
      .snapshots(includeMetadataChanges: true)
      .where((s) => !s.metadata.isFromCache) // only what the server says, never a copy kept on the phone
      .map((s) => s.exists
          ? Account(Account.statusOf(s.data()!['accountStatus']),
              expiresAt: (s.data()!['expiresAt'] as Timestamp?)?.toDate(),
              claimedAt: (s.data()!['paymentClaimedAt'] as Timestamp?)?.toDate())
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
        return Review(suspendReason: r['suspendReason'] as String?);
      });

  @override
  Stream<PaperReview?> watchPapers() => liveOne(db.doc('verification/$authUid'), (d) => PaperReview.fromMap(d.data()!));

  @override
  Future<void> submitPapers(String taxNumber, String registerNumber, List<PaperPage> pages) =>
      _store.submit(authUid, taxNumber, registerNumber, pages);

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
  Future<void> deleteAccount(String password) async {
    final user = FirebaseAuth.instance.currentUser!;
    try {
      // Firebase only deletes a sign-in that was confirmed recently, and it proves this is the owner.
      await user.reauthenticateWithCredential(EmailAuthProvider.credential(email: user.email!, password: password));
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(e.code);
    }
    deleting = true;
    try {
      await _store.remove(user.uid); // the papers first: they are the most sensitive
      await _deleteData(user.uid);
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
      // Refused only under rules older than payment records, when there can be none to delete.
      ...await refs(db.collection('orderPayments').where('owner', isEqualTo: uid)).catchError((Object _) => <DocumentReference<Json>>[]),
      ...await refs(db.collection('users/$uid/private')),
      ...await refs(db.collection('users/$uid/searches')),
      _review(uid),
      for (final o in orders.docs) o.reference.collection('contacts').doc(uid),
      db.doc('users/$uid'),
      db.doc('accounts/$uid'),
      // The phone is free for a new account.
      if (Me.phone.isNotEmpty) db.doc('phoneIndex/${Me.phone}'),
      db.doc('phoneVerifications/$uid'),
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

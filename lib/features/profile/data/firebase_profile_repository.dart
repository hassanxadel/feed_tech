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
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';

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
String loginName(String e164) => '${e164.substring(1)}$_loginDomain';
const _loginDomain = '@phone.feedtech.invalid';

/// The phone a sign-in belongs to, '' when it has none. Android gives a saved sign-in back with an empty [phoneNumber],
/// not null, each time the app starts.
String phoneOf(String? phoneNumber, String? login) => phoneNumber != null && phoneNumber.isNotEmpty
    ? phoneNumber
    : login != null && login.endsWith(_loginDomain)
        ? '+${login.split('@').first}'
        : '';

/// Name and e-mail are asked for at the first sign-in only; Apple never sends them again.
AppleAuthProvider get _apple => AppleAuthProvider()
  ..addScope('email')
  ..addScope('name');

/// Google's account chooser each time, on the web and on phones (_googleCredential).
GoogleAuthProvider get _googleWeb => GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'});
AuthProvider _web(String provider) => provider == 'google.com' ? _googleWeb : _apple;

/// Sign in with Google on Android and iPhone (google_sign_in): its tokens become a Firebase credential. Made on first
/// use, so the web and the tests never touch the plugin.
final _google = GoogleSignIn(scopes: const ['email']);

/// [reuse]: the account chosen a moment ago (linking it after the password); otherwise the chooser shows again,
/// since the plugin would silently hand back whichever account it last held (another person's, on a shared phone).
Future<AuthCredential> _googleCredential({bool reuse = false}) async {
  try {
    if (!reuse) await _googleOut();
    final account = await _google.signIn();
    if (account == null) throw const AuthFailure('canceled');
    final t = await account.authentication;
    return GoogleAuthProvider.credential(idToken: t.idToken, accessToken: t.accessToken);
  } on PlatformException catch (e) {
    throw AuthFailure(switch (e.code) {
      'sign_in_canceled' => 'canceled',
      'network_error' => 'network-request-failed',
      _ => 'google-failed',
    });
  }
}

/// Ends the plugin's sign-in, so the next one asks which account; [revoke] also withdraws FeedTech's access.
Future<void> _googleOut({bool revoke = false}) async {
  if (kIsWeb) return;
  try {
    await (revoke ? _google.disconnect() : _google.signOut());
  } catch (_) {} // nothing signed in with the plugin on this phone
}

/// Browsers on phones, tablets and Macs leave for Google's or Apple's page and come back: Safari blocks the popup
/// a Windows or Linux computer gets.
bool get _redirect =>
    kIsWeb &&
    const {TargetPlatform.iOS, TargetPlatform.android, TargetPlatform.macOS}.contains(defaultTargetPlatform);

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

  /// Empty for a Google or Apple account without a password: its e-mail is theirs, and its phone is in
  /// phoneVerifications.
  @override
  String get phone => phoneOf(_auth.currentUser?.phoneNumber, _auth.currentUser?.email);

  @override
  Future<Set<String>> providers() async {
    final on = await db.doc('config/auth').get().then((d) => d.data() ?? const <String, Object?>{},
        onError: (Object _) => const <String, Object?>{});
    return {if (on['google'] != false) 'google.com', if (on['apple'] == true) 'apple.com'};
  }

  @override
  Future<void> signInWith(String provider) => _wrap(() async {
        if (!kIsWeb && provider == 'google.com') {
          await _auth.signInWithCredential(await _googleCredential());
        } else if (!kIsWeb) {
          // iPhone: Firebase saves the name Apple gives at the first sign-in as the account's display name.
          await _auth.signInWithProvider(_apple);
        } else if (_redirect) {
          await _auth.signInWithRedirect(_web(provider));
        } else {
          await _auth.signInWithPopup(_web(provider));
        }
      });

  @override
  Future<void> finishRedirect() => _wrap(() => _auth.getRedirectResult());

  @override
  Stream<String?> watchProvedPhone(String uid) =>
      db.doc('phoneVerifications/$uid').snapshots().map((d) => d.data()?['phone'] as String?);

  @override
  String get displayName => _auth.currentUser?.displayName ?? '';

  @override
  List<String> get methods => [for (final p in _auth.currentUser?.providerData ?? const <UserInfo>[]) p.providerId];

  @override
  Future<void> addPassword(String e164, String password) => _wrap(() async {
        final u = _auth.currentUser!;
        // Only the phone this account proved: the rules ignore any other login name, which would only block that
        // number's owner from signing up (docs/SECURITY.md).
        final proved = (await db.doc('phoneVerifications/${u.uid}').get()).data()?['phone'];
        if (proved != e164) throw const AuthFailure('invalid-phone');
        await u.linkWithCredential(EmailAuthProvider.credential(email: loginName(e164), password: password));
      });

  @override
  Future<void> link(String provider) => _wrap(() async {
        await _recentSignIn();
        await _link(provider);
      });

  /// A token issued now by Firebase says when this sign-in was made: both times are the server's.
  Future<void> _recentSignIn() async {
    final t = await _auth.currentUser!.getIdTokenResult(true);
    if (!signedInRecently(t.authTime, t.issuedAtTime)) throw const AuthFailure('methods-again');
  }

  /// [page]: the whole page on the web, for a link that does not follow a tap at once (a popup would be blocked).
  /// [reuse]: on phones, Google's account just chosen.
  Future<void> _link(String provider, {bool page = false, bool reuse = false}) async {
    final u = _auth.currentUser!;
    if (!kIsWeb && provider == 'google.com') {
      await u.linkWithCredential(await _googleCredential(reuse: reuse));
    } else if (!kIsWeb) {
      await u.linkWithProvider(_apple);
    } else if (page || _redirect) {
      await u.linkWithRedirect(_web(provider));
    } else {
      await u.linkWithPopup(_web(provider));
    }
  }

  @override
  Future<void> unlink(String method) => _wrap(() async {
        if (methods.length < 2) throw const AuthFailure('last-method');
        await _recentSignIn();
        await _auth.currentUser!.unlink(method);
        if (method == 'google.com') await _googleOut(revoke: true);
      });

  @override
  Future<void> moveTo(String provider, String e164, String password) => _wrap(() async {
        final u = _auth.currentUser;
        // The Google or Apple sign-in still at its phone step (none after a wrong password, when it is already gone).
        if (u != null && phone.isEmpty && methods.contains(provider)) {
          if ((await db.doc('phoneVerifications/${u.uid}').get()).exists) throw const AuthFailure('already-registered');
          try {
            await u.delete(); // frees Google or Apple for the account; it has no profile, phone or data to lose
          } on FirebaseAuthException catch (e) {
            // Firebase deletes only a sign-in from the last few minutes.
            throw AuthFailure(e.code == 'requires-recent-login' ? '${provider.split('.').first}-again' : e.code);
          }
        }
        await _auth.signInWithEmailAndPassword(email: loginName(e164), password: password);
        // On phones Google's plugin still has the account just chosen: it links without asking again.
        await _link(provider, page: true, reuse: true);
      });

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
    await _googleOut(); // also a Google account chosen for a sign-in that then failed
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
  Future<void> requestActivation() =>
      db.doc('accounts/$authUid').update({'activationRequestedAt': FieldValue.serverTimestamp()});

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
              requestedAt: (s.data()!['activationRequestedAt'] as Timestamp?)?.toDate())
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
  /// [password] is empty for an account without one (Google or Apple only), and on phones whenever Apple is linked.
  @override
  Future<void> deleteAccount(String password) async {
    final auth = FirebaseAuth.instance, user = auth.currentUser!;
    final ways = {for (final p in user.providerData) p.providerId};
    final iphone = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    String? appleCode;
    try {
      // Firebase only deletes a sign-in that was confirmed recently, and it proves this is the owner.
      if (password.isNotEmpty) {
        await user.reauthenticateWithCredential(EmailAuthProvider.credential(email: user.email!, password: password));
      } else if (!kIsWeb && ways.contains('apple.com') && (iphone || !ways.contains('google.com'))) {
        // Apple asks again; on iPhone its answer carries the code that withdraws FeedTech's Apple access (App Store).
        appleCode = (await user.reauthenticateWithProvider(_apple)).additionalUserInfo?.authorizationCode;
      } else if (!kIsWeb && ways.contains('google.com')) {
        await user.reauthenticateWithCredential(await _googleCredential());
      } else if (DateTime.now().difference(user.metadata.lastSignInTime ?? DateTime(2000)) > const Duration(minutes: 4)) {
        // shortcut: the web cannot withdraw Apple's access without a server (docs/APPLE_SIGN_IN.md), and a popup
        // after the questions would be blocked, so a recent sign-in is asked for; use a server on Blaze.
        throw AuthFailure(ways.contains('apple.com') ? 'apple-again' : 'google-again');
      }
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(e.code);
    }
    deleting = true;
    try {
      await _store.remove(user.uid); // the papers first: they are the most sensitive
      await _deleteData(user.uid);
      await Drafts.clearAll();
      if (appleCode != null && iphone) await auth.revokeTokenWithAuthorizationCode(appleCode);
      // Google's plugin on phones: FeedTech's access is withdrawn and the next sign-in asks for an account again.
      if (ways.contains('google.com')) await _googleOut(revoke: true);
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
      ...await refs(db.collection('users/$uid/blocked')),
      _review(uid),
      for (final o in orders.docs) o.reference.collection('contacts').doc(uid),
      db.doc('users/$uid'),
      // A suspension stays: just the status, no personal data (firestore.rules, docs/SECURITY.md S-06).
      if ((await db.doc('accounts/$uid').get()).data()?['accountStatus'] != 'suspended') db.doc('accounts/$uid'),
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

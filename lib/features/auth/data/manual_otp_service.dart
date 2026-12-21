// Codes sent by hand (AppEnv.otpProvider manual, docs/MANUAL_OTP.md), with Firebase alone (Spark). The app signs in
// anonymously and asks in otpRequests; staff make the code (dashboard "طلبات التفعيل", or the Apps Script) and send
// it on WhatsApp. Each try is saved and counted (otpAttempts), and firestore.rules accept the proof
// (phoneVerifications/{uid}) only from a saved try with the right code. The anonymous sign-in then becomes the
// phone's, same uid, by linking the phone's hidden login name and the password.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/features/auth/domain/otp.dart';
import 'package:feedtech/features/profile/data/firebase_profile_repository.dart' show loginName;
import 'package:feedtech/features/profile/domain/business.dart';

/// The day in Egypt as firestore.rules count it, UTC+2. shortcut: in summer time (UTC+3) the day turns an hour
/// early; use the real zone if the daily limit ever matters to the hour.
int cairoDay(DateTime t) => (t.millisecondsSinceEpoch + 7200000) ~/ 86400000;

/// Tries per code and requests per phone per day, as firestore.rules allow.
const maxTries = 5, maxRequestsPerDay = 5, maxAsksPerSignIn = 6; // firestore.rules: otpPhones, otpAskers

/// Statuses of a request that still waits for its code to be used.
const openStatuses = ['pending', 'emailed', 'coded', 'sent'];

class ManualOtpService implements OtpService {
  final _auth = FirebaseAuth.instance;

  @override
  Duration get validity => const Duration(minutes: 30);
  @override
  Duration get resendAfter => const Duration(minutes: 2);
  @override
  bool get manual => true;

  @override
  Future<String> request(String e164, String purpose) async {
    if (purpose != 'signup') throw const AuthFailure('manual-reset'); // staff reset passwords by hand
    try {
      if (_auth.currentUser == null) await _auth.signInAnonymously();
      final uid = _auth.currentUser!.uid;
      if ((await db.doc('phoneIndex/$e164').get()).exists) throw const AuthFailure('already-registered');
      final counter = db.doc('otpPhones/$e164');
      final c = (await counter.get()).data();
      final now = DateTime.now(), today = cairoDay(now);
      final count = c?['day'] == today ? (c!['count'] as num).toInt() : 0;
      final last = (c?['lastAt'] as Timestamp?)?.toDate();
      final wait = last == null ? 0 : last.add(resendAfter).difference(now).inSeconds;
      if (wait > 0) throw AuthFailure('wait', {'retryAfter': wait});
      if (count >= maxRequestsPerDay) {
        final tomorrow = DateTime.fromMillisecondsSinceEpoch((today + 1) * 86400000 - 7200000);
        throw AuthFailure('too-many-sends', {'retryAfter': tomorrow.difference(now).inSeconds});
      }
      // This sign-in's own count (firestore.rules: at most 6 requests a day, whatever the numbers).
      final mine = (await db.doc('otpAskers/$uid').get()).data();
      final asked = mine?['day'] == today ? (mine!['count'] as num).toInt() : 0;
      if (asked >= maxAsksPerSignIn) {
        final tomorrow = DateTime.fromMillisecondsSinceEpoch((today + 1) * 86400000 - 7200000);
        throw AuthFailure('too-many-sends', {'retryAfter': tomorrow.difference(now).inSeconds});
      }
      final r = db.collection('otpRequests').doc();
      final b = db.batch()
        ..set(r, {'phone': e164, 'uid': uid, 'createdAt': FieldValue.serverTimestamp(), 'status': 'pending'})
        ..set(counter, {'last': r.id, 'lastAt': FieldValue.serverTimestamp(), 'day': today, 'count': count + 1})
        ..set(db.doc('otpAskers/$uid'), {'lastAt': FieldValue.serverTimestamp(), 'day': today, 'count': asked + 1});
      // This phone's previous request, if it is ours and still open, is closed: only the newest counts.
      final prev = c?['last'] as String?;
      if (prev != null && openStatuses.contains(await _statusOf(prev))) {
        b.update(db.doc('otpRequests/$prev'), {'status': 'replaced'});
      }
      await b.commit();
      return r.id;
    } on FirebaseException catch (e) {
      // The checks above match the rules; a refusal left is a clock far off or two taps at once.
      throw AuthFailure(e.code == 'permission-denied' ? 'too-many-requests' : e.code);
    }
  }

  /// Null for someone else's request: the rules let each asker read only their own.
  Future<String?> _statusOf(String request) async {
    try {
      return (await db.doc('otpRequests/$request').get()).data()?['status'] as String?;
    } on FirebaseException {
      return null;
    }
  }

  @override
  Stream<String> status(String request) =>
      db.doc('otpRequests/$request').snapshots().map((d) => (d.data()?['status'] as String?) ?? 'pending');

  @override
  Future<String> verify(String request, String e164, String code, String purpose) async {
    final uid = _auth.currentUser!.uid;
    try {
      // The try, saved and counted whether it is right or not.
      await (db.batch()
            ..set(db.doc('otpAttempts/$request'),
                {'code': code, 'n': FieldValue.increment(1), 'uid': uid, 'at': FieldValue.serverTimestamp()},
                SetOptions(merge: true))
            ..update(db.doc('otpSecrets/$request'), {'attempts': FieldValue.increment(1)}))
          .commit();
      // The proof: accepted only when the try just saved has the code.
      await (db.batch()
            ..set(db.doc('phoneVerifications/$uid'),
                {'phone': e164, 'requestId': request, 'verifiedAt': FieldValue.serverTimestamp()})
            ..update(db.doc('otpRequests/$request'), {'status': 'verified', 'verifiedAt': FieldValue.serverTimestamp()})
            ..update(db.doc('otpSecrets/$request'), {'used': true}))
          .commit();
      return request;
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') throw AuthFailure(e.code);
      throw await _why(request);
    }
  }

  /// Why a try or the proof was refused, from what the asker may read: its request and its own last try.
  Future<AuthFailure> _why(String request) async {
    final r = await db.doc('otpRequests/$request').get().then((d) => d.data() ?? const <String, Object?>{},
        onError: (Object _) => const <String, Object?>{});
    final tries = await db.doc('otpAttempts/$request').get().then((d) => (d.data()?['n'] as num?)?.toInt() ?? 0,
        onError: (Object _) => 0); // no try saved yet
    final ends = (r['expiresAt'] as Timestamp?)?.toDate();
    final open = openStatuses.contains(r['status']);
    if (open && ends == null) return const AuthFailure('not-sent'); // no code made yet
    if (!open || !ends!.isAfter(DateTime.now())) return const AuthFailure('expired');
    if (tries >= maxTries) return const AuthFailure('too-many-attempts');
    return AuthFailure('wrong-code', {'attemptsLeft': maxTries - tries});
  }

  @override
  Future<void> createAccount(String e164, String proof, String password) async {
    try {
      await _auth.currentUser!.linkWithCredential(EmailAuthProvider.credential(email: loginName(e164), password: password));
      // Signed in again with it, so the token says "password" and carries the login name the rules read.
      await _auth.signInWithEmailAndPassword(email: loginName(e164), password: password);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(e.code == 'credential-already-in-use' ? 'already-registered' : e.code);
    }
  }

  @override
  Future<void> resetPassword(String e164, String proof, String password) => throw const AuthFailure('manual-reset');
}

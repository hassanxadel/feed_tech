// Business verification: the tax card and commercial register are sent privately, an admin checks
// them in the app, and only then is `verified` set on the profile (firestore.rules stop self-verifying).

import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:feedtech/services/firebase_service.dart';
import 'package:feedtech/services/notification_service.dart';

/// The papers, in the order they are asked for.
const papers = {'taxCard': 'البطاقة الضريبية', 'register': 'السجل التجاري'};

/// Adds the papers to [b]. The photos stay in /private (the owner and admins only);
/// the public profile only records that they were sent.
WriteBatch addPapers(WriteBatch b, Map<String, Uint8List> photos) {
  for (final e in photos.entries) {
    b.set(db.doc('users/$myUid/private/${e.key}'), {'data': base64Encode(e.value), 'at': FieldValue.serverTimestamp()});
  }
  return b
    ..set(db.doc('users/$myUid'), {'papers': 'sent', 'papersAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));
}

Future<Uint8List?> loadPaper(String uid, String key) async {
  final data = (await db.doc('users/$uid/private/$key').get()).data()?['data'];
  return data is String ? base64Decode(data) : null;
}

/// An admin's decision. The business is told either way.
Future<void> reviewPapers(String uid, {required bool approve}) {
  final b = db.batch()..update(db.doc('users/$uid'), {'verified': approve, 'papers': approve ? 'approved' : 'rejected'});
  addNotification(b,
      to: uid,
      type: approve ? 'verified' : 'papers',
      text: approve
          ? 'مبروك! تم توثيق حسابك، وأصبحت علامة "موثّق" تظهر بجانب اسمك'
          : 'صور الأوراق لم تكن واضحة. أرسل صورة البطاقة الضريبية والسجل التجاري مرة أخرى من حسابك',
      kind: 'profile',
      target: uid);
  return b.commit();
}

/// Verified businesses and whether this user is an admin, loaded once per session with the catalogue.
/// shortcut: a business verified while someone has the app open gets its badge on their screens after
/// their next start; read `users/{uid}.verified` live if that ever matters.
class Verified {
  static var _ids = <String>{};
  static var isAdmin = false; // admins are listed in `admins/{uid}`, added from the Firebase console
  static bool has(String? uid) => _ids.contains(uid);

  /// Badges are extra: if either read fails, the app still opens, just without them.
  static Future<void> load() async {
    final (ids, admin) = await (
      db.collection('users').where('verified', isEqualTo: true).get().then(
          (s) => {for (final d in s.docs) d.id}, onError: (_) => <String>{}), // no badges this session
      db.doc('admins/$myUid').get().then((d) => d.exists, onError: (_) => false), // no review screen
    ).wait;
    _ids = ids;
    isAdmin = admin;
  }
}

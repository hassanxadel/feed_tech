// Reports and blocks in Firestore (firestore.rules: reports, users/{uid}/blocked).

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/features/moderation/domain/moderation.dart';
import 'package:feedtech/features/profile/domain/me.dart';

class FirebaseModerationRepository implements ModerationRepository {
  @override
  Future<bool> report(
      {required ReportTarget type,
      required String target,
      required String owner,
      required ReportReason reason,
      String note = ''}) async {
    // One report per person and thing: the id says who and what, so a second tap changes nothing.
    final ref = db.doc('reports/${Me.uid}_${type.name}_$target');
    if ((await ref.get()).exists) return false;
    await ref.set({
      'reporter': Me.uid,
      'type': type.name,
      'target': target,
      'owner': owner,
      'reason': reason.name,
      if (note.trim().isNotEmpty) 'note': note.trim(),
      'at': FieldValue.serverTimestamp(),
      'status': 'open',
    });
    return true;
  }

  @override
  Stream<Map<String, String>> watchBlocked(String me) => db.collection('users/$me/blocked').snapshots().map(
      (s) => {for (final d in s.docs) d.id: (d.data()['company'] as String?) ?? ''});

  @override
  Future<void> block(String uid, String company) => db.doc('users/${Me.uid}/blocked/$uid').set({
        'at': FieldValue.serverTimestamp(),
        if (company.isNotEmpty) 'company': company.length > 80 ? company.substring(0, 80) : company,
      });

  @override
  Future<void> unblock(String uid) => db.doc('users/${Me.uid}/blocked/$uid').delete();
}

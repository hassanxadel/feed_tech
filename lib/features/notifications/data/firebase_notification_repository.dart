// In-app notifications (written by the Cloud Functions) and the per-topic push switches, kept with the
// device tokens in the private document users/{uid}/private/push.

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/features/notifications/domain/app_notification.dart';

class FirebaseNotificationRepository implements NotificationRepository {
  final _all = db.collection('notifications');
  DocumentReference<Json> get _push => db.doc('users/$authUid/private/push');

  @override
  Stream<List<AppNotification>> watchMine() => liveList(
        _all.where('to', isEqualTo: authUid).orderBy('at', descending: true).limit(100),
        (d) {
          final n = d.data();
          return AppNotification(
            id: d.id,
            type: strOf(n['type']),
            title: strOf(n['title']),
            text: strOf(n['text']),
            kind: strOf(n['kind']),
            target: strOf(n['target']),
            read: n['read'] == true,
            at: timeOf(n['at']),
          );
        },
      );

  @override
  Future<void> markRead(String id) => _all.doc(id).update({'read': true});

  @override
  Future<void> markAllRead(Iterable<String> ids) async {
    final l = ids.toList();
    for (var i = 0; i < l.length; i += 450) {
      final b = db.batch();
      for (final id in l.skip(i).take(450)) {
        b.update(_all.doc(id), {'read': true});
      }
      await b.commit();
    }
  }

  @override
  Stream<Set<String>> watchMuted() => _push.snapshots().map((d) => strings(d.data()?['muted']).toSet());

  @override
  Future<void> setMuted(String topic, bool muted) => _push.set({
        'muted': muted ? FieldValue.arrayUnion([topic]) : FieldValue.arrayRemove([topic]),
      }, SetOptions(merge: true));
}

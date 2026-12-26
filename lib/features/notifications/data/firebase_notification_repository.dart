// In-app notifications (written by the app on the free plan, by the Cloud Functions on Blaze) and the per-topic
// push switches, kept with the device tokens in the private document users/{uid}/private/push.

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/core/data/firebase.dart' as app show watchAppNotifies;
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/notifications/domain/app_notification.dart';
import 'package:feedtech/features/notifications/domain/notification_text.dart';
import 'package:feedtech/features/notifications/domain/reminders.dart';

class FirebaseNotificationRepository implements NotificationRepository {
  final _all = db.collection('notifications');
  DocumentReference<Json> get _push => db.doc('users/$authUid/private/push');

  @override
  Stream<List<AppNotification>> watchMine() => liveList(
        _all.where('to', isEqualTo: authUid).orderBy('at', descending: true).limit(100),
        (d) {
          final n = d.data();
          final type = strOf(n['type']);
          // One from another phone has figures instead of words. Old ones have words without a title.
          final (title, text) = n['text'] is String
              ? (strOf(n['title']), strOf(n['text']))
              : notificationText(type,
                  company: strOf(n['company']),
                  product: Catalog.nameOf(strOf(n['materialId'])),
                  price: intOf(n['price']),
                  qty: intOf(n['qty']),
                  toBuyer: n['toBuyer'] == true,
                  reason: strOf(n['reason']),
                  until: timeOrNull(n['until']));
          return AppNotification(
            id: d.id,
            type: type,
            title: title,
            text: text,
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

  @override
  Stream<bool> watchAppNotifies() => app.watchAppNotifies();

  /// Its id keeps it single. In a transaction, because another phone of this account may write it right now.
  @override
  Future<void> remind(Reminder r) {
    final ref = _all.doc('${authUid}_${r.type}_${r.key}');
    return db.runTransaction((tx) async {
      if (!(await tx.get(ref)).exists) tx.set(ref, _new(r));
    });
  }

  Json _new(Reminder r) => {
        'to': authUid,
        'from': authUid,
        'type': r.type,
        'kind': r.kind,
        'target': r.target,
        'title': r.title,
        'text': r.text,
        'read': false,
        'at': FieldValue.serverTimestamp(),
      };

  @override
  Future<void> setProfileReminder(Reminder? r) {
    final ref = _all.doc('${authUid}_profile');
    return db.runTransaction((tx) async {
      final old = await tx.get(ref);
      if (r == null) {
        if (old.exists) tx.delete(ref);
      } else if (!old.exists) {
        tx.set(ref, _new(r));
      } else if (old.data()?['text'] != r.text || old.data()?['target'] != r.target) {
        tx.update(ref, {'text': r.text, 'target': r.target});
      }
    });
  }
}

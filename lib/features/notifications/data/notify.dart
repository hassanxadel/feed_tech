// Notifications written by the app itself, on the free plan. On Blaze functions/notify.js writes them instead.

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/core/env/feature_flags.dart';

/// Adds to [b] the notification about the change [b] makes. firestore.rules accept it only together with that
/// change, under the [id] the change gives it, and with [figures] that match it. The reader's phone turns them
/// into words (notification_text.dart).
void addNotification(WriteBatch b, String id,
    {required String to, required String type, required String kind, required String target, required Json figures}) {
  if (!FeatureFlags.appNotifies) return;
  b.set(db.doc('notifications/$id'), {
    'to': to,
    'from': authUid,
    'type': type,
    'kind': kind,
    'target': target,
    ...figures,
    'read': false,
    'at': FieldValue.serverTimestamp(),
  });
}

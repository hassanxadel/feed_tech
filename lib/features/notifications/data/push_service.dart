// Phone notifications (Firebase Cloud Messaging). The Cloud Function `pushNotification` sends every
// new in-app notification to the tokens saved here, unless the user switched that topic off. While the
// app is open, the in-app banner shows it instead (lib/features/notifications/presentation).

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/features/notifications/domain/app_notification.dart';

/// Web push needs the project's public VAPID key: `--dart-define=VAPID_KEY=...` (Firebase console →
/// Project settings → Cloud Messaging → Web Push certificates).
const _vapidKey = String.fromEnvironment('VAPID_KEY');

class FcmPushService implements PushService {
  final _m = FirebaseMessaging.instance;
  final _subs = <StreamSubscription<Object?>>[];
  String? _uid; // the account whose token is saved, so sign-out removes it from the right document

  /// Private: a push token must not be readable by other users.
  DocumentReference<Json> _doc(String uid) => db.doc('users/$uid/private/push');

  Future<String?> _token() => _m.getToken(vapidKey: kIsWeb && _vapidKey.isNotEmpty ? _vapidKey : null);

  Future<void> _save(String token) => _doc(authUid).set(
      {'tokens': FieldValue.arrayUnion([token]), 'platform': defaultTargetPlatform.name, 'at': FieldValue.serverTimestamp()},
      SetOptions(merge: true));

  @override
  Future<bool> allowed() async {
    if (!await _m.isSupported()) return false;
    final s = (await _m.getNotificationSettings()).authorizationStatus;
    return s == AuthorizationStatus.authorized || s == AuthorizationStatus.provisional;
  }

  @override
  Future<String?> enable() async {
    if (!await _m.isSupported()) {
      return kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
          ? 'على الآيفون: اضغط زر المشاركة في الأسفل، واختر "إضافة إلى الشاشة الرئيسية". افتح التطبيق من الأيقونة الجديدة ثم ارجع هنا وفعّل التنبيهات.'
          : 'هذا الجهاز لا يدعم تنبيهات الهاتف. ستظل التنبيهات تظهر لك هنا داخل التطبيق.';
    }
    final s = await _m.requestPermission();
    if (s.authorizationStatus != AuthorizationStatus.authorized && s.authorizationStatus != AuthorizationStatus.provisional) {
      return kIsWeb
          ? 'يجب أن توافق على التنبيهات عندما يسألك المتصفح. إذا رفضتها سابقاً، فعّلها من إعدادات المتصفح.'
          : 'التنبيهات مغلقة لهذا التطبيق. افتح إعدادات الهاتف ← التطبيقات ← فيد تك ← التنبيهات، وفعّلها.';
    }
    final token = await _token();
    if (token == null) return 'تعذّر تفعيل التنبيهات الآن. حاول مرة أخرى لاحقاً.';
    await _save(token);
    _uid = authUid;
    return null;
  }

  @override
  Future<void> start({required void Function(String kind, String target) onOpen}) async {
    stop();
    try {
      void route(RemoteMessage m) => onOpen((m.data['kind'] ?? '') as String, (m.data['target'] ?? '') as String);
      // Taps are handled even before permission is known (a notification can open a cold app).
      _subs.add(FirebaseMessaging.onMessageOpenedApp.listen(route));
      final first = await _m.getInitialMessage();
      if (first != null) route(first);
      if (!await allowed()) return;
      final token = await _token();
      if (token != null) await _save(token);
      _uid = authUid;
      _subs.add(_m.onTokenRefresh.listen(_save));
    } catch (e, st) {
      reportError(e, st, reason: 'push start');
    }
  }

  @override
  void stop() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
  }

  @override
  Future<void> forget() async {
    stop();
    final uid = _uid;
    _uid = null;
    if (uid == null) return;
    try {
      final token = await _token();
      if (token != null) await _doc(uid).set({'tokens': FieldValue.arrayRemove([token])}, SetOptions(merge: true));
      if (!kIsWeb) await _m.deleteToken(); // the next account on this phone gets a fresh token
    } catch (e, st) {
      reportError(e, st, reason: 'push forget');
    }
  }
}

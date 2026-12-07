// Phone notifications. On Blaze the Cloud Function `pushNotification` sends every new in-app notification to the
// tokens saved here (Firebase Cloud Messaging), unless the user switched that topic off. On the free plan nothing
// can reach a closed app: while it still runs behind other apps, it shows its own ([show]). While the app is in
// front, the in-app banner shows them instead (lib/app/auth_gate.dart).

import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/features/notifications/domain/app_notification.dart';

/// Web push needs the project's public VAPID key: `--dart-define=VAPID_KEY=...` (Firebase console →
/// Project settings → Cloud Messaging → Web Push certificates).
const _vapidKey = String.fromEnvironment('VAPID_KEY');

class FcmPushService implements PushService {
  final _m = FirebaseMessaging.instance;
  final _local = FlutterLocalNotificationsPlugin();
  static bool _launchRead = false; // the tap that started the app opens its screen once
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
    try {
      final token = await _token();
      if (token == null) throw StateError('no token');
      await _save(token);
      _uid = authUid;
    } catch (e, st) {
      // The token is only for pushes from the server; the app's own notifications need just the permission.
      if (!FeatureFlags.appNotifies) return 'تعذّر تفعيل التنبيهات الآن. حاول مرة أخرى لاحقاً.';
      reportError(e, st, reason: 'push token');
    }
    return null;
  }

  @override
  Future<void> start({required void Function(String kind, String target, String id) onOpen}) async {
    stop();
    try {
      if (!kIsWeb) await _startLocal(onOpen);
    } catch (e, st) {
      reportError(e, st, reason: 'local notifications');
    }
    try {
      void route(RemoteMessage m) => onOpen(
          (m.data['kind'] ?? '') as String, (m.data['target'] ?? '') as String, (m.data['id'] ?? '') as String);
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

  Future<void> _startLocal(void Function(String kind, String target, String id) onOpen) async {
    void tapped(NotificationResponse? r) {
      if (r?.payload == null) return;
      final [kind, target, id] = (jsonDecode(r!.payload!) as List).cast<String>();
      onOpen(kind, target, id);
    }

    await _local.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
        // The permission is asked for later, with an explanation (askForNotifications).
        iOS: DarwinInitializationSettings(
            requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
      ),
      onDidReceiveNotificationResponse: tapped,
    );
    if (_launchRead) return;
    _launchRead = true;
    final launch = await _local.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) tapped(launch!.notificationResponse);
  }

  @override
  Future<void> show(AppNotification n) async {
    if (kIsWeb) return;
    try {
      await _local.show(
        n.id.hashCode & 0x7fffffff,
        n.title.isEmpty ? 'فيد تك' : n.title,
        n.text,
        NotificationDetails(
          // The channel MainActivity creates.
          android: AndroidNotificationDetails('feedtech', 'تنبيهات فيد تك',
              importance: Importance.high, priority: Priority.high, styleInformation: BigTextStyleInformation(n.text)),
          iOS: const DarwinNotificationDetails(),
        ),
        payload: jsonEncode([n.kind, n.target, n.id]),
      );
    } catch (e, st) {
      reportError(e, st, reason: 'show notification');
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
    try {
      if (!kIsWeb) await _local.cancelAll(); // the next account on this phone must not see these
      if (uid == null) return;
      final token = await _token();
      if (token != null) await _doc(uid).set({'tokens': FieldValue.arrayRemove([token])}, SetOptions(merge: true));
      if (!kIsWeb) await _m.deleteToken(); // the next account on this phone gets a fresh token
    } catch (e, st) {
      reportError(e, st, reason: 'push forget');
    }
  }
}

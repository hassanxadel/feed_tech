// Phone notifications (push). Every in-app notification (the `notifications` collection) is also
// sent as a push by the Cloud Function in functions/index.js, to the tokens saved here.

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/data/firebase.dart';

class Push {
  static final _m = FirebaseMessaging.instance;
  static final _subs = <StreamSubscription<Object?>>[];

  /// Private: a push token must not be readable by other users.
  static DocumentReference<Json> get _doc => db.doc('users/$myUid/private/push');

  static Future<void> _save(String token) =>
      _doc.set({'tokens': FieldValue.arrayUnion([token]), 'at': FieldValue.serverTimestamp()}, SetOptions(merge: true));

  /// Whether this phone already lets the app show notifications.
  static Future<bool> allowed() async {
    if (!await _m.isSupported()) return false;
    final s = (await _m.getNotificationSettings()).authorizationStatus;
    return s == AuthorizationStatus.authorized || s == AuthorizationStatus.provisional;
  }

  /// Asks the phone for permission. Returns null on success, or what the user should do.
  static Future<String?> enable() async {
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
    final token = await _m.getToken();
    if (token == null) return 'تعذّر تفعيل التنبيهات الآن. حاول مرة أخرى لاحقاً.';
    await _save(token);
    return null;
  }

  /// After sign-in: keeps this phone's token current and handles notifications that arrive or are tapped.
  static Future<void> start({required void Function(String text) onShow, required void Function(String kind, String target) onOpen}) async {
    stop();
    try {
      // Older versions saved tokens on the public profile; move them to the private document.
      final old = (Me.data['fcmTokens'] as List?)?.cast<String>();
      if (old != null) {
        if (old.isNotEmpty) await _doc.set({'tokens': FieldValue.arrayUnion(old)}, SetOptions(merge: true));
        await db.doc('users/$myUid').update({'fcmTokens': FieldValue.delete()});
      }
      if (!await allowed()) return;
      final token = await _m.getToken();
      if (token != null) await _save(token);
      void route(RemoteMessage m) => onOpen((m.data['kind'] ?? '') as String, (m.data['target'] ?? '') as String);
      _subs
        ..add(_m.onTokenRefresh.listen(_save))
        ..add(FirebaseMessaging.onMessage.listen((m) {
          final text = m.notification?.body;
          if (text != null && text.isNotEmpty) onShow(text);
        }))
        ..add(FirebaseMessaging.onMessageOpenedApp.listen(route));
      final first = await _m.getInitialMessage();
      if (first != null) route(first);
    } catch (e, st) {
      reportError(e, st, reason: 'push start');
    }
  }

  static void stop() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
  }

  /// Before sign-out: this phone stops receiving the signed-out account's notifications.
  static Future<void> forget() async {
    stop();
    try {
      if (!await allowed()) return; // getToken would otherwise ask for permission on the web
      final token = await _m.getToken();
      if (token != null) await _doc.set({'tokens': FieldValue.arrayRemove([token])}, SetOptions(merge: true));
    } catch (e, st) {
      reportError(e, st, reason: 'push forget');
    }
  }
}

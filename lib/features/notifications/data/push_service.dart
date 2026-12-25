// Push notifications (docs/NOTIFICATIONS.md): this device's Firebase Cloud Messaging token is kept in
// users/{uid}/private/push, and the server (an Apps Script on the free plan, a Cloud Function on Blaze) sends every
// new notification to it, unless its topic is switched off. The phone or the browser shows it while the app is behind
// others or closed; in front, the app shows its own banner at once (lib/app/auth_gate.dart).

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'package:feedtech/core/data/browser_push.dart';
import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/features/notifications/domain/app_notification.dart';

/// Web push needs the project's public VAPID key: `--dart-define=VAPID_KEY=...` (Firebase console →
/// Project settings → Cloud Messaging → Web Push certificates).
const _vapidKey = String.fromEnvironment('VAPID_KEY');

class FcmPushService implements PushService {
  final _m = FirebaseMessaging.instance;
  final _subs = <StreamSubscription<Object?>>[];

  bool get _iosApp => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Private: a push token must not be readable by other users.
  DocumentReference<Json> get _doc => db.doc('users/$authUid/private/push');

  /// On an iPhone, Firebase has no token before Apple's, which arrives a moment after the permission: it is waited
  /// for, [tries] half seconds.
  Future<String> _token({int tries = 20}) async {
    for (var i = 0; _iosApp && await _m.getAPNSToken() == null; i++) {
      if (i == tries) throw StateError('no APNs token');
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    final token = await _m.getToken(vapidKey: kIsWeb && _vapidKey.isNotEmpty ? _vapidKey : null);
    return token ?? (throw StateError('no token'));
  }

  Future<void> _save(String token) => _doc.set({
        'tokens': FieldValue.arrayUnion([token]),
        'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
        'at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

  @override
  Future<PushStatus> status() async {
    if (!await _m.isSupported()) {
      return kIsWeb && defaultTargetPlatform == TargetPlatform.iOS ? PushStatus.addToHome : PushStatus.unsupported;
    }
    return switch ((await _m.getNotificationSettings()).authorizationStatus) {
      AuthorizationStatus.authorized || AuthorizationStatus.provisional => PushStatus.on,
      // Android says "denied" before it was ever asked, too: only asking tells.
      AuthorizationStatus.denied when kIsWeb || _iosApp => PushStatus.blocked,
      _ => PushStatus.off,
    };
  }

  @override
  Future<PushStatus> enable() async {
    if (!await _m.isSupported()) return status();
    final s = (await _m.requestPermission()).authorizationStatus; // alert, badge and sound
    if (s != AuthorizationStatus.authorized && s != AuthorizationStatus.provisional) return PushStatus.blocked;
    await _save(await _token());
    return PushStatus.on;
  }

  @override
  Future<void> start({required void Function(String kind, String target, String id) onOpen}) async {
    stop();
    void tapped(Map<String, Object?> d) => onOpen(strOf(d['kind']), strOf(d['target']), strOf(d['id']));
    try {
      // Taps are handled even before permission is known (a notification can open a closed app).
      if (kIsWeb) {
        _subs.add(tappedInWorker().listen(tapped));
        final link = takeTappedLink();
        if (link != null) tapped(link);
      } else {
        _subs.add(FirebaseMessaging.onMessageOpenedApp.listen((m) => tapped(m.data)));
        final first = await _m.getInitialMessage();
        if (first != null) tapped(first.data);
      }
      if (!await _m.isSupported()) return;
      // In front, the app's own banner has shown it already: a second one from the iPhone would repeat it.
      if (_iosApp) await _m.setForegroundNotificationPresentationOptions(alert: false, badge: false, sound: false);
      _subs.add(_m.onTokenRefresh.listen((t) async {
        if (await status() == PushStatus.on) await _save(t);
      }, onError: (Object e, StackTrace st) => reportError(e, st, reason: 'push token')));
      if (await status() == PushStatus.on) await _save(await _token());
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
    try {
      if (await status() == PushStatus.on) {
        final token = await _token(tries: 0);
        await _doc.set({'tokens': FieldValue.arrayRemove([token])}, SetOptions(merge: true));
      }
    } catch (e, st) {
      reportError(e, st, reason: 'push forget');
    }
    try {
      await _m.deleteToken(); // whatever happened above, this one stops working; the next account gets its own
    } catch (e, st) {
      reportError(e, st, reason: 'push token delete');
    }
  }
}

// New sign-up code requests reach staff at once (docs/MANUAL_OTP.md): while the dashboard is open, a sound and a
// message on the page (lib/admin/shell.dart listens to otpRequests); with the dashboard closed, a push to every
// device staff turned on here (the Apps Script sends it through Firebase Cloud Messaging, free on Spark, and
// web/firebase-messaging-sw.js shows it). Tapping it opens the request: /otp-requests/<id>.

import 'dart:async';
import 'dart:js_interop';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import 'package:feedtech/admin/data.dart';

/// The dashboard installed on a phone (Chrome → "Add to Home screen"), not a browser tab.
bool get installedApp => web.window.matchMedia('(display-mode: standalone)').matches;

/// The request a tapped notification asked for when it started the dashboard: /otp-requests/<id>. Read once.
String? takeStartRequest() {
  final m = RegExp(r'^/otp-requests/([A-Za-z0-9_-]{1,64})$').firstMatch(web.window.location.pathname);
  if (m == null) return null;
  web.window.history.replaceState(null, '', '/'); // a reload must not open it again
  return m.group(1);
}

/// Requests a tapped notification asks the open dashboard to show (the service worker posts {kind: otp, id}).
Stream<String> requestsFromNotifications() {
  final out = StreamController<String>.broadcast();
  try {
    final sw = web.window.navigator.serviceWorker;
    sw.addEventListener(
        'message',
        ((web.MessageEvent e) {
          final d = e.data.dartify();
          if (d is Map && d['kind'] == 'otp' && d['id'] is String) out.add(d['id'] as String);
        }).toJS);
    sw.startMessages();
  } catch (e) {
    debugPrint('notification messages: $e'); // no service workers here (an old browser, or http)
  }
  return out.stream;
}

/// Whether this page goes out of view within [wait]: the only sign a browser gives that a link to another app
/// (WhatsApp) really opened. A blocked or failed open leaves the page in view.
Future<bool> pageHiddenWithin(Duration wait) => _visibility(hidden: true, wait: wait);

/// When this page is in view again (back from WhatsApp).
Future<void> pageShown() => _visibility(hidden: false, wait: const Duration(days: 1));

Future<bool> _visibility({required bool hidden, required Duration wait}) {
  if (web.document.hidden == hidden) return Future.value(true);
  final done = Completer<bool>();
  final listener = ((web.Event _) {
    if (web.document.hidden == hidden && !done.isCompleted) done.complete(true);
  }).toJS;
  web.document.addEventListener('visibilitychange', listener);
  final timer = Timer(wait, () => done.isCompleted ? null : done.complete(false));
  return done.future.whenComplete(() {
    timer.cancel();
    web.document.removeEventListener('visibilitychange', listener);
  });
}

web.AudioContext? _audio;

/// Two short rising tones. Browsers play sound only after the first click on the page.
void beep() {
  try {
    final ctx = _audio ??= web.AudioContext();
    ctx.resume();
    final t = ctx.currentTime;
    final o = ctx.createOscillator(), g = ctx.createGain();
    o.connect(g);
    g.connect(ctx.destination);
    o.frequency.setValueAtTime(880, t);
    o.frequency.setValueAtTime(1320, t + 0.18);
    g.gain.setValueAtTime(0.3, t);
    g.gain.exponentialRampToValueAtTime(0.001, t + 0.7);
    o.start(t);
    o.stop(t + 0.7);
  } catch (e) {
    debugPrint('beep: $e');
  }
}

/// A system notification for request [id], when the dashboard is open but not in view; the same tag as the push,
/// so one replaces the other.
Future<void> notifyRequest(String id, String title, String body) async {
  if (!web.document.hidden || web.Notification.permission != 'granted') return;
  final options = web.NotificationOptions(
      body: body, tag: 'otp-$id', requireInteraction: true, icon: '/icons/Icon-192.png', data: {'kind': 'otp', 'id': id}.jsify());
  try {
    // Only the messaging worker opens the request when tapped (Flutter may register a worker of its own).
    final regs = (await web.window.navigator.serviceWorker.getRegistrations().toDart).toDart;
    final push = regs.where((r) => r.active?.scriptURL.endsWith('/firebase-messaging-sw.js') ?? false);
    if (push.isNotEmpty) {
      await push.first.showNotification(title, options).toDart;
    } else {
      // Push not turned on here: a plain one, which brings this tab forward.
      web.Notification(title, options).onclick = ((web.Event _) => web.window.focus()).toJS;
    }
  } catch (e) {
    debugPrint('notification: $e');
  }
}

/// Firebase Cloud Messaging's public key for web push: `--dart-define=VAPID_KEY=...` (Firebase console → Project
/// settings → Cloud Messaging → Web Push certificates). The app's builds use the same one.
const _vapidKey = String.fromEnvironment('VAPID_KEY');
const _saved = 'feedtech.staffPushToken';

/// This device's push registration, as saved in adminDevices/{uid}/tokens/{token}; null when off.
String? get pushToken => web.window.localStorage.getItem(_saved);

/// "فعّل الإشعارات على الموبايل": asks the browser, then saves this device's token for the Apps Script.
/// Returns what went wrong, in staff words, or null.
Future<String?> enablePush() async {
  final m = FirebaseMessaging.instance;
  if (!await m.isSupported()) {
    return 'هذا المتصفح لا يدعم الإشعارات. على أندرويد افتح اللوحة في Chrome وأضفها إلى الشاشة الرئيسية.';
  }
  if (_vapidKey.isEmpty) return 'هذه النسخة من اللوحة بُنيت بدون مفتاح الإشعارات (VAPID_KEY).';
  final s = await m.requestPermission();
  if (s.authorizationStatus != AuthorizationStatus.authorized) {
    return 'يجب أن توافق على الإشعارات عندما يسألك المتصفح. إذا رفضتها سابقاً، فعّلها من إعدادات الموقع في Chrome.';
  }
  final token = await m.getToken(vapidKey: _vapidKey);
  if (token == null) return 'تعذّر تسجيل هذا الجهاز للإشعارات. حاول مرة أخرى.';
  await db.doc('adminDevices/${Staff.me.uid}/tokens/$token').set({
    'token': token,
    'agent': web.window.navigator.userAgent.length > 300
        ? web.window.navigator.userAgent.substring(0, 300)
        : web.window.navigator.userAgent,
    'at': FieldValue.serverTimestamp(),
  });
  web.window.localStorage.setItem(_saved, token);
  return null;
}

/// Stops pushes to this device, before handing the phone on.
Future<void> disablePush() async {
  final token = pushToken;
  if (token != null) await db.doc('adminDevices/${Staff.me.uid}/tokens/$token').delete();
  await FirebaseMessaging.instance.deleteToken().catchError((Object e) => debugPrint('push off: $e'));
  web.window.localStorage.removeItem(_saved);
}

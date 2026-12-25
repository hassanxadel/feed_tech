import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

/// The {kind, target, id} of each notification tapped while this page is open: the service worker brings the page
/// forward and tells it.
Stream<Map<String, String>> tappedInWorker() {
  final out = StreamController<Map<String, String>>.broadcast();
  try {
    final sw = web.window.navigator.serviceWorker;
    sw.addEventListener(
        'message',
        ((web.MessageEvent e) {
          final d = e.data.dartify();
          if (d is Map && d['kind'] is String && d['id'] is String) {
            out.add({for (final k in ['kind', 'target', 'id']) k: d[k] is String ? d[k] as String : ''});
          }
        }).toJS);
    sw.startMessages();
  } catch (e) {
    debugPrint('notification messages: $e'); // no service workers here (an old browser, or http)
  }
  return out.stream;
}

/// The same from the address, when the tap opened the site: /?kind=…&target=…&id=…. Taken once: a reload must not
/// open it again.
Map<String, String>? takeTappedLink() {
  final q = Uri.base.queryParameters;
  if ((q['kind'] ?? '').isEmpty) return null;
  web.window.history.replaceState(null, '', '/');
  return q;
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

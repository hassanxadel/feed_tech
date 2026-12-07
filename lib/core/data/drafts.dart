// Drafts: nothing the user typed is lost if they leave a form.

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/data/firebase.dart';

/// Best effort: a storage problem must never break a form, so failures are only reported.
class Drafts {
  static Future<Json?> load(String key) async {
    try {
      final s = (await SharedPreferences.getInstance()).getString('draft:$key');
      return s == null ? null : jsonDecode(s) as Json;
    } catch (e, st) {
      reportError(e, st, reason: 'draft load');
      return null;
    }
  }

  static Future<void> save(String key, Json v) async {
    try {
      await (await SharedPreferences.getInstance()).setString('draft:$key', jsonEncode(v));
    } catch (e, st) {
      reportError(e, st, reason: 'draft save');
    }
  }

  static Future<void> clear(String key) async {
    try {
      await (await SharedPreferences.getInstance()).remove('draft:$key');
    } catch (e, st) {
      reportError(e, st, reason: 'draft clear');
    }
  }

  /// Everything in the saved drafts, as text.
  static Future<String> all() async {
    final p = await SharedPreferences.getInstance();
    return [for (final k in p.getKeys()) if (k.startsWith('draft:')) p.getString(k)].join(' ');
  }

  /// On sign-out and account deletion, so the next person on this phone starts clean.
  static Future<void> clearAll() async {
    try {
      final p = await SharedPreferences.getInstance();
      for (final k in p.getKeys().where((k) => k.startsWith('draft:'))) {
        await p.remove(k);
      }
    } catch (e, st) {
      reportError(e, st, reason: 'draft clear');
    }
  }
}

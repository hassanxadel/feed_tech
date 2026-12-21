// Reports, blocks and the word filter (App Store guideline 1.2: apps with content from their users must let people
// report it and block who posts it, filter objectionable text, and act on reports; staff do in the dashboard).

import 'dart:async';

import 'package:flutter/foundation.dart';

/// Why someone reports an ad, a request or a business. The names match firestore.rules (reports).
enum ReportReason {
  spam('إعلان مزعج أو مكرر'),
  fraud('احتيال أو نصب'),
  offensive('محتوى أو ألفاظ مسيئة'),
  fake('بيانات أو أسعار غير حقيقية'),
  other('سبب آخر');

  const ReportReason(this.label);
  final String label;
}

/// What a report is about: an ad, a buy request, or the business itself.
enum ReportTarget { ad, request, user }

abstract class ModerationRepository {
  /// Sends a report to FeedTech; false when this person already reported the same thing.
  Future<bool> report(
      {required ReportTarget type, required String target, required String owner, required ReportReason reason, String note = ''});

  /// The businesses I blocked, by uid, with the name each had when blocked.
  Stream<Map<String, String>> watchBlocked(String me);
  Future<void> block(String uid, String company);
  Future<void> unblock(String uid);
}

/// The businesses the signed-in person blocked, kept current by ProfileGate. Lists leave out their ads, requests
/// and offers at once.
abstract final class Blocked {
  static final ids = ValueNotifier<Map<String, String>>(const {});
  static bool has(String? uid) => uid != null && ids.value.containsKey(uid);
  static void clear() => ids.value = const {};
}

/// [source] without what FeedTech hid after a report or what a business I blocked posted; it changes as soon as
/// I block or unblock someone.
Stream<List<T>> visibleOnly<T>(Stream<List<T>> source,
    {required String Function(T) owner, required bool Function(T) hidden}) {
  List<T>? last;
  StreamSubscription<List<T>>? sub;
  late final StreamController<List<T>> out;
  void emit() {
    if (last != null && !out.isClosed) out.add(keepVisible(last!, owner: owner, hidden: hidden));
  }

  out = StreamController<List<T>>(
    onListen: () {
      Blocked.ids.addListener(emit);
      sub = source.listen((l) {
        last = l;
        emit();
      }, onError: out.addError, onDone: out.close);
    },
    onPause: () => sub?.pause(),
    onResume: () => sub?.resume(),
    onCancel: () {
      Blocked.ids.removeListener(emit);
      return sub?.cancel();
    },
  );
  return out.stream;
}

List<T> keepVisible<T>(Iterable<T> items, {required String Function(T) owner, required bool Function(T) hidden}) =>
    [for (final x in items) if (!hidden(x) && !Blocked.has(owner(x))) x];

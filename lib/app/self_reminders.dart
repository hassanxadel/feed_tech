// On the free plan nothing runs on a server, so each phone writes its own business's reminders
// (features/notifications/domain/reminders.dart): as the app starts, when it comes back to the front, and live
// while it runs. A fixed id per reminder keeps each one single, however often or on how many phones this runs.

import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/data/drafts.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/features/market/domain/ad.dart';
import 'package:feedtech/features/market/domain/ad_search.dart';
import 'package:feedtech/features/notifications/domain/reminders.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/completeness.dart';
import 'package:feedtech/features/profile/domain/me.dart';

/// How far back a phone looks for what it missed, and how many it tells about at once.
const _lookBack = Duration(days: 3);
const _most = 20;

/// The monthly report reminder, from the 1st or the first open after it. Written whatever FeatureFlags.appNotifies
/// says (no server writes this one); remembered on the phone too, so one the user deleted does not come back.
Future<void> remindMonthlyReport(DateTime now) async {
  final r = monthlyReport(now);
  final key = 'report-${r.key}-${Me.uid}';
  try {
    if (await Drafts.load(key) != null) return;
    await deps.notifications.remind(r);
    await Drafts.save(key, {'at': now.millisecondsSinceEpoch});
  } catch (_) {} // extra: the next start tries again
}

/// Keeps "كمّل بياناتك" true to the profile, from the start of the app: there while something is missing, gone when
/// nothing is. Like the report's, written whatever FeatureFlags.appNotifies says: no server writes it.
class ProfileReminder {
  StreamSubscription<PaperReview?>? _sub;
  Business? _me;
  PaperReview? _papers;
  var _known = false; // the papers' status has come: before it, sent papers would look missing
  String? _written;
  Future<void> _last = Future.value(); // one write after the other

  void update(Business me) {
    _me = me;
    _sub ??= deps.profiles.watchPapers().listen((p) {
      _papers = p;
      _known = true;
      _sync();
    }, onError: (Object _) {});
    _sync();
  }

  void _sync() {
    if (!_known || deps.profiles.deleting) return; // an account being deleted gets nothing new
    final r = profileReminder(completeness(_me!, _papers).missing);
    final now = r?.text ?? '';
    if (now == _written) return;
    _written = now;
    // Extra: a failed one is tried again with the next change, or the next start.
    _last = _last.then((_) => deps.notifications.setProfileReminder(r)).catchError((Object _) {
      _written = null;
    });
  }

  void stop() => _sub?.cancel();
}

class SelfReminders with WidgetsBindingObserver {
  final _subs = <StreamSubscription<Object?>>[];
  StreamSubscription<List<Ad>>? _newAds;
  Timer? _timer;
  bool _on = false;
  var _mine = <Ad>[];
  var _searches = <SavedSearch>[];
  final _written = <String>{};

  Future<void> start() async {
    if (_on) return;
    _on = true;
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(minutes: 10), (_) => _expiring());
    _listen(deps.ads.watchBySeller(Me.uid), (l) {
      _mine = l;
      _expiring();
    });
    _listen(deps.searches.watchSaved(), (l) {
      _searches = l;
      _watchAds();
    });
    final since = await _since('requests');
    if (!_on) return;
    _listen(deps.requests.watchSince(since), (l) async {
      final sells = Me.sells ? Me.materials : const <String>[];
      if (await _write(requestReminders(l, uid: Me.uid, sells: sells))) _seen('requests', l.map((r) => r.createdAt));
    });
  }

  void stop() {
    if (!_on) return;
    _on = false;
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _newAds?.cancel();
    _newAds = null;
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _expiring();
  }

  // Reminders are extra: a failed read here never shows an error, the screens have their own.
  void _listen<T>(Stream<T> s, void Function(T) f) => _subs.add(s.listen(f, onError: (Object _) {}));

  void _expiring() => _write(expiryReminders(_mine, DateTime.now()));

  /// New ads are read only by someone who saved a search.
  Future<void> _watchAds() async {
    if (_searches.isEmpty) {
      _newAds?.cancel();
      _newAds = null;
      return;
    }
    if (_newAds != null) return;
    final since = await _since('ads');
    if (!_on || _newAds != null) return;
    _newAds = deps.ads.watchSince(since).listen((l) async {
      final found = searchReminders(l, _searches, uid: Me.uid, now: DateTime.now(), isVerified: Verified.has);
      if (await _write(found)) _seen('ads', l.map((a) => a.createdAt));
    }, onError: (Object _) {});
  }

  /// Newest first. False when one could not be written: the next start looks at the same ones again.
  Future<bool> _write(List<Reminder> list) async {
    for (final r in list.take(_most)) {
      final id = '${r.type}_${r.key}';
      if (!_on) return false;
      if (!_written.add(id)) continue;
      try {
        await deps.notifications.remind(r);
      } catch (e, st) {
        _written.remove(id);
        if (await Net.online()) reportError(e, st, reason: 'reminder');
        return false;
      }
    }
    return true;
  }

  // Where the last look ended, in the server's time (a phone's clock can be wrong).
  String _key(String what) => 'since-$what-${Me.uid}';

  Future<DateTime> _since(String what) async {
    final floor = DateTime.now().subtract(_lookBack);
    final last = DateTime.fromMillisecondsSinceEpoch((await Drafts.load(_key(what)))?['at'] as int? ?? 0);
    return last.isAfter(floor) ? last : floor;
  }

  Future<void> _seen(String what, Iterable<DateTime> times) async {
    if (times.isEmpty) return;
    final newest = times.reduce((a, b) => a.isAfter(b) ? a : b);
    await Drafts.save(_key(what), {'at': newest.millisecondsSinceEpoch});
  }
}

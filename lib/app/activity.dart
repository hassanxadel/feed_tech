// What waits for the signed-in business, kept live for the badges, the home card and the in-app banner:
// offers to answer, orders to confirm or complete, prices to send, and unread notifications.

import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/features/deals/domain/deal.dart';
import 'package:feedtech/features/deals/domain/deal_rules.dart';
import 'package:feedtech/features/market/domain/ad.dart';
import 'package:feedtech/features/notifications/domain/app_notification.dart';

class Activity extends ChangeNotifier {
  Activity(this.uid, {this.onNew});
  final String uid;

  /// Called with the notifications that arrive while the app runs (not with older ones), newest first.
  final void Function(List<AppNotification>)? onNew;

  var deals = <Deal>[];
  var orders = <Order>[];
  var quotes = <PriceRequest>[];
  var notifications = <AppNotification>[];
  final _subs = <StreamSubscription<Object?>>[];
  Set<String>? _seen;

  void start() {
    void on<T>(Stream<T> s, void Function(T) set) =>
        _subs.add(s.listen((v) {
          set(v);
          notifyListeners();
        }, onError: (Object _) {/* badges are extra: the screens show their own errors */}));
    on(deps.deals.watchMine(), (v) => deals = v);
    on(deps.deals.watchOrders(), (v) => orders = v);
    on(deps.ads.watchMyPriceRequests(), (v) => quotes = v);
    on(deps.notifications.watchMine(), _gotNotifications);
  }

  void _gotNotifications(List<AppNotification> l) {
    notifications = l;
    final seen = _seen;
    _seen = {for (final n in l) n.id};
    if (seen == null) return; // the first load: these were already there
    final fresh = l.where((n) => !n.read && !seen.contains(n.id)).toList();
    if (fresh.isNotEmpty) onNew?.call(fresh);
  }

  /// Things that need this business's decision.
  int get waiting =>
      deals.where((d) => d.turnOf(uid)).length +
      deals.where((d) => d.status == DealStatus.agreed && d.orderId == null && d.isBuyer(uid)).length +
      orders.where((o) => o.status == 'new' && o.isSeller(uid)).length +
      quotes.where((q) => q.waitingFor(uid)).length;

  int get unread => notifications.where((n) => !n.read).length;

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}

/// Gives the screens below it the live [Activity]; they rebuild when it changes.
class ActivityScope extends InheritedNotifier<Activity> {
  const ActivityScope({super.key, required Activity activity, required super.child}) : super(notifier: activity);

  static Activity of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ActivityScope>()!.notifier!;
}

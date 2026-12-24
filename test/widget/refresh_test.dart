// Pull-to-refresh: a pull reads the page again from the server (a new Firestore listener, the market from its first
// page), keeps what is on screen meanwhile (one spinner), and ends with "تم التحديث" or what went wrong.

import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:feedtech/admin/ui.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/skeleton.dart';
import 'package:feedtech/features/deals/presentation/my_orders_screen.dart';
import 'package:feedtech/features/market/presentation/market_screens.dart';
import 'package:feedtech/features/notifications/domain/app_notification.dart';
import 'package:feedtech/features/notifications/presentation/notifications_screen.dart';
import 'package:feedtech/features/profile/domain/me.dart';

import '../support/fakes.dart';
import '../support/screens.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(Me.clear);

  /// Pulls the page down and lets the refresh run (the message is still on screen afterwards).
  Future<void> pull(WidgetTester t, {Type scroll = CustomScrollView}) async {
    await t.fling(find.byType(scroll).first, const Offset(0, 500), 1000);
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  void offline(WidgetTester t) => t.binding.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/connectivity'), (_) async => ['none']);

  AppNotification note(String id, String text) => AppNotification(
      id: id, type: 'offer', title: 'عرض جديد', text: text, kind: 'negotiation', target: 't', read: false, at: now);

  testWidgets('TC-WIDGET-087 the market: a pull reads the first page again, keeps the ads meanwhile, says تم التحديث',
      (t) async {
    final f = useFakes()..ads.live = [testAd(id: 'a', at: DateTime.now())];
    await show(t, const MarketScreen());
    expect(byKey('ad-a'), findsOneWidget);
    final size = f.ads.watched.single;

    f.ads.live = [testAd(id: 'a', at: DateTime.now()), testAd(id: 'b', at: DateTime.now())];
    await t.fling(find.byType(CustomScrollView).first, const Offset(0, 500), 1000);
    await t.pump(const Duration(milliseconds: 300));
    expect(byKey('ad-a'), findsOneWidget, reason: 'still on screen while it reloads');
    expect(find.byType(SkeletonList), findsNothing, reason: 'one spinner: the page\'s');
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(f.ads.watched, [size, size], reason: 'a new listener, from the first page');
    expect(byKey('ad-b'), findsOneWidget);
    expect(find.text('تم التحديث'), findsOneWidget);
    await messageLeaves(t);

    // The server fails: said, and the ads stay.
    f.ads.offline = true;
    await pull(t);
    expect(find.textContaining('تعذّر التحديث'), findsOneWidget);
    await messageLeaves(t);

    // Showing the error, it is pulled again, and loads.
    f.ads.offline = false;
    await show(t, const MarketScreen(key: Key('again')));
    f.ads.offline = true;
    await pull(t);
    await messageLeaves(t);
    expect(find.text('تعذّر تحميل البيانات'), findsOneWidget);
    f.ads.offline = false;
    await pull(t);
    expect(find.text('تعذّر تحميل البيانات'), findsNothing);
    expect(byKey('ad-b'), findsOneWidget);
    await messageLeaves(t);
  });

  testWidgets('TC-WIDGET-088 my orders: a pull reads the deals again, from the server', (t) async {
    final f = useFakes();
    await show(t, const MyOrdersScreen());
    expect(find.text('لا توجد مفاوضات جارية'), findsOneWidget);
    expect(f.deals.listens, 1);

    f.deals.mine = [testDeal()];
    await pull(t);
    expect(f.deals.listens, 2);
    expect(find.text('لا توجد مفاوضات جارية'), findsNothing);
    expect(find.textContaining('جارية:'), findsWidgets);
    expect(find.text('تم التحديث'), findsOneWidget);
    await messageLeaves(t);
  });

  testWidgets('TC-WIDGET-089 notifications: pulled when empty, it shows the new one; without internet it says so',
      (t) async {
    useFakes();
    await show(t, const NotificationsScreen());
    expect(notifications.listens, 1);

    notifications.mine = [note('n1', 'عرض على إعلانك')];
    await pull(t);
    expect(notifications.listens, 2, reason: 'an empty list is pulled too');
    expect(byKey('notification-n1'), findsOneWidget);
    expect(find.text('تم التحديث'), findsOneWidget);
    await messageLeaves(t);

    offline(t);
    await pull(t);
    expect(notifications.listens, 2, reason: 'no internet: not read again');
    expect(find.textContaining('لا يوجد اتصال بالإنترنت'), findsOneWidget);
    await messageLeaves(t);
  });

  testWidgets('TC-WIDGET-090 the iOS control on iPhones, iPads and Macs; the Android circle elsewhere; both green',
      (t) async {
    useFakes();
    // Not const: the same instance would not be built again for the next platform.
    Widget page(String key) => IosPage(key: Key(key), title: 'التنبيهات', refreshable: true, children: const [Text('x')]);
    await show(t, page('android'));
    final circle = t.widget<RefreshIndicator>(byKey('page-refresh'));
    expect(circle.color, const Color(0xFF1B7A43));
    expect(find.byType(CupertinoSliverRefreshControl, skipOffstage: false), findsNothing);

    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await show(t, page('ios'));
    expect(find.byType(CupertinoSliverRefreshControl, skipOffstage: false), findsOneWidget);
    expect(find.byType(RefreshIndicator), findsNothing);
    // A large title: it no longer stretches into the pull, which hid the spinner on iPhones.
    final finger = await t.startGesture(t.getCenter(find.text('x')));
    for (var i = 0; i < 8; i++) {
      await finger.moveBy(const Offset(0, 30));
      await t.pump(const Duration(milliseconds: 16));
    }
    final spinner = find.byType(CupertinoActivityIndicator, skipOffstage: false);
    expect(t.widget<CupertinoActivityIndicator>(spinner.first).color, const Color(0xFF1B7A43));
    await finger.up();
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('تم التحديث'), findsOneWidget);
    await messageLeaves(t);

    debugDefaultTargetPlatformOverride = null;
    await show(t, const IosPage(key: Key('off'), title: 'x', children: [Text('x')]));
    expect(find.byType(RefreshIndicator), findsNothing, reason: 'only on pages with data that changes');
  });

  testWidgets('TC-WIDGET-093 on Android a slow pull of under a third of the screen refreshes; iPhones keep the bounce',
      (t) async {
    useFakes();
    await show(t, const IosPage(title: 'التنبيهات', refreshable: true, children: [Text('x')]));
    final finger = await t.startGesture(t.getCenter(find.text('x')));
    for (var i = 0; i < 30; i++) {
      await finger.moveBy(const Offset(0, 10)); // 300 of 1000 px, slowly: no fling to help it
      await t.pump(const Duration(milliseconds: 32));
    }
    await finger.up();
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('تم التحديث'), findsOneWidget);
    await messageLeaves(t);
    expect(pagePhysics.parent, isA<ClampingScrollPhysics>());

    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(pagePhysics.parent, isA<BouncingScrollPhysics>());
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('TC-WIDGET-091 the dashboard: a pull starts the list stream again, says تم التحديث or the error',
      (t) async {
    var listens = 0;
    final src = StreamController<int>.broadcast(onListen: () => listens++);
    late Future<void> Function() refresh;
    Stream<int> stream = src.stream;
    await show(
        t,
        Scaffold(body: StatefulBuilder(builder: (context, setState) {
          refresh = () {
            final (s, first) = watched(src.stream);
            setState(() => stream = s);
            return first;
          };
          return AdminPage(title: 'طلبات التفعيل', onRefresh: () => refresh(), children: [
            StreamBuilder<int>(stream: stream, builder: (_, s) => Text(s.hasData ? 'عدد ${s.data}' : 'لا شيء')),
          ]);
        })));
    expect(listens, 1);
    src.add(1);
    await settle(t);
    expect(find.text('عدد 1'), findsOneWidget);

    await t.fling(find.byType(ListView), const Offset(0, 500), 1000);
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(milliseconds: 100));
    expect(listens, 2, reason: 'a new listener');
    expect(find.text('عدد 1'), findsOneWidget, reason: 'kept until the new answer');
    src.add(2);
    await settle(t);
    expect(find.text('عدد 2'), findsOneWidget);
    expect(find.text('تم التحديث'), findsOneWidget);
    await messageLeaves(t);

    await t.fling(find.byType(ListView), const Offset(0, 500), 1000);
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(milliseconds: 100));
    src.addError(StateError('permission-denied'));
    await settle(t);
    expect(find.textContaining('تعذّر التحديث'), findsOneWidget);
    await messageLeaves(t);
  });
}

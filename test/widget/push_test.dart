// حسابي › التنبيهات: what the phone or browser really says about notifications, turning them on, and the test one.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/features/notifications/domain/app_notification.dart';
import 'package:feedtech/features/notifications/presentation/notifications_screen.dart';

import '../support/fakes.dart';
import '../support/screens.dart';

String _state(WidgetTester t) => t.widget<Text>(byKey('push-status')).data!;

/// The settings screen on a phone that says [now].
Future<void> _settings(WidgetTester t, PushStatus now) async {
  useFakes();
  push.now = now;
  await show(t, NotificationSettingsScreen(key: UniqueKey()));
}

/// The phone's settings come to the front, then the app again.
Future<void> _leaveAndReturn(WidgetTester t) async {
  for (final s in [
    AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused, //
    AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed,
  ]) {
    t.binding.handleAppLifecycleStateChanged(s);
  }
  await settle(t);
}

void main() {
  testWidgets('TC-WIDGET-114 the settings say how notifications really are on this phone, and what to do', (t) async {
    for (final (status, text, on, test, help) in [
      (PushStatus.on, 'التنبيهات مفعّلة على هذا الهاتف', false, true, null),
      (PushStatus.off, 'التنبيهات غير مفعّلة على هذا الهاتف', true, false, 'حتى لو كان التطبيق مغلقاً'),
      (PushStatus.blocked, 'التنبيهات مغلقة على هذا الهاتف', false, false, 'افتح إعدادات الهاتف'),
      (PushStatus.addToHome, 'التنبيهات غير متاحة على هذا الهاتف', false, false, 'إضافة إلى الشاشة الرئيسية'),
      (PushStatus.unsupported, 'التنبيهات غير متاحة على هذا الهاتف', false, false, 'لا يدعم'),
    ]) {
      await _settings(t, status);
      expect(_state(t), text, reason: '$status');
      expect(byKey('push-on'), on ? findsOneWidget : findsNothing, reason: '$status');
      expect(byKey('push-test'), test ? findsOneWidget : findsNothing, reason: '$status');
      if (help != null) expect(find.textContaining(help), findsOneWidget, reason: '$status');
    }
  });

  testWidgets('TC-WIDGET-115 "فعّل التنبيهات": allowed, refused, and no answer from Firebase; read again after the phone settings',
      (t) async {
    await _settings(t, PushStatus.off);
    await tapKey(t, 'push-on');
    expect(_state(t), contains('مفعّلة على'));
    expect(byKey('push-test'), findsOneWidget);
    await messageLeaves(t);

    // Refused: Android still says "not asked yet" when it is read again, the screen keeps what the user answered.
    await _settings(t, PushStatus.off);
    push.answer = PushStatus.blocked;
    await tapKey(t, 'push-on');
    push.now = PushStatus.off;
    await _leaveAndReturn(t);
    expect(_state(t), contains('مغلقة'));
    expect(find.textContaining('افتح إعدادات الهاتف'), findsOneWidget);
    push.now = PushStatus.on; // switched on there
    await _leaveAndReturn(t);
    expect(_state(t), 'التنبيهات مفعّلة على هذا الهاتف');

    await _settings(t, PushStatus.off);
    push.broken = true;
    await tapKey(t, 'push-on');
    expect(find.textContaining('تعذّر تفعيل التنبيهات'), findsOneWidget);
    expect(byKey('push-on'), findsOneWidget, reason: 'it can be tried again');
  });

  testWidgets('TC-WIDGET-116 "جرّب التنبيه" writes one test notification to my own account', (t) async {
    await _settings(t, PushStatus.on);
    await tapKey(t, 'push-test');
    final r = notifications.reminders.single;
    expect([r.type, r.kind, r.title], ['test', 'test', 'تنبيه تجريبي']);
    expect(find.textContaining('اخرج من التطبيق الآن'), findsOneWidget);
    await messageLeaves(t);
  });

  testWidgets('TC-WIDGET-117 a switch for each kind; the list offers to turn notifications on only while they are off',
      (t) async {
    await _settings(t, PushStatus.on);
    for (final (title, _) in pushTopics.values) {
      await t.scrollUntilVisible(find.text(title), 200, scrollable: find.byType(Scrollable).first);
    }
    await t.scrollUntilVisible(find.text('الطلبيات'), -100, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('الطلبيات'));
    await settle(t);
    expect(notifications.muted, [('orders', true)]);

    for (final s in PushStatus.values) {
      useFakes();
      push.now = s;
      await show(t, NotificationsScreen(key: UniqueKey()));
      final offers = s == PushStatus.off || s == PushStatus.addToHome;
      expect(byKey('push-status'), offers ? findsOneWidget : findsNothing, reason: '$s');
    }
  });
}

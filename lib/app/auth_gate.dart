// Signed out → phone sign-in. Signed in → profile (sign-up if new) → the tabs. Users stay signed in.

import 'dart:async';

import 'package:flutter/material.dart';

import 'package:feedtech/app/activity.dart';
import 'package:feedtech/app/di.dart';
import 'package:feedtech/app/main_shell.dart';
import 'package:feedtech/app/self_reminders.dart';
import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/features/auth/presentation/auth_screens.dart';
import 'package:feedtech/features/notifications/domain/app_notification.dart';
import 'package:feedtech/features/notifications/presentation/notifications_screen.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/profile_screens.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) => StreamBuilder<String?>(
        stream: deps.auth.watchUser(),
        builder: (context, s) {
          if (s.connectionState == ConnectionState.waiting) return const Scaffold(body: LoadingView());
          final uid = s.data;
          if (uid == null) {
            Me.clear();
            return const LoginScreen();
          }
          return ProfileGate(key: ValueKey(uid), uid: uid);
        },
      );
}

class ProfileGate extends StatefulWidget {
  const ProfileGate({super.key, required this.uid});
  final String uid;
  @override
  State<ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<ProfileGate> {
  static Future<void> _load() async {
    final (_, ids) = await (deps.catalog.load(), deps.profiles.verifiedIds()).wait;
    Verified.ids = ids;
  }

  late Future<void> _catalog = _load();
  late final Stream<Business?> _profile = deps.profiles.watch(widget.uid);
  late final Activity _activity = Activity(widget.uid, onNew: _arrived)..start();
  late final StreamSubscription<bool> _switch;
  final _reminders = SelfReminders();
  bool _pushStarted = false;
  bool _active = false; // signed up and not suspended

  @override
  void initState() {
    super.initState();
    Me.uid = widget.uid;
    Me.phone = deps.auth.phone;
    shellTab.value = 0; // every sign-in starts on the home tab
    _switch = deps.notifications.watchAppNotifies().listen((on) {
      FeatureFlags.appNotifies = on;
      _remind();
    });
  }

  @override
  void dispose() {
    _switch.cancel();
    _reminders.stop();
    deps.push.stop();
    _activity.dispose();
    super.dispose();
  }

  void _remind() => _active && FeatureFlags.appNotifies ? _reminders.start() : _reminders.stop();

  /// In front, the newest notification slides down from the top. Behind other apps, the phone's own list shows
  /// each one (on Blaze the Cloud Functions push them there).
  Future<void> _arrived(List<AppNotification> fresh) async {
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == null || state == AppLifecycleState.resumed || state == AppLifecycleState.inactive) {
      final n = fresh.first;
      return showTopBanner(n.title.isEmpty ? 'فيد تك' : n.title, n.text, onTap: () => _open(n.kind, n.target, n.id));
    }
    if (!FeatureFlags.appNotifies) return;
    final muted = await deps.notifications.watchMuted().first.catchError((Object _) => <String>{});
    for (final n in fresh.take(5)) {
      if (!muted.contains(topicOf(n.type))) await deps.push.show(n);
    }
  }

  /// A tapped banner or phone notification.
  void _open(String kind, String target, String id) {
    final c = appNavigator.currentContext;
    if (c == null) return;
    if (id.isNotEmpty) deps.notifications.markRead(id).ignore();
    open(c, screenFor(kind, target) ?? const NotificationsScreen());
  }

  /// Once per sign-in, after the profile is loaded: phone notifications on this device.
  void _startPush() {
    if (_pushStarted) return;
    _pushStarted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => deps.push.start(onOpen: _open));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
        future: _catalog,
        builder: (context, c) {
          if (c.hasError) return Scaffold(body: errorView(() => setState(() => _catalog = _load())));
          if (c.connectionState != ConnectionState.done) return const Scaffold(body: LoadingView());
          return StreamBuilder<Business?>(
            stream: _profile,
            builder: (context, s) {
              if (s.hasError) return Scaffold(body: errorView());
              if (s.connectionState == ConnectionState.waiting && !s.hasData) return const Scaffold(body: LoadingView());
              final me = s.data;
              if (me == null) return deps.profiles.deleting ? const Scaffold(body: LoadingView()) : const SignUpScreen();
              Me.profile = me;
              _active = !me.suspended;
              _remind();
              if (me.suspended) {
                // Close any screen opened on top, so a suspension stops the account right away.
                WidgetsBinding.instance.addPostFrameCallback((_) => appNavigator.currentState?.popUntil((r) => r.isFirst));
                return const SuspendedScreen();
              }
              _startPush();
              return ActivityScope(activity: _activity, child: MainShell(profile: me));
            },
          );
        },
      );
}

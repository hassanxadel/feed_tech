import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/auth/presentation/auth_screens.dart';
import 'package:feedtech/features/home/presentation/home_screens.dart';
import 'package:feedtech/app/main_shell.dart';
import 'package:feedtech/features/notifications/presentation/notifications_screen.dart';
import 'package:feedtech/features/profile/presentation/profile_screens.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/features/profile/data/account_service.dart';
import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/features/notifications/data/push_service.dart';
import 'package:feedtech/features/profile/data/verification_service.dart';

/// Signed out → phone sign-in. Signed in → profile (sign-up if new) → home. Users stay signed in.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, s) {
          if (s.connectionState == ConnectionState.waiting) return const Scaffold(body: LoadingView());
          final user = s.data;
          if (user == null) return const LoginScreen();
          return ProfileGate(key: ValueKey(user.uid), uid: user.uid);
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
  static Future<void> _load() => Future.wait([Catalog.load(), Verified.load()]);
  late Future<void> _catalog = _load();
  bool _pushStarted = false;

  @override
  void initState() {
    super.initState();
    shellTab.value = 0; // every sign-in starts on the home tab
  }

  @override
  void dispose() {
    Push.stop();
    super.dispose();
  }

  /// Once per sign-in, after the profile is loaded: phone notifications on this device.
  void _startPush() {
    if (_pushStarted) return;
    _pushStarted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => Push.start(
          onShow: (text) {
            final c = appNavigator.currentContext;
            if (c != null) showInfo(c, text);
          },
          onOpen: (kind, target) {
            final c = appNavigator.currentContext;
            final screen = screenFor(kind, target);
            if (c != null) open(c, screen ?? const NotificationsScreen());
          },
        ));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
        future: _catalog,
        builder: (context, c) {
          if (c.hasError) {
            return Scaffold(body: errorView(() => setState(() => _catalog = _load())));
          }
          if (c.connectionState != ConnectionState.done) return const Scaffold(body: LoadingView());
          return StreamBuilder<Doc>(
            stream: db.doc('users/${widget.uid}').snapshots(),
            builder: (context, s) {
              if (s.hasError) return Scaffold(body: errorView());
              if (!s.hasData) return const Scaffold(body: LoadingView());
              if (!s.data!.exists) return deletingAccount ? const Scaffold(body: LoadingView()) : const SignUpScreen();
              Me.data = s.data!.data()!;
              if (Me.data['suspended'] == true) {
                // Close any screen opened on top, so a suspension stops the account right away.
                WidgetsBinding.instance
                    .addPostFrameCallback((_) => appNavigator.currentState?.popUntil((r) => r.isFirst));
                return const SuspendedScreen();
              }
              _startPush();
              return MainShell(profile: Me.data);
            },
          );
        },
      );
}

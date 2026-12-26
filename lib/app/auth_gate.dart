// Signed out → phone sign-in. Signed in → profile (sign-up if new) → the tabs, at once. The market and the requests
// open once staff activate the account (accounts/{uid}, live); until then and after its end they show the activation
// popup (lib/features/profile/presentation/activation.dart). Users stay signed in.

import 'dart:async';

import 'package:flutter/material.dart';

import 'package:feedtech/app/activity.dart';
import 'package:feedtech/app/di.dart';
import 'package:feedtech/app/main_shell.dart';
import 'package:feedtech/app/self_reminders.dart';
import 'package:feedtech/core/data/browser_push.dart';
import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/features/auth/presentation/auth_screens.dart';
import 'package:feedtech/features/deals/presentation/deals_screens.dart';
import 'package:feedtech/features/market/domain/ad.dart';
import 'package:feedtech/features/market/domain/market_rules.dart';
import 'package:feedtech/features/moderation/domain/moderation.dart';
import 'package:feedtech/features/notifications/domain/app_notification.dart';
import 'package:feedtech/features/notifications/presentation/notifications_screen.dart';
import 'package:feedtech/features/profile/domain/account.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/activation.dart';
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
          return PhoneGate(key: ValueKey(uid), uid: uid);
        },
      );
}

/// No phone, no app: a Google or Apple account without a password has no login name, so it proves a phone first
/// (phoneVerifications/{uid}, also required by firestore.rules). Closed half-way, it opens here again.
class PhoneGate extends StatefulWidget {
  const PhoneGate({super.key, required this.uid});
  final String uid;
  @override
  State<PhoneGate> createState() => _PhoneGateState();
}

class _PhoneGateState extends State<PhoneGate> {
  late final Stream<String?> _phone =
      deps.auth.phone.isNotEmpty ? Stream.value(deps.auth.phone) : deps.auth.watchProvedPhone(widget.uid);
  bool _proving = false; // the flow stays until its optional password step is done

  @override
  Widget build(BuildContext context) => StreamBuilder<String?>(
        stream: _phone,
        builder: (context, s) {
          if (s.hasError) return Scaffold(body: errorView());
          if (s.connectionState == ConnectionState.waiting) return const Scaffold(body: LoadingView());
          final phone = s.data;
          if (phone == null || _proving) {
            _proving = true;
            return PhoneCodeFlow(purpose: 'idp', onDone: () => setState(() => _proving = false));
          }
          return ProfileGate(uid: widget.uid, phone: phone);
        },
      );
}

class ProfileGate extends StatefulWidget {
  const ProfileGate({super.key, required this.uid, required this.phone});
  final String uid, phone;
  @override
  State<ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<ProfileGate> with WidgetsBindingObserver {
  late Future<void> _catalog = deps.catalog.load();
  late final Stream<Business?> _profile = deps.profiles.watch(widget.uid);
  // Live, and read again from the server whenever the app comes back to the front.
  late Stream<Account?> _account = _watchAccount();
  Future<void>? _verified; // badges: other businesses' profiles, readable once the account is active
  Timer? _expiry;
  bool _welcomed = false;
  // An active business's app keeps today's averages saved from the live ads, for البورصة (the free part reads only
  // those averages).
  StreamSubscription<List<Ad>>? _prices;
  // Made on first use in the tabs, so dispose never starts one after sign-out.
  Activity? _activityOrNull;
  Activity get _activity => _activityOrNull ??= Activity(widget.uid, onNew: _arrived)..start();
  late final StreamSubscription<bool> _switch;
  late final StreamSubscription<Map<String, String>> _blocks;
  final _reminders = SelfReminders();
  final _profileReminder = ProfileReminder();
  bool _pushStarted = false;
  bool _active = false; // activated, not expired and not suspended
  bool _reported = false; // the monthly report reminder was looked at this sign-in
  bool _linked = false; // a web address with ?order=<id> (an Excel export's link) was opened

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Me.uid = widget.uid;
    Me.phone = widget.phone;
    shellTab.value = 0; // every sign-in starts on the home tab
    _switch = deps.notifications.watchAppNotifies().listen((on) {
      FeatureFlags.appNotifies = on;
      _remind();
    });
    // The businesses I blocked: the market leaves out what they post (App Store guideline 1.2).
    _blocks = deps.moderation.watchBlocked(widget.uid).listen((b) => Blocked.ids.value = b, onError: (Object _) {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _recheck();
  }

  void _recheck() => setState(() => _account = _watchAccount());

  // Membership is set as each answer arrives, before the screens build with it (never during a build).
  Stream<Account?> _watchAccount() => deps.profiles.watchAccount(widget.uid).map((a) {
        _member(accessFor(a, DateTime.now()));
        _timeExpiry(a);
        return a;
      });

  /// Activated: the market and the requests open at once. No longer active: the screens of the market close.
  void _member(Access access) {
    final was = Membership.active;
    Membership.access.value = access;
    if (access == Access.home) {
      _prices ??= deps.ads.watchLive().listen((ads) => deps.prices.saveToday(publicAverages(ads, DateTime.now())),
          onError: (Object _) => _prices = null);
      // Badges are extra: without them the market still works, and the next answer tries again.
      _verified ??= deps.profiles.verifiedIds().then((ids) {
        Verified.ids = ids;
        if (mounted) setState(() {});
      }).catchError((Object _) => _verified = null);
    } else {
      _prices?.cancel();
      _prices = null;
      if (was) {
        _toFirst();
        shellTab.value = 0;
      }
    }
    // Cloud API mode: the activation details on WhatsApp, sent once; asking again on later visits is a no-op.
    if (access == Access.pending && !_welcomed) {
      _welcomed = true;
      deps.profiles.askWelcome().catchError((Object _) {});
    }
  }

  /// Leaves the market the moment an active account reaches its end, even while the app stays open.
  void _timeExpiry(Account? a) {
    _expiry?.cancel();
    final end = a?.status == AccountStatus.active ? a!.expiresAt : null;
    if (end == null) return;
    final left = end.difference(DateTime.now());
    if (left > Duration.zero && left < const Duration(days: 20)) {
      _expiry = Timer(left, () {
        _member(accessFor(a, DateTime.now()));
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _expiry?.cancel();
    _prices?.cancel();
    _switch.cancel();
    _blocks.cancel();
    Blocked.clear();
    _reminders.stop();
    _profileReminder.stop();
    deps.push.stop();
    _activityOrNull?.dispose();
    Membership.access.value = Access.pending;
    super.dispose();
  }

  void _remind() => _active && FeatureFlags.appNotifies ? _reminders.start() : _reminders.stop();

  /// In front, the newest notification slides down from the top at once; a web page adds the sound itself. Behind
  /// other apps or closed, the phone's own list shows each one, pushed by the server (docs/NOTIFICATIONS.md).
  void _arrived(List<AppNotification> arrived) {
    // "كمّل بياناتك" is the app's own note, on home already: nothing arrived.
    final fresh = arrived.where((n) => n.type != 'profile').toList();
    if (fresh.isEmpty) return;
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed && state != AppLifecycleState.inactive) return;
    final n = fresh.first;
    beep();
    showTopBanner(n.title.isEmpty ? 'فيد تك' : n.title, n.text, onTap: () => _open(n.kind, n.target, n.id));
  }

  /// A tapped banner or phone notification.
  void _open(String kind, String target, String id) {
    final c = appNavigator.currentContext;
    if (c == null) return;
    if (id.isNotEmpty) deps.notifications.markRead(id).ignore();
    open(c, screenFor(kind, target) ?? const NotificationsScreen());
  }

  /// Once per sign-in, after the profile and the account are loaded (a tap that started the app opens its screen, which
  /// needs to know whether the account is active): phone notifications on this device, activated or not, so the "account
  /// activated" notice can reach the phone.
  void _startPush() {
    if (_pushStarted) return;
    _pushStarted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => deps.push.start(onOpen: _open));
  }

  /// Close any screen opened on top, so a stop takes effect right away.
  void _toFirst() => WidgetsBinding.instance.addPostFrameCallback((_) => appNavigator.currentState?.popUntil((r) => r.isFirst));

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
        future: _catalog,
        builder: (context, c) {
          if (c.hasError) return Scaffold(body: errorView(() => setState(() => _catalog = deps.catalog.load())));
          if (c.connectionState != ConnectionState.done) return const Scaffold(body: LoadingView());
          return StreamBuilder<Business?>(
            stream: _profile,
            builder: (context, s) {
              if (s.hasError) return Scaffold(body: errorView());
              if (s.connectionState == ConnectionState.waiting && !s.hasData) return const Scaffold(body: LoadingView());
              final me = s.data;
              if (me == null) return deps.profiles.deleting ? const Scaffold(body: LoadingView()) : const SignUpScreen();
              Me.profile = me;
              return StreamBuilder<Account?>(
                stream: _account,
                builder: (context, a) {
                  if (a.hasError) return Scaffold(body: errorView(_recheck));
                  // While a re-check waits for the server, the last server answer stays (no reload of the tabs).
                  if (a.connectionState == ConnectionState.waiting && !a.hasData) {
                    return const Scaffold(body: LoadingView());
                  }
                  final access = accessFor(a.data, DateTime.now());
                  _startPush();
                  _active = access == Access.home && !me.suspended;
                  _remind();
                  if (_active && !_reported) {
                    _reported = true;
                    remindMonthlyReport(DateTime.now());
                  }
                  // Staff refused or suspended the account: a wall, as before. Pending and expired get the app.
                  if (access == Access.rejected || access == Access.inactive) {
                    _toFirst();
                    return AccountGateScreen(access: access, onRefresh: _recheck);
                  }
                  if (me.suspended) {
                    _toFirst();
                    return const SuspendedScreen();
                  }
                  _profileReminder.update(me);
                  if (Me.weakPassword) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      final c = appNavigator.currentContext;
                      if (c != null) askStrongerPassword(c);
                    });
                  }
                  if (!_linked) {
                    _linked = true;
                    final order = Uri.base.queryParameters['order'] ?? '';
                    if (order.isNotEmpty) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        final c = appNavigator.currentContext;
                        if (c != null) open(c, OrderScreen(id: order)); // the activation popup, while not active
                      });
                    }
                  }
                  return ActivityScope(activity: _activity, child: MainShell(profile: me));
                },
              );
            },
          );
        },
      );
}

// Messages, confirmations, loading/empty/error states, live builders and the in-app banner.

import 'dart:async';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/utils/validators.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/core/widgets/skeleton.dart';
import 'package:feedtech/core/theme/app_theme.dart';

TextTheme tt(BuildContext c) => Theme.of(c).textTheme;

// ── Feedback ────────────────────────────────────────────────────────────────

/// [short]: a passing word (after a pull-to-refresh), gone in 2 seconds instead of 5.
void showDone(BuildContext context, String text, {bool short = false}) {
  Haptic.success();
  _toast(context, text, Symbols.check_circle_rounded, C.green, seconds: short ? 2 : 5);
}

void showProblem(BuildContext context, String text) {
  Haptic.warn();
  _toast(context, text, Symbols.error_rounded, C.red);
}

/// The app's navigator, for opening a screen from outside the widget tree (a tapped phone notification).
final appNavigator = GlobalKey<NavigatorState>();

void showInfo(BuildContext context, String text) => _toast(context, text, Symbols.info_rounded, C.ink);

void _toast(BuildContext context, String text, IconData icon, Color color, {int seconds = 5}) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        backgroundColor: color,
        duration: Duration(seconds: seconds),
        content: Row(children: [
          Icon(icon, color: Colors.white, size: 28, fill: 1),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ]),
      ));

/// A yes/no question in plain words (an iOS alert). Returns true only on "yes".
Future<bool> confirm(BuildContext context, String question,
        {String yes = 'نعم', String no = 'لا، رجوع', bool destructive = false}) =>
    iosConfirm(context, question, yes: yes, no: no, destructive: destructive);

var _saving = false;

/// Runs a write with clear feedback. Returns true on success.
/// - A second tap while the first is still saving is ignored (no double orders or offers).
/// - With no network it says so and does not try (a queued write could be sent twice later).
/// - On a slow connection it tells the user it is still working.
Future<bool> attempt(BuildContext context, Future<void> Function() write) async {
  if (_saving) return false;
  if (!await Net.online()) {
    if (context.mounted) showProblem(context, 'لا يوجد اتصال بالإنترنت. اتصل بالإنترنت ثم حاول مرة أخرى.');
    return false;
  }
  _saving = true;
  final slow = Timer(const Duration(seconds: 8), () {
    if (context.mounted) showInfo(context, 'الاتصال بطيء. ما زلنا نحفظ، انتظر قليلاً…');
  });
  try {
    await write().timeout(const Duration(seconds: 45));
    return true;
  } on TimeoutException {
    if (context.mounted) showProblem(context, 'الاتصال ضعيف جداً. تأكد من الإنترنت قبل المحاولة مرة أخرى.');
    return false;
  } on ValidationError catch (e) {
    if (context.mounted) showProblem(context, e.message);
    return false;
  } catch (e, st) {
    if (e is! FirebaseException || e.code != 'permission-denied') reportError(e, st, reason: 'write');
    if (context.mounted) showProblem(context, 'حدثت مشكلة ولم يتم الحفظ. حاول مرة أخرى.');
    return false;
  } finally {
    slow.cancel();
    _saving = false;
  }
}

// ── States ──────────────────────────────────────────────────────────────────

class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.text = 'لحظة من فضلك…'});
  final String text;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CupertinoActivityIndicator(radius: 16),
            const SizedBox(height: 14),
            Text(text, style: tt(context).bodyLarge?.copyWith(color: C.muted)),
          ]),
        ),
      );
}

/// Empty and error states: what happened, and what to do next.
class MessageView extends StatelessWidget {
  const MessageView({super.key, required this.icon, required this.title, this.text, this.action, this.onAction});
  final IconData icon;
  final String title;
  final String? text, action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 76,
              height: 76,
              decoration: const BoxDecoration(color: C.group, shape: BoxShape.circle),
              child: Icon(icon, size: 38, color: C.muted),
            ),
            const SizedBox(height: 14),
            Text(title, style: tt(context).titleMedium, textAlign: TextAlign.center),
            if (text != null) ...[
              const SizedBox(height: 6),
              Text(text!, style: tt(context).bodyMedium?.copyWith(color: C.muted), textAlign: TextAlign.center),
            ],
            if (action != null) ...[
              const SizedBox(height: 20),
              SizedBox(width: double.infinity, child: FilledButton(onPressed: onAction, child: Text(action!))),
            ],
          ]),
        ),
      );
}

Widget errorView([VoidCallback? retry]) => MessageView(
      icon: Symbols.wifi_off_rounded,
      title: 'تعذّر تحميل البيانات',
      text: 'تأكد من الاتصال بالإنترنت ثم حاول مرة أخرى',
      action: retry == null ? null : 'حاول مرة أخرى',
      onAction: retry,
    );

/// A live stream with loading (skeleton) and error states built in. Pulled to refresh (an [IosPage] above), it
/// listens again and keeps its rows on screen until the new ones come: one spinner, the page's.
class Live<T> extends StatefulWidget {
  const Live(this.stream, {super.key, required this.builder, this.loading = const SkeletonList()});
  final Stream<T> stream;
  final Widget Function(BuildContext, T) builder;
  final Widget loading;
  @override
  State<Live<T>> createState() => _LiveState<T>();
}

class _LiveState<T> extends State<Live<T>> {
  StreamSubscription<T>? _sub;
  late T _data;
  var _has = false;
  Object? _error;
  int? _gen;

  void _listen([Completer<void>? fresh]) {
    // Cancel first: a Firestore stream shares one listener while anyone listens, so only then does listening
    // again start a new one, read from the server.
    _sub?.cancel();
    _sub = widget.stream.listen((d) {
      if (mounted) {
        setState(() {
          _data = d;
          _has = true;
          _error = null;
        });
      }
      if (fresh?.isCompleted == false) fresh!.complete();
    }, onError: (Object e) {
      if (mounted) setState(() => _error = e);
      if (fresh?.isCompleted == false) fresh!.completeError(e);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final refresh = Refresh.of(context), gen = refresh?.gen ?? 0;
    if (gen == _gen) return;
    final first = _gen == null;
    _gen = gen;
    if (first) return _listen();
    if (!widget.stream.isBroadcast) return; // a one-time stream (in tests) cannot be listened to twice
    final fresh = Completer<void>();
    refresh!.wait(fresh.future);
    _listen(fresh);
  }

  @override
  void didUpdateWidget(Live<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stream != widget.stream) _listen();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return errorView();
    if (!_has) return widget.loading;
    return AnimatedSwitcher(duration: Motion.of(context, Motion.fast), child: widget.builder(context, _data));
  }
}

/// A live single item for a whole screen: skeleton while loading, a message when it no longer exists.
class LiveOne<T> extends StatelessWidget {
  const LiveOne(this.stream, {super.key, required this.builder});
  final Stream<T?> stream;
  final Widget Function(BuildContext, T) builder;
  @override
  Widget build(BuildContext context) => StreamBuilder<T?>(
        stream: stream,
        builder: (context, s) {
          if (s.hasError) return IosPage(title: '', large: false, children: [errorView()]);
          if (s.connectionState == ConnectionState.waiting && !s.hasData) {
            return const IosPage(title: '', large: false, children: [SkeletonRows(count: 5)]);
          }
          if (s.data == null) {
            return const IosPage(title: '', large: false, children: [
              MessageView(icon: Symbols.search_off_rounded, title: 'هذا العنصر لم يعد موجوداً'),
            ]);
          }
          return builder(context, s.data as T);
        },
      );
}

// ── In-app banner ──────────────────────────────────────────────────────────────

VoidCallback? _closeBanner;

/// A notification that slides down from the top while the app is open; tap it to open, swipe it away.
void showTopBanner(String title, String text, {VoidCallback? onTap}) {
  final overlay = appNavigator.currentState?.overlay;
  if (overlay == null) return;
  _closeBanner?.call(); // a newer notification replaces the one on screen
  late final OverlayEntry entry;
  var closed = false;
  // Runs once: the banner closes itself after 6 seconds, but a newer one may have closed it first.
  void close() {
    if (closed) return;
    closed = true;
    entry
      ..remove()
      ..dispose();
    if (_closeBanner == close) _closeBanner = null;
  }

  entry = OverlayEntry(
      builder: (c) => _TopBanner(key: const Key('top-banner'), title: title, text: text, onTap: onTap, onClose: close));
  _closeBanner = close;
  overlay.insert(entry);
  Haptic.select();
}

class _TopBanner extends StatefulWidget {
  const _TopBanner({super.key, required this.title, required this.text, required this.onClose, this.onTap});
  final String title, text;
  final VoidCallback? onTap;
  final VoidCallback onClose;
  @override
  State<_TopBanner> createState() => _TopBannerState();
}

class _TopBannerState extends State<_TopBanner> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Motion.normal);
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.status == AnimationStatus.dismissed) {
      Motion.reduced(context) ? _c.value = 1 : _c.forward();
      _timer = Timer(const Duration(seconds: 6), _hide);
    }
  }

  Future<void> _hide() async {
    _timer?.cancel();
    if (!mounted) return;
    await _c.reverse();
    widget.onClose();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: SafeArea(
          child: SlideTransition(
            position: Tween(begin: const Offset(0, -1.3), end: Offset.zero)
                .animate(CurvedAnimation(parent: _c, curve: Motion.curve)),
            child: Dismissible(
              key: const ValueKey('banner'),
              direction: DismissDirection.up,
              onDismissed: (_) => widget.onClose(),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                child: Material(
                  color: Colors.white,
                  elevation: 8,
                  shadowColor: const Color(0x33000000),
                  borderRadius: BorderRadius.circular(R.card),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(R.card),
                    onTap: () {
                      _hide();
                      widget.onTap?.call();
                    },
                    child: Semantics(
                      liveRegion: true,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const IconSquare(Symbols.notifications_rounded, color: C.green),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(widget.title,
                                      style: tt(context).titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                                  Text(widget.text,
                                      style: tt(context).bodyMedium, maxLines: 3, overflow: TextOverflow.ellipsis),
                                ]),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

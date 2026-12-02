// Messages, confirmations, loading/empty/error states and live Firestore builders.

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/presentation/widgets/ios.dart';
import 'package:feedtech/services/app_services.dart';
import 'package:feedtech/services/firebase_service.dart';
import 'package:feedtech/shared/constants/app_theme.dart';

TextTheme tt(BuildContext c) => Theme.of(c).textTheme;

// ── Feedback ────────────────────────────────────────────────────────────────

void showDone(BuildContext context, String text) {
  Haptic.success();
  _toast(context, text, Symbols.check_circle_rounded, C.green);
}

void showProblem(BuildContext context, String text) {
  Haptic.warn();
  _toast(context, text, Symbols.error_rounded, C.red);
}

/// The app's navigator, for opening a screen from outside the widget tree (a tapped phone notification).
final appNavigator = GlobalKey<NavigatorState>();

void showInfo(BuildContext context, String text) => _toast(context, text, Symbols.info_rounded, C.ink);

void _toast(BuildContext context, String text, IconData icon, Color color) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(
    backgroundColor: color,
    duration: const Duration(seconds: 5),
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

/// A live query with loading and error states built in.
class Live extends StatelessWidget {
  const Live(this.query, {super.key, required this.builder, this.loading = const LoadingView()});
  final Query<Json> query;
  final Widget Function(BuildContext, List<QDoc>) builder;
  final Widget loading;
  @override
  Widget build(BuildContext context) => StreamBuilder<QuerySnapshot<Json>>(
        stream: query.snapshots(),
        builder: (context, s) {
          if (s.hasError) return errorView();
          if (!s.hasData) return loading;
          return builder(context, s.data!.docs);
        },
      );
}

/// A live single document with loading and error states built in (whole screens).
class LiveDoc extends StatelessWidget {
  const LiveDoc(this.ref, {super.key, required this.builder});
  final DocumentReference<Json> ref;
  final Widget Function(BuildContext, Doc) builder;
  @override
  Widget build(BuildContext context) => StreamBuilder<Doc>(
        stream: ref.snapshots(),
        builder: (context, s) {
          if (s.hasError) return IosPage(title: '', large: false, children: [errorView()]);
          if (!s.hasData) return const IosPage(title: '', large: false, children: [SizedBox(height: 120), LoadingView()]);
          if (!s.data!.exists) {
            return const IosPage(title: '', large: false, children: [
              MessageView(icon: Symbols.search_off_rounded, title: 'هذا العنصر لم يعد موجوداً'),
            ]);
          }
          return builder(context, s.data!);
        },
      );
}

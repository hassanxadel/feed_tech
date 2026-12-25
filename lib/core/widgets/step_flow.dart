// Step-by-step forms with progress, back, and saved drafts.

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/core/data/drafts.dart';
import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/core/theme/app_theme.dart';

/// Frame for one step of a form: iOS navigation bar, "خطوة 2 من 7" with a progress line,
/// one question, and the main button pinned at the bottom.
class StepFlow extends StatelessWidget {
  const StepFlow({
    super.key,
    required this.title,
    required this.step,
    required this.total,
    required this.child,
    required this.onNext,
    required this.onBack,
    this.nextLabel = 'التالي',
    this.busy = false,
    this.extra,
    this.banner,
    this.error,
    this.errorTick = 0,
  });
  final String title, nextLabel;
  final int step, total;
  final Widget child;
  final VoidCallback onNext, onBack;
  final bool busy;
  final Widget? extra, banner;
  final String? error; // shown under the question, shaking on every failed "التالي"
  final int errorTick;

  @override
  Widget build(BuildContext context) {
    // While typing, a small phone needs the progress line's room for the field itself.
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PopScope(
      // The phone's back gesture goes one step back, like the on-screen button.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !busy) onBack();
      },
      child: Scaffold(
        appBar: CupertinoNavigationBar(
          leading: CupertinoNavigationBarBackButton(
            key: const Key('step-back'),
            previousPageTitle: step > 1 ? 'السابق' : 'رجوع',
            color: C.green,
            // Never null: a null onPressed means "pop this route", which the first sign-up screen cannot do.
            onPressed: () {
              if (!busy) onBack();
            },
          ),
          middle: Text(title),
          backgroundColor: const Color(0xF2FFFFFF),
          border: const Border(bottom: BorderSide(color: C.line, width: 0.6)),
        ),
        body: Column(children: [
          if (!typing)
            Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('خطوة $step من $total', style: tt(context).labelMedium?.copyWith(color: C.muted)),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: step / total),
                  duration: const Duration(milliseconds: 250),
                  builder: (_, v, __) => LinearProgressIndicator(value: v, minHeight: 6),
                ),
              ),
            ]),
          ),
          if (!typing && banner != null) banner!,
          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: pagePhysics,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [child],
            ),
          ),
        ]),
        bottomNavigationBar: BottomActions(children: [
          // Above the button, not under the form: on a long step it would be out of sight.
          if (error != null) FieldError(error, tick: errorTick),
          FilledButton(
            key: const Key('step-next'),
            onPressed: busy
                ? null
                : () {
                    Haptic.tap();
                    onNext();
                  },
            child: busy ? const CupertinoActivityIndicator(color: Colors.white, radius: 12) : Text(nextLabel),
          ),
          if (extra != null) extra!,
        ]),
      ),
    );
  }
}

/// The question asked on a step.
class Ask extends StatelessWidget {
  const Ask(this.title, {super.key, this.hint});
  final String title;
  final String? hint;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity, // questions line up at the start (right), not centred
        padding: const EdgeInsetsDirectional.fromSTEB(4, 0, 4, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: tt(context).headlineSmall),
          if (hint != null) ...[const SizedBox(height: 6), Text(hint!, style: tt(context).bodyMedium?.copyWith(color: C.muted))],
        ]),
      );
}

/// Saves the form on every change and restores it when the user comes back.
mixin DraftForm<T extends StatefulWidget> on State<T> {
  String get draftKey;
  Json defaults();
  Json v = {};
  int step = 1;
  bool restored = false;

  @override
  void initState() {
    super.initState();
    v = defaults();
    Drafts.load(draftKey).then((d) {
      if (d == null || !mounted) return;
      setState(() {
        v = {...v, ...d}..remove('_step');
        step = (d['_step'] ?? 1) as int;
        restored = true;
      });
    });
  }

  void _persist() => Drafts.save(draftKey, {...v, '_step': step});

  String? error;
  int errorTick = 0;

  void set(String key, Object? value) {
    setState(() {
      v[key] = value;
      error = null;
    });
    _persist();
  }

  /// Shows [problem] under the question (or clears it). True when there is one.
  bool fail(String? problem) {
    setState(() {
      error = problem;
      if (problem != null) errorTick++;
    });
    if (problem != null) Haptic.warn();
    return problem != null;
  }

  void go(int s) {
    setState(() {
      step = s;
      error = null;
    });
    _persist();
  }

  void back() => step > 1 ? go(step - 1) : Navigator.pop(context);

  void startOver() {
    Drafts.clear(draftKey);
    setState(() {
      v = defaults();
      step = 1;
      restored = false;
    });
  }

  Widget? get restoredBanner => restored
      ? Container(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 4, 4),
          decoration: BoxDecoration(color: C.goldBg, borderRadius: BorderRadius.circular(R.field)),
          child: Row(children: [
            const Icon(Symbols.history_rounded, color: C.goldInk),
            const SizedBox(width: 8),
            Expanded(child: Text('استرجعنا ما كتبته سابقاً', style: tt(context).labelMedium?.copyWith(color: C.goldInk))),
            TextButton(onPressed: startOver, child: const Text('ابدأ من جديد')),
          ]),
        )
      : null;
}

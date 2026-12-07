// Calm motion (200–350 ms, ease-out) that switches off when the phone asks for less motion:
// buttons that react to a press and show progress, list items that ease in, a shake for an inline
// error, and the success check mark.

import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/widgets/ios.dart';

abstract final class Motion {
  static const fast = Duration(milliseconds: 200), normal = Duration(milliseconds: 280), slow = Duration(milliseconds: 350);
  static const curve = Curves.easeOutCubic;

  /// True when the phone's "reduce motion" (iOS) or "remove animations" (Android) is on.
  static bool reduced(BuildContext c) => MediaQuery.maybeDisableAnimationsOf(c) ?? false;
  static Duration of(BuildContext c, [Duration d = normal]) => reduced(c) ? Duration.zero : d;
}

/// Grows or shrinks smoothly with its content. With "reduce motion" on, the size simply changes: AnimatedSize
/// cannot take a zero duration (it would finish inside its own layout, which Flutter does not allow).
class GrowSize extends StatelessWidget {
  const GrowSize({super.key, required this.child, this.duration = Motion.normal, this.alignment = Alignment.center});
  final Widget child;
  final Duration duration;
  final AlignmentGeometry alignment;
  @override
  Widget build(BuildContext context) => Motion.reduced(context)
      ? child
      : AnimatedSize(duration: duration, curve: Motion.curve, alignment: alignment, child: child);
}

/// Shrinks its child a little while a finger is on it, like an iOS button.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, this.enabled = true});
  final Widget child;
  final bool enabled;
  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  var _down = false;
  void _set(bool v) {
    if (widget.enabled && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(
          scale: _down ? 0.97 : 1,
          duration: Motion.of(context, const Duration(milliseconds: 120)),
          curve: Motion.curve,
          child: widget.child,
        ),
      );
}

enum ButtonKind { filled, outlined, text }

/// The app's action button. [onPressed] may be async: while it runs the button shows a spinner and
/// ignores more taps (no double submits). A light haptic confirms the tap.
class ActionButton extends StatefulWidget {
  const ActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.kind = ButtonKind.filled,
    this.busy = false,
    this.destructive = false,
  });
  final String label;
  final IconData? icon;
  final Future<void> Function()? onPressed;
  final ButtonKind kind;
  final bool busy, destructive;
  @override
  State<ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<ActionButton> {
  var _running = false;

  Future<void> _tap() async {
    if (_running || widget.busy) return;
    Haptic.tap();
    setState(() => _running = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _running || widget.busy;
    final enabled = widget.onPressed != null && !busy;
    final filled = widget.kind == ButtonKind.filled;
    final color = widget.destructive ? C.red : C.green;
    final content = AnimatedSwitcher(
      duration: Motion.of(context, Motion.fast),
      child: busy
          ? SizedBox(
              key: const ValueKey('busy'),
              height: 24,
              child: CupertinoActivityIndicator(color: filled ? Colors.white : color, radius: 11),
            )
          : Row(key: const ValueKey('label'), mainAxisSize: MainAxisSize.min, children: [
              if (widget.icon != null) ...[Icon(widget.icon), const SizedBox(width: 8)],
              Flexible(child: Text(widget.label, textAlign: TextAlign.center)),
            ]),
    );
    final onPressed = enabled ? _tap : null;
    // While busy the button keeps its colour (only the spinner shows), so it does not look broken.
    final style = busy
        ? ButtonStyle(
            backgroundColor: WidgetStatePropertyAll(filled ? color : null),
            foregroundColor: WidgetStatePropertyAll(filled ? Colors.white : color),
          )
        : (widget.destructive
            ? (filled
                ? FilledButton.styleFrom(backgroundColor: C.red)
                : OutlinedButton.styleFrom(foregroundColor: C.red, side: const BorderSide(color: C.red)))
            : null);
    final button = switch (widget.kind) {
      ButtonKind.filled => FilledButton(onPressed: busy ? () {} : onPressed, style: style, child: content),
      ButtonKind.outlined => OutlinedButton(onPressed: busy ? () {} : onPressed, style: style, child: content),
      ButtonKind.text => TextButton(onPressed: busy ? () {} : onPressed, style: style, child: content),
    };
    return Semantics(
      liveRegion: busy,
      label: busy ? 'جارٍ التنفيذ' : null,
      child: PressScale(enabled: enabled, child: AbsorbPointer(absorbing: busy, child: button)),
    );
  }
}

/// Fades and lifts a list item in the first time it appears; the first few start one after another.
class EnterAnimation extends StatefulWidget {
  const EnterAnimation({super.key, required this.child, this.index = 0});
  final Widget child;
  final int index;
  @override
  State<EnterAnimation> createState() => _EnterAnimationState();
}

class _EnterAnimationState extends State<EnterAnimation> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Motion.normal);
  late final _t = CurvedAnimation(parent: _c, curve: Motion.curve);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.status != AnimationStatus.dismissed) return;
    if (Motion.reduced(context)) {
      _c.value = 1;
    } else {
      Future.delayed(Duration(milliseconds: 40 * math.min(widget.index, 6)), () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _t,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(_t),
          child: widget.child,
        ),
      );
}

/// Shakes its child sideways once each time [trigger] changes to a new non-null value (an inline error).
class Shake extends StatefulWidget {
  const Shake({super.key, required this.trigger, required this.child});
  final Object? trigger;
  final Widget child;
  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Motion.slow);

  @override
  void didUpdateWidget(Shake old) {
    super.didUpdateWidget(old);
    if (widget.trigger != null && widget.trigger != old.trigger && !Motion.reduced(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) =>
            Transform.translate(offset: Offset(math.sin(_c.value * math.pi * 4) * 8 * (1 - _c.value), 0), child: child),
      );
}

/// An inline error under a field: red text with an icon that eases in and shakes once.
class FieldError extends StatelessWidget {
  const FieldError(this.message, {super.key, this.tick});
  final String? message;
  final Object? tick; // changes on every failed attempt, so the same message shakes again
  @override
  Widget build(BuildContext context) => GrowSize(
        duration: Motion.fast,
        alignment: AlignmentDirectional.topStart,
        child: message == null
            ? const SizedBox(width: double.infinity)
            : Shake(
                trigger: tick ?? message,
                child: Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 4, 0),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Icon(Icons.error_outline_rounded, color: C.red, size: 22),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(message!,
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: C.red, fontWeight: FontWeight.w600)),
                      ),
                    ]),
                  ),
                ),
              ),
      );
}

/// A green circle with a check mark that draws itself (success screens).
class SuccessCheck extends StatefulWidget {
  const SuccessCheck({super.key, this.size = 96});
  final double size;
  @override
  State<SuccessCheck> createState() => _SuccessCheckState();
}

class _SuccessCheckState extends State<SuccessCheck> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.status != AnimationStatus.dismissed) return;
    if (Motion.reduced(context)) {
      _c.value = 1;
    } else {
      Haptic.success();
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'تم بنجاح',
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) {
            final pop = Curves.easeOutBack.transform((_c.value / 0.5).clamp(0, 1));
            final draw = Curves.easeOut.transform(((_c.value - 0.35) / 0.65).clamp(0, 1));
            return Transform.scale(
              scale: 0.6 + 0.4 * pop,
              child: Container(
                width: widget.size,
                height: widget.size,
                decoration: const BoxDecoration(color: C.green, shape: BoxShape.circle),
                child: CustomPaint(painter: _CheckPainter(draw)),
              ),
            );
          },
        ),
      );
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size s) {
    final path = Path()
      ..moveTo(s.width * 0.28, s.height * 0.52)
      ..lineTo(s.width * 0.44, s.height * 0.67)
      ..lineTo(s.width * 0.73, s.height * 0.36);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * t),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = s.width * 0.08
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.t != t;
}

// Price charts: a 30-day line chart, a small sparkline, and the "change since yesterday" label.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/formatters.dart';

typedef Series = List<(DateTime, int)>;

/// Green when the price went up, red when it went down (as the design brief asks), grey when flat.
Color changeColor(int? change) => change == null || change == 0 ? C.muted : (change > 0 ? C.green : C.red);

/// "▲ 200 (0.8%)" — amount and percent since the previous day.
class ChangeText extends StatelessWidget {
  const ChangeText(this.change, this.previous, {super.key, this.big = false});
  final int? change, previous;
  final bool big;
  @override
  Widget build(BuildContext context) {
    final ch = change;
    final style = (big ? tt(context).titleSmall : tt(context).labelSmall)?.copyWith(color: changeColor(ch));
    if (ch == null) return Text('—', style: style);
    if (ch == 0) return Text('بدون تغيير', style: style);
    final p = previous == null || previous == 0 ? '' : ' (${pct(ch * 100 / previous!)})';
    // Smaller where there is no room (a narrow phone with large text), never cut.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(ch > 0 ? Symbols.arrow_drop_up_rounded : Symbols.arrow_drop_down_rounded, color: changeColor(ch), size: big ? 30 : 24),
        Text('${fmt(ch.abs())}$p', style: style, textDirection: TextDirection.ltr),
      ]),
    );
  }
}

/// A tiny line of the last 30 days (no labels), for product rows.
class Sparkline extends StatelessWidget {
  const Sparkline(this.points, {super.key, this.color = C.green, this.width = 72, this.height = 32});
  final Series points;
  final Color color;
  final double width, height;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Directionality(
          textDirection: TextDirection.ltr, // time runs left to right, as on every price chart
          child: SizedBox(
            width: width,
            height: height,
            child: points.length < 2 ? null : CustomPaint(painter: _LinePainter(points, color, thin: true)),
          ),
        ),
      );
}

/// The 30-day chart: oldest day on the left, today on the right, with the highest and lowest marked.
class PriceChart extends StatelessWidget {
  const PriceChart(this.points, {super.key, this.height = 170, this.color = C.green});
  final Series points;
  final double height;
  final Color color;
  @override
  Widget build(BuildContext context) {
    if (points.length < 2) {
      return SizedBox(
        height: height * 0.6,
        child: Center(child: Text('لا توجد أيام كافية لرسم السعر بعد', style: tt(context).bodySmall)),
      );
    }
    final values = points.map((p) => p.$2);
    final lo = values.reduce(math.min), hi = values.reduce(math.max);
    final first = points.first, last = points.last;
    return Semantics(
      label: 'السعر كان ${fmt(first.$2)} يوم ${dateText(first.$1)} وأصبح ${fmt(last.$2)} يوم ${dateText(last.$1)}',
      child: ExcludeSemantics(
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Column(children: [
            Row(children: [
              Text('أعلى ${fmt(hi)}', textDirection: TextDirection.rtl, style: tt(context).labelSmall?.copyWith(color: C.muted)),
              const Spacer(),
            ]),
            const SizedBox(height: 4),
            SizedBox(height: height, child: CustomPaint(size: Size.infinite, painter: _LinePainter(points, color))),
            const SizedBox(height: 4),
            Row(children: [
              Text('أقل ${fmt(lo)}', textDirection: TextDirection.rtl, style: tt(context).labelSmall?.copyWith(color: C.muted)),
              const Spacer(),
            ]),
            const Divider(height: 12),
            Row(children: [
              Expanded(
                child: Text(dateText(first.$1),
                    maxLines: 1, overflow: TextOverflow.ellipsis, textDirection: TextDirection.rtl, textAlign: TextAlign.left,
                    style: tt(context).bodySmall),
              ),
              Text('اليوم', textDirection: TextDirection.rtl, style: tt(context).bodySmall),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.points, this.color, {this.thin = false});
  final Series points;
  final Color color;
  final bool thin;

  @override
  void paint(Canvas canvas, Size size) {
    final values = points.map((p) => p.$2);
    final lo = values.reduce(math.min), hi = values.reduce(math.max);
    final span = math.max(hi - lo, 1);
    final pad = thin ? 3.0 : 8.0;
    // x by date, so missing days leave a gap in time rather than squeezing the line.
    final t0 = points.first.$1, days = math.max(points.last.$1.difference(t0).inHours / 24, 1);
    Offset at(int i) => Offset(size.width * (points[i].$1.difference(t0).inHours / 24) / days,
        size.height - pad - (points[i].$2 - lo) / span * (size.height - pad * 2));
    if (!thin) {
      final grid = Paint()
        ..color = C.line
        ..strokeWidth = 1;
      for (var k = 0; k <= 2; k++) {
        canvas.drawLine(Offset(0, size.height * k / 2), Offset(size.width, size.height * k / 2), grid);
      }
    }
    final line = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < points.length; i++) {
      line.lineTo(at(i).dx, at(i).dy);
    }
    final area = Path.from(line)
      ..lineTo(at(points.length - 1).dx, size.height)
      ..lineTo(at(0).dx, size.height)
      ..close();
    canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withAlpha(thin ? 40 : 60), color.withAlpha(0)],
          ).createShader(Offset.zero & size));
    canvas.drawPath(
        line,
        Paint()
          ..color = color
          ..strokeWidth = thin ? 2 : 3.5
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round);
    canvas.drawCircle(at(points.length - 1), thin ? 3 : 6, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.points != points || old.color != color;
}

/// Bars per day: what was sold (green) and bought (gold) each day of a month, first day on the left.
class DayBars extends StatelessWidget {
  const DayBars(this.days, {super.key, this.height = 150});
  final List<(DateTime, int, int)> days; // day, sold, bought
  final double height;
  @override
  Widget build(BuildContext context) {
    final sold = days.fold<int>(0, (s, d) => s + d.$2), bought = days.fold<int>(0, (s, d) => s + d.$3);
    Widget key(Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 14, height: 14, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(4))),
          const SizedBox(width: 6),
          Text(label, style: tt(context).bodySmall),
        ]);
    return Semantics(
      label: 'المبيعات ${fmt(sold)} جنيه والمشتريات ${fmt(bought)} جنيه على ${days.length} يوماً',
      child: ExcludeSemantics(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 16, children: [key(C.green, 'بعت'), key(C.gold, 'اشتريت')]),
          const SizedBox(height: 8),
          Directionality(
            textDirection: TextDirection.ltr, // time runs left to right, as on the price chart
            child: Column(children: [
              SizedBox(height: height, child: CustomPaint(size: Size.infinite, painter: _BarsPainter(days))),
              const Divider(height: 12),
              if (days.isNotEmpty)
                Row(children: [
                  Text(dateText(days.first.$1), textDirection: TextDirection.rtl, style: tt(context).bodySmall),
                  const Spacer(),
                  Text(dateText(days.last.$1), textDirection: TextDirection.rtl, style: tt(context).bodySmall),
                ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.days);
  final List<(DateTime, int, int)> days;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = C.line
      ..strokeWidth = 1;
    for (var k = 0; k <= 2; k++) {
      canvas.drawLine(Offset(0, size.height * k / 2), Offset(size.width, size.height * k / 2), grid);
    }
    if (days.isEmpty) return;
    final top = days.fold<int>(1, (m, d) => math.max(m, math.max(d.$2, d.$3)));
    final slot = size.width / days.length, bar = math.max(1.5, slot * 0.36);
    void draw(double x, int v, Color c) {
      if (v <= 0) return;
      final h = math.max(2.0, v / top * size.height);
      canvas.drawRRect(
          RRect.fromRectAndCorners(Rect.fromLTWH(x, size.height - h, bar, h),
              topLeft: const Radius.circular(3), topRight: const Radius.circular(3)),
          Paint()..color = c);
    }

    for (final (i, d) in days.indexed) {
      final x = i * slot + (slot - bar * 2) / 2;
      draw(x, d.$2, C.green);
      draw(x + bar, d.$3, C.gold);
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.days != days;
}

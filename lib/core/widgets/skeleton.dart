// Grey placeholders in the shape of the content while it loads, gently pulsing (still when the phone
// asks for less motion). Screen readers hear "جارٍ التحميل" once.

import 'package:flutter/material.dart';

import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/widgets/motion.dart';

class _Pulse extends StatefulWidget {
  const _Pulse({required this.child});
  final Widget child;
  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    Motion.reduced(context) ? _c.stop() : _c.repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'جارٍ التحميل',
        child: ExcludeSemantics(
          child: FadeTransition(opacity: Tween(begin: 1.0, end: 0.55).animate(_c), child: widget.child),
        ),
      );
}

class Bone extends StatelessWidget {
  const Bone({super.key, this.width, this.height = 16, this.radius = 8});
  final double? width;
  final double height, radius;
  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(color: const Color(0xFFE6E8EC), borderRadius: BorderRadius.circular(radius)),
      );
}

/// Placeholder for an ad or deal card.
class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(R.card),
          border: Border.all(color: C.line),
        ),
        child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Bone(width: 84, height: 84, radius: 12),
          SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Bone(width: 140, height: 20),
              SizedBox(height: 10),
              Bone(width: 90),
              SizedBox(height: 10),
              Bone(width: 160, height: 22),
            ]),
          ),
        ]),
      );
}

/// Placeholder for rows in an inset grouped section.
class SkeletonRows extends StatelessWidget {
  const SkeletonRows({super.key, this.count = 4});
  final int count;
  @override
  Widget build(BuildContext context) => _Pulse(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(R.card),
          child: ColoredBox(
            color: C.group,
            child: Column(children: [
              for (var i = 0; i < count; i++)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Row(children: [
                    Bone(width: 36, height: 36, radius: 9),
                    SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Bone(width: 150, height: 18),
                        SizedBox(height: 8),
                        Bone(width: 100, height: 14),
                      ]),
                    ),
                  ]),
                ),
            ]),
          ),
        ),
      );
}

/// Placeholder for a list of cards.
class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.count = 3});
  final int count;
  @override
  Widget build(BuildContext context) =>
      _Pulse(child: Column(children: [for (var i = 0; i < count; i++) const SkeletonCard()]));
}

/// Placeholder for home's prices: the chart, then the grid.
class SkeletonPrices extends StatelessWidget {
  const SkeletonPrices({super.key});
  @override
  Widget build(BuildContext context) => _Pulse(
        child: Column(children: [
          const Bone(height: 380, radius: R.card),
          for (var i = 0; i < 3; i++)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Row(children: [
                Expanded(child: Bone(height: 160, radius: R.card)),
                SizedBox(width: 12),
                Expanded(child: Bone(height: 160, radius: R.card)),
              ]),
            ),
        ]),
      );
}

/// Placeholder for one block of [height], such as the banners.
class SkeletonBlock extends StatelessWidget {
  const SkeletonBlock({super.key, required this.height});
  final double height;
  @override
  Widget build(BuildContext context) => _Pulse(child: Bone(height: height, radius: R.card));
}

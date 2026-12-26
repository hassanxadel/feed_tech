// "اطلب بضاعتك" and "اعرض بضاعتك": two large cards at the top of home that shrink, with the scroll, into two pills pinned
// under the top bar.

import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';

/// One of the two actions: its words, its colours and where it leads.
class HomeAction {
  const HomeAction({
    required this.key,
    required this.icon,
    required this.title,
    required this.text,
    required this.colors,
    required this.onColor,
    required this.chip,
    required this.onChip,
    required this.onTap,
  });
  final Key key;
  final IconData icon;
  final String title, text;
  final List<Color> colors; // the gradient
  final Color onColor, chip, onChip; // the words, and the icon on its tile
  final VoidCallback onTap;
}

const _gap = 12.0, _around = 6.0, _pill = 48.0; // between the two, above and below them, and the pill's height
const _pad = 14.0, _chip = 44.0, _smallChip = 30.0;

/// The pinned header with both actions. [side] is the page's side padding.
class HomeActions extends StatelessWidget {
  const HomeActions({super.key, required this.side, required this.actions});
  final double side;
  final List<HomeAction> actions;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
    final inner = (MediaQuery.sizeOf(context).width - side * 2 - _gap) / 2 - _pad * 2;
    // How tall the cards must be, from how long the texts are: about 7 pt a letter at this size, and 20 lost at the end
    // of each line. A little too much only leaves room under them; measuring would be wrong until the font has arrived.
    final longest = actions.map((a) => a.text.length).reduce(math.max);
    final lines = (longest * 7.2 * scale / math.max(40, inner - 20 * scale)).ceil().clamp(1, 7);
    final card = _pad + _chip + 12 + (18 * 1.4 + 2 + lines * 15 * 1.35) * scale + _pad;
    return SliverPersistentHeader(pinned: true, delegate: _Header(side: side, card: card, actions: actions));
  }
}

class _Header extends SliverPersistentHeaderDelegate {
  const _Header({required this.side, required this.card, required this.actions});
  final double side, card;
  final List<HomeAction> actions;

  @override
  double get maxExtent => card + _around * 2;
  @override
  double get minExtent => _pill + _around * 2;
  @override
  bool shouldRebuild(_Header old) => true; // built again only with the page

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    final t = (shrinkOffset / (maxExtent - minExtent)).clamp(0.0, 1.0); // 0 the cards, 1 the pills
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: C.line.withOpacity(t), width: 0.6)),
        boxShadow: [BoxShadow(color: Color.fromRGBO(31, 41, 51, 0.06 * t), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: side, vertical: _around),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, a) in actions.indexed) ...[
            if (i > 0) const SizedBox(width: _gap),
            Expanded(child: _ActionCard(key: a.key, a: a, t: t)),
          ],
        ]),
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({super.key, required this.a, required this.t});
  final HomeAction a;
  final double t;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(lerpDouble(R.sheet, _pill / 2, t)!);
    final words = (1 - t * 2.5).clamp(0.0, 1.0); // the description is gone before the title gets to its place
    return PressScale(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
              begin: AlignmentDirectional.topStart, end: AlignmentDirectional.bottomEnd, colors: a.colors),
          borderRadius: radius,
          boxShadow: [
            BoxShadow(color: a.colors.last.withOpacity(0.28 * (1 - t)), blurRadius: 14, offset: const Offset(0, 5)),
          ],
        ),
        child: Semantics(
          button: true,
          child: Material(
            type: MaterialType.transparency,
            clipBehavior: Clip.antiAlias,
            borderRadius: radius,
            child: InkWell(
              onTap: () {
                Haptic.tap();
                a.onTap();
              },
              highlightColor: const Color(0x22000000),
              child: CustomMultiChildLayout(
                delegate: _Morph(t: t, rtl: Directionality.of(context) == TextDirection.rtl),
                children: [
                  LayoutId(
                    id: _Part.icon,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                          color: a.chip, borderRadius: BorderRadius.circular(lerpDouble(14, _smallChip / 2, t)!)),
                      child: Icon(a.icon, color: a.onChip, size: lerpDouble(26, 19, t), fill: 1),
                    ),
                  ),
                  LayoutId(
                    id: _Part.title,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(a.title,
                          maxLines: 1,
                          style: tt(context).titleSmall?.copyWith(color: a.onColor, fontWeight: FontWeight.w800)),
                    ),
                  ),
                  LayoutId(
                    id: _Part.text,
                    child: Text(a.text,
                        style: tt(context).labelSmall?.copyWith(
                            color: a.onColor.withOpacity(words), fontWeight: FontWeight.w600, height: 1.35)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _Part { icon, title, text }

/// Moves the icon and the title from their places in the card (one under the other) to the middle of the pill, side by
/// side. The description fades where it is.
class _Morph extends MultiChildLayoutDelegate {
  _Morph({required this.t, required this.rtl});
  final double t;
  final bool rtl;

  @override
  void performLayout(Size size) {
    const between = 8.0;
    // Sideways first: the title is beside the icon before it comes up to it.
    final aside = math.min(1.0, t * 1.4);
    final chip = layoutChild(_Part.icon, BoxConstraints.tight(Size.square(lerpDouble(_chip, _smallChip, t)!)));
    final title = layoutChild(_Part.title,
        BoxConstraints(maxWidth: size.width - lerpDouble(_pad * 2, 10 * 2 + _smallChip + between, aside)!));
    final text = layoutChild(_Part.text, BoxConstraints(maxWidth: size.width - _pad * 2));
    const titleTop = _pad + _chip + 12;
    _place(_Part.text, text, Offset(_pad, titleTop + title.height + 2), size);
    final start = (size.width - _smallChip - between - title.width) / 2;
    _place(_Part.icon, chip, Offset.lerp(const Offset(_pad, _pad), Offset(start, (size.height - chip.height) / 2), t)!, size);
    _place(
        _Part.title,
        title,
        Offset(lerpDouble(_pad, start + _smallChip + between, aside)!,
            lerpDouble(titleTop, (size.height - title.height) / 2, t)!),
        size);
  }

  /// [at] is measured from the side reading starts.
  void _place(_Part part, Size child, Offset at, Size size) =>
      positionChild(part, rtl ? Offset(size.width - at.dx - child.width, at.dy) : at);

  @override
  bool shouldRelayout(_Morph old) => t != old.t || rtl != old.rtl;
}

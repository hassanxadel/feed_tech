// Layout pieces: titles, detail rows, pills, prices, ad times, big buttons and labelled icons.

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/features/market/domain/market_rules.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/features/market/domain/ad.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/formatters.dart';

/// A section heading with an optional "عرض الكل" link on the other side.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.sub, this.action, this.onAction});
  final String title;
  final String? sub, action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 0, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: tt(context).titleLarge),
              if (sub != null) Text(sub!, style: tt(context).bodySmall),
            ]),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              child: Row(mainAxisSize: MainAxisSize.min, children: [Text(action!), Icon(forwardIcon(context), size: 24)]),
            ),
        ]),
      );
}

/// A white card with a soft edge, for details and content blocks.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.color = Colors.white});
  final Widget child;
  final EdgeInsets padding;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(R.card),
          border: Border.all(color: C.line),
          boxShadow: const [BoxShadow(color: Color(0x0D1F2933), blurRadius: 12, offset: Offset(0, 3))],
        ),
        child: child,
      );
}

/// Label on top, value below — easier to scan than side-by-side on a small screen.
class InfoRow extends StatelessWidget {
  const InfoRow(this.icon, this.label, this.value, {super.key, this.verified = false});
  final IconData icon;
  final String label, value;
  final bool verified; // the value is a company with the "موثّق" badge
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, size: 26, color: C.green)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: tt(context).bodySmall),
              Text(value, style: tt(context).titleSmall),
              if (verified) const VerifiedBadge(),
            ]),
          ),
        ]),
      );
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.icon, this.color = C.green, this.bg = C.greenBg});
  final String text;
  final IconData? icon;
  final Color color, bg;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 19, color: color, fill: 1), const SizedBox(width: 5)],
          Flexible(child: Text(text, style: tt(context).labelSmall?.copyWith(color: color))),
        ]),
      );
}

/// When an ad was posted, and (for its owner) how long it stays in the market.
class AdTime extends StatelessWidget {
  const AdTime(this.ad, {super.key, this.owner = false});
  final Ad ad;
  final bool owner;
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    if (!ad.isLiveAt(now)) {
      return const Pill('منتهي · لا يظهر في السوق', icon: Symbols.timer_off_rounded, color: C.red, bg: C.redBg);
    }
    final end = ad.expiresAt;
    if (owner) {
      final soon = end.difference(now) <= expiryWarning;
      return Pill('نشط · ${timeLeft(end)}',
          icon: soon ? Symbols.timer_rounded : Symbols.check_circle_rounded,
          color: soon ? C.goldInk : C.green,
          bg: soon ? C.goldBg : C.greenBg);
    }
    return Text('نُشر ${ago(ad.publishedAt)}', style: tt(context).bodySmall);
  }
}

/// A price per ton, or "السعر عند الطلب" when the seller hid it.
class PriceText extends StatelessWidget {
  const PriceText(this.price, {super.key, this.big = false});
  final num? price;
  final bool big;
  @override
  Widget build(BuildContext context) => price == null
      ? Text('السعر عند الطلب', style: (big ? tt(context).headlineSmall : tt(context).titleMedium)?.copyWith(color: C.goldInk))
      : Text.rich(TextSpan(children: [
          TextSpan(text: fmt(price!), style: (big ? tt(context).headlineMedium : tt(context).headlineSmall)),
          TextSpan(text: ' جنيه للطن', style: tt(context).bodyMedium?.copyWith(color: C.muted)),
        ]));
}

/// A navigation-bar button: icon with its label beside it (icons are never shown alone).
class LabeledIcon extends StatelessWidget {
  const LabeledIcon({super.key, required this.icon, required this.label, required this.onTap, this.badge = 0});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int badge;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: badge > 0 ? '$label، $badge جديدة' : label,
        child: InkWell(
          onTap: () {
            Haptic.tap();
            onTap();
          },
          borderRadius: BorderRadius.circular(22),
          highlightColor: C.pressed,
          child: ExcludeSemantics(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Badge(
                    isLabelVisible: badge > 0,
                    label: Text('$badge'),
                    child: Icon(icon, size: 28, color: C.green),
                  ),
                  const SizedBox(width: 6),
                  Text(label, style: tt(context).labelMedium?.copyWith(color: C.green)),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// "موثّق": the business sent its tax card and commercial register, and an admin checked them.
class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key});
  @override
  Widget build(BuildContext context) =>
      const Pill('موثّق', icon: Symbols.verified_rounded, color: C.goldInk, bg: C.goldBg);
}

/// A company name, with the "موثّق" badge when the business is verified.
class CompanyName extends StatelessWidget {
  const CompanyName(this.uid, this.name, {super.key, this.style});
  final String? uid;
  final String name;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [Text(name, style: style ?? tt(context).titleSmall), if (Verified.has(uid)) const VerifiedBadge()],
      );
}

/// An icon on a soft round tint.
class IconCircle extends StatelessWidget {
  const IconCircle(this.icon, {super.key, this.size = 52, this.color = C.green, this.bg = C.greenBg});
  final IconData icon;
  final double size;
  final Color color, bg;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        child: Icon(icon, size: size * 0.54, color: color),
      );
}

/// One of the two home actions (اطلب بضاعة / اعرض بضاعتك), shown side by side.
class BigButton extends StatelessWidget {
  const BigButton({
    super.key,
    required this.icon,
    required this.title,
    required this.color,
    required this.onColor,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final Color color, onColor;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(R.card),
          child: InkWell(
            onTap: () {
              Haptic.tap();
              onTap();
            },
            highlightColor: const Color(0x22000000),
            borderRadius: BorderRadius.circular(R.card),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 72),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(children: [
                  Icon(icon, color: onColor, size: 30, fill: 1),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(title,
                        style: tt(context).titleSmall?.copyWith(color: onColor, fontWeight: FontWeight.w800)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}

// Layout pieces: titles, info rows, prices, ad times, big buttons, action rows.

import 'package:flutter/material.dart';

import 'package:feedtech/domain/market_rules.dart';
import 'package:feedtech/presentation/widgets/feedback.dart';
import 'package:feedtech/services/verification_service.dart';
import 'package:feedtech/shared/constants/app_theme.dart';
import 'package:feedtech/shared/utils/formatters.dart';

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.sub, this.action, this.onAction});
  final String title;
  final String? sub, action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 10),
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
              child: Row(mainAxisSize: MainAxisSize.min, children: [Text(action!), const Icon(Icons.chevron_right, size: 26)]),
            ),
        ]),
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
          Icon(icon, size: 28, color: C.muted),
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
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 20, color: color), const SizedBox(width: 6)],
          Flexible(child: Text(text, style: tt(context).labelSmall?.copyWith(color: color))),
        ]),
      );
}

/// When an ad was posted, and (for its owner) how long it stays in the market.
class AdTime extends StatelessWidget {
  const AdTime(this.ad, {super.key, this.owner = false});
  final Map ad;
  final bool owner;
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    if (!isLive(ad, now)) {
      return const Pill('منتهي · لا يظهر في السوق', icon: Icons.timer_off_outlined, color: C.red, bg: C.redBg);
    }
    final end = expiryOf(ad);
    if (owner) {
      final soon = end.difference(now) <= expiryWarning;
      return Pill('نشط · ${timeLeft(end)}',
          icon: soon ? Icons.timer_outlined : Icons.check_circle_outline,
          color: soon ? C.goldInk : C.green,
          bg: soon ? C.goldBg : C.greenBg);
    }
    return Text('نُشر ${ago(publishedOf(ad))}', style: tt(context).bodySmall);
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
          TextSpan(text: ' جنيه للطن', style: tt(context).bodyMedium),
        ]));
}

/// Icon with its label underneath (icons are never shown alone).
class LabeledIcon extends StatelessWidget {
  const LabeledIcon({super.key, required this.icon, required this.label, required this.onTap, this.badge = 0});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int badge;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 64, minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Badge(
                isLabelVisible: badge > 0,
                label: Text('$badge', style: const TextStyle(fontSize: 14)),
                child: Icon(icon, size: 30),
              ),
              Text(label, style: tt(context).labelSmall),
            ]),
          ),
        ),
      );
}

/// "موثّق": the business sent its tax card and commercial register, and an admin checked them.
class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key});
  @override
  Widget build(BuildContext context) => const Pill('موثّق', icon: Icons.verified, color: C.goldInk, bg: C.goldBg);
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

/// An icon on a soft round tint: the app's standard icon frame.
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
        child: Icon(icon, size: size * 0.56, color: color),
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
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(18),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(children: [
                  Icon(icon, color: onColor, size: 30),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(title, style: tt(context).titleSmall?.copyWith(color: onColor, fontWeight: FontWeight.w800)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// A full-width tappable row with a count and an optional "waiting for your reply" badge.
class ActionRow extends StatelessWidget {
  const ActionRow(
      {super.key, required this.icon, required this.title, required this.sub, required this.onTap, this.badge = 0});
  final IconData icon;
  final String title, sub;
  final VoidCallback onTap;
  final int badge;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 76),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  IconCircle(icon),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: tt(context).titleMedium),
                      Text(sub, style: tt(context).bodySmall),
                    ]),
                  ),
                  if (badge > 0)
                    Pill('بانتظار ردك ($badge)', color: C.ink, bg: C.gold)
                  else
                    const Icon(Icons.chevron_right, size: 28, color: C.muted),
                ]),
              ),
            ),
          ),
        ),
      );
}

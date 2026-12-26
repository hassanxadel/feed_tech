// "بياناتك مكتملة 60%": what the profile still misses, on home (✕ hides it for a day) and in حسابي. It goes away by
// itself once nothing is missing.

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/data/drafts.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/completeness.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/profile_screens.dart';

class CompletenessCard extends StatefulWidget {
  const CompletenessCard({super.key, required this.profile, this.hideable = false});
  final Business profile;
  final bool hideable;
  @override
  State<CompletenessCard> createState() => _CompletenessCardState();
}

class _CompletenessCardState extends State<CompletenessCard> {
  static const _hiddenFor = Duration(hours: 24);
  final _key = 'profile-card-${Me.uid}';
  Stream<PaperReview?>? _papers;
  int? _gen;
  var _known = false; // the papers' status has come once
  late var _ready = !widget.hideable; // whether it was hidden is read from the phone first
  DateTime? _hiddenAt;

  @override
  void initState() {
    super.initState();
    if (_ready) return;
    Drafts.load(_key).then((d) {
      if (!mounted) return;
      setState(() {
        _hiddenAt = DateTime.fromMillisecondsSinceEpoch(d?['at'] as int? ?? 0);
        _ready = true;
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final gen = Refresh.of(context)?.gen;
    if (_papers == null || gen != _gen) _papers = deps.profiles.watchPapers(); // pulled: a new listener
    _gen = gen;
  }

  void _hide() {
    final now = DateTime.now();
    Haptic.tap();
    setState(() => _hiddenAt = now);
    Drafts.save(_key, {'at': now.millisecondsSinceEpoch});
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<PaperReview?>(
        stream: _papers,
        builder: (context, s) {
          _known = _known || s.connectionState != ConnectionState.waiting;
          final (:missing, :percent) = completeness(widget.profile, s.data);
          final hidden = _hiddenAt != null && DateTime.now().difference(_hiddenAt!) < _hiddenFor;
          return GrowSize(
            alignment: Alignment.topCenter,
            child: !_ready || !_known || s.hasError || hidden || missing.isEmpty
                ? const SizedBox(width: double.infinity)
                : Padding(padding: const EdgeInsets.only(bottom: 16), child: _card(context, missing, percent)),
          );
        },
      );

  Widget _card(BuildContext context, List<ProfileItem> missing, int percent) => Panel(
        key: const Key('completeness-card'),
        padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 6, 12).resolve(Directionality.of(context)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            SizedBox.square(
              dimension: 36,
              child: Stack(alignment: Alignment.center, children: [
                ExcludeSemantics(
                  child: SizedBox.square(
                    dimension: 36,
                    child: CircularProgressIndicator(
                        value: percent / 100, strokeWidth: 4, strokeCap: StrokeCap.round, backgroundColor: C.line),
                  ),
                ),
                const Icon(Symbols.person_rounded, size: 20, color: C.green, fill: 1),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text('بياناتك مكتملة $percent%', style: tt(context).labelMedium)),
            if (widget.hideable)
              IconButton(
                key: const Key('completeness-hide'),
                tooltip: 'إخفاء ليوم واحد',
                onPressed: _hide,
                icon: const Icon(Symbols.close_rounded, size: 22, color: C.muted),
              )
            else
              const SizedBox(height: 48),
          ]),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.end, children: [
              Flexible(
                flex: 3,
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final m in missing.take(2)) Pill(m.short, color: C.goldInk, bg: C.goldBg),
                ]),
              ),
              Flexible(
                flex: 2,
                child: PressScale(
                  child: FilledButton(
                    key: const Key('completeness-go'),
                    style: FilledButton.styleFrom(
                        minimumSize: const Size(44, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        textStyle: tt(context).labelMedium),
                    onPressed: () {
                      Haptic.tap();
                      openProfileItem(context, missing.first);
                    },
                    child: const FittedBox(fit: BoxFit.scaleDown, child: Text('كمّل دلوقتي')),
                  ),
                ),
              ),
            ]),
          ),
        ]),
      );
}

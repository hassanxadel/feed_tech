// Choices: option lists, product cards, the place picker, segmented control, day choice and the number stepper.

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/core/utils/arabic.dart';
import 'package:feedtech/features/catalog/presentation/product_style.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/constants/app_constants.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/constants/egypt_places.dart';
import 'package:feedtech/core/utils/formatters.dart';

class Opt<T> {
  const Opt(this.value, this.label, {this.sub, this.icon});
  final T value;
  final String label;
  final String? sub;
  final IconData? icon;
}

/// The mark at the end of a choice row: a filled green check when chosen, an empty ring otherwise.
class _Mark extends StatelessWidget {
  const _Mark({required this.on, this.multi = false});
  final bool on, multi;
  @override
  Widget build(BuildContext context) => Icon(
        on
            ? (multi ? Symbols.check_box_rounded : Symbols.check_circle_rounded)
            : (multi ? Symbols.check_box_outline_blank_rounded : Symbols.radio_button_unchecked_rounded),
        size: 30,
        fill: on ? 1 : 0,
        color: on ? C.green : C.edge,
      );
}

/// One choice row, on its own (rounded) or inside [Options].
class OptionTile extends StatelessWidget {
  const OptionTile(
      {super.key, required this.label, required this.selected, required this.onTap, this.sub, this.icon, this.multi = false});
  final String label;
  final String? sub;
  final IconData? icon;
  final bool selected, multi;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(R.card),
          child: ColoredBox(color: C.group, child: asRow()),
        ),
      );

  /// The same choice as a bare row, for use inside a [Section].
  Widget asRow({Key? key}) => IosTile(
        key: key,
        title: label,
        subtitle: sub,
        icon: icon,
        selected: selected,
        chevron: false,
        trailing: _Mark(on: selected, multi: multi),
        onTap: onTap,
      );
}

/// A list of choices in one grouped block; the chosen row is tinted and checked.
class Options<T> extends StatelessWidget {
  const Options({super.key, required this.items, required this.selected, required this.onSelect, this.header});
  final List<Opt<T>> items;
  final T? selected;
  final ValueChanged<T> onSelect;
  final String? header;
  @override
  Widget build(BuildContext context) => Section(
        header: header,
        inset: items.any((o) => o.icon != null) ? 66 : 16,
        children: [
          for (final o in items)
            OptionTile(label: o.label, sub: o.sub, icon: o.icon, selected: o.value == selected, onTap: () => onSelect(o.value))
                .asRow(key: ValueKey('opt-${o.value}')),
        ],
      );
}

/// "من أنت؟" with one or more answers: factory owner, trader, supplier.
class KindsPicker extends StatelessWidget {
  const KindsPicker({super.key, required this.selected, required this.onChanged, this.header});
  final List<String> selected;
  final ValueChanged<List<String>> onChanged;
  final String? header;
  @override
  Widget build(BuildContext context) => Section(header: header, inset: 66, children: [
        for (final k in kinds.entries)
          OptionTile(
            multi: true,
            label: k.value.label,
            sub: k.value.sub,
            icon: k.value.icon,
            selected: selected.contains(k.key),
            onTap: () => onChanged(sortedKinds(selected.contains(k.key)
                ? selected.where((x) => x != k.key)
                : [...selected, k.key])),
          ).asRow(key: ValueKey('opt-${k.key}')),
      ]);
}

/// Short values as capsule chips in a wrap.
class ChipPick<T> extends StatelessWidget {
  const ChipPick({super.key, required this.items, required this.selected, required this.onSelect});
  final List<Opt<T>> items;
  final T? selected;
  final ValueChanged<T> onSelect;
  @override
  Widget build(BuildContext context) => Wrap(spacing: 10, runSpacing: 10, children: [
        for (final o in items)
          ChoiceChip(
            key: ValueKey('chip-${o.value}'),
            label: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 56, minHeight: 32),
              child: Text(o.label,
                  textAlign: TextAlign.center,
                  style: tt(context).labelMedium?.copyWith(color: o.value == selected ? Colors.white : C.ink)),
            ),
            selected: o.value == selected,
            onSelected: (_) {
              Haptic.select();
              onSelect(o.value);
            },
          ),
      ]);
}

/// Two or three side-by-side choices: the iOS segmented control.
class Segmented<T extends Object> extends StatelessWidget {
  const Segmented({super.key, required this.items, required this.selected, required this.onSelect});
  final List<Opt<T>> items;
  final T selected;
  final ValueChanged<T> onSelect;
  @override
  Widget build(BuildContext context) =>
      Segments<T>(items: [for (final o in items) (o.value, o.label, o.icon)], selected: selected, onSelect: onSelect);
}

/// Opens a list of options in a sheet and returns the chosen value.
Future<T?> pickOption<T>(BuildContext context, String title, List<Opt<T>> items, T? selected) => showSheet<T>(
      context,
      title: title,
      builder: (c) => ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 16), shrinkWrap: true, children: [
        Options<T>(items: items, selected: selected, onSelect: (v) => Navigator.pop(c, v)),
      ]),
    );

// ── Products ────────────────────────────────────────────────────────────────

/// One product as a big card: family icon and name.
class ProductCard extends StatelessWidget {
  const ProductCard({super.key, required this.c, required this.selected, required this.onTap});
  final Commodity c;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final (fg, bg) = commodityColors(c.icon);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? C.greenBg : C.group,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(R.card),
          side: BorderSide(color: selected ? C.green : Colors.transparent, width: 2.5),
        ),
        child: InkWell(
          onTap: () {
            Haptic.select();
            onTap();
          },
          highlightColor: C.pressed,
          borderRadius: BorderRadius.circular(R.card),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 88),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: selected ? C.green : bg, borderRadius: BorderRadius.circular(12)),
                  child: Icon(selected ? Symbols.check_rounded : commodityIcon(c.icon),
                      color: selected ? Colors.white : fg, size: 26),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(c.name, style: tt(context).titleSmall, maxLines: 3)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// All products as cards, two per row.
class ProductGrid extends StatelessWidget {
  const ProductGrid({super.key, required this.selected, required this.onSelect, this.leading});
  final String? selected;
  final ValueChanged<String> onSelect;
  final Widget? leading; // e.g. an "all products" card
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final w = (box.maxWidth - 10) / 2;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          if (leading != null) SizedBox(width: box.maxWidth, child: leading),
          for (final c in Catalog.all)
            SizedBox(width: w, child: ProductCard(key: ValueKey('product-${c.id}'), c: c, selected: c.id == selected, onTap: () => onSelect(c.id))),
        ]);
      });
}

/// Product picker sheet; returns the product id, or '' for "all products" when [allowAll].
Future<String?> pickProduct(BuildContext context, String? selected, {bool allowAll = false}) => showSheet<String>(
      context,
      title: 'اختر المنتج',
      builder: (c) => ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 16), shrinkWrap: true, children: [
        ProductGrid(
          selected: selected,
          onSelect: (id) => Navigator.pop(c, id),
          leading: allowAll
              ? OptionTile(
                  key: const Key('product-all'),
                  label: 'كل المنتجات',
                  icon: Symbols.apps_rounded,
                  selected: selected == null,
                  onTap: () => Navigator.pop(c, ''))
              : null,
        ),
      ]),
    );

// ── Places: governorate, then city ──────────────────────────────────────────

/// Full-screen, searchable: first the governorate, then a city or area inside it. Returns (gov, city).
Future<(String, String)?> pickPlace(BuildContext context, {String? gov}) =>
    Navigator.of(context).push<(String, String)>(CupertinoPageRoute(builder: (_) => _PlacePicker(gov)));

class _PlacePicker extends StatefulWidget {
  const _PlacePicker(this.gov);
  final String? gov;
  @override
  State<_PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<_PlacePicker> {
  String? _gov;
  final _search = TextEditingController();

  void _back() {
    if (_gov == null) return Navigator.pop(context);
    setState(() => _gov = null);
    _search.clear();
  }

  // Search ignores the forms of alef, taa marbuta and alef maqsura, diacritics and digits (core/utils/arabic.dart).
  static String _norm(String s) => normalizeArabic(s);

  Widget _row(String title, {required Key key, String? sub, bool industrial = false, required VoidCallback onTap}) =>
      IosTile(
        key: key,
        title: title,
        subtitle: sub,
        onTap: onTap,
        trailing: industrial ? const _IndustrialTag() : null,
        chevron: true,
      );

  @override
  Widget build(BuildContext context) {
    final q = _norm(_search.text);
    final gov = _gov;
    final rows = <Widget>[];
    if (gov == null) {
      for (final g in egyptPlaces.keys.where((g) => _norm(g).contains(q))) {
        rows.add(_row(g, key: ValueKey('gov-$g'), sub: '${egyptPlaces[g]!.length} مدينة ومنطقة', onTap: () {
          _search.clear();
          setState(() => _gov = g);
        }));
      }
      if (q.length >= 2) {
        // Typing a city finds it in any governorate.
        for (final e in egyptPlaces.entries) {
          for (final city in e.value.where((c) => _norm(c).contains(q) && c != e.key)) {
            rows.add(_row(city,
                key: ValueKey('city-${e.key}-$city'),
                sub: 'محافظة ${e.key}',
                industrial: industrialAreas.contains(city),
                onTap: () => Navigator.pop(context, (e.key, city))));
          }
        }
      }
    } else {
      for (final city in egyptPlaces[gov]!.where((c) => _norm(c).contains(q))) {
        rows.add(_row(city, key: ValueKey('city-$city'), industrial: industrialAreas.contains(city), onTap: () => Navigator.pop(context, (gov, city))));
      }
    }
    return PopScope(
      canPop: gov == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: CupertinoNavigationBar(
          leading: CupertinoNavigationBarBackButton(previousPageTitle: 'رجوع', onPressed: _back, color: C.green),
          middle: Text(gov == null ? 'اختر المحافظة' : 'محافظة $gov'),
          backgroundColor: const Color(0xF2FFFFFF),
          border: const Border(bottom: BorderSide(color: C.line, width: 0.6)),
        ),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: CupertinoSearchTextField(
              key: const Key('place-search'),
              controller: _search,
              onChanged: (_) => setState(() {}),
              placeholder: gov == null ? 'ابحث باسم المحافظة أو المدينة' : 'ابحث باسم المدينة',
              style: tt(context).bodyMedium,
              placeholderStyle: tt(context).bodyMedium?.copyWith(color: C.muted),
              padding: const EdgeInsetsDirectional.fromSTEB(8, 12, 8, 12),
              itemSize: 24,
            ),
          ),
          if (gov != null)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text('اختر المدينة أو المنطقة', style: tt(context).titleMedium),
              ),
            ),
          Expanded(
            child: rows.isEmpty
                ? const MessageView(icon: Symbols.search_off_rounded, title: 'لا توجد نتائج', text: 'جرّب كتابة الاسم بشكل آخر')
                : ListView(
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    children: [Section(children: rows)],
                  ),
          ),
        ]),
      ),
    );
  }
}

class _IndustrialTag extends StatelessWidget {
  const _IndustrialTag();
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: C.goldBg, borderRadius: BorderRadius.circular(8)),
        child: Text('منطقة صناعية', style: tt(context).labelSmall?.copyWith(color: C.goldInk)),
      );
}

/// The chosen place, as one row that opens the picker.
class PlaceTile extends StatelessWidget {
  const PlaceTile({super.key, required this.city, required this.gov, required this.onPick, this.hint = 'المكان'});
  final String? city, gov;
  final String hint;
  final void Function(String gov, String city) onPick;
  @override
  Widget build(BuildContext context) {
    final has = (city ?? '').isNotEmpty;
    return Section(children: [
      IosTile(
        key: const Key('place-tile'),
        icon: Symbols.location_on_rounded,
        title: has ? placeLabel(city, gov) : 'اختر المحافظة والمدينة',
        subtitle: has ? '$hint · اضغط للتغيير' : 'اضغط هنا',
        selected: has,
        onTap: () async {
          final p = await pickPlace(context, gov: gov);
          if (p != null) onPick(p.$1, p.$2);
        },
      ),
    ]);
  }
}

// ── Dates and numbers ───────────────────────────────────────────────────────

/// Delivery day choices + "another day" on the iOS date wheel. Returns millis.
class DatePick extends StatelessWidget {
  const DatePick({super.key, required this.selected, required this.onSelect});
  final int? selected;
  final ValueChanged<int> onSelect;
  @override
  Widget build(BuildContext context) {
    final fixed = {for (final (d, _) in deliveryChoices) dayMillis(d)};
    final custom = selected != null && !fixed.contains(selected);
    return Section(inset: 16, children: [
      for (final (d, label) in deliveryChoices)
        OptionTile(
          label: label,
          sub: dateText(DateTime.fromMillisecondsSinceEpoch(dayMillis(d))),
          selected: selected == dayMillis(d),
          onTap: () => onSelect(dayMillis(d)),
        ).asRow(key: ValueKey('day-$d')),
      OptionTile(
        icon: Symbols.calendar_month_rounded,
        label: custom ? 'يوم ${dayLabel(DateTime.fromMillisecondsSinceEpoch(selected!))}' : 'اختر يوماً آخر',
        sub: 'من التقويم',
        selected: custom,
        onTap: () async {
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final d = await pickDay(context,
              initial: custom ? DateTime.fromMillisecondsSinceEpoch(selected!) : today.add(const Duration(days: 3)),
              first: today,
              last: today.add(const Duration(days: 120)));
          if (d != null) onSelect(DateTime(d.year, d.month, d.day).millisecondsSinceEpoch);
        },
      ).asRow(key: const Key('day-custom')),
    ]);
  }
}

/// Big number with round − / + buttons; tap the number to type it.
class NumberStepper extends StatelessWidget {
  const NumberStepper({
    super.key,
    required this.value,
    required this.onChanged,
    required this.unit,
    this.step = 1,
    this.min = 1,
    this.max = 10000000,
    this.quick = const [],
    this.quickRelative = false,
  });
  final int value, step, min, max;
  final ValueChanged<int> onChanged;
  final String unit;
  final List<int> quick;
  final bool quickRelative; // quick chips add/subtract instead of setting a value

  void _set(int x) => onChanged(x.clamp(min, max));

  Future<void> _type(BuildContext context) async {
    final ctrl = TextEditingController(text: '$value');
    final r = await showCupertinoDialog<int>(
      context: context,
      barrierDismissible: true,
      builder: (c) => CupertinoAlertDialog(
        title: Text('اكتب الرقم', style: tt(c).titleMedium),
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: CupertinoTextField(
            key: const Key('stepper-input'),
            controller: ctrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            style: tt(c).headlineSmall,
            suffix: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text(unit, style: tt(c).bodySmall)),
            onSubmitted: (t) => Navigator.pop(c, roundedAmount(t)),
          ),
        ),
        actions: [
          CupertinoDialogAction(onPressed: () => Navigator.pop(c), child: Text('إلغاء', style: tt(c).titleSmall?.copyWith(color: C.green))),
          CupertinoDialogAction(
            key: const Key('stepper-done'),
            isDefaultAction: true,
            onPressed: () => Navigator.pop(c, roundedAmount(ctrl.text)),
            child: Text('تم', style: tt(c).titleSmall?.copyWith(color: C.green)),
          ),
        ],
      ),
    );
    if (r != null) _set(r);
  }

  Widget _btn(BuildContext context, IconData icon, String label, int delta) {
    final enabled = !(value + delta < min || value + delta > max);
    return Semantics(
      button: true,
      label: label,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Material(
          color: enabled ? C.greenBg : C.group,
          shape: const CircleBorder(),
          child: InkWell(
            key: Key(delta > 0 ? 'stepper-plus' : 'stepper-minus'),
            customBorder: const CircleBorder(),
            highlightColor: const Color(0x22000000),
            onTap: enabled
                ? () {
                    Haptic.select();
                    _set(value + delta);
                  }
                : null,
            child: SizedBox.square(dimension: 68, child: Icon(icon, size: 34, color: enabled ? C.green : C.edge, weight: 600)),
          ),
        ),
        const SizedBox(height: 4),
        ExcludeSemantics(child: Text(label, style: tt(context).labelSmall?.copyWith(color: C.muted))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Row(children: [
          _btn(context, Symbols.add_rounded, 'زيادة', step),
          Expanded(
            child: InkWell(
              key: const Key('stepper-value'),
              onTap: () => _type(context),
              borderRadius: BorderRadius.circular(R.field),
              highlightColor: C.pressed,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Column(children: [
                  FittedBox(child: Text(fmt(value), style: tt(context).displaySmall)),
                  Text(unit, style: tt(context).titleSmall),
                  Text('اضغط على الرقم لكتابته', style: tt(context).bodySmall, textAlign: TextAlign.center),
                ]),
              ),
            ),
          ),
          _btn(context, Symbols.remove_rounded, 'نقص', -step),
        ]),
        if (quick.isNotEmpty) ...[
          const SizedBox(height: 16),
          Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
            for (final q in quick)
              ActionChip(
                key: ValueKey('stepper-quick-$q'),
                label: Text(quickRelative ? (q > 0 ? '+${fmt(q)}' : '−${fmt(-q)}') : fmt(q),
                    textDirection: TextDirection.ltr, style: tt(context).labelMedium),
                onPressed: () {
                  Haptic.select();
                  _set(quickRelative ? value + q : q);
                },
              ),
          ]),
        ],
      ]);
}

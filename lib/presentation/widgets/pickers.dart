// Choices: option tiles, product cards, the place picker, segmented buttons, date choice and the number stepper.

import 'package:flutter/material.dart';

import 'package:feedtech/domain/market_rules.dart';
import 'package:feedtech/models/commodity.dart';
import 'package:feedtech/presentation/widgets/feedback.dart';
import 'package:feedtech/shared/constants/app_constants.dart';
import 'package:feedtech/shared/constants/app_theme.dart';
import 'package:feedtech/shared/constants/egypt_places.dart';
import 'package:feedtech/shared/utils/formatters.dart';

class Opt<T> {
  const Opt(this.value, this.label, {this.sub, this.icon});
  final T value;
  final String label;
  final String? sub;
  final IconData? icon;
}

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
        child: Semantics(
          selected: selected,
          button: true,
          child: Material(
            color: selected ? C.greenBg : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: selected ? C.green : C.line, width: selected ? 3 : 1.5),
            ),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 68),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(children: [
                    if (icon != null) ...[Icon(icon, size: 34, color: C.green), const SizedBox(width: 14)],
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(label, style: tt(context).titleMedium),
                        if (sub != null) Text(sub!, style: tt(context).bodySmall),
                      ]),
                    ),
                    Icon(
                      multi
                          ? (selected ? Icons.check_box : Icons.check_box_outline_blank)
                          : (selected ? Icons.check_circle : Icons.radio_button_unchecked),
                      size: 32,
                      color: selected ? C.green : C.muted,
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

class Options<T> extends StatelessWidget {
  const Options({super.key, required this.items, required this.selected, required this.onSelect});
  final List<Opt<T>> items;
  final T? selected;
  final ValueChanged<T> onSelect;
  @override
  Widget build(BuildContext context) => Column(children: [
        for (final o in items)
          OptionTile(
              label: o.label, sub: o.sub, icon: o.icon, selected: o.value == selected, onTap: () => onSelect(o.value)),
      ]);
}

/// Several big chips in a wrap (for short values).
class ChipPick<T> extends StatelessWidget {
  const ChipPick({super.key, required this.items, required this.selected, required this.onSelect});
  final List<Opt<T>> items;
  final T? selected;
  final ValueChanged<T> onSelect;
  @override
  Widget build(BuildContext context) => Wrap(spacing: 10, runSpacing: 10, children: [
        for (final o in items)
          ChoiceChip(
            label: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 56, minHeight: 32),
                child: Text(o.label, textAlign: TextAlign.center)),
            selected: o.value == selected,
            onSelected: (_) => onSelect(o.value),
          ),
      ]);
}

/// Two or three big side-by-side buttons; exactly one is on (e.g. sort by price / nearest).
class Segmented<T> extends StatelessWidget {
  const Segmented({super.key, required this.items, required this.selected, required this.onSelect});
  final List<Opt<T>> items;
  final T selected;
  final ValueChanged<T> onSelect;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
            color: C.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: C.line, width: 1.5)),
        child: Row(children: [
          for (final o in items)
            Expanded(
              child: Semantics(
                selected: o.value == selected,
                button: true,
                child: Material(
                  color: o.value == selected ? C.green : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => onSelect(o.value),
                    child: SizedBox(
                      height: 52,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        if (o.icon != null) ...[
                          Icon(o.icon, size: 24, color: o.value == selected ? Colors.white : C.ink),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(o.label,
                              overflow: TextOverflow.ellipsis,
                              style: tt(context).labelMedium?.copyWith(color: o.value == selected ? Colors.white : C.ink)),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      );
}

/// Opens a list of options in a sheet and returns the chosen value.
Future<T?> pickOption<T>(BuildContext context, String title, List<Opt<T>> items, T? selected) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.85),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), shrinkWrap: true, children: [
            Text(title, style: tt(c).headlineSmall),
            const SizedBox(height: 12),
            Options<T>(items: items, selected: selected, onSelect: (v) => Navigator.pop(c, v)),
          ]),
        ),
      ),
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
        color: selected ? C.greenBg : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: selected ? C.green : C.line, width: selected ? 3 : 1.5),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 92),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
                  child: Icon(selected ? Icons.check : commodityIcon(c.icon), color: selected ? C.green : fg, size: 26),
                ),
                const SizedBox(width: 8),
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
            SizedBox(width: w, child: ProductCard(c: c, selected: c.id == selected, onTap: () => onSelect(c.id))),
        ]);
      });
}

/// Product picker sheet; returns the product id, or '' for "all products" when [allowAll].
Future<String?> pickProduct(BuildContext context, String? selected, {bool allowAll = false}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.88),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), shrinkWrap: true, children: [
            Text('اختر المنتج', style: tt(c).headlineSmall),
            const SizedBox(height: 12),
            ProductGrid(
              selected: selected,
              onSelect: (id) => Navigator.pop(c, id),
              leading: allowAll
                  ? OptionTile(
                      label: 'كل المنتجات', icon: Icons.apps, selected: selected == null, onTap: () => Navigator.pop(c, ''))
                  : null,
            ),
          ]),
        ),
      ),
    );

// ── Places: governorate, then city ──────────────────────────────────────────

/// Full-screen, searchable: first the governorate, then a city or area inside it. Returns (gov, city).
Future<(String, String)?> pickPlace(BuildContext context, {String? gov}) =>
    Navigator.of(context).push<(String, String)>(MaterialPageRoute(builder: (_) => _PlacePicker(gov)));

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

  // Search ignores the forms of alef, taa marbuta and alef maqsura, which people type differently.
  static String _norm(String s) =>
      s.replaceAll(RegExp('[أإآ]'), 'ا').replaceAll('ة', 'ه').replaceAll('ى', 'ي').trim();

  Widget _row(String title, {String? sub, bool industrial = false, required VoidCallback onTap}) => InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: tt(context).titleMedium),
                  if (sub != null) Text(sub, style: tt(context).bodySmall),
                ]),
              ),
              if (industrial) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: C.goldBg, borderRadius: BorderRadius.circular(8)),
                  child: Text('منطقة صناعية', style: tt(context).labelSmall?.copyWith(color: C.goldInk)),
                ),
                const SizedBox(width: 8),
              ],
              const Icon(Icons.chevron_right, color: C.muted, size: 28),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final q = _norm(_search.text);
    final gov = _gov;
    final rows = <Widget>[];
    if (gov == null) {
      for (final g in egyptPlaces.keys.where((g) => _norm(g).contains(q))) {
        rows.add(_row(g, sub: '${egyptPlaces[g]!.length} مدينة ومنطقة', onTap: () {
          _search.clear();
          setState(() => _gov = g);
        }));
      }
      if (q.length >= 2) {
        // Typing a city finds it in any governorate.
        for (final e in egyptPlaces.entries) {
          for (final city in e.value.where((c) => _norm(c).contains(q) && c != e.key)) {
            rows.add(_row(city,
                sub: 'محافظة ${e.key}',
                industrial: industrialAreas.contains(city),
                onTap: () => Navigator.pop(context, (e.key, city))));
          }
        }
      }
    } else {
      for (final city in egyptPlaces[gov]!.where((c) => _norm(c).contains(q))) {
        rows.add(_row(city, industrial: industrialAreas.contains(city), onTap: () => Navigator.pop(context, (gov, city))));
      }
    }
    return PopScope(
      canPop: gov == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(tooltip: 'رجوع', icon: const Icon(Icons.arrow_back), onPressed: _back),
          title: Text(gov == null ? 'اختر المحافظة' : 'اختر المدينة أو المنطقة'),
        ),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (gov != null) ...[
                Text('محافظة $gov', style: tt(context).titleLarge),
                const SizedBox(height: 8),
              ],
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                style: tt(context).titleMedium,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search, size: 28),
                  hintText: gov == null ? 'ابحث باسم المحافظة أو المدينة' : 'ابحث باسم المدينة',
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'مسح',
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() => _search.clear())),
                ),
              ),
            ]),
          ),
          Expanded(
            child: rows.isEmpty
                ? Center(child: Text('لا توجد نتائج. جرّب كتابة الاسم بشكل آخر.', style: tt(context).bodyMedium))
                : ListView.separated(
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) => rows[i],
                  ),
          ),
        ]),
      ),
    );
  }
}

/// The chosen place, as one big tile that opens the picker.
class PlaceTile extends StatelessWidget {
  const PlaceTile({super.key, required this.city, required this.gov, required this.onPick, this.hint = 'المكان'});
  final String? city, gov;
  final String hint;
  final void Function(String gov, String city) onPick;
  @override
  Widget build(BuildContext context) {
    final has = (city ?? '').isNotEmpty;
    return OptionTile(
      icon: Icons.place_outlined,
      label: has ? placeLabel(city, gov) : 'اختر المحافظة والمدينة',
      sub: has ? '$hint · اضغط للتغيير' : 'اضغط هنا',
      selected: has,
      onTap: () async {
        final p = await pickPlace(context, gov: gov);
        if (p != null) onPick(p.$1, p.$2);
      },
    );
  }
}

// ── Dates and numbers ───────────────────────────────────────────────────────

/// Delivery day choices + "pick a day from the calendar". Returns millis or null.
class DatePick extends StatelessWidget {
  const DatePick({super.key, required this.selected, required this.onSelect});
  final int? selected;
  final ValueChanged<int> onSelect;
  @override
  Widget build(BuildContext context) {
    final fixed = {for (final (d, _) in deliveryChoices) dayMillis(d)};
    final custom = selected != null && !fixed.contains(selected);
    return Column(children: [
      for (final (d, label) in deliveryChoices)
        OptionTile(
          label: label,
          sub: dateText(DateTime.fromMillisecondsSinceEpoch(dayMillis(d))),
          selected: selected == dayMillis(d),
          onTap: () => onSelect(dayMillis(d)),
        ),
      OptionTile(
        icon: Icons.calendar_month,
        label: custom ? 'يوم ${dayLabel(DateTime.fromMillisecondsSinceEpoch(selected!))}' : 'اختر يوماً آخر من التقويم',
        selected: custom,
        onTap: () async {
          final now = DateTime.now();
          final d = await showDatePicker(
            context: context,
            firstDate: now,
            lastDate: now.add(const Duration(days: 120)),
            initialDate: now.add(const Duration(days: 3)),
            helpText: 'اختر يوم التسليم',
            cancelText: 'إلغاء',
            confirmText: 'تم',
          );
          if (d != null) onSelect(DateTime(d.year, d.month, d.day).millisecondsSinceEpoch);
        },
      ),
    ]);
  }
}

/// Big number with − / + buttons; tap the number to type it.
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
    final r = await showDialog<int>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('اكتب الرقم'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          style: tt(c).headlineSmall,
          decoration: InputDecoration(suffixText: unit),
          onSubmitted: (t) => Navigator.pop(c, parseAmount(t)),
        ),
        actions: [
          OutlinedButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, parseAmount(ctrl.text)), child: const Text('تم')),
        ],
      ),
    );
    if (r != null) _set(r);
  }

  Widget _btn(BuildContext context, IconData icon, String label, int delta) => SizedBox(
        width: 84,
        height: 84,
        child: FilledButton.tonal(
          style: FilledButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(84, 84)),
          onPressed: (value + delta < min || value + delta > max) ? null : () => _set(value + delta),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 34),
            Text(label, style: tt(context).labelSmall),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => Column(children: [
        Row(children: [
          _btn(context, Icons.add, 'زيادة', step),
          Expanded(
            child: InkWell(
              onTap: () => _type(context),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(children: [
                  FittedBox(child: Text(fmt(value), style: tt(context).displaySmall)),
                  Text(unit, style: tt(context).titleSmall),
                  Text('اضغط على الرقم لكتابته', style: tt(context).bodySmall, textAlign: TextAlign.center),
                ]),
              ),
            ),
          ),
          _btn(context, Icons.remove, 'نقص', -step),
        ]),
        if (quick.isNotEmpty) ...[
          const SizedBox(height: 16),
          Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
            for (final q in quick)
              ActionChip(
                label: Text(quickRelative ? (q > 0 ? '+${fmt(q)}' : '−${fmt(-q)}') : fmt(q),
                    textDirection: TextDirection.ltr),
                onPressed: () => _set(quickRelative ? value + q : q),
              ),
          ]),
        ],
      ]);
}

// The admin dashboard's look and building blocks: the app's colours (white, green, gold) and Cairo font,
// sized for a desktop screen, plus cards, charts, tables and dialogs shared by every page.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/admin/data.dart' show staffDecisionProblem;
import 'package:feedtech/core/env/app_env.dart' show Net;
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/formatters.dart';

export 'package:feedtech/core/theme/app_theme.dart' show C;
export 'package:feedtech/core/utils/formatters.dart' show count, fmt, pct, requestsN;

TextTheme tt(BuildContext c) => Theme.of(c).textTheme;

ThemeData adminTheme() {
  TextStyle c(double size, FontWeight w, [Color color = C.ink]) =>
      GoogleFonts.cairo(fontSize: size, fontWeight: w, color: color, height: 1.45);
  final text = TextTheme(
    displaySmall: c(30, FontWeight.w800),
    headlineMedium: c(26, FontWeight.w800),
    headlineSmall: c(22, FontWeight.w800),
    titleLarge: c(19, FontWeight.w700),
    titleMedium: c(17, FontWeight.w700),
    titleSmall: c(15, FontWeight.w700),
    bodyLarge: c(16, FontWeight.w400),
    bodyMedium: c(15, FontWeight.w400),
    bodySmall: c(13.5, FontWeight.w500, C.muted),
    labelLarge: c(15, FontWeight.w700),
    labelMedium: c(14, FontWeight.w700),
    labelSmall: c(12.5, FontWeight.w700),
  );
  RoundedRectangleBorder round(double r) => RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));
  const size = Size(64, 44);
  const pad = EdgeInsets.symmetric(horizontal: 18, vertical: 10);
  final base = buildTheme();
  return base.copyWith(
    platform: defaultTargetPlatform, // desktop scrolling and text selection in the browser
    textTheme: text,
    iconTheme: const IconThemeData(size: 22, color: C.ink, weight: 500),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
      TargetPlatform.macOS: FadeUpwardsPageTransitionsBuilder(),
      TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
      TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
      TargetPlatform.iOS: FadeUpwardsPageTransitionsBuilder(),
    }),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: size, textStyle: text.labelLarge, shape: round(10), padding: pad)),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: size,
        textStyle: text.labelLarge,
        shape: round(10),
        padding: pad,
        foregroundColor: C.green,
        backgroundColor: C.greenBg,
        side: BorderSide.none,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
            minimumSize: const Size(48, 40), textStyle: text.labelMedium, foregroundColor: C.green)),
    iconButtonTheme:
        IconButtonThemeData(style: IconButton.styleFrom(minimumSize: const Size(40, 40), foregroundColor: C.ink)),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      labelStyle: text.bodyMedium?.copyWith(color: C.muted),
      hintStyle: text.bodyMedium?.copyWith(color: C.muted),
      errorStyle: c(13, FontWeight.w700, C.red),
      counterStyle: c(12, FontWeight.w500, C.muted),
    ),
    chipTheme: base.chipTheme.copyWith(
      labelStyle: text.labelMedium,
      secondaryLabelStyle: text.labelMedium?.copyWith(color: Colors.white),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    ),
    snackBarTheme: base.snackBarTheme.copyWith(contentTextStyle: c(15, FontWeight.w700, Colors.white)),
    listTileTheme: base.listTileTheme.copyWith(titleTextStyle: text.titleSmall, subtitleTextStyle: text.bodySmall),
    dataTableTheme: DataTableThemeData(
      headingTextStyle: c(13.5, FontWeight.w700, C.muted),
      dataTextStyle: c(14.5, FontWeight.w400),
      headingRowColor: const WidgetStatePropertyAll(C.surface),
      headingRowHeight: 44,
      dataRowMinHeight: 50,
      dataRowMaxHeight: 64,
      dividerThickness: 0.8,
      horizontalMargin: 16,
      columnSpacing: 28,
    ),
    tooltipTheme: TooltipThemeData(
      textStyle: c(13, FontWeight.w600, Colors.white),
      decoration: BoxDecoration(color: C.ink, borderRadius: BorderRadius.circular(8)),
      waitDuration: const Duration(milliseconds: 250),
    ),
    dialogTheme: DialogTheme(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: round(16),
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyMedium,
    ),
    tabBarTheme: TabBarTheme(
      labelStyle: text.labelLarge,
      unselectedLabelStyle: text.labelLarge,
      labelColor: C.green,
      unselectedLabelColor: C.muted,
      indicatorColor: C.green,
      dividerColor: C.line,
    ),
  );
}

// ── Dates ───────────────────────────────────────────────────────────────────

const arMonths = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر'
];
String dmy(DateTime? d) => d == null ? '—' : '${d.day} ${arMonths[d.month - 1]} ${d.year}';
String dmyHm(DateTime? d) =>
    d == null ? '—' : '${dmy(d)}، ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
String monthLabel(DateTime m) => '${arMonths[m.month - 1]} ${m.year % 100}';
String egp(num v) => '${fmt(v)} ج.م';
String sinceText(DateTime? t) => t == null ? '—' : ago(t);

// ── Pages ───────────────────────────────────────────────────────────────────

/// A dashboard page: title, actions on the other side, then its sections 16px apart.
/// Pages opened from a page (a business's details) get a back button.
/// A page of the dashboard. With [onRefresh], pulling it down (on a phone) reloads the page, then says so.
class AdminPage extends StatelessWidget {
  const AdminPage(
      {super.key, required this.title, this.subtitle, this.actions = const [], required this.children, this.onRefresh});
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final List<Widget> children;
  final Future<void> Function()? onRefresh;

  Future<void> _pull(BuildContext context) async {
    if (!await Net.online()) {
      if (context.mounted) toast(context, 'لا يوجد اتصال بالإنترنت', error: true);
      return;
    }
    try {
      await onRefresh!().timeout(const Duration(seconds: 20));
      if (context.mounted) toast(context, 'تم التحديث');
    } catch (_) {
      if (context.mounted) toast(context, 'تعذّر التحديث. تأكد من الاتصال ثم حاول مرة أخرى.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final back = Navigator.of(context).canPop();
    return Material(
      color: C.surface,
      child: LayoutBuilder(builder: (context, box) {
        final narrow = box.maxWidth < 700;
        final head = Row(children: [
          if (back) ...[
            IconButton(
                tooltip: 'رجوع',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Symbols.arrow_back_rounded)),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: tt(context).headlineSmall),
              if (subtitle != null) Text(subtitle!, style: tt(context).bodySmall),
            ]),
          ),
          if (!narrow) ...actions.expand((a) => [const SizedBox(width: 8), a]),
        ]);
        final list = ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const AlwaysScrollableScrollPhysics(), // pulled even when short, empty or showing an error
          padding: EdgeInsets.fromLTRB(narrow ? 14 : 28, 20, narrow ? 14 : 28, 48),
          children: [
            head,
            if (narrow && actions.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: actions)
            ],
            for (final c in children) ...[const SizedBox(height: 16), c],
          ],
        );
        return onRefresh == null
            ? list
            : RefreshIndicator(
                key: const Key('admin-refresh'), onRefresh: () => _pull(context), color: C.green, child: list);
      }),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(top: 8), child: Text(text, style: tt(context).titleLarge));
}

// ── Cards ───────────────────────────────────────────────────────────────────

/// A white card with a soft edge; [title] and [actions] form its header.
class Box extends StatelessWidget {
  const Box(
      {super.key,
      this.title,
      this.subtitle,
      this.actions = const [],
      required this.child,
      this.padding = const EdgeInsets.all(20)});
  final String? title, subtitle;
  final List<Widget> actions;
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: C.line),
          boxShadow: const [BoxShadow(color: Color(0x0A1F2933), blurRadius: 10, offset: Offset(0, 2))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          if (title != null || actions.isNotEmpty) ...[
            LayoutBuilder(builder: (context, box) {
              final heading = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (title != null) Text(title!, style: tt(context).titleMedium),
                if (subtitle != null) Text(subtitle!, style: tt(context).bodySmall),
              ]);
              // On a phone the buttons go under the title: beside it they squeezed it to one word a line.
              if (box.maxWidth < 520 && actions.isNotEmpty) {
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  heading,
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: actions),
                ]);
              }
              return Row(children: [Expanded(child: heading), ...actions]);
            }),
            const SizedBox(height: 14),
          ],
          child,
        ]),
      );
}

/// A headline number: what it is, the value, and how it compares with the period before.
class StatCard extends StatelessWidget {
  const StatCard(
      {super.key,
      required this.icon,
      required this.label,
      required this.value,
      this.note,
      this.change,
      this.color = C.green});
  final IconData icon;
  final String label, value;
  final String? note;
  final double? change; // percent vs the previous period
  final Color color;
  @override
  Widget build(BuildContext context) {
    final ch = change;
    return Box(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: color, size: 22, fill: 1),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: tt(context).labelMedium?.copyWith(color: C.muted))),
        ]),
        const SizedBox(height: 12),
        Text(value, style: tt(context).headlineMedium, textDirection: TextDirection.rtl),
        const SizedBox(height: 4),
        Row(children: [
          if (ch != null) ...[
            Icon(ch >= 0 ? Symbols.trending_up_rounded : Symbols.trending_down_rounded,
                size: 18, color: ch >= 0 ? C.green : C.red),
            const SizedBox(width: 4),
            Text('${ch >= 0 ? '+' : '−'}${pct(ch)}',
                style: tt(context).labelSmall?.copyWith(color: ch >= 0 ? C.green : C.red),
                textDirection: TextDirection.ltr),
            const SizedBox(width: 6),
          ],
          if (note != null) Expanded(child: Text(note!, style: tt(context).bodySmall, overflow: TextOverflow.ellipsis)),
        ]),
      ]),
    );
  }
}

/// Lays cards out in a responsive grid ([minWidth] each).
class CardGrid extends StatelessWidget {
  const CardGrid({super.key, required this.children, this.minWidth = 230, this.gap = 16});
  final List<Widget> children;
  final double minWidth, gap;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final cols = (box.maxWidth / (minWidth + gap)).floor().clamp(1, children.length);
        final w = (box.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(spacing: gap, runSpacing: gap, children: [for (final c in children) SizedBox(width: w, child: c)]);
      });
}

/// A label and its value on one line (a business's details).
class KeyValue extends StatelessWidget {
  const KeyValue(this.label, this.value, {super.key, this.ltr = false});
  final String label, value;
  final bool ltr; // phone numbers and e-mails read left to right
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 130, child: Text(label, style: tt(context).bodySmall)),
          Expanded(
            child: Text(value.isEmpty ? '—' : value,
                style: tt(context).bodyMedium,
                textDirection: ltr ? TextDirection.ltr : null,
                textAlign: ltr ? TextAlign.end : TextAlign.start),
          ),
        ]),
      );
}

// ── Charts ──────────────────────────────────────────────────────────────────

/// Vertical bars, one per month, oldest on the left (time runs left to right, as in the app's charts).
class BarChart extends StatelessWidget {
  const BarChart(
      {super.key,
      required this.values,
      required this.labels,
      this.format = fmtInt,
      this.color = C.green,
      this.height = 220,
      this.highlightLast = true});
  final List<num> values;
  final List<String> labels;
  final String Function(num) format;
  final Color color;
  final double height;
  final bool highlightLast;

  static String fmtInt(num v) => fmt(v);

  @override
  Widget build(BuildContext context) {
    final top = values.fold<num>(0, (a, b) => b > a ? b : a);
    return Semantics(
      label: [for (var i = 0; i < values.length; i++) '${labels[i]}: ${format(values[i])}'].join('، '),
      child: ExcludeSemantics(
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            height: height,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 0; i < values.length; i++)
                Expanded(
                  child: Tooltip(
                    message: '${labels[i]}: ${format(values[i])}',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                        FittedBox(
                          child: Text(values[i] == 0 ? '' : format(values[i]),
                              style: tt(context).labelSmall?.copyWith(color: C.muted),
                              textDirection: TextDirection.rtl),
                        ),
                        const SizedBox(height: 4),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          height: top == 0 ? 2 : 2 + (height - 56) * values[i] / top,
                          decoration: BoxDecoration(
                            color: highlightLast && i == values.length - 1 ? color : color.withOpacity(0.45),
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                          ),
                        ),
                        const SizedBox(height: 6),
                        FittedBox(
                          child: Text(labels[i],
                              style: tt(context).labelSmall?.copyWith(color: C.muted),
                              textDirection: TextDirection.rtl),
                        ),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Horizontal bars for a breakdown (governorates, products), largest first.
class HBars extends StatelessWidget {
  const HBars({super.key, required this.entries, this.limit = 10, this.color = C.green, this.unit = ''});
  final List<MapEntry<String, int>> entries;
  final int limit;
  final Color color;
  final String unit;
  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const EmptyBox(icon: Symbols.bar_chart_rounded, title: 'لا توجد بيانات في هذه الفترة');
    final shown = entries.take(limit).toList();
    final top = shown.first.value;
    return Column(children: [
      for (final e in shown)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            SizedBox(width: 150, child: Text(e.key, style: tt(context).bodyMedium, overflow: TextOverflow.ellipsis)),
            Expanded(
              child: LayoutBuilder(
                builder: (context, b) => Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Container(
                    height: 22,
                    width: b.maxWidth * (top == 0 ? 0 : e.value / top),
                    decoration: BoxDecoration(color: color.withOpacity(0.75), borderRadius: BorderRadius.circular(6)),
                  ),
                ),
              ),
            ),
            SizedBox(
                width: 64,
                child: Text('${fmt(e.value)}$unit', textAlign: TextAlign.end, style: tt(context).labelMedium)),
          ]),
        ),
      if (entries.length > limit)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text('و${fmt(entries.length - limit)} غيرها (في ملف التصدير)', style: tt(context).bodySmall),
        ),
    ]);
  }
}

// ── Tables ──────────────────────────────────────────────────────────────────

class Col<T> {
  const Col(this.label, this.cell, {this.sort, this.numeric = false});
  final String label;
  final Widget Function(T row) cell;
  final Comparable<Object?> Function(T row)? sort;
  final bool numeric;
}

/// A sortable table (click a column title), shown 50 rows at a time.
class SortTable<T> extends StatefulWidget {
  const SortTable({super.key, required this.rows, required this.cols, this.onTap, this.sortCol, this.ascending = true});
  final List<T> rows;
  final List<Col<T>> cols;
  final void Function(T row)? onTap;
  final int? sortCol;
  final bool ascending;
  @override
  State<SortTable<T>> createState() => _SortTableState<T>();
}

class _SortTableState<T> extends State<SortTable<T>> {
  late int? _col = widget.sortCol;
  late bool _asc = widget.ascending;
  int _shown = 50;

  @override
  Widget build(BuildContext context) {
    final rows = [...widget.rows];
    final key = _col == null ? null : widget.cols[_col!].sort;
    if (key != null) rows.sort((a, b) => _asc ? key(a).compareTo(key(b)) : key(b).compareTo(key(a)));
    if (rows.isEmpty) return const EmptyBox(icon: Symbols.search_off_rounded, title: 'لا توجد نتائج');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: box.maxWidth),
            child: DataTable(
              sortColumnIndex: _col,
              sortAscending: _asc,
              showCheckboxColumn: false,
              columns: [
                for (var i = 0; i < widget.cols.length; i++)
                  DataColumn(
                    label: Text(widget.cols[i].label),
                    numeric: widget.cols[i].numeric,
                    onSort: widget.cols[i].sort == null
                        ? null
                        : (c, asc) => setState(() {
                              _col = c;
                              _asc = asc;
                            }),
                  ),
              ],
              rows: [
                for (final r in rows.take(_shown))
                  DataRow(
                    onSelectChanged: widget.onTap == null ? null : (_) => widget.onTap!(r),
                    cells: [for (final c in widget.cols) DataCell(c.cell(r))],
                  ),
              ],
            ),
          ),
        ),
      ),
      if (rows.length > _shown)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Center(
            child: OutlinedButton(
              onPressed: () => setState(() => _shown += 50),
              child: Text('عرض المزيد (${fmt(rows.length - _shown)} متبقية)'),
            ),
          ),
        ),
    ]);
  }
}

/// A coloured status label.
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.color = C.green, this.bg = C.greenBg, this.icon});
  final String text;
  final Color color, bg;
  final IconData? icon;

  const Tag.gold(this.text, {super.key, this.icon})
      : color = C.goldInk,
        bg = C.goldBg;
  const Tag.red(this.text, {super.key, this.icon})
      : color = C.red,
        bg = C.redBg;
  const Tag.grey(this.text, {super.key, this.icon})
      : color = C.muted,
        bg = C.group;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 16, color: color, fill: 1), const SizedBox(width: 4)],
          Text(text, style: tt(context).labelSmall?.copyWith(color: color)),
        ]),
      );
}

class SearchField extends StatelessWidget {
  const SearchField({super.key, required this.hint, required this.onChanged, this.width = 340});
  final String hint;
  final ValueChanged<String> onChanged;
  final double width;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        child: TextField(
          onChanged: onChanged,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(hintText: hint, prefixIcon: const Icon(Symbols.search_rounded)),
        ),
      );
}

// ── States and feedback ─────────────────────────────────────────────────────

class EmptyBox extends StatelessWidget {
  const EmptyBox({super.key, required this.icon, required this.title, this.text});
  final IconData icon;
  final String title;
  final String? text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
        child: Column(children: [
          Icon(icon, size: 40, color: C.muted),
          const SizedBox(height: 10),
          Text(title, style: tt(context).titleSmall, textAlign: TextAlign.center),
          if (text != null) Text(text!, style: tt(context).bodySmall, textAlign: TextAlign.center),
        ]),
      );
}

class LoadingBox extends StatelessWidget {
  const LoadingBox({super.key, this.text = 'جارٍ التحميل…'});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(48),
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
            const SizedBox(height: 12),
            Text(text, style: tt(context).bodySmall),
          ]),
        ),
      );
}

class ErrorBox extends StatelessWidget {
  const ErrorBox({super.key, this.retry, this.text = 'تأكد من الاتصال بالإنترنت ثم حاول مرة أخرى.'});
  final VoidCallback? retry;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(children: [
          const Icon(Symbols.cloud_off_rounded, size: 40, color: C.red),
          const SizedBox(height: 10),
          Text('تعذّر تحميل البيانات', style: tt(context).titleSmall),
          Text(text, style: tt(context).bodySmall, textAlign: TextAlign.center),
          if (retry != null) ...[
            const SizedBox(height: 12),
            OutlinedButton(onPressed: retry, child: const Text('حاول مرة أخرى'))
          ],
        ]),
      );
}

/// Loads [future] and shows loading / error (with retry) / the result.
class Loader<T> extends StatelessWidget {
  const Loader({super.key, required this.future, required this.builder, this.onRetry});
  final Future<T> future;
  final Widget Function(BuildContext, T) builder;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: future,
        builder: (context, s) {
          if (s.hasError) {
            debugPrint('admin load: ${s.error}');
            return ErrorBox(retry: onRetry);
          }
          if (s.connectionState != ConnectionState.done) return const LoadingBox();
          return builder(context, s.data as T);
        },
      );
}

/// For a pull-to-refresh: [stream], and when it first answers (or fails). Give the stream to the page's
/// StreamBuilder: a new stream is a new Firestore listener, read from the server.
(Stream<T>, Future<void>) watched<T>(Stream<T> stream) {
  final first = Completer<void>();
  void answered([Object? e]) {
    if (first.isCompleted) return;
    e == null ? first.complete() : first.completeError(e);
  }

  return (
    stream.transform(StreamTransformer<T, T>.fromHandlers(handleData: (x, sink) {
      answered();
      sink.add(x);
    }, handleError: (e, st, sink) {
      answered(e);
      sink.addError(e, st);
    })),
    first.future,
  );
}

void toast(BuildContext context, String text, {bool error = false}) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(
    backgroundColor: error ? C.red : C.green,
    behavior: SnackBarBehavior.floating,
    width: 520,
    content: Row(children: [
      Icon(error ? Symbols.error_rounded : Symbols.check_circle_rounded, color: Colors.white, fill: 1),
      const SizedBox(width: 10),
      Expanded(child: Text(text)),
    ]),
  ));

/// Runs a staff action once (a second click while it runs is ignored) and says how it went.
Future<bool> act(BuildContext context, Future<void> Function() run, {required String done}) async {
  if (_acting) return false;
  _acting = true;
  try {
    await run();
    if (context.mounted) toast(context, done);
    return true;
  } catch (e) {
    debugPrint('admin action: $e');
    if (context.mounted) {
      toast(
          context,
          staffDecisionProblem(e) ??
              ('$e'.contains('permission-denied')
                  ? 'ليست لديك صلاحية لهذا الإجراء.'
                  : 'لم يتم الحفظ. تأكد من الاتصال ثم حاول مرة أخرى.'),
          error: true);
    }
    return false;
  } finally {
    _acting = false;
  }
}

var _acting = false;

Future<bool> confirmDialog(BuildContext context,
        {required String title, required String text, required String yes, bool danger = false}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: Text(text)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('رجوع')),
          FilledButton(
            style: danger ? FilledButton.styleFrom(backgroundColor: C.red) : null,
            onPressed: () => Navigator.pop(c, true),
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;

/// Asks for a reason: one of [presets], or written. Returns null when cancelled.
Future<String?> reasonDialog(BuildContext context,
        {required String title,
        required String yes,
        List<String> presets = const [],
        bool danger = true,
        String? intro}) =>
    showDialog<String>(context: context, builder: (c) => _ReasonDialog(title, yes, presets, danger, intro));

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog(this.title, this.yes, this.presets, this.danger, this.intro);
  final String title, yes;
  final List<String> presets;
  final bool danger;
  final String? intro;
  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  late String? _pick = widget.presets.isEmpty ? '' : null; // '' = written
  final _text = TextEditingController();
  String? _error;

  void _submit() {
    final r = _pick == '' ? _text.text.trim() : _pick;
    if (r == null || r.length < 3) return setState(() => _error = 'اختر سبباً أو اكتبه (3 أحرف على الأقل)');
    Navigator.pop(context, r);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (widget.intro != null) ...[Text(widget.intro!), const SizedBox(height: 8)],
              for (final p in [...widget.presets, if (widget.presets.isNotEmpty) ''])
                RadioListTile<String>(
                  value: p,
                  groupValue: _pick,
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(p.isEmpty ? 'سبب آخر' : p, style: tt(context).bodyMedium),
                  onChanged: (v) => setState(() {
                    _pick = v;
                    _error = null;
                  }),
                ),
              if (_pick == '')
                TextField(
                  controller: _text,
                  autofocus: true,
                  textInputAction: TextInputAction.newline,
                  maxLength: 150,
                  maxLines: 2,
                  decoration: const InputDecoration(hintText: 'اكتب السبب كما سيقرؤه صاحب الحساب'),
                  onChanged: (_) => setState(() => _error = null),
                ),
              if (_error != null) Text(_error!, style: tt(context).bodySmall?.copyWith(color: C.red)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('رجوع')),
          FilledButton(
            style: widget.danger ? FilledButton.styleFrom(backgroundColor: C.red) : null,
            onPressed: _submit,
            child: Text(widget.yes),
          ),
        ],
      );
}

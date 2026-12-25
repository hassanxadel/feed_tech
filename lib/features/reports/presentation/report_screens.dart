// "تقاريري وصادراتي" (حسابي and the orders screen), "ملخص الشهر" and "عملائي ومورديني". Files are built on the
// device (lib/core/utils/spreadsheet.dart) and shared or downloaded (lib/core/data/save_file.dart).

import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/data/save_file.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/arabic.dart';
import 'package:feedtech/core/utils/formatters.dart';
import 'package:feedtech/core/utils/spreadsheet.dart';
import 'package:feedtech/core/widgets/charts.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/core/widgets/pickers.dart';
import 'package:feedtech/core/widgets/skeleton.dart';
import 'package:feedtech/features/market/presentation/import_ads_screen.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/profile_screens.dart';
import 'package:feedtech/features/reports/domain/report.dart';
import 'package:feedtech/features/profile/presentation/activation.dart';

const _sheetNames = ['ملخص', 'المشتريات', 'المبيعات', 'التفاوضات', 'إعلاناتي وطلباتي'];

/// The address of an order in the web app; the app opens it after sign-in (lib/app/auth_gate.dart).
String orderLink(String id) => '${AppEnv.webUrl}/?order=$id';

/// Builds the workbook of [d] and shares it (phones) or downloads it (web).
Future<void> saveExcel(BuildContext context, ReportData d) async {
  final bytes = writeXlsx(reportSheets(d, uid: Me.uid, link: orderLink, today: DateTime.now()));
  await saveFile(reportFileName(d.business, d.period), bytes, xlsxMime);
  if (context.mounted) showDone(context, kIsWeb ? 'تم تحميل ملف الإكسل' : 'ملف الإكسل جاهز');
}

/// "تقاريري وصادراتي": a period (this month by default) and one big button for the Excel file, then a CSV per sheet.
class ExportScreen extends StatefulWidget with MembersOnly {
  const ExportScreen({super.key, this.period});
  final ReportPeriod? period; // the monthly reminder opens last month
  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends State<ExportScreen> {
  final _now = DateTime.now();
  late ReportPeriod _period = widget.period ?? ReportPeriod.thisMonth(_now);
  late int _choice = _period == ReportPeriod.thisMonth(_now)
      ? 0
      : (_period == ReportPeriod.lastMonth(_now) ? 1 : (_period.wholeMonth ? 2 : 3));
  double? _progress; // while the file is being built
  bool _empty = false;
  ReportData? _data; // the last period read, for the CSV buttons

  void _set(int choice, ReportPeriod p) => setState(() {
        _choice = choice;
        _period = p;
        _empty = false;
      });

  Future<void> _pick(int c) async {
    switch (c) {
      case 0:
        _set(0, ReportPeriod.thisMonth(_now));
      case 1:
        _set(1, ReportPeriod.lastMonth(_now));
      case 2:
        final months = [for (var i = 0; i < 24; i++) ReportPeriod.month(_now.year, _now.month - i)];
        final p = await pickOption<ReportPeriod>(
            context, 'اختر الشهر', [for (final m in months) Opt(m, monthText(m.start))], _choice == 2 ? _period : null);
        if (p != null) _set(2, p);
      case 3:
        final first = await pickDay(context,
            initial: _period.start, first: DateTime(_now.year - 3), last: DateTime(_now.year, _now.month, _now.day));
        if (first == null || !mounted) return;
        final last = await pickDay(context,
            initial: first.isAfter(_period.lastDay) ? first : _period.lastDay,
            first: first,
            last: DateTime(_now.year, _now.month, _now.day));
        if (last != null) _set(3, ReportPeriod.days(first, last));
    }
  }

  /// The period's records, read once per period. Null when reading failed or there is nothing in it.
  Future<ReportData?> _read() async {
    if (_data?.period == _period) return _data!.isEmpty ? null : _data;
    setState(() {
      _progress = 0;
      _empty = false;
    });
    try {
      final d = await deps.reports
          .load(_period, progress: (x) => mounted ? setState(() => _progress = x) : null)
          .timeout(const Duration(seconds: 60));
      _data = d;
      if (mounted) setState(() => _empty = d.isEmpty);
      return d.isEmpty ? null : d;
    } catch (e, st) {
      reportError(e, st, reason: 'export');
      if (mounted) showProblem(context, 'تعذّر تجهيز الملف. تأكد من الإنترنت ثم حاول مرة أخرى.');
      return null;
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  Future<void> _excel() async {
    final d = await _read();
    if (d != null && mounted) await saveExcel(context, d);
  }

  Future<void> _csv(int sheet) async {
    if (_progress != null) return;
    final d = await _read();
    if (d == null || !mounted) return;
    final s = reportSheets(d, uid: Me.uid, link: orderLink, today: DateTime.now())[sheet];
    await saveFile(reportFileName(d.business, d.period, ext: 'csv', sheet: _sheetNames[sheet].replaceAll(' ', '_')),
        utf8.encode(s.toCsvText()), csvMime);
    if (mounted) showDone(context, 'ملف CSV جاهز: ${_sheetNames[sheet]}');
  }

  @override
  Widget build(BuildContext context) {
    final busy = _progress != null;
    return IosPage(
      title: 'تقاريري وصادراتي',
      children: [
        Options<int>(
          header: 'الفترة',
          selected: _choice,
          onSelect: busy ? (_) {} : _pick,
          items: [
            Opt(0, 'هذا الشهر', sub: monthText(_now), icon: Symbols.today_rounded),
            Opt(1, 'الشهر الماضي', sub: monthText(ReportPeriod.lastMonth(_now).start), icon: Symbols.history_rounded),
            Opt(2, 'شهر آخر', sub: _choice == 2 ? _period.label : 'اختر الشهر', icon: Symbols.calendar_month_rounded),
            Opt(3, 'فترة محددة', sub: _choice == 3 ? _period.label : 'من يوم إلى يوم', icon: Symbols.date_range_rounded),
          ],
        ),
        Panel(
          color: C.greenBg,
          child: Row(children: [
            const Icon(Symbols.table_view_rounded, color: C.green, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  // Zero-width spaces let the name wrap between words; a left-to-right mark keeps the month after an
                  // Arabic name in its place (Unicode bidi rule W2).
                  reportFileName(Me.company, _period).replaceAll('_', '_\u200B').replaceAll(RegExp(r'\u200B(?=\d)'), '\u200B\u200E'),
                  style: tt(context).titleSmall,
                  textDirection: TextDirection.ltr,
                ),
                Text('ملخص، المشتريات، المبيعات، التفاوضات، إعلاناتي وطلباتي', style: tt(context).bodySmall),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        ActionButton(key: const Key('export-excel'), onPressed: _excel, icon: Symbols.download_rounded, label: 'تحميل ملف إكسل'),
        GrowSize(
          child: busy
              ? Padding(
                  key: const Key('export-progress'),
                  padding: const EdgeInsets.only(top: 14),
                  child: Column(children: [
                    LinearProgressIndicator(value: _progress == 0 ? null : _progress, color: C.green, backgroundColor: C.greenBg),
                    const SizedBox(height: 6),
                    Text('نجهز ملفك من بياناتك… ${((_progress ?? 0) * 100).round()}%', style: tt(context).bodySmall),
                  ]),
                )
              : const SizedBox(width: double.infinity),
        ),
        if (_empty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: MessageView(
              key: const Key('export-empty'),
              icon: Symbols.event_busy_rounded,
              title: 'لا توجد بيانات في هذه الفترة',
              text: 'لم نجد طلبيات أو مفاوضات أو إعلانات أو طلبات في ${_period.label}. اختر فترة أخرى.',
            ),
          ),
        const SizedBox(height: 24),
        Section(
          header: 'كل ورقة في ملف CSV',
          footer: 'ملف CSV يفتح في أي برنامج جداول، ورقة واحدة في كل ملف',
          inset: 66,
          children: [
            for (final (i, name) in _sheetNames.indexed)
              IosTile(
                key: Key('export-csv-$i'),
                icon: Symbols.description_rounded,
                iconColor: C.goldInk,
                title: name,
                value: 'تحميل CSV',
                onTap: () => _csv(i),
              ),
          ],
        ),
        Section(header: 'أدوات أخرى', inset: 66, children: [
          IosTile(
            key: const Key('export-month'),
            icon: Symbols.monitoring_rounded,
            title: 'ملخص الشهر',
            subtitle: 'ما اشتريته وبعته والصافي والمدفوع',
            onTap: () => open(context, MonthSummaryScreen(month: _period.wholeMonth ? _period : null)),
          ),
          IosTile(
            key: const Key('export-parties'),
            icon: Symbols.groups_rounded,
            title: 'عملائي ومورديني',
            subtitle: 'كل شركة تعاملت معها والمتبقي',
            onTap: () => open(context, const PartiesScreen()),
          ),
          if (Me.sells)
            IosTile(
              key: const Key('export-import'),
              icon: Symbols.upload_file_rounded,
              title: 'استيراد إعلانات من إكسل',
              subtitle: 'انشر عدة إعلانات مرة واحدة',
              onTap: () => open(context, const ImportAdsScreen()),
            ),
        ]),
      ],
    );
  }
}

// ── ملخص الشهر ──────────────────────────────────────────────────────────────

class MonthSummaryScreen extends StatefulWidget with MembersOnly {
  const MonthSummaryScreen({super.key, this.month});
  final ReportPeriod? month;
  @override
  State<MonthSummaryScreen> createState() => _MonthSummaryScreenState();
}

class _MonthSummaryScreenState extends State<MonthSummaryScreen> {
  final _now = DateTime.now();
  late ReportPeriod _month = widget.month ?? ReportPeriod.thisMonth(_now);
  late Future<ReportData> _data = _load();

  Future<ReportData> _load() => deps.reports.load(_month, full: false);

  void _go(int by) => setState(() {
        _month = ReportPeriod.month(_month.start.year, _month.start.month + by);
        _data = _load();
      });

  @override
  Widget build(BuildContext context) {
    final latest = _month == ReportPeriod.thisMonth(_now);
    return IosPage(
      title: 'ملخص الشهر',
      refreshable: true,
      onRefresh: () {
        final d = _load();
        setState(() => _data = d);
        return d;
      },
      children: [
        Row(children: [
          IconButton(
            key: const Key('month-prev'),
            tooltip: 'الشهر السابق',
            onPressed: () => _go(-1),
            icon: const Icon(Symbols.chevron_right_rounded, size: 32, color: C.green),
          ),
          Expanded(child: Text(monthText(_month.start), textAlign: TextAlign.center, style: tt(context).titleLarge)),
          IconButton(
            key: const Key('month-next'),
            tooltip: 'الشهر التالي',
            onPressed: latest ? null : () => _go(1),
            icon: Icon(Symbols.chevron_left_rounded, size: 32, color: latest ? C.line : C.green),
          ),
        ]),
        const SizedBox(height: 12),
        FutureBuilder<ReportData>(
          future: _data,
          builder: (context, snap) {
            if (snap.hasError) return errorView(() => setState(() => _data = _load()));
            if (!snap.hasData) return const SkeletonRows();
            final d = snap.data!;
            final s = Summary.of(d, today: _now);
            if (d.orders.isEmpty) {
              return MessageView(
                key: const Key('month-empty'),
                icon: Symbols.receipt_long_rounded,
                title: 'لا توجد طلبيات في ${monthText(_month.start)}',
                text: 'عندما تشتري أو تبيع من خلال فيد تك يظهر ملخصك هنا.',
              );
            }
            Widget figure(String label, int value, {Color color = C.ink, Key? key}) => Expanded(
                  child: Panel(
                    key: key,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(label, style: tt(context).bodySmall),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text('${fmt(value)} جنيه', style: tt(context).titleLarge?.copyWith(color: color)),
                      ),
                    ]),
                  ),
                );
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                figure('اشتريت (${count(s.bought.count, ordersN)})', s.bought.value, key: const Key('month-bought')),
                const SizedBox(width: 10),
                figure('بعت (${count(s.sold.count, ordersN)})', s.sold.value, key: const Key('month-sold')),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                figure('الصافي', s.net, color: s.net < 0 ? C.red : C.green, key: const Key('month-net')),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                figure('دفعت', s.paid, key: const Key('month-paid')),
                const SizedBox(width: 10),
                figure('متبقٍ عليك', s.owe, color: s.owe > 0 ? C.goldInk : C.ink, key: const Key('month-owe')),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                figure('حصّلت', s.received),
                const SizedBox(width: 10),
                figure('متبقٍ لك', s.owed, color: s.owed > 0 ? C.goldInk : C.ink, key: const Key('month-owed')),
              ]),
              const SizedBox(height: 16),
              const SectionTitle('كل يوم'),
              Panel(child: DayBars([for (final x in s.days) (x.day, x.sold.value, x.bought.value)])),
              const SizedBox(height: 16),
              ActionButton(
                key: const Key('month-export'),
                onPressed: () async {
                  final full = await deps.reports.load(_month).catchError((Object _) => d);
                  if (context.mounted) await saveExcel(context, full);
                },
                icon: Symbols.download_rounded,
                label: 'تحميل ملف إكسل',
              ),
            ]);
          },
        ),
      ],
    );
  }
}

// ── عملائي ومورديني ─────────────────────────────────────────────────────────

class PartiesScreen extends StatefulWidget with MembersOnly {
  const PartiesScreen({super.key});
  @override
  State<PartiesScreen> createState() => _PartiesScreenState();
}

class _PartiesScreenState extends State<PartiesScreen> {
  late Future<List<Party>> _parties = _load();
  var _q = <String>[];

  Future<List<Party>> _load() async => partiesOf(await deps.reports.allOrders());

  Future<void> _export(List<Party> list) async {
    final now = DateTime.now();
    await saveFile(reportFileName(Me.company, ReportPeriod.days(now, now), sheet: 'عملائي_ومورديني'),
        writeXlsx([partiesSheet(list)]), xlsxMime);
    if (mounted) showDone(context, 'ملف الإكسل جاهز');
  }

  String _balance(Party p) => [
        if (p.theyOwe > 0) 'لك ${fmt(p.theyOwe)}',
        if (p.iOwe > 0) 'عليك ${fmt(p.iOwe)}',
      ].join(' · ');

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Party>>(
        future: _parties,
        builder: (context, snap) {
          final all = snap.data ?? const <Party>[];
          final shown = [for (final p in all) if (matchesSearch(p.company, _q)) p];
          return IosPage(
            title: 'عملائي ومورديني',
            refreshable: true,
            onRefresh: () {
              final p = _load();
              setState(() => _parties = p);
              return p;
            },
            trailing: all.isEmpty
                ? null
                : LabeledIcon(icon: Symbols.download_rounded, label: 'إكسل', onTap: () => _export(shown)),
            children: [
              CupertinoSearchTextField(
                key: const Key('parties-search'),
                placeholder: 'ابحث باسم الشركة',
                style: tt(context).bodyLarge,
                placeholderStyle: tt(context).bodyLarge?.copyWith(color: C.muted),
                padding: const EdgeInsetsDirectional.fromSTEB(8, 14, 8, 14),
                itemSize: 24,
                onChanged: (t) => setState(() => _q = searchTokens(t)),
              ),
              const SizedBox(height: 14),
              if (snap.hasError)
                errorView(() => setState(() => _parties = _load()))
              else if (!snap.hasData)
                const SkeletonRows()
              else if (all.isEmpty)
                const MessageView(
                  icon: Symbols.groups_rounded,
                  title: 'لا يوجد عملاء أو موردون بعد',
                  text: 'كل شركة تشتري منها أو تبيع لها تظهر هنا بعد أول طلبية.',
                )
              else if (shown.isEmpty)
                const MessageView(icon: Symbols.search_off_rounded, title: 'لا توجد شركة بهذا الاسم')
              else
                Section(
                  footer: 'المبالغ بالجنيه من طلبياتك غير الملغاة، والمتبقي من سجل الدفع الخاص بك',
                  inset: 66,
                  children: [
                    for (final (i, p) in shown.indexed)
                      EnterAnimation(
                        key: ValueKey(p.uid),
                        index: i,
                        child: IosTile(
                          key: ValueKey('party-${p.uid}'),
                          icon: Symbols.storefront_rounded,
                          title: p.company.isEmpty ? 'شركة' : p.company,
                          subtitle: [
                            if (p.boughtFrom > 0) 'اشتريت منه ${fmt(p.boughtFrom)}',
                            if (p.soldTo > 0) 'بعت له ${fmt(p.soldTo)}',
                            if (p.last != null) 'آخر طلبية ${dateText(p.last!)}',
                          ].join(' · '),
                          value: _balance(p).isEmpty ? null : _balance(p),
                          onTap: () => open(context, ProfileScreen(uid: p.uid)),
                        ),
                      ),
                  ],
                ),
            ],
          );
        },
      );
}

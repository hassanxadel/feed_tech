// "تصدير إكسل" on the dashboard's lists: choose a period, get an .xlsx made by the same writer as the app's own
// reports (lib/core/utils/spreadsheet.dart): right to left, a frozen bold header, filters, real numbers and dates.

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/core/data/save_file.dart';
import 'package:feedtech/core/utils/spreadsheet.dart';
import 'package:feedtech/features/reports/domain/report.dart';

/// "كل الفترات": wide enough for any record of the marketplace.
final allTime = ReportPeriod(DateTime(2020), DateTime(2100));

/// The file name: feedtech-accounts-2026-11.xlsx, or feedtech-accounts-all.xlsx.
String exportName(String what, ReportPeriod p) => 'feedtech-$what-${p == allTime ? 'all' : p.key}.xlsx';

/// Asks which period to export; null when the dialog is closed.
Future<ReportPeriod?> pickExportPeriod(BuildContext context, {DateTime? now}) async {
  final n = now ?? DateTime.now();
  final choice = await showDialog<int>(
    context: context,
    builder: (c) => SimpleDialog(
      title: const Text('تصدير إكسل: أي فترة؟'),
      children: [
        for (final (i, label, icon) in [
          (0, 'هذا الشهر', Symbols.today_rounded),
          (1, 'الشهر الماضي', Symbols.history_rounded),
          (2, 'آخر 3 أشهر', Symbols.date_range_rounded),
          (3, 'كل الفترات', Symbols.all_inclusive_rounded),
          (4, 'فترة محددة…', Symbols.edit_calendar_rounded),
        ])
          SimpleDialogOption(
            key: ValueKey('export-period-$i'),
            onPressed: () => Navigator.pop(c, i),
            child: Row(children: [Icon(icon, size: 20), const SizedBox(width: 12), Text(label)]),
          ),
      ],
    ),
  );
  switch (choice) {
    case 0:
      return ReportPeriod.thisMonth(n);
    case 1:
      return ReportPeriod.lastMonth(n);
    case 2:
      return ReportPeriod(DateTime(n.year, n.month - 2), DateTime(n.year, n.month + 1));
    case 3:
      return allTime;
    case 4:
      if (!context.mounted) return null;
      final r = await showDateRangePicker(
          context: context, firstDate: DateTime(2024), lastDate: DateTime(n.year, n.month, n.day), helpText: 'فترة التصدير');
      return r == null ? null : ReportPeriod.days(r.start, r.end);
  }
  return null;
}

/// Asks the period, then downloads the sheet [build] makes for it.
Future<void> exportXlsx(BuildContext context, String what, XSheet Function(ReportPeriod p) build) async {
  final p = await pickExportPeriod(context);
  if (p == null) return;
  final sheet = build(p);
  await saveFile(exportName(what, p), writeXlsx([sheet]), xlsxMime);
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(sheet.rows.isEmpty
            ? 'لا توجد بيانات في ${p == allTime ? 'هذه القائمة' : p.label}: نزل الملف بالعناوين فقط'
            : 'نزل ملف الإكسل: ${sheet.rows.length} صف')));
  }
}

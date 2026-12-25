// "استيراد إعلانات من إكسل": download the template, pick the filled file, see every row's problems, then publish
// the valid ads in one batch.

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/constants/app_constants.dart';
import 'package:feedtech/core/data/save_file.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/formatters.dart';
import 'package:feedtech/core/utils/spreadsheet.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/market/domain/ad_import.dart';
import 'package:feedtech/features/market/domain/use_cases.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/activation.dart';

const importTemplateName = 'FeedTech_قالب_الإعلانات.xlsx';

class ImportAdsScreen extends StatefulWidget with MembersOnly {
  const ImportAdsScreen({super.key, this.pick});

  /// Picks the file's bytes; tests pass their own instead of the system file picker.
  final Future<List<int>?> Function()? pick;
  @override
  State<ImportAdsScreen> createState() => _ImportAdsScreenState();
}

class _ImportAdsScreenState extends State<ImportAdsScreen> {
  List<ImportRow>? _rows;
  String? _file;

  Future<List<int>?> _pickFile() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: const ['xlsx'], withData: true);
    _file = r?.files.single.name;
    return r?.files.single.bytes;
  }

  Future<void> _template() async {
    await saveFile(importTemplateName, writeXlsx(importTemplate()), xlsxMime);
    if (mounted) showDone(context, 'القالب جاهز: املأه ثم اختره هنا');
  }

  Future<void> _choose() async {
    final bytes = await (widget.pick ?? _pickFile)();
    if (bytes == null || !mounted) return;
    final List<List<Object?>> sheet;
    try {
      sheet = readXlsx(Uint8List.fromList(bytes), sheet: 'الإعلانات');
    } on FormatException {
      showProblem(context, 'تعذّرت قراءة الملف. احفظه بصيغة Excel ‏(.xlsx) ثم اختره مرة أخرى');
      return;
    }
    final problem = importFileProblem(sheet);
    if (problem != null) {
      setState(() => _rows = null);
      showProblem(context, problem);
      return;
    }
    setState(() => _rows = parseAdRows(sheet, area: Me.area, gov: Me.gov));
  }

  Future<void> _publish(List<ImportRow> ok) async {
    final yes = await confirm(context, 'نشر ${count(ok.length, adsN)} في السوق؟ تظهر 24 ساعة مثل أي إعلان.', yes: 'انشر');
    if (!yes || !mounted) return;
    final done = await attempt(context, () => PublishAds(deps.ads)([for (final r in ok) r.input!]));
    if (done && mounted) {
      showDone(context, 'تم نشر ${count(ok.length, adsN)}');
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final ok = [for (final r in rows ?? const <ImportRow>[]) if (r.ok) r];
    final bad = (rows?.length ?? 0) - ok.length;
    return IosPage(
      title: 'استيراد إعلانات',
      bottomBar: ok.isEmpty
          ? null
          : BottomActions(children: [
              ActionButton(
                key: const Key('import-publish'),
                onPressed: () => _publish(ok),
                icon: Symbols.campaign_rounded,
                label: bad == 0 ? 'انشر ${count(ok.length, adsN)}' : 'انشر الصالح فقط (${fmt(ok.length)})',
              ),
            ]),
      children: [
        Section(
          header: 'خطوتان',
          footer: 'مكان البضاعة من حسابك: ${[Me.area, Me.gov].where((s) => s.isNotEmpty).join('، ')}. الحد $maxImportRows إعلان في الملف.',
          inset: 66,
          children: [
            IosTile(
              key: const Key('import-template'),
              icon: Symbols.download_rounded,
              title: '١. حمّل القالب واملأه',
              subtitle: 'كل إعلان في صف، بأسماء المنتجات كما في فيد تك',
              onTap: _template,
            ),
            IosTile(
              key: const Key('import-pick'),
              icon: Symbols.upload_file_rounded,
              title: '٢. اختر الملف بعد ملئه',
              subtitle: _file ?? 'نراجع كل صف قبل النشر',
              onTap: _choose,
            ),
          ],
        ),
        if (rows != null) ...[
          Panel(
            key: const Key('import-result'),
            color: bad == 0 ? C.greenBg : C.goldBg,
            child: Text(
              bad == 0
                  ? 'كل الصفوف سليمة: ${count(ok.length, adsN)} جاهزة للنشر'
                  : '${count(ok.length, adsN)} سليمة، و${fmt(bad)} ${bad == 1 ? 'صف فيه' : 'صفوف فيها'} أخطاء. صحّحها في الملف واختره مرة أخرى، أو انشر السليم فقط.',
              style: tt(context).bodyMedium,
            ),
          ),
          const SizedBox(height: 16),
          Section(
            header: 'الصفوف',
            inset: 66,
            children: [
              for (final r in rows)
                IosTile(
                  key: ValueKey('import-row-${r.row}'),
                  icon: r.ok ? Symbols.check_circle_rounded : Symbols.error_rounded,
                  iconColor: r.ok ? C.green : C.red,
                  title: 'صف ${r.row}: ${r.ok ? Catalog.nameOf(r.input!.materialId) : 'لم يُنشر'}',
                  subtitle: r.ok
                      ? '${fmt(r.input!.qty)} طن · ${packagingLabel(r.input!.packaging)} · ${importPrice(r.input!)}'
                      : r.problems.join('\n'),
                  chevron: false,
                ),
            ],
          ),
        ],
      ],
    );
  }
}

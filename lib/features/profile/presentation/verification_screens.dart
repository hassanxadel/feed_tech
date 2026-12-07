// Verification in the app: sending the commercial register and tax card, and seeing the review status.
// FeedTech staff review them in the admin dashboard (lib/admin), never in this app.

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/validators.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/core/widgets/photos.dart';
import 'package:feedtech/features/profile/domain/business.dart';

/// A paper from the camera, the photos, or a PDF file.
Future<PaperFile?> pickPaper(BuildContext context, String label) async {
  final source = await actionSheet<String>(context, title: label, actions: const [
    ('camera', 'التقط صورة بالكاميرا', Symbols.photo_camera_rounded),
    ('gallery', 'اختر من الصور', Symbols.photo_library_rounded),
    ('pdf', 'اختر ملف PDF', Symbols.picture_as_pdf_rounded),
  ]);
  if (source == null || !context.mounted) return null;
  if (source != 'pdf') {
    // Sharp enough to read the numbers.
    final b = await takePhoto(context, source == 'camera' ? ImageSource.camera : ImageSource.gallery, maxSide: 1600);
    return b == null ? null : PaperFile(b, 'image/jpeg');
  }
  FilePickerResult? r;
  try {
    r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf'], withData: true);
  } catch (_) {
    if (context.mounted) showProblem(context, 'لا يمكن فتح الملفات. اسمح للتطبيق بذلك من إعدادات الهاتف.');
    return null;
  }
  final f = r?.files.singleOrNull;
  if (f?.bytes == null || !context.mounted) return null;
  final problem = Validate.file(bytes: f!.bytes!.length, type: 'application/pdf');
  if (problem != null) {
    showProblem(context, '$problem. صوّر المستند بالكاميرا بدلاً منه.');
    return null;
  }
  return PaperFile(f.bytes!, 'application/pdf', f.name);
}

/// The two papers, each one big tap target. Used at sign-up and from the profile.
class PapersPicker extends StatelessWidget {
  const PapersPicker({super.key, required this.files, required this.onPick});
  final Map<String, PaperFile> files;
  final void Function(String key, PaperFile file) onPick;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Panel(
          color: C.goldBg,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Symbols.verified_rounded, color: C.goldInk, size: 32, fill: 1),
            const SizedBox(width: 10),
            Expanded(
              child: Text('يحصل الحساب الموثّق على علامة "موثّق" بجانب اسمه، فتثق به المصانع والتجار أكثر.',
                  style: tt(context).bodyMedium),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        for (final e in papers.entries) ...[
          _PaperSlot(
            key: ValueKey('paper-${e.key}'),
            label: e.value,
            file: files[e.key],
            onTap: () async {
              final f = await pickPaper(context, e.value);
              if (f != null) onPick(e.key, f);
            },
          ),
          const SizedBox(height: 12),
        ],
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Symbols.lock_rounded, color: C.muted),
          const SizedBox(width: 8),
          Expanded(
              child: Text('صورة أو ملف PDF. تصل المستندات إلى فريق فيد تك فقط للمراجعة، ولا يراها أحد غيره.',
                  style: tt(context).bodySmall?.copyWith(color: C.muted))),
        ]),
      ]);
}

class _PaperSlot extends StatelessWidget {
  const _PaperSlot({super.key, required this.label, required this.file, required this.onTap});
  final String label;
  final PaperFile? file;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final f = file;
    final done = f != null;
    return Semantics(
      button: true,
      label: done ? 'أضيف $label. اضغط لتغييره' : 'أضف $label',
      child: Material(
        color: done ? C.greenBg : C.group,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(R.card),
          side: done ? const BorderSide(color: C.green, width: 2) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          highlightColor: C.pressed,
          onTap: () {
            Haptic.tap();
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(R.field),
                child: SizedBox.square(
                  dimension: 84,
                  child: f == null
                      ? const ColoredBox(
                          color: Colors.white, child: Icon(Symbols.upload_file_rounded, size: 36, color: C.green))
                      : f.isPdf
                          ? const ColoredBox(
                              color: Colors.white, child: Icon(Symbols.picture_as_pdf_rounded, size: 40, color: C.red))
                          : Image.memory(f.bytes, fit: BoxFit.cover),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: tt(context).titleMedium),
                  Text(
                      f == null
                          ? 'اضغط لتصويره أو اختيار صورة أو ملف PDF'
                          : f.isPdf
                              ? 'ملف PDF أضيف. اضغط لتغييره'
                              : 'أضيفت الصورة. اضغط لتغييرها',
                      style: tt(context).bodySmall?.copyWith(color: done ? C.green : C.muted)),
                ]),
              ),
              Icon(done ? Symbols.check_circle_rounded : forwardIcon(context),
                  fill: done ? 1 : 0, color: done ? C.green : C.muted, size: done ? 30 : 24),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Which paper is still missing, or null when both are there.
String? missingPaper(Map<String, PaperFile> files) => [
      for (final e in papers.entries)
        if (!files.containsKey(e.key)) e.value
    ].firstOrNull;

/// Sending the papers after sign-up, or again after a rejection (from the profile).
class PapersScreen extends StatefulWidget {
  const PapersScreen({super.key});
  @override
  State<PapersScreen> createState() => _PapersScreenState();
}

class _PapersScreenState extends State<PapersScreen> {
  final _files = <String, PaperFile>{};
  double? _progress; // null while not sending

  String? _error;
  int _tick = 0;

  Future<void> _send() async {
    final missing = missingPaper(_files);
    setState(() {
      _error = missing == null ? null : 'أضف $missing';
      if (missing != null) _tick++;
    });
    if (missing != null) return Haptic.warn();
    if (!await Net.online()) {
      if (mounted) showProblem(context, 'لا يوجد اتصال بالإنترنت. اتصل بالإنترنت ثم حاول مرة أخرى.');
      return;
    }
    setState(() => _progress = 0);
    try {
      // No time limit here: a PDF can take a while on a weak connection, and the bar shows it moving.
      await deps.profiles.uploadPapers(_files, onProgress: (p) => mounted ? setState(() => _progress = p) : null);
      await deps.profiles.sendPapers();
    } catch (e, st) {
      reportError(e, st, reason: 'papers upload');
      if (mounted) {
        setState(() => _progress = null);
        showProblem(context, 'تعذّر رفع المستندات. تأكد من الإنترنت وحاول مرة أخرى.');
      }
      return;
    }
    if (!mounted) return;
    showDone(context, 'وصلتنا المستندات. سنراجعها ونبلغك بالنتيجة');
    closeScreen(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = _progress;
    return IosPage(
      title: 'وثّق حسابك',
      large: false,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      bottomBar: BottomActions(children: [
        if (p != null) ...[
          LinearProgressIndicator(
              value: p, minHeight: 8, borderRadius: BorderRadius.circular(4), color: C.green, backgroundColor: C.group),
          const SizedBox(height: 8),
        ],
        FilledButton(
          key: const Key('papers-send'),
          onPressed: p != null ? null : _send,
          child: Text(p != null ? 'جارٍ الرفع… ${(p * 100).round()}%' : 'أرسل للمراجعة'),
        ),
      ]),
      children: [
        PapersPicker(
            files: _files,
            onPick: (k, f) => setState(() {
                  _files[k] = f;
                  _error = null;
                })),
        FieldError(_error, tick: _tick),
      ],
    );
  }
}

/// On your own profile: لم يتم الرفع / قيد المراجعة / تم التوثيق ✓ / مرفوض (with the reason and a re-upload button).
class VerificationCard extends StatefulWidget {
  const VerificationCard({super.key, required this.user});
  final Business user;
  @override
  State<VerificationCard> createState() => _VerificationCardState();
}

class _VerificationCardState extends State<VerificationCard> {
  // The status and the refusal reason are private (moderation/{uid}); the badge is on the public profile.
  final _review = deps.profiles.watchReview();

  @override
  Widget build(BuildContext context) => StreamBuilder<Review?>(
        stream: _review,
        builder: (context, s) {
          // Until it loads, a verified business already knows its status; others wait a moment.
          if (s.connectionState == ConnectionState.waiting && !widget.user.verified) return const SizedBox.shrink();
          return _card(context, s.data);
        },
      );

  Widget _card(BuildContext context, Review? review) {
    final status = papersStatus(widget.user, review);
    final reason = review?.papersReason ?? '';
    final (icon, label, color, bg, text, action) = switch (status) {
      PapersStatus.verified => (
          Symbols.verified_rounded,
          'تم التوثيق ✓',
          C.green,
          C.greenBg,
          'راجعنا السجل التجاري والبطاقة الضريبية. علامة "موثّق" تظهر بجانب اسمك وعلى إعلاناتك وعروضك.',
          null,
        ),
      _ when !FeatureFlags.papers => (
          Symbols.schedule_rounded,
          'قريباً',
          C.goldInk,
          C.goldBg,
          'قريباً ترفع السجل التجاري والبطاقة الضريبية من هنا، وتظهر علامة "موثّق" بجانب اسمك بعد مراجعتهما.',
          null,
        ),
      PapersStatus.review => (
          Symbols.hourglass_top_rounded,
          'قيد المراجعة',
          C.goldInk,
          C.goldBg,
          'وصلتنا المستندات ويراجعها فريق فيد تك. سيصلك تنبيه بالنتيجة.',
          null,
        ),
      PapersStatus.rejected => (
          Symbols.error_rounded,
          'مرفوض',
          C.red,
          C.redBg,
          'لم نتمكن من توثيق حسابك. صحّح ما في السبب ثم أعد رفع المستندات.',
          'أعد رفع المستندات',
        ),
      PapersStatus.none => (
          Symbols.upload_file_rounded,
          'لم يتم الرفع',
          C.goldInk,
          C.goldBg,
          'ارفع السجل التجاري والبطاقة الضريبية واحصل على علامة "موثّق". تثق المصانع والتجار أكثر بالحسابات الموثّقة.',
          'ارفع المستندات',
        ),
    };
    return Panel(
      color: bg,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(icon, color: color, size: 32, fill: 1),
          const SizedBox(width: 10),
          Expanded(child: Text('توثيق الحساب', style: tt(context).titleMedium)),
          Pill(label, color: color, bg: Colors.white),
        ]),
        const SizedBox(height: 8),
        Text(text, style: tt(context).bodyMedium),
        if (status == PapersStatus.rejected && reason.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(R.field)),
            child: Text('السبب: $reason',
                style: tt(context).bodyMedium?.copyWith(color: C.red, fontWeight: FontWeight.w600)),
          ),
        ],
        if (action != null) ...[
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('profile-verify'),
            onPressed: () => open(context, const PapersScreen()),
            icon: const Icon(Symbols.upload_file_rounded),
            label: Text(action),
          ),
        ],
      ]),
    );
  }
}

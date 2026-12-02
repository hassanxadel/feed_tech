import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/presentation/screens/deals/deals_screens.dart';
import 'package:feedtech/presentation/screens/home/home_screens.dart';
import 'package:feedtech/presentation/widgets/feedback.dart';
import 'package:feedtech/presentation/widgets/info_widgets.dart';
import 'package:feedtech/presentation/widgets/ios.dart';
import 'package:feedtech/presentation/widgets/photos.dart';
import 'package:feedtech/services/firebase_service.dart';
import 'package:feedtech/services/verification_service.dart';
import 'package:feedtech/shared/constants/app_constants.dart';
import 'package:feedtech/shared/constants/app_theme.dart';
import 'package:feedtech/shared/constants/egypt_places.dart';

/// The two paper photos, each one big tap target. Used at sign-up and from the profile.
class PapersPicker extends StatelessWidget {
  const PapersPicker({super.key, required this.photos, required this.onPick});
  final Map<String, Uint8List> photos;
  final void Function(String key, Uint8List bytes) onPick;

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
            label: e.value,
            bytes: photos[e.key],
            onTap: () async {
              final b = await pickPhoto(context, maxSide: 1400); // sharp enough to read the numbers
              if (b != null) onPick(e.key, b);
            },
          ),
          const SizedBox(height: 12),
        ],
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Symbols.lock_rounded, color: C.muted),
          const SizedBox(width: 8),
          Expanded(
              child: Text('تصل الصور إلى فريق فيد تك فقط للمراجعة، ولا يراها أحد غيره.',
                  style: tt(context).bodySmall?.copyWith(color: C.muted))),
        ]),
      ]);
}

class _PaperSlot extends StatelessWidget {
  const _PaperSlot({required this.label, required this.bytes, required this.onTap});
  final String label;
  final Uint8List? bytes;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final done = bytes != null;
    return Semantics(
      button: true,
      label: done ? 'أضيفت صورة $label. اضغط لتغييرها' : 'صوّر $label',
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
                  child: done
                      ? Image.memory(bytes!, fit: BoxFit.cover)
                      : const ColoredBox(color: Colors.white, child: Icon(Symbols.add_a_photo_rounded, size: 36, color: C.green)),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: tt(context).titleMedium),
                  Text(done ? 'أضيفت. اضغط لتغييرها' : 'اضغط لتصويرها أو اختيارها من الصور',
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
String? missingPaper(Map<String, Uint8List> photos) =>
    [for (final e in papers.entries) if (!photos.containsKey(e.key)) e.value].firstOrNull;

/// Sending the papers after sign-up (from the profile).
class PapersScreen extends StatefulWidget {
  const PapersScreen({super.key});
  @override
  State<PapersScreen> createState() => _PapersScreenState();
}

class _PapersScreenState extends State<PapersScreen> {
  final _photos = <String, Uint8List>{};
  bool _busy = false;

  Future<void> _send() async {
    final missing = missingPaper(_photos);
    if (missing != null) return showProblem(context, 'أضف صورة $missing');
    setState(() => _busy = true);
    final ok = await attempt(context, () => addPapers(db.batch(), _photos).commit());
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    showDone(context, 'وصلتنا الأوراق. سنراجعها ونبلغك');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => IosPage(
        title: 'وثّق حسابك',
        large: false,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        bottomBar: BottomActions(children: [
          FilledButton(
            onPressed: _busy ? null : _send,
            child: _busy ? const LoadingDots() : const Text('أرسل للمراجعة'),
          ),
        ]),
        children: [PapersPicker(photos: _photos, onPick: (k, b) => setState(() => _photos[k] = b))],
      );
}

/// On your own profile: verified, under review, or an invitation to send the papers.
class VerificationCard extends StatelessWidget {
  const VerificationCard({super.key, required this.user});
  final Json user;
  @override
  Widget build(BuildContext context) {
    final (icon, title, text, action) = user['verified'] == true
        ? (Symbols.verified_rounded, 'حسابك موثّق', 'راجعنا البطاقة الضريبية والسجل التجاري. علامة "موثّق" تظهر بجانب اسمك.', null)
        : user['papers'] == 'sent'
            ? (Symbols.hourglass_top_rounded, 'أوراقك قيد المراجعة', 'سيصلك تنبيه عند انتهاء المراجعة.', null)
            : (
                Symbols.verified_rounded,
                'وثّق حسابك',
                user['papers'] == 'rejected'
                    ? 'الصور السابقة لم تكن واضحة. صوّر البطاقة الضريبية والسجل التجاري مرة أخرى في إضاءة جيدة.'
                    : 'أرسل صورة البطاقة الضريبية والسجل التجاري واحصل على علامة "موثّق". تثق المصانع والتجار أكثر بالحسابات الموثّقة.',
                'أرسل الأوراق',
              );
    return Panel(
      color: C.goldBg,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: C.goldInk, size: 32, fill: 1),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: tt(context).titleMedium),
              Text(text, style: tt(context).bodyMedium),
            ]),
          ),
        ]),
        if (action != null) ...[
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => open(context, const PapersScreen()),
            icon: const Icon(Symbols.upload_file_rounded),
            label: Text(action),
          ),
        ],
      ]),
    );
  }
}

/// Admins only: businesses waiting for a decision on their papers.
class ReviewPapersScreen extends StatelessWidget {
  const ReviewPapersScreen({super.key});
  @override
  Widget build(BuildContext context) => IosPage(title: 'مراجعة أوراق التوثيق', large: false, refreshable: true, children: [
        Live(db.collection('users').where('papers', isEqualTo: 'sent'), builder: (context, users) {
          if (users.isEmpty) {
            return const MessageView(icon: Symbols.task_alt_rounded, title: 'لا توجد أوراق بانتظار المراجعة');
          }
          return Column(children: [for (final u in users) _ReviewCard(uid: u.id, user: u.data())]);
        }),
      ]);
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.uid, required this.user});
  final String uid;
  final Json user;

  Future<void> _decide(BuildContext context, bool approve) async {
    final yes = await confirm(
        context,
        approve
            ? 'هل توثّق ${user['company']}؟ ستظهر علامة "موثّق" بجانب اسمهم للجميع.'
            : 'هل تعيد الأوراق إلى ${user['company']} ليرسلوها مرة أخرى؟',
        yes: approve ? 'نعم، وثّق' : 'نعم، أعدها',
        destructive: !approve);
    if (yes && context.mounted && await attempt(context, () => reviewPapers(uid, approve: approve)) && context.mounted) {
      showDone(context, approve ? 'تم توثيق الحساب' : 'أعدنا الأوراق وأبلغناهم');
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text((user['company'] ?? '') as String, style: tt(context).titleLarge),
            Text('${user['name'] ?? ''} · ${kinds[kindOf(user)]!.label} · ${placeLabel(user['area'] as String?, user['gov'] as String?)}',
                style: tt(context).bodySmall?.copyWith(color: C.muted)),
            const SizedBox(height: 10),
            for (final e in papers.entries) ...[
              Text(e.value, style: tt(context).titleSmall),
              const SizedBox(height: 6),
              FutureBuilder<Uint8List?>(
                future: loadPaper(uid, e.key),
                builder: (context, s) => ClipRRect(
                  borderRadius: BorderRadius.circular(R.field),
                  child: s.data == null
                      ? Container(
                          height: 120,
                          color: C.group,
                          alignment: Alignment.center,
                          child: Text(s.connectionState == ConnectionState.done ? 'لا توجد صورة' : 'جارٍ تحميل الصورة…',
                              style: tt(context).bodySmall),
                        )
                      : InteractiveViewer(maxScale: 5, child: Image.memory(s.data!, fit: BoxFit.contain)),
                ),
              ),
              const SizedBox(height: 12),
            ],
            FilledButton.icon(
                onPressed: () => _decide(context, true), icon: const Icon(Symbols.verified_rounded), label: const Text('وثّق الحساب')),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: C.red, backgroundColor: C.redBg),
              onPressed: () => _decide(context, false),
              icon: const Icon(Symbols.undo_rounded),
              label: const Text('الصور غير واضحة، أعدها'),
            ),
          ]),
        ),
      );
}

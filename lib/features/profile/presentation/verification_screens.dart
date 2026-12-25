// Verification in the app: the tax card and commercial register (photos, a front and if needed a back), their
// numbers, and the review status. FeedTech staff review them in the admin dashboard (lib/admin), never here.
// Each photo is framed by the business (crop, turn), then checked, shrunk and watermarked on the phone
// (paper_image.dart) before anything is sent.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/arabic.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/features/profile/data/paper_image.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/core/widgets/keyboard.dart';

const _numberLabels = {'taxCard': 'رقم التسجيل الضريبي', 'commercialRegister': 'رقم السجل التجاري'};
const _numberHelp = {'taxCard': '9 أرقام، مثل 123-456-789', 'commercialRegister': 'الرقم المكتوب على شهادة السجل التجاري'};

/// The papers being prepared: up to two pages each and the two numbers. Used at sign-up and from the profile.
class PapersDraft extends ChangeNotifier {
  final pages = <String, List<PaperPage?>>{for (final k in papers.keys) k: List.filled(maxPages, null)};
  final numbers = <String, TextEditingController>{for (final k in papers.keys) k: TextEditingController()};

  PapersDraft() {
    for (final c in numbers.values) {
      c.addListener(notifyListeners);
    }
  }

  bool get started => all.isNotEmpty || numbers.values.any((c) => c.text.trim().isNotEmpty);
  List<PaperPage> get all => [for (final l in pages.values) ...l.whereType<PaperPage>()];

  void put(String type, int page, PaperPage? p) {
    pages[type]![page - 1] = p;
    notifyListeners();
  }

  static String clean(String s) => westernDigits(s).trim();
  String _digits(String type) => clean(numbers[type]!.text).replaceAll(RegExp('[^0-9]'), '');

  /// Set by the first try to send: from then on each number box shows its own problem as it is typed.
  bool checked = false;

  /// What is wrong with this paper's number, in words, or null when it is fine.
  String? numberProblem(String type) {
    final label = _numberLabels[type]!;
    final text = clean(numbers[type]!.text);
    final digits = _digits(type);
    if (text.contains(RegExp(r'\p{L}', unicode: true))) return '$label أرقام فقط، والمكتوب فيه حروف';
    if (!RegExp(r'^[0-9 /-]*$').hasMatch(text)) return '$label أرقام فقط. افصل بينها بمسافة أو شرطة - إن أردت';
    if (digits.isEmpty) return 'اكتب $label، تجده على ${papers[type]}';
    if (type == 'commercialRegister' && digits == _digits('taxCard')) {
      return 'رقم السجل التجاري هو نفسه رقم التسجيل الضريبي. انقله من شهادة السجل التجاري';
    }
    if (type != 'taxCard' || digits.length == 9) return null;
    if (digits.length == 14) return 'رقم التسجيل الضريبي 9 أرقام، وهذا يشبه الرقم القومي (14 رقماً)';
    final n = digits.length;
    return n < 9
        ? 'رقم التسجيل الضريبي 9 أرقام مثل 123-456-789، والمكتوب $n فقط'
        : 'رقم التسجيل الضريبي 9 أرقام مثل 123-456-789، والمكتوب $n. هل كتبت رقم الملف بدلاً منه؟';
  }

  /// What is still missing, in words, or null when it can be sent.
  String? missing() {
    checked = true;
    for (final e in papers.entries) {
      if (pages[e.key]![0] == null) return 'أضف صورة ${e.value}';
      final problem = numberProblem(e.key);
      if (problem != null) return problem;
    }
    return null;
  }

  /// All pages and both numbers in one go (verification_store.dart).
  Future<void> submit() =>
      deps.profiles.submitPapers(clean(numbers['taxCard']!.text), clean(numbers['commercialRegister']!.text), all);

  @override
  void dispose() {
    for (final c in numbers.values) {
      c.dispose();
    }
    super.dispose();
  }
}

/// Picks a photo, lets the business frame it, and prepares it. Null when cancelled or unusable (already said why).
Future<PaperPage?> addPaperPage(BuildContext context, String type, int page) async {
  final title = '${papers[type]} · ${page == 1 ? 'الوجه' : 'الظهر'}';
  final pick = await actionSheet<String>(context, title: title, actions: const [
    ('camera', 'التقط صورة بالكاميرا', Symbols.photo_camera_rounded),
    ('gallery', 'اختر من الصور', Symbols.photo_library_rounded),
  ]);
  if (pick == null || !context.mounted) return null;
  final source = pick == 'camera' ? ImageSource.camera : ImageSource.gallery;
  XFile? x;
  try {
    // Large enough to crop and still keep 1000 px; the phone does this resize fast, the rest is ours.
    x = await ImagePicker().pickImage(source: source, maxWidth: 3200, maxHeight: 3200, imageQuality: 95);
  } catch (_) {
    if (context.mounted) {
      showProblem(context,
          'لا يمكن فتح ${source == ImageSource.camera ? 'الكاميرا' : 'الصور'}. اسمح للتطبيق بذلك من إعدادات الهاتف.');
    }
    return null;
  }
  if (x == null || !context.mounted) return null;
  final bytes = await x.readAsBytes();
  if (!context.mounted) return null;
  final frame = await Navigator.of(context)
      .push<PaperFrame>(MaterialPageRoute(builder: (_) => PaperFrameScreen(bytes: bytes, title: title)));
  if (frame == null || !context.mounted) return null;
  final done = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('جارٍ تجهيز الصورة…'),
            ]),
          ),
        ),
      ),
    ),
  );
  try {
    final p = await preparePaper(bytes, frame);
    done.pop();
    return PaperPage(type, page, p.jpeg, width: p.width, height: p.height);
  } on PaperException catch (e) {
    done.pop();
    if (context.mounted) showProblem(context, e.problem.message);
  } catch (e, st) {
    done.pop();
    reportError(e, st, reason: 'paper prepare');
    if (context.mounted) showProblem(context, PaperProblem.unreadable.message);
  }
  return null;
}

/// Framing a photo of a paper: drag the four corners around it, turn it upright.
class PaperFrameScreen extends StatefulWidget {
  const PaperFrameScreen({super.key, required this.bytes, required this.title});
  final Uint8List bytes;
  final String title;
  @override
  State<PaperFrameScreen> createState() => _PaperFrameScreenState();
}

class _PaperFrameScreenState extends State<PaperFrameScreen> {
  static const _all = Rect.fromLTRB(0, 0, 1, 1);
  int _turns = 0;
  Rect _crop = _all; // fractions of the turned photo
  Size? _size;

  @override
  void initState() {
    super.initState();
    ui.instantiateImageCodec(widget.bytes).then((c) => c.getNextFrame()).then(
        (f) => mounted ? setState(() => _size = Size(f.image.width.toDouble(), f.image.height.toDouble())) : null,
        onError: (Object _) => mounted ? setState(() => _size = Size.zero) : null);
  }

  void _turn(int by) => setState(() {
        _turns = (_turns + by) % 4;
        _crop = _all;
      });

  /// Moves corner [i] (0 top-left, 1 top-right, 2 bottom-right, 3 bottom-left) by [d] on a [box]-sized view.
  void _drag(int i, Offset d, Size box) {
    const min = 0.15;
    final dx = d.dx / box.width, dy = d.dy / box.height;
    var r = _crop;
    double clampTo(double v, double lo, double hi) => v.clamp(lo, hi).toDouble();
    if (i == 0 || i == 3) r = Rect.fromLTRB(clampTo(r.left + dx, 0, r.right - min), r.top, r.right, r.bottom);
    if (i == 1 || i == 2) r = Rect.fromLTRB(r.left, r.top, clampTo(r.right + dx, r.left + min, 1), r.bottom);
    if (i == 0 || i == 1) r = Rect.fromLTRB(r.left, clampTo(r.top + dy, 0, r.bottom - min), r.right, r.bottom);
    if (i == 2 || i == 3) r = Rect.fromLTRB(r.left, r.top, r.right, clampTo(r.bottom + dy, r.top + min, 1));
    setState(() => _crop = r);
  }

  @override
  Widget build(BuildContext context) => IosPage(
        title: widget.title,
        large: false,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        bottomBar: BottomActions(children: [
          FilledButton(
            key: const Key('paper-frame-done'),
            onPressed: _size == null || _size == Size.zero
                ? null
                : () => Navigator.of(context).pop(PaperFrame(
                    turns: _turns, left: _crop.left, top: _crop.top, right: _crop.right, bottom: _crop.bottom)),
            child: const Text('استخدم الصورة'),
          ),
        ]),
        children: [
          Row(children: [
            Expanded(
              child: Text('اسحب الزوايا حول المستند فقط، وأدِر الصورة حتى تُقرأ الكتابة مستقيمة.',
                  style: tt(context).bodyMedium?.copyWith(color: C.muted)),
            ),
            IconButton.outlined(
              key: const Key('paper-turn-right'),
              tooltip: 'أدِر يميناً',
              onPressed: () => _turn(1),
              icon: const Icon(Symbols.rotate_right_rounded),
            ),
            const SizedBox(width: 8),
            IconButton.outlined(
              key: const Key('paper-turn-left'),
              tooltip: 'أدِر يساراً',
              onPressed: () => _turn(3),
              icon: const Icon(Symbols.rotate_left_rounded),
            ),
          ]),
          const SizedBox(height: 12),
          if (_size == null)
            const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
          else if (_size == Size.zero)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Column(children: [
                const Icon(Symbols.broken_image_rounded, size: 48, color: C.muted),
                const SizedBox(height: 8),
                Text(PaperProblem.unreadable.message, textAlign: TextAlign.center, style: tt(context).bodyMedium),
              ]),
            )
          else
            LayoutBuilder(builder: (context, c) {
              final turned = _turns.isOdd ? Size(_size!.height, _size!.width) : _size!;
              // Under half the screen, so all four corners stay in reach without scrolling.
              final most = math.min(520.0, MediaQuery.sizeOf(context).height * 0.45);
              const r = 22.0; // a handle's reach around its corner: a Stack only takes touches inside itself
              final h = math.min(most, (c.maxWidth - 2 * r) / turned.aspectRatio), w = h * turned.aspectRatio;
              final corners = [_crop.topLeft, _crop.topRight, _crop.bottomRight, _crop.bottomLeft];
              return Center(
                child: SizedBox(
                  width: w + 2 * r,
                  height: h + 2 * r,
                  child: Directionality(
                    textDirection: TextDirection.ltr, // corners are where they are on the photo
                    child: Stack(children: [
                      Positioned(
                          left: r,
                          top: r,
                          width: w,
                          height: h,
                          child: RotatedBox(quarterTurns: _turns, child: Image.memory(widget.bytes, fit: BoxFit.fill))),
                      Positioned(
                          left: r,
                          top: r,
                          width: w,
                          height: h,
                          child: IgnorePointer(child: CustomPaint(painter: _Shade(_crop)))),
                      for (final (i, p) in corners.indexed)
                        Positioned(
                          left: p.dx * w,
                          top: p.dy * h,
                          // Claims the touch at once: the page scrolls, and a pan would lose a mostly-up-or-down
                          // drag to it (a scroll needs 18 px of movement to win, a pan 36).
                          child: RawGestureDetector(
                            gestures: {
                              EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                                  EagerGestureRecognizer.new, (_) {}),
                            },
                            child: Listener(
                              key: Key('paper-corner-$i'),
                              behavior: HitTestBehavior.opaque,
                              onPointerMove: (e) => _drag(i, e.delta, Size(w, h)),
                              child: const SizedBox.square(
                                dimension: 2 * r,
                                child: Center(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                        color: Colors.white,
                                        shape: BoxShape.circle,
                                        border: Border.fromBorderSide(BorderSide(color: C.green, width: 3))),
                                    child: SizedBox.square(dimension: 22),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ]),
                  ),
                ),
              );
            }),
        ],
      );
}

/// Dims what is outside the crop and outlines it.
class _Shade extends CustomPainter {
  _Shade(this.crop);
  final Rect crop;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTRB(
        crop.left * size.width, crop.top * size.height, crop.right * size.width, crop.bottom * size.height);
    canvas
      ..drawPath(Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), Path()..addRect(r)),
          Paint()..color = const Color(0x8C000000))
      ..drawRect(
          r,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_Shade old) => old.crop != crop;
}

/// The two papers, each with a front, an optional back and its number. Used at sign-up and from the profile.
class PapersForm extends StatelessWidget {
  const PapersForm({super.key, required this.draft});
  final PapersDraft draft;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: draft,
        builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Panel(
            color: C.goldBg,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const Icon(Symbols.verified_rounded, color: C.goldInk, size: 32, fill: 1),
                const SizedBox(width: 10),
                Expanded(child: Text('لماذا توثّق نشاطك؟', style: tt(context).titleMedium)),
              ]),
              const SizedBox(height: 8),
              for (final t in const [
                'علامة "موثّق" بجانب اسمك في السوق والعروض والطلبات.',
                'ثقة أكبر من المصانع والتجار والموردين.',
                'عند تساوي السعر يظهر إعلانك قبل الإعلانات غير الموثّقة.',
              ])
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Symbols.check_rounded, color: C.green, size: 20),
                    const SizedBox(width: 6),
                    Expanded(child: Text(t, style: tt(context).bodyMedium)),
                  ]),
                ),
            ]),
          ),
          const SizedBox(height: 16),
          for (final e in papers.entries) ...[
            Text(e.value, style: tt(context).titleMedium),
            const SizedBox(height: 8),
            Row(children: [
              for (var page = 1; page <= maxPages; page++) ...[
                if (page > 1) const SizedBox(width: 10),
                Expanded(
                  child: _PageSlot(
                    key: ValueKey('paper-${e.key}-$page'),
                    label: page == 1 ? 'الوجه' : 'الظهر (إن وُجد)',
                    page: draft.pages[e.key]![page - 1],
                    onTap: () async {
                      final p = await addPaperPage(context, e.key, page);
                      if (p != null) draft.put(e.key, page, p);
                    },
                    onRemove: page == 1 ? null : () => draft.put(e.key, page, null),
                  ),
                ),
              ],
            ]),
            const SizedBox(height: 10),
            TextField(
              key: ValueKey('paper-number-${e.key}'),
              controller: draft.numbers[e.key],
              keyboardType: TextInputType.number,
              textInputAction: e.key == papers.keys.last ? TextInputAction.done : TextInputAction.next,
              onEditingComplete: e.key == papers.keys.last ? null : nextField,
              textDirection: TextDirection.ltr,
              maxLength: 30,
              decoration: InputDecoration(
                labelText: _numberLabels[e.key],
                helperText: _numberHelp[e.key],
                errorText: draft.checked ? draft.numberProblem(e.key) : null, // on the box itself, not only by the button
                errorMaxLines: 2,
                counterText: '',
              ),
            ),
            const SizedBox(height: 20),
          ],
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Symbols.lock_rounded, color: C.muted),
            const SizedBox(width: 8),
            Expanded(
                child: Text(
                    'تصل الصور إلى إدارة فيد تك فقط للمراجعة، ولا يراها أحد غيرها. تُختم كل صورة بعبارة "$paperWatermark" حتى لا تُستخدم في مكان آخر.',
                    style: tt(context).bodySmall?.copyWith(color: C.muted))),
          ]),
        ]),
      );
}

class _PageSlot extends StatelessWidget {
  const _PageSlot({super.key, required this.label, required this.page, required this.onTap, this.onRemove});
  final String label;
  final PaperPage? page;
  final VoidCallback onTap;
  final VoidCallback? onRemove;
  @override
  Widget build(BuildContext context) {
    final p = page;
    return Semantics(
      button: true,
      label: p == null ? 'أضف $label' : 'أضيف $label. اضغط لتغييره',
      child: Material(
        color: p == null ? C.group : C.greenBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(R.card),
          side: p == null ? BorderSide.none : const BorderSide(color: C.green, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          highlightColor: C.pressed,
          onTap: () {
            Haptic.tap();
            onTap();
          },
          child: SizedBox(
            height: 132,
            child: Stack(fit: StackFit.expand, children: [
              if (p != null)
                Image.memory(p.bytes, fit: BoxFit.cover, gaplessPlayback: true)
              else
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Symbols.add_a_photo_rounded, color: C.green, size: 32),
                  const SizedBox(height: 6),
                  Text(label, style: tt(context).bodyMedium, textAlign: TextAlign.center),
                ]),
              if (p != null)
                PositionedDirectional(
                  start: 6,
                  bottom: 6,
                  child: Pill('${(p.bytes.length / 1024).round()} KB ✓', color: C.green, bg: Colors.white),
                ),
              if (p != null && onRemove != null)
                PositionedDirectional(
                  end: 0,
                  top: 0,
                  child: IconButton(
                    tooltip: 'احذف $label',
                    onPressed: onRemove,
                    icon: const Icon(Symbols.cancel_rounded, fill: 1, color: C.red),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Sending the papers after sign-up, or again after a refusal (from the profile).
class PapersScreen extends StatefulWidget {
  const PapersScreen({super.key});
  @override
  State<PapersScreen> createState() => _PapersScreenState();
}

class _PapersScreenState extends State<PapersScreen> {
  late final _draft = PapersDraft()..addListener(() => setState(() => _error = null)); // gone once fixed
  bool _sending = false, _failed = false;
  String? _error;
  int _tick = 0;

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final missing = _draft.missing();
    setState(() {
      _error = missing;
      if (missing != null) _tick++;
    });
    if (missing != null) return Haptic.warn();
    if (!await Net.online()) {
      if (mounted) showProblem(context, 'لا يوجد اتصال بالإنترنت. اتصل بالإنترنت ثم حاول مرة أخرى.');
      return;
    }
    setState(() => _sending = true);
    try {
      // No time limit: on a weak connection a few hundred KB take a while, and the bar shows it is moving.
      // Once started, Firestore keeps it on the phone and finishes it even after the app closes.
      await _draft.submit();
    } catch (e, st) {
      reportError(e, st, reason: 'papers submit');
      if (mounted) {
        setState(() {
          _sending = false;
          _failed = true;
        });
        showProblem(context, 'تعذّر إرسال المستندات. تأكد من الإنترنت ثم اضغط "أعد المحاولة".');
      }
      return;
    }
    if (!mounted) return;
    showDone(context, 'وصلتنا المستندات. سنراجعها ونبلغك بالنتيجة');
    closeScreen(context);
  }

  @override
  Widget build(BuildContext context) => IosPage(
        title: 'وثّق نشاطك',
        large: false,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        bottomBar: BottomActions(children: [
          if (_error != null) FieldError(_error, tick: _tick), // in sight, whatever is scrolled
          if (_sending) ...[
            LinearProgressIndicator(
                minHeight: 8, borderRadius: BorderRadius.circular(4), color: C.green, backgroundColor: C.group),
            const SizedBox(height: 8),
          ],
          FilledButton(
            key: const Key('papers-send'),
            onPressed: _sending ? null : _send,
            child: Text(_sending
                ? 'جارٍ إرسال ${_draft.all.length} صور…'
                : _failed
                    ? 'أعد المحاولة'
                    : 'أرسل للمراجعة'),
          ),
        ]),
        children: [
          PapersForm(draft: _draft),
        ],
      );
}

/// On your own profile: لم يتم الرفع / قيد المراجعة / تم التوثيق ✓ / مرفوض (with the reason and a re-upload button).
class VerificationCard extends StatefulWidget {
  const VerificationCard({super.key, required this.user});
  final Business user;
  @override
  State<VerificationCard> createState() => _VerificationCardState();
}

class _VerificationCardState extends State<VerificationCard> {
  // The status and the refusal reason are private (verification/{uid}); the badge is on the public profile.
  Stream<PaperReview?>? _review;
  int? _gen;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final gen = Refresh.of(context)?.gen;
    if (_review == null || gen != _gen) _review = deps.profiles.watchPapers(); // pulled: a new listener
    _gen = gen;
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<PaperReview?>(
        stream: _review,
        builder: (context, s) {
          // Until it loads, a verified business already knows its status; others wait a moment.
          if (s.connectionState == ConnectionState.waiting && !widget.user.verified) return const SizedBox.shrink();
          return _card(context, s.data);
        },
      );

  Widget _card(BuildContext context, PaperReview? review) {
    final status = papersStatus(widget.user, review);
    final reason = review?.reason ?? '';
    final (icon, label, color, bg, text, action) = switch (status) {
      PapersStatus.verified => (
          Symbols.verified_rounded,
          'تم التوثيق ✓',
          C.green,
          C.greenBg,
          'راجعنا البطاقة الضريبية والسجل التجاري. علامة "موثّق" تظهر بجانب اسمك وعلى إعلاناتك وعروضك.',
          null,
        ),
      _ when !FeatureFlags.papers => (
          Symbols.schedule_rounded,
          'قريباً',
          C.goldInk,
          C.goldBg,
          'قريباً ترفع البطاقة الضريبية والسجل التجاري من هنا، وتظهر علامة "موثّق" بجانب اسمك بعد مراجعتهما.',
          null,
        ),
      PapersStatus.review => (
          Symbols.hourglass_top_rounded,
          'قيد المراجعة',
          C.goldInk,
          C.goldBg,
          'وصلتنا المستندات ويراجعها فريق فيد تك. سيصلك تنبيه بالنتيجة.',
          'أعد رفع المستندات',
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
          'ارفع البطاقة الضريبية والسجل التجاري واحصل على علامة "موثّق". تثق المصانع والتجار أكثر بالحسابات الموثّقة.',
          'ارفع المستندات',
        ),
    };
    return Panel(
      key: Key('papers-status-${status.name}'),
      color: bg,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(icon, color: color, size: 32, fill: 1),
          const SizedBox(width: 10),
          Expanded(child: Text('توثيق النشاط', style: tt(context).titleMedium)),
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
          // While under review a re-send is possible but not the main thing to do.
          if (status == PapersStatus.review)
            OutlinedButton.icon(
              key: const Key('profile-verify'),
              onPressed: () => open(context, const PapersScreen()),
              icon: const Icon(Symbols.upload_file_rounded),
              label: Text(action),
            )
          else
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

// A business's papers (البطاقة الضريبية, السجل التجاري), large enough to read: every page side by side, each with
// zoom (buttons or pinch; drag to move), rotate and full screen. The pages are read only when a request is
// opened (one document per page, verification_store.dart), never in the lists, so the dashboard stays fast.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/admin/data.dart';
import 'package:feedtech/admin/ui.dart';
import 'package:feedtech/features/profile/data/verification_store.dart';
import 'package:feedtech/features/profile/domain/business.dart' show PaperPage;

String pageTitle(PaperPage p) => '${papers[p.type]} · ${p.page == 1 ? 'الوجه' : 'الظهر'}';

/// Every page of [uid]'s request. Give it a key that changes when the business sends new papers.
class PapersViewer extends StatefulWidget {
  const PapersViewer({super.key, required this.uid});
  final String uid;
  @override
  State<PapersViewer> createState() => _PapersViewerState();
}

class _PapersViewerState extends State<PapersViewer> {
  late Future<List<PaperPage>> _pages = VerificationFileStore.current.pages(widget.uid);

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _pages,
        builder: (context, s) {
          if (s.hasError) {
            debugPrint('papers of ${widget.uid}: ${s.error}');
            return Box(
              title: 'المستندات',
              child: ErrorBox(
                text: 'تعذّر فتح المستندات. تأكد من الاتصال ثم حاول مرة أخرى.',
                retry: () => setState(() => _pages = VerificationFileStore.current.pages(widget.uid)),
              ),
            );
          }
          if (s.connectionState != ConnectionState.done) {
            return const Box(title: 'المستندات', child: LoadingBox(text: 'جارٍ فتح المستندات…'));
          }
          final pages = s.data!;
          if (pages.isEmpty) {
            return const Box(title: 'المستندات', child: EmptyBox(icon: Symbols.draft_rounded, title: 'لم يتم رفع المستندات'));
          }
          return LayoutBuilder(builder: (context, box) {
            final perRow = box.maxWidth >= 900 ? 2 : 1;
            final w = (box.maxWidth - 16 * (perRow - 1)) / perRow;
            return Wrap(spacing: 16, runSpacing: 16, children: [
              for (final p in pages) SizedBox(width: w, child: DocViewer(key: ValueKey(p.id), page: p)),
            ]);
          });
        },
      );
}

/// One page: zoom, rotate, back to the start, and full screen.
class DocViewer extends StatefulWidget {
  const DocViewer({super.key, required this.page, this.height = 460, this.full = false});
  final PaperPage page;
  final double height;
  final bool full;
  @override
  State<DocViewer> createState() => _DocViewerState();
}

class _DocViewerState extends State<DocViewer> {
  final _zoom = TransformationController();
  final _view = GlobalKey();
  int _turns = 0;

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  /// Zooms around the middle of the view (an Arabic page starts on the right, so not from a corner),
  /// keeping the photo covering the view.
  void _scale(double by) {
    final box = _view.currentContext?.size ?? Size.zero, mid = box.center(Offset.zero);
    final s = (_zoom.value.getMaxScaleOnAxis() * by).clamp(1.0, 6.0);
    final t = mid - _zoom.toScene(mid) * s;
    setState(() => _zoom.value = Matrix4.identity()
      ..translate(t.dx.clamp(box.width * (1 - s), 0.0), t.dy.clamp(box.height * (1 - s), 0.0))
      ..scale(s));
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.page;
    final tools = Row(children: [
      Expanded(
        child: Text('${p.width}×${p.height} · ${(p.bytes.length / 1024).round()} KB',
            style: tt(context).bodySmall, overflow: TextOverflow.ellipsis),
      ),
      _tool(Symbols.zoom_out_rounded, 'تصغير', () => _scale(1 / 1.5)),
      _tool(Symbols.zoom_in_rounded, 'تكبير', () => _scale(1.5)),
      _tool(Symbols.rotate_left_rounded, 'تدوير', () => setState(() => _turns = (_turns + 3) % 4)),
      _tool(
          Symbols.fit_screen_rounded,
          'الحجم الأصلي',
          () => setState(() {
                _turns = 0;
                _zoom.value = Matrix4.identity();
              })),
      if (!widget.full)
        _tool(
          Symbols.fullscreen_rounded,
          'ملء الشاشة',
          () => showDialog<void>(
            context: context,
            builder: (context) => Dialog.fullscreen(
              child: Scaffold(
                appBar: AppBar(title: Text(pageTitle(p))),
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: LayoutBuilder(
                    builder: (context, box) => DocViewer(page: p, height: box.maxHeight - 70, full: true),
                  ),
                ),
              ),
            ),
          ),
        ),
    ]);
    final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      tools,
      const SizedBox(height: 10),
      ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Container(height: widget.height, color: C.group, child: _image(p)),
      ),
    ]);
    return widget.full ? body : Box(title: pageTitle(p), padding: const EdgeInsets.all(16), child: body);
  }

  Widget _tool(IconData icon, String tip, VoidCallback onTap) =>
      IconButton(tooltip: tip, onPressed: onTap, icon: Icon(icon));

  Widget _image(PaperPage p) => InteractiveViewer(
        key: _view,
        transformationController: _zoom,
        minScale: 1,
        maxScale: 6,
        // The mouse wheel scrolls the page as everywhere else; otherwise the photo would catch it and zoom.
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerSignal: (e) {
            if (e is! PointerScrollEvent) return;
            GestureBinding.instance.pointerSignalResolver.register(e,
                (e) => Scrollable.maybeOf(context)?.position.pointerScroll((e as PointerScrollEvent).scrollDelta.dy));
          },
          child: Center(
            child: RotatedBox(
              quarterTurns: _turns,
              child: Image.memory(p.bytes, key: Key('paper-${p.id}'), fit: BoxFit.contain, gaplessPlayback: true),
            ),
          ),
        ),
      );
}

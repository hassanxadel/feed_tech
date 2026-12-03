// Shows a business's paper (السجل التجاري or البطاقة الضريبية) large enough to read:
// photos with zoom (buttons or pinch; drag to move), rotate and "open full size"; PDFs in the browser's own viewer.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:web/web.dart' as web;

import 'package:feedtech/admin/data.dart';
import 'package:feedtech/admin/download.dart';
import 'package:feedtech/admin/ui.dart';

/// Give it a key that changes when the business sends new papers, so it fetches the new file.
class DocViewer extends StatefulWidget {
  const DocViewer({super.key, required this.uid, required this.paper, this.height = 560});
  final String uid, paper;
  final double height;
  @override
  State<DocViewer> createState() => _DocViewerState();
}

class _DocViewerState extends State<DocViewer> {
  late Future<({String url, String type, DateTime? at})?> _file = paperFile(widget.uid, widget.paper);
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
  Widget build(BuildContext context) => Box(
        title: papers[widget.paper],
        padding: const EdgeInsets.all(16),
        child: FutureBuilder(
          future: _file,
          builder: (context, s) {
            if (s.hasError) {
              debugPrint('paper ${widget.paper}: ${s.error}');
              return ErrorBox(
                text: 'تعذّر فتح المستند. تأكد من الاتصال، ومن تفعيل التخزين (Storage) في المشروع.',
                retry: () => setState(() => _file = paperFile(widget.uid, widget.paper)),
              );
            }
            if (s.connectionState != ConnectionState.done) return const LoadingBox(text: 'جارٍ فتح المستند…');
            final f = s.data;
            if (f == null) {
              return const EmptyBox(icon: Symbols.draft_rounded, title: 'لم يتم رفع هذا المستند');
            }
            final pdf = f.type == 'application/pdf';
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Tag.grey(pdf ? 'ملف PDF' : 'صورة', icon: pdf ? Symbols.picture_as_pdf_rounded : Symbols.image_rounded),
                const SizedBox(width: 8),
                Expanded(child: Text('رُفع ${dmyHm(f.at)}', style: tt(context).bodySmall)),
                if (!pdf) ...[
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
                ],
                TextButton.icon(
                  onPressed: () => openTab(f.url),
                  icon: const Icon(Symbols.open_in_new_rounded, size: 20),
                  label: const Text('فتح بالحجم الكامل'),
                ),
              ]),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  height: widget.height,
                  color: C.group,
                  child: pdf ? _pdf(f.url) : _image(f.url),
                ),
              ),
            ]);
          },
        ),
      );

  Widget _tool(IconData icon, String tip, VoidCallback onTap) =>
      IconButton(tooltip: tip, onPressed: onTap, icon: Icon(icon));

  Widget _image(String url) => InteractiveViewer(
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
              child: Image.network(
                url,
                fit: BoxFit.contain,
                loadingBuilder: (context, child, p) => p == null ? child : const LoadingBox(text: 'جارٍ تحميل الصورة…'),
                // On a bucket without the CORS setting (docs/ADMIN.md) the browser refuses the photo here,
                // but it still opens in its own tab.
                errorBuilder: (context, e, _) => const EmptyBox(
                  icon: Symbols.broken_image_rounded,
                  title: 'تعذّر عرض الصورة هنا',
                  text: 'اضغط "فتح بالحجم الكامل" لعرضها في نافذة جديدة.',
                ),
              ),
            ),
          ),
        ),
      );

  Widget _pdf(String url) => HtmlElementView.fromTagName(
        tagName: 'iframe',
        onElementCreated: (e) {
          final f = e as web.HTMLIFrameElement;
          f.src = url;
          f.title = papers[widget.paper] ?? '';
          f.style
            ..border = 'none'
            ..width = '100%'
            ..height = '100%';
        },
      );
}

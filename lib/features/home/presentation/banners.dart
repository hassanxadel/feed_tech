// The home banner carousel, managed from the `banners` collection so paid banners can be added later
// without an app update. A banner is either a photo with a headline and a button (our own), or one
// finished image (a paid design). Fields: image, title?, sub?, button?, link, order, active, start?, end?.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/app/main_shell.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/features/home/domain/promo_banner.dart';
import 'package:feedtech/features/market/presentation/my_ads_screens.dart';
import 'package:feedtech/features/prices/presentation/prices_screens.dart';
import 'package:feedtech/features/requests/presentation/requests_screens.dart';

const _panel = Color(0xFF145C33); // deep green: white text on it is 8:1

/// Where a banner leads: a screen in the app ("app:request", "app:sell", "app:prices", "app:market") or a web page.
void openLink(BuildContext context, String? link) {
  switch (link) {
    case 'app:request':
      open(context, const RequestFlow());
    case 'app:sell':
      open(context, const AdFlow());
    case 'app:prices':
      open(context, const PriceAnalysisScreen());
    case 'app:market':
      shellTab.value = 1;
    case final String url when url.startsWith('https://'):
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }
}

class BannerCarousel extends StatefulWidget {
  const BannerCarousel({super.key});
  @override
  State<BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<BannerCarousel> {
  final _page = PageController();
  Timer? _timer;
  var _at = 0, _count = 0;

  @override
  void initState() {
    super.initState();
    // Moves on every 7 seconds; a swipe restarts the wait.
    _timer = Timer.periodic(const Duration(seconds: 7), (_) {
      // Still when the phone asks for less motion.
      if (_count > 1 && _page.hasClients && !MediaQuery.of(context).disableAnimations) {
        _page.animateToPage((_at + 1) % _count, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Live<List<PromoBanner>>(
        deps.banners.watch(),
        loading: const SizedBox(height: 200),
        builder: (context, all) {
          final now = DateTime.now();
          final banners = [for (final b in all) if (b.showingAt(now)) b];
          _count = banners.length;
          if (banners.isEmpty) return const SizedBox();
          return LayoutBuilder(builder: (context, box) {
            final h = (box.maxWidth * 0.52).clamp(170.0, 260.0);
            return Column(children: [
              SizedBox(
                height: h,
                child: PageView.builder(
                  controller: _page,
                  itemCount: banners.length,
                  onPageChanged: (i) => setState(() => _at = i),
                  itemBuilder: (context, i) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: _BannerCard(b: banners[i]),
                  ),
                ),
              ),
              if (banners.length > 1) ...[
                const SizedBox(height: 10),
                Semantics(
                  label: 'إعلان ${_at + 1} من ${banners.length}',
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    for (var i = 0; i < banners.length; i++)
                      AnimatedContainer(
                        duration: Motion.of(context),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: i == _at ? 22 : 9,
                        height: 9,
                        decoration: BoxDecoration(
                            color: i == _at ? C.green : C.edge, borderRadius: BorderRadius.circular(5)),
                      ),
                  ]),
                ),
              ],
            ]);
          });
        },
      );
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({required this.b});
  final PromoBanner b;

  // Our own banners are stored as paths on the website ("banners/sell.jpg"). The web app resolves them
  // against its own page; phones have no page, so they load them from the site's full address.
  Widget _photo() => Image.network(
        kIsWeb ? b.image : Uri.parse('${AppEnv.webUrl}/').resolve(b.image).toString(),
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        semanticLabel: b.alt,
        errorBuilder: (_, __, ___) => const ColoredBox(
            color: C.greenBg, child: Center(child: Icon(Symbols.image_rounded, color: C.green, size: 48))),
      );

  @override
  Widget build(BuildContext context) {
    final title = b.title ?? '';
    return Semantics(
      button: true,
      label: title,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(R.card),
        child: Material(
          color: _panel,
          child: InkWell(
            onTap: () => openLink(context, b.link),
            child: title.isEmpty
                ? _photo() // a finished design (e.g. a paid banner)
                : Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    // Right to left: the headline sits on the right, the photo on the left.
                    Expanded(
                      flex: 11,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 14, 16, 14),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(title,
                              maxLines: 3,
                              style: tt(context).titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w800, height: 1.3)),
                          if ((b.sub ?? '').isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(b.sub!,
                                maxLines: 2,
                                style: tt(context).bodySmall?.copyWith(color: const Color(0xFFE8F5EC), height: 1.3)),
                          ],
                          const Spacer(),
                          if ((b.button ?? '').isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(color: C.gold, borderRadius: BorderRadius.circular(12)),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Text(b.button!, style: tt(context).labelMedium?.copyWith(color: C.ink)),
                                const SizedBox(width: 4),
                                Icon(forwardIcon(context), color: C.ink, size: 22),
                              ]),
                            ),
                        ]),
                      ),
                    ),
                    Expanded(flex: 9, child: _photo()),
                  ]),
          ),
        ),
      ),
    );
  }
}

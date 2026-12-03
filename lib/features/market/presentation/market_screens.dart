import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/features/market/domain/market_rules.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/market/presentation/my_ads_screens.dart';
import 'package:feedtech/features/deals/presentation/deals_screens.dart';
import 'package:feedtech/features/home/presentation/home_screens.dart';
import 'package:feedtech/features/profile/presentation/profile_screens.dart';
import 'package:feedtech/features/requests/presentation/requests_screens.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/photos.dart';
import 'package:feedtech/core/widgets/pickers.dart';
import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/features/market/data/market_service.dart';
import 'package:feedtech/core/data/queries.dart';
import 'package:feedtech/features/profile/data/verification_service.dart';
import 'package:feedtech/core/constants/app_constants.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/constants/egypt_places.dart';
import 'package:feedtech/core/utils/formatters.dart';

String _govOfAd(Json a) => (a['gov'] as String?) ?? govOf(a['area'] as String?);

/// Browse live ads: pick a product, sort by price or nearest, and filter.
class MarketScreen extends StatefulWidget {
  const MarketScreen({super.key, this.materialId});
  final String? materialId;
  @override
  State<MarketScreen> createState() => _MarketScreenState();
}

class _MarketScreenState extends State<MarketScreen> {
  late String? _mat = widget.materialId;
  String _sort = 'price';
  int? _maxPrice, _minQty;
  String? _gov, _packaging;

  int get _filters => [_maxPrice, _gov, _minQty, _packaging].where((f) => f != null).length;

  Future<void> _filter(List<QDoc> ads) async {
    final prices = [for (final a in ads) priceOf(a.data()) ?? 0];
    var maxPrice = _maxPrice ?? (prices.isEmpty ? 25000 : prices.reduce((a, b) => a > b ? a : b));
    var useMax = _maxPrice != null;
    var gov = _gov, minQty = _minQty, packaging = _packaging;
    await showSheet<void>(
      context,
      title: 'فلترة العروض',
      builder: (c) => StatefulBuilder(
        builder: (c, setSheet) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Flexible(
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), shrinkWrap: true, children: [
              Section(inset: 66, children: [
                SwitchTile(
                  icon: Symbols.sell_rounded,
                  title: 'حد أعلى للسعر',
                  subtitle: useMax ? '${perTon(maxPrice)} أو أقل' : 'كل الأسعار',
                  value: useMax,
                  onChanged: (x) => setSheet(() => useMax = x),
                ),
                IosTile(
                  icon: Symbols.location_on_rounded,
                  title: 'المحافظة',
                  value: gov ?? 'كل المحافظات',
                  onTap: () async {
                    final g = await pickOption<String?>(c, 'المحافظة', [
                      const Opt(null, 'كل المحافظات'),
                      if (Me.gov.isNotEmpty) Opt(Me.gov, Me.gov, sub: 'محافظتك'),
                      for (final g in egyptPlaces.keys)
                        if (g != Me.gov) Opt(g, g),
                    ], gov);
                    setSheet(() => gov = g);
                  },
                ),
              ]),
              if (useMax) ...[
                NumberStepper(
                  value: maxPrice,
                  step: 100,
                  unit: 'جنيه للطن أو أقل',
                  quick: const [-1000, -500, 500, 1000],
                  quickRelative: true,
                  onChanged: (x) => setSheet(() => maxPrice = x),
                ),
                const SizedBox(height: 20),
              ],
              Text('أقل كمية متاحة', style: tt(c).titleMedium),
              const SizedBox(height: 10),
              ChipPick<int?>(
                items: const [Opt(null, 'أي كمية'), Opt(50, '50 طن'), Opt(100, '100 طن'), Opt(200, '200 طن')],
                selected: minQty,
                onSelect: (x) => setSheet(() => minQty = x),
              ),
              const SizedBox(height: 20),
              Text('التعبئة والتسليم', style: tt(c).titleMedium),
              const SizedBox(height: 10),
              ChipPick<String?>(
                items: [const Opt(null, 'الكل'), for (final p in packagings.entries) Opt(p.key, p.value.label)],
                selected: packaging,
                onSelect: (x) => setSheet(() => packaging = x),
              ),
              const SizedBox(height: 8),
            ]),
          ),
          BottomActions(children: [
            Row(children: [
              Expanded(
                child: FilledButton(
                  onPressed: () {
                    setState(() {
                      _maxPrice = useMax ? maxPrice : null;
                      _gov = gov;
                      _minQty = minQty;
                      _packaging = packaging;
                    });
                    Navigator.pop(c);
                  },
                  child: const Text('تطبيق'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    setState(() => _maxPrice = _gov = _minQty = _packaging = null);
                    Navigator.pop(c);
                  },
                  child: const Text('مسح الكل'),
                ),
              ),
            ]),
          ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => IosPage(title: 'السوق', refreshable: true, children: [
        Live(liveAdsQuery, builder: (context, all) {
          final live = liveOnly(all);
          final ads = live.where((a) {
            final d = a.data();
            final p = priceOf(d);
            return (_mat == null || d['materialId'] == _mat) &&
                (_maxPrice == null || (p != null && p <= _maxPrice!)) &&
                (_gov == null || _govOfAd(d) == _gov) &&
                (_minQty == null || (d['qty'] as num) >= _minQty!) &&
                (_packaging == null || d['packaging'] == _packaging);
          }).toList();
          int near(Json d) => d['area'] == Me.area ? 0 : (_govOfAd(d) == Me.gov ? 1 : 2);
          // Priced ads by price; ads with a hidden price ("السعر عند الطلب") always come after them.
          int byPrice(QDoc a, QDoc b) => (priceOf(a.data()) ?? 1 << 30).compareTo(priceOf(b.data()) ?? 1 << 30);
          ads.sort((a, b) {
            if (_sort == 'near') {
              final k = near(a.data()).compareTo(near(b.data()));
              if (k != 0) return k;
            }
            final k = byPrice(a, b);
            return k != 0 ? k : publishedOf(b.data()).compareTo(publishedOf(a.data()));
          });
          final mat = _mat == null ? null : Catalog.byId(_mat!);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Section(inset: 66, children: [
              IosTile(
                icon: mat == null ? Symbols.apps_rounded : commodityIcon(mat.icon),
                title: mat?.name ?? 'كل المنتجات',
                subtitle: 'المنتج · اضغط للتغيير',
                onTap: () async {
                  final id = await pickProduct(context, _mat, allowAll: true);
                  if (id != null) setState(() => _mat = id.isEmpty ? null : id);
                },
              ),
              IosTile(
                icon: Symbols.tune_rounded,
                title: 'فلترة النتائج',
                subtitle: _filters == 0 ? 'السعر، المكان، الكمية، التعبئة' : 'مفعّلة: $_filters',
                badge: _filters,
                onTap: () => _filter(live),
              ),
            ]),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(4, 0, 4, 8),
              child: Text('ترتيب حسب', style: tt(context).titleSmall),
            ),
            Segmented<String>(
              items: const [
                Opt('price', 'الأقل سعراً', icon: Symbols.sell_rounded),
                Opt('near', 'الأقرب لي', icon: Symbols.near_me_rounded),
              ],
              selected: _sort,
              onSelect: (s) => setState(() => _sort = s),
            ),
            if (_sort == 'near' && Me.area.isNotEmpty)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 4, 0),
                child: Text('الأقرب إلى ${placeLabel(Me.area, Me.gov)} أولاً (من بيانات حسابك)', style: tt(context).bodySmall),
              ),
            const SizedBox(height: 18),
            if (ads.isEmpty)
              MessageView(
                icon: Symbols.search_off_rounded,
                title: 'لا توجد عروض بهذه الشروط',
                text: 'جرّب إزالة الفلترة، أو اطلب البضاعة وسيرسل لك التجار عروضهم',
                action: 'اطلب بضاعة',
                onAction: () => open(context, const RequestFlow()),
              )
            else ...[
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(4, 0, 4, 8),
                child: Text('وجدنا ${count(ads.length, offersN)}', style: tt(context).titleMedium),
              ),
              for (final a in ads) AdCard(id: a.id, ad: a.data()),
            ],
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(R.card),
              child: ColoredBox(
                color: C.greenBg,
                child: IosTile(
                  icon: Symbols.auto_awesome_rounded,
                  title: 'تريد ما يناسبك تماماً؟',
                  subtitle: 'اكتب طلبك ونعرض لك البائعين المناسبين',
                  onTap: () => open(context, const RequestFlow()),
                ),
              ),
            ),
          ]);
        }),
      ]);
}
/// One ad: product photo, product, origin and packaging, price, seller, place and when it was posted.
class AdCard extends StatelessWidget {
  const AdCard({super.key, required this.id, required this.ad, this.extra});
  final String id;
  final Json ad;
  final Widget? extra;
  @override
  Widget build(BuildContext context) {
    final c = Catalog.byId(ad['materialId'] as String);
    final photos = List<String>.from((ad['photos'] ?? const []) as List);
    final mine = ad['sellerId'] == myUid;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            Haptic.tap();
            open(context, AdScreen(id: id));
          },
          highlightColor: C.pressed,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                PhotoBox(photos.firstOrNull, size: 84, icon: commodityIcon(c.icon), label: ''),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.name, style: tt(context).titleMedium),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      if (ad['origin'] != null) Pill(ad['origin'] as String, color: C.ink, bg: C.group),
                      if (ad['packaging'] != null) Pill(packagingLabel(ad['packaging']), color: C.ink, bg: C.group),
                    ]),
                    const SizedBox(height: 4),
                    PriceText(priceOf(ad)),
                  ]),
                ),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Avatar(ad['sellerLogo'] as String?, size: 40),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    CompanyName(ad['sellerId'] as String?, ad['company'] as String),
                    Text('${placeLabel(ad['area'] as String?, ad['gov'] as String?)} · متاح ${tons(ad['qty'] as num)}',
                        style: tt(context).bodySmall),
                  ]),
                ),
              ]),
              const SizedBox(height: 6),
              AdTime(ad, owner: mine),
              if (extra != null) ...[const SizedBox(height: 10), extra!],
            ]),
          ),
        ),
      ),
    );
  }
}

/// One seller ad: photos, price (or "السعر عند الطلب"), details, the seller, and what the buyer can do.
class AdScreen extends StatelessWidget {
  const AdScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) => LiveDoc(db.doc('ads/$id'), builder: (context, doc) {
        final a = doc.data()!;
        final c = Catalog.byId(a['materialId'] as String);
        final mine = a['sellerId'] == myUid;
        final live = isLive(a, DateTime.now());
        final price = priceOf(a);
        final photos = List<String>.from((a['photos'] ?? const []) as List);
        final specs = specsText(a['specs']);
        return IosPage(
          title: c.name,
          large: false,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          bottomBar: BottomActions(children: [
            mine
                ? FilledButton.icon(
                    onPressed: () => price == null || !live ? renewAd(context, doc) : updatePriceSheet(context, doc),
                    icon: Icon(price == null || !live ? Symbols.refresh_rounded : Symbols.edit_rounded),
                    label: Text(price == null || !live ? 'تجديد الإعلان 24 ساعة' : 'تحديث السعر'),
                  )
                : !live
                    ? const FilledButton(onPressed: null, child: Text('انتهى هذا الإعلان'))
                    : _BuyerAction(adId: id, ad: a),
          ]),
          children: [
            if (photos.isNotEmpty) ...[
              SizedBox(
                height: 220,
                child: PageView(children: [for (final p in photos) Center(child: PhotoBox(p, size: 220))]),
              ),
              if (photos.length > 1) Text('اسحب الصورة لترى الباقي', style: tt(context).bodySmall),
              const SizedBox(height: 12),
            ],
            Text(c.name, style: tt(context).headlineSmall),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              if (a['origin'] != null) Pill(a['origin'] as String, color: C.ink, bg: C.group),
              if (a['packaging'] != null) Pill(packagingLabel(a['packaging']), color: C.ink, bg: C.group),
            ]),
            const SizedBox(height: 10),
            PriceText(price, big: true),
            if (price == null && !mine) ...[const SizedBox(height: 10), _QuoteBox(adId: id)],
            const SizedBox(height: 8),
            AdTime(a, owner: mine),
            const SizedBox(height: 12),
            Panel(
                child: Column(children: [
                  InfoRow(Symbols.science_rounded, 'المواصفات', specs.isEmpty ? 'لم يذكرها البائع' : specs),
                  if (a['origin'] != null) InfoRow(Symbols.public_rounded, 'المنشأ أو النوع', a['origin'] as String),
                  InfoRow(
                    Symbols.local_shipping_rounded,
                    'التعبئة والتسليم',
                    a['packaging'] == null
                        ? (a['delivers'] == true ? 'يوصل البضاعة' : 'الاستلام من البائع')
                        : '${packagingLabel(a['packaging'])}${a['packaging'] == 'delivered' ? ' · خلال ${a['deliveryDays'] == 0 ? 'نفس اليوم' : '${a['deliveryDays']} يوم'}' : ''}',
                  ),
                  InfoRow(Symbols.inventory_2_rounded, 'الكمية المتاحة', tons(a['qty'] as num)),
                  InfoRow(Symbols.scale_rounded, 'أقل كمية للطلب', tons(a['minOrder'] as num)),
                  InfoRow(Symbols.location_on_rounded, 'مكان البضاعة', placeLabel(a['area'] as String?, a['gov'] as String?)),
                  InfoRow(Symbols.payments_rounded, 'طرق الدفع',
                      [for (final p in (a['payments'] ?? const []) as List) payments[p] ?? p].join('، ')),
                  if ((a['notes'] ?? '').toString().isNotEmpty) InfoRow(Symbols.notes_rounded, 'ملاحظات', a['notes'] as String),
                ]),
            ),
            const SizedBox(height: 16),
            Section(header: 'البائع', children: [
              IosTile(
                leading: Avatar(a['sellerLogo'] as String?, size: 48),
                title: a['company'] as String,
                subtitle: '${placeLabel(a['area'] as String?, a['gov'] as String?)} · صفحة الشركة',
                trailing: Verified.has(a['sellerId'] as String?) ? const VerifiedBadge() : null,
                chevron: true,
                onTap: () => open(context, ProfileScreen(uid: a['sellerId'] as String)),
              ),
            ]),
          ],
        );
      });
}

/// The buyer's private quote on a hidden-price ad (read by its fixed id; null when not asked yet).
Stream<Doc> _quote(String adId) => db.doc('priceRequests/${priceRequestId(adId, myUid)}').snapshots();

class _QuoteBox extends StatelessWidget {
  const _QuoteBox({required this.adId});
  final String adId;
  @override
  Widget build(BuildContext context) => StreamBuilder<Doc>(
        stream: _quote(adId),
        builder: (context, s) {
          final r = s.data?.data();
          final (icon, text, color, bg) = r == null
              ? (Symbols.info_rounded, 'البائع يرسل السعر عند الطلب. اضغط "اطلب السعر" وسيصلك سعره الخاص بك.', C.goldInk, C.goldBg)
              : r['status'] == 'answered'
                  ? (Symbols.lock_rounded, 'السعر الخاص بك: ${perTon(r['price'] as num)}\nأرسله البائع لك وحدك.', C.green, C.greenBg)
                  : (Symbols.hourglass_top_rounded, 'طلبت السعر ${ago(timeOf(r['askedAt']))}. سيصلك تنبيه عندما يرد البائع.', C.goldInk, C.goldBg);
          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(R.field)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, color: color, size: 28),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: tt(context).titleSmall?.copyWith(color: color))),
            ]),
          );
        },
      );
}

/// "اعرض سعرك", "أكمل التفاوض", or for a hidden price: "اطلب السعر" → waiting → offer at the quoted price.
class _BuyerAction extends StatelessWidget {
  const _BuyerAction({required this.adId, required this.ad});
  final String adId;
  final Json ad;
  @override
  Widget build(BuildContext context) => Live(myNegotiations, loading: const SizedBox(height: 60), builder: (context, negos) {
        final talk = negos.where((n) => n.data()['adId'] == adId && n.data()['status'] == 'negotiating').firstOrNull;
        if (talk != null) {
          return FilledButton(onPressed: () => open(context, NegotiationScreen(id: talk.id)), child: const Text('أكمل التفاوض'));
        }
        if (priceOf(ad) != null) {
          return FilledButton.icon(
            onPressed: () => open(context, OfferFlow.onAd(id: adId, ad: ad)),
            icon: const Icon(Symbols.price_change_rounded),
            label: const Text('اعرض سعرك'),
          );
        }
        return StreamBuilder<Doc>(
          stream: _quote(adId),
          builder: (context, s) {
            if (!s.hasData) return const SizedBox(height: 60);
            final r = s.data!.data();
            if (r == null) {
              return FilledButton.icon(
                onPressed: () async {
                  if (await attempt(context, () => askPrice(adId, ad)) && context.mounted) {
                    showDone(context, 'أرسلنا طلبك للبائع. سيصلك السعر في التنبيهات');
                  }
                },
                icon: const Icon(Symbols.request_quote_rounded),
                label: const Text('اطلب السعر'),
              );
            }
            if (r['status'] != 'answered') {
              return const FilledButton(onPressed: null, child: Text('بانتظار رد البائع'));
            }
            return FilledButton.icon(
              onPressed: () => open(context, OfferFlow.onAd(id: adId, ad: ad, quote: (r['price'] as num).toInt())),
              icon: const Icon(Symbols.price_change_rounded),
              label: const Text('اعرض سعرك أو اطلب'),
            );
          },
        );
      });
}

/// A price request on a hidden-price ad. The seller answers with a price only that buyer sees.
class PriceRequestScreen extends StatefulWidget {
  const PriceRequestScreen({super.key, required this.id});
  final String id;
  @override
  State<PriceRequestScreen> createState() => _PriceRequestScreenState();
}

class _PriceRequestScreenState extends State<PriceRequestScreen> {
  int? _price;
  bool _busy = false, _avgAsked = false;

  @override
  Widget build(BuildContext context) => LiveDoc(db.doc('priceRequests/${widget.id}'), builder: (context, doc) {
        final r = doc.data()!;
        final c = Catalog.byId(r['materialId'] as String);
        final seller = r['sellerId'] == myUid;
        final answered = r['status'] == 'answered';
        if (seller && !answered && !_avgAsked) {
          _avgAsked = true;
          marketAverage(c.id).then((avg) {
            if (mounted && _price == null) setState(() => _price = avg ?? 20000);
          });
        }
        return IosPage(
          title: 'طلب سعر',
          large: false,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          bottomBar: BottomActions(children: [
            seller && !answered
                ? FilledButton(
                    onPressed: _busy || _price == null
                        ? null
                        : () async {
                            setState(() => _busy = true);
                            final ok = await attempt(context, () => answerPrice(doc, _price!));
                            if (!context.mounted) return;
                            setState(() => _busy = false);
                            if (ok) showDone(context, 'أرسلنا السعر للمشتري');
                          },
                    child: const Text('أرسل السعر للمشتري'),
                  )
                : OutlinedButton(
                    onPressed: () => open(context, AdScreen(id: r['adId'] as String)), child: const Text('عرض الإعلان')),
          ]),
          children: [
            Panel(
              child: Column(children: [
                InfoRow(commodityIcon(c.icon), 'المنتج', c.name),
                InfoRow(seller ? Symbols.factory_rounded : Symbols.storefront_rounded, seller ? 'المشتري' : 'البائع',
                    seller ? r['buyerCompany'] as String : r['sellerCompany'] as String),
                InfoRow(Symbols.schedule_rounded, 'وقت الطلب', ago(timeOf(r['askedAt']))),
              ]),
            ),
            const SizedBox(height: 20),
            if (answered) ...[
              Text(seller ? 'السعر الذي أرسلته' : 'السعر الخاص بك', style: tt(context).titleMedium),
              PriceText(r['price'] as num, big: true),
              Text('هذا السعر يراه ${seller ? 'هذا المشتري' : 'أنت'} فقط.', style: tt(context).bodySmall),
            ] else if (seller) ...[
              Text('اكتب سعر الطن لهذا المشتري', style: tt(context).titleLarge),
              Text('يراه هذا المشتري وحده، ثم يمكنه أن يرسل عرضاً أو يطلب.', style: tt(context).bodyMedium),
              const SizedBox(height: 16),
              if (_price != null)
                NumberStepper(
                  value: _price!,
                  step: 50,
                  min: 100,
                  unit: 'جنيه للطن',
                  quick: const [-500, -100, 100, 500],
                  quickRelative: true,
                  onChanged: (x) => setState(() => _price = x),
                ),
            ] else
              const MessageView(
                  icon: Symbols.hourglass_top_rounded, title: 'بانتظار رد البائع', text: 'سيصلك تنبيه عندما يرسل البائع السعر'),
          ],
        );
      });
}
/// Ads that fit a buyer's request (see matchAds in market_rules.dart for the rules).
class MatchesList extends StatelessWidget {
  const MatchesList({super.key, required this.want});
  final Want want;
  @override
  Widget build(BuildContext context) => Live(liveAdsQuery, builder: (context, ads) {
        final matches = matchAds([
          for (final a in ads)
            if (a.data()['sellerId'] != myUid) MapEntry(a.id, a.data())
        ], want, DateTime.now(), packagingLabel);
        if (matches.isEmpty) {
          return const MessageView(
              icon: Symbols.search_off_rounded,
              title: 'لا يوجد بائعون لهذا المنتج الآن',
              text: 'سيصلهم طلبك عندما ينشرون عروضهم');
        }
        final full = matches.first.gaps.isEmpty;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(full ? 'لدى ${count(matches.length, sellersN)} ما تريده' : 'لا يوجد تطابق كامل. هذه أقرب العروض لطلبك:',
              style: tt(context).titleMedium),
          const SizedBox(height: 8),
          for (final m in matches)
            AdCard(
              id: m.id,
              ad: m.ad,
              extra: Wrap(spacing: 6, runSpacing: 6, children: [
                if (m.overBudget != null)
                  Pill(budgetDiff(m.overBudget!),
                      icon: m.overBudget! > 0 ? Symbols.arrow_upward_rounded : Symbols.check_rounded,
                      color: m.overBudget! > 0 ? C.red : C.green,
                      bg: m.overBudget! > 0 ? C.redBg : C.greenBg),
                for (final g in [...m.gaps, if (!m.payOk) 'لا يقبل ${payments[want.payment]}'])
                  Pill(g, icon: Symbols.info_rounded, color: C.goldInk, bg: C.goldBg),
              ]),
            ),
        ]);
      });
}

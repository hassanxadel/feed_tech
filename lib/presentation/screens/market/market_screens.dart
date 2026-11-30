import 'package:flutter/material.dart';

import 'package:feedtech/domain/market_rules.dart';
import 'package:feedtech/models/commodity.dart';
import 'package:feedtech/models/me.dart';
import 'package:feedtech/presentation/screens/ads/ads_screens.dart';
import 'package:feedtech/presentation/screens/deals/deals_screens.dart';
import 'package:feedtech/presentation/screens/home/home_screens.dart';
import 'package:feedtech/presentation/screens/profile/profile_screens.dart';
import 'package:feedtech/presentation/screens/requests/requests_screens.dart';
import 'package:feedtech/presentation/widgets/feedback.dart';
import 'package:feedtech/presentation/widgets/info_widgets.dart';
import 'package:feedtech/presentation/widgets/photos.dart';
import 'package:feedtech/presentation/widgets/pickers.dart';
import 'package:feedtech/services/firebase_service.dart';
import 'package:feedtech/services/market_service.dart';
import 'package:feedtech/services/queries.dart';
import 'package:feedtech/shared/constants/app_constants.dart';
import 'package:feedtech/shared/constants/app_theme.dart';
import 'package:feedtech/shared/constants/egypt_places.dart';
import 'package:feedtech/shared/utils/formatters.dart';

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
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, setSheet) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.9),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text('فلترة العروض', style: tt(c).headlineSmall),
              ),
              Flexible(
                child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), shrinkWrap: true, children: [
                  OptionTile(
                    multi: true,
                    icon: Icons.sell_outlined,
                    label: 'حد أعلى للسعر',
                    sub: useMax ? '${perTon(maxPrice)} أو أقل' : 'كل الأسعار',
                    selected: useMax,
                    onTap: () => setSheet(() => useMax = !useMax),
                  ),
                  if (useMax) ...[
                    NumberStepper(
                      value: maxPrice,
                      step: 100,
                      unit: 'جنيه للطن أو أقل',
                      quick: const [-1000, -500, 500, 1000],
                      quickRelative: true,
                      onChanged: (x) => setSheet(() => maxPrice = x),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Text('المحافظة', style: tt(c).titleMedium),
                  const SizedBox(height: 8),
                  OptionTile(
                    icon: Icons.place_outlined,
                    label: gov ?? 'كل المحافظات',
                    sub: 'اضغط للتغيير',
                    selected: gov != null,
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
                  Text('أقل كمية متاحة', style: tt(c).titleMedium),
                  const SizedBox(height: 8),
                  ChipPick<int?>(
                    items: const [Opt(null, 'أي كمية'), Opt(50, '50 طن'), Opt(100, '100 طن'), Opt(200, '200 طن')],
                    selected: minQty,
                    onSelect: (x) => setSheet(() => minQty = x),
                  ),
                  const SizedBox(height: 16),
                  Text('التعبئة والتسليم', style: tt(c).titleMedium),
                  const SizedBox(height: 8),
                  ChipPick<String?>(
                    items: [const Opt(null, 'الكل'), for (final p in packagings.entries) Opt(p.key, p.value.label)],
                    selected: packaging,
                    onSelect: (x) => setSheet(() => packaging = x),
                  ),
                ]),
              ),
              Container(
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.line))),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Row(children: [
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
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('السوق')),
        body: Live(liveAdsQuery, builder: (context, all) {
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
          int byPrice(QDoc a, QDoc b) =>
              (priceOf(a.data()) ?? 1 << 30).compareTo(priceOf(b.data()) ?? 1 << 30);
          ads.sort((a, b) {
            if (_sort == 'near') {
              final k = near(a.data()).compareTo(near(b.data()));
              if (k != 0) return k;
            }
            final k = byPrice(a, b);
            return k != 0 ? k : publishedOf(b.data()).compareTo(publishedOf(a.data()));
          });
          final mat = _mat == null ? null : Catalog.byId(_mat!);
          return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
            Row(children: [
              Expanded(
                child: OptionTile(
                  icon: mat == null ? Icons.apps : commodityIcon(mat.icon),
                  label: mat?.name ?? 'كل المنتجات',
                  sub: 'المنتج · اضغط للتغيير',
                  selected: mat != null,
                  onTap: () async {
                    final id = await pickProduct(context, _mat, allowAll: true);
                    if (id != null) setState(() => _mat = id.isEmpty ? null : id);
                  },
                ),
              ),
            ]),
            Text('ترتيب حسب', style: tt(context).titleSmall),
            const SizedBox(height: 6),
            Segmented<String>(
              items: const [
                Opt('price', 'الأقل سعراً', icon: Icons.sell_outlined),
                Opt('near', 'الأقرب لي', icon: Icons.near_me_outlined),
              ],
              selected: _sort,
              onSelect: (s) => setState(() => _sort = s),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: _filters > 0 ? OutlinedButton.styleFrom(backgroundColor: C.greenBg) : null,
              onPressed: () => _filter(live),
              icon: Badge(
                isLabelVisible: _filters > 0,
                label: Text('$_filters'),
                child: const Icon(Icons.tune),
              ),
              label: Text(_filters == 0 ? 'فلترة النتائج' : 'فلترة: $_filters مفعّلة'),
            ),
            if (_sort == 'near' && Me.area.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('الأقرب إلى ${placeLabel(Me.area, Me.gov)} أولاً (من بيانات حسابك)',
                    style: tt(context).bodySmall),
              ),
            const SizedBox(height: 12),
            if (ads.isEmpty)
              MessageView(
                icon: Icons.search_off,
                title: 'لا توجد عروض بهذه الشروط',
                text: 'جرّب إزالة الفلترة، أو اطلب البضاعة وسيرسل لك التجار عروضهم',
                action: 'اطلب بضاعة',
                onAction: () => open(context, const RequestFlow()),
              )
            else ...[
              Text('وجدنا ${count(ads.length, offersN)}', style: tt(context).titleMedium),
              const SizedBox(height: 8),
              for (final a in ads) AdCard(id: a.id, ad: a.data()),
            ],
            const SizedBox(height: 8),
            Card(
              color: C.greenBg,
              child: ListTile(
                leading: const Icon(Icons.auto_awesome, color: C.green, size: 32),
                title: const Text('تريد ما يناسبك تماماً؟'),
                subtitle: const Text('اكتب طلبك (الكمية والمنشأ والسعر) ونعرض لك البائعين المناسبين'),
                onTap: () => open(context, const RequestFlow()),
              ),
            ),
          ]);
        }),
      );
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
          onTap: () => open(context, AdScreen(id: id)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                PhotoBox(photos.firstOrNull, size: 84, icon: commodityIcon(c.icon), label: ''),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.name, style: tt(context).titleMedium),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      if (ad['origin'] != null) Pill(ad['origin'] as String, color: C.ink, bg: C.surface),
                      if (ad['packaging'] != null) Pill(packagingLabel(ad['packaging']), color: C.ink, bg: C.surface),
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
        return Scaffold(
          appBar: AppBar(title: Text(c.name)),
          body: ListView(padding: const EdgeInsets.all(16), children: [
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
              if (a['origin'] != null) Pill(a['origin'] as String, color: C.ink, bg: C.surface),
              if (a['packaging'] != null) Pill(packagingLabel(a['packaging']), color: C.ink, bg: C.surface),
            ]),
            const SizedBox(height: 10),
            PriceText(price, big: true),
            if (price == null && !mine) ...[const SizedBox(height: 10), _QuoteBox(adId: id)],
            const SizedBox(height: 8),
            AdTime(a, owner: mine),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(children: [
                  InfoRow(Icons.science_outlined, 'المواصفات', specs.isEmpty ? 'لم يذكرها البائع' : specs),
                  if (a['origin'] != null) InfoRow(Icons.public, 'المنشأ أو النوع', a['origin'] as String),
                  InfoRow(
                    Icons.local_shipping_outlined,
                    'التعبئة والتسليم',
                    a['packaging'] == null
                        ? (a['delivers'] == true ? 'يوصل البضاعة' : 'الاستلام من البائع')
                        : '${packagingLabel(a['packaging'])}${a['packaging'] == 'delivered' ? ' · خلال ${a['deliveryDays'] == 0 ? 'نفس اليوم' : '${a['deliveryDays']} يوم'}' : ''}',
                  ),
                  InfoRow(Icons.inventory_2_outlined, 'الكمية المتاحة', tons(a['qty'] as num)),
                  InfoRow(Icons.scale_outlined, 'أقل كمية للطلب', tons(a['minOrder'] as num)),
                  InfoRow(Icons.place_outlined, 'مكان البضاعة', placeLabel(a['area'] as String?, a['gov'] as String?)),
                  InfoRow(Icons.payments_outlined, 'طرق الدفع',
                      [for (final p in (a['payments'] ?? const []) as List) payments[p] ?? p].join('، ')),
                  if ((a['notes'] ?? '').toString().isNotEmpty) InfoRow(Icons.notes, 'ملاحظات', a['notes'] as String),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                contentPadding: const EdgeInsets.all(12),
                leading: Avatar(a['sellerLogo'] as String?, size: 52),
                title: CompanyName(a['sellerId'] as String?, a['company'] as String),
                subtitle: Text('${placeLabel(a['area'] as String?, a['gov'] as String?)} · اضغط لعرض صفحة الشركة'),
                onTap: () => open(context, ProfileScreen(uid: a['sellerId'] as String)),
              ),
            ),
          ]),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: mine
                  ? FilledButton.icon(
                      onPressed: () => price == null || !live
                          ? renewAd(context, doc)
                          : updatePriceSheet(context, doc),
                      icon: Icon(price == null || !live ? Icons.refresh : Icons.edit),
                      label: Text(price == null || !live ? 'تجديد الإعلان 24 ساعة' : 'تحديث السعر'),
                    )
                  : !live
                      ? const FilledButton(onPressed: null, child: Text('انتهى هذا الإعلان'))
                      : _BuyerAction(adId: id, ad: a),
            ),
          ),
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
              ? (Icons.info_outline, 'البائع يرسل السعر عند الطلب. اضغط "اطلب السعر" وسيصلك سعره الخاص بك.', C.goldInk, C.goldBg)
              : r['status'] == 'answered'
                  ? (Icons.lock_outline, 'السعر الخاص بك: ${perTon(r['price'] as num)}\nأرسله البائع لك وحدك.', C.green, C.greenBg)
                  : (Icons.hourglass_top, 'طلبت السعر ${ago(timeOf(r['askedAt']))}. سيصلك تنبيه عندما يرد البائع.', C.goldInk, C.goldBg);
          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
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
            icon: const Icon(Icons.price_change_outlined),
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
                icon: const Icon(Icons.request_quote_outlined),
                label: const Text('اطلب السعر'),
              );
            }
            if (r['status'] != 'answered') {
              return const FilledButton(onPressed: null, child: Text('بانتظار رد البائع'));
            }
            return FilledButton.icon(
              onPressed: () => open(context, OfferFlow.onAd(id: adId, ad: ad, quote: (r['price'] as num).toInt())),
              icon: const Icon(Icons.price_change_outlined),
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
        return Scaffold(
          appBar: AppBar(title: const Text('طلب سعر')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(children: [
                  InfoRow(commodityIcon(c.icon), 'المنتج', c.name),
                  InfoRow(seller ? Icons.factory_outlined : Icons.storefront, seller ? 'المشتري' : 'البائع',
                      seller ? r['buyerCompany'] as String : r['sellerCompany'] as String),
                  InfoRow(Icons.schedule, 'وقت الطلب', ago(timeOf(r['askedAt']))),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            if (answered) ...[
              Text(seller ? 'السعر الذي أرسلته' : 'السعر الخاص بك', style: tt(context).titleMedium),
              PriceText(r['price'] as num, big: true),
              Text('هذا السعر يراه ${seller ? 'هذا المشتري' : 'أنت'} فقط.', style: tt(context).bodySmall),
            ] else if (seller) ...[
              Text('اكتب سعر الطن لهذا المشتري', style: tt(context).titleLarge),
              Text('يراه هذا المشتري وحده، ثم يمكنه أن يرسل عرضاً أو يطلب.', style: tt(context).bodyMedium),
              const SizedBox(height: 12),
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
                  icon: Icons.hourglass_top, title: 'بانتظار رد البائع', text: 'سيصلك تنبيه عندما يرسل البائع السعر'),
          ]),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: seller && !answered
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
            ),
          ),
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
              icon: Icons.search_off,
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
                      icon: m.overBudget! > 0 ? Icons.arrow_upward : Icons.check,
                      color: m.overBudget! > 0 ? C.red : C.green,
                      bg: m.overBudget! > 0 ? C.redBg : C.greenBg),
                for (final g in [...m.gaps, if (!m.payOk) 'لا يقبل ${payments[want.payment]}'])
                  Pill(g, icon: Icons.info_outline, color: C.goldInk, bg: C.goldBg),
              ]),
            ),
        ]);
      });
}

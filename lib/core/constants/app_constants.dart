// Payment methods, packaging and delivery, business types and delivery days.
// Places (governorates and cities) are in egypt_places.dart.

import 'package:material_symbols_icons/symbols.dart';

const payments = {'cash': 'كاش', 'transfer': 'تحويل بنكي', 'deferred': 'آجل'};
const paymentIcons = {'cash': Symbols.payments_rounded, 'transfer': Symbols.account_balance_rounded, 'deferred': Symbols.event_note_rounded};

/// Packaging and delivery, as traders write it: "صب أرضه" = bulk, collected from the seller.
const packagings = {
  'bulk': (label: 'صب أرضه', sub: 'سائب، يستلمه المشتري من مخزن البائع', icon: Symbols.warehouse_rounded),
  'bagged': (label: 'معبأ أرضه', sub: 'في أجولة، يستلمه المشتري من مخزن البائع', icon: Symbols.inventory_2_rounded),
  'delivered': (label: 'معبأ واصل', sub: 'في أجولة، ويوصله البائع إلى مكان المشتري', icon: Symbols.local_shipping_rounded),
};

String packagingLabel(Object? key) => packagings[key]?.label ?? '';

/// Who the business is, chosen at sign-up. Each kind sets `role` (buy / sell / both), which matching uses.
const kinds = {
  'factory': (label: 'صاحب مصنع', sub: 'تشتري خامات لمصنع الأعلاف', role: 'buy', icon: Symbols.factory_rounded),
  'trader': (label: 'تاجر', sub: 'تشتري وتبيع خامات الأعلاف', role: 'both', icon: Symbols.storefront_rounded),
  'supplier': (label: 'مورد', sub: 'تورّد الخامات للمصانع والتجار', role: 'sell', icon: Symbols.local_shipping_rounded),
};

/// Profiles made before `kind` existed only have `role`.
String kindOf(Map<String, dynamic> user) =>
    (user['kind'] as String?) ?? switch (user['role']) { 'buy' => 'factory', 'sell' => 'supplier', _ => 'trader' };

/// Every kind of a profile: `kinds`, or the single `kind` (or `role`) of profiles made before several were allowed.
List<String> kindsOf(Map<String, dynamic> user) {
  final ks = [for (final k in (user['kinds'] as List?) ?? const []) if (kinds.containsKey(k)) k as String];
  return ks.isEmpty ? [kindOf(user)] : ks;
}

/// [ks] in the order of [kinds] (factory, trader, supplier), so the first one is always the same.
List<String> sortedKinds(Iterable<String> ks) => [for (final k in kinds.keys) if (ks.contains(k)) k];

/// Buy, sell or both, from every kind chosen: a factory buys, a supplier sells, a trader does both.
String roleOf(Iterable<String> ks) {
  final r = {for (final k in ks) kinds[k]?.role};
  final buys = r.contains('both') || r.contains('buy'), sells = r.contains('both') || r.contains('sell');
  return buys && sells ? 'both' : (sells ? 'sell' : (buys ? 'buy' : 'both'));
}

/// Delivery choices shown as big buttons (days from today).
const deliveryChoices = <(int, String)>[
  (0, 'اليوم'),
  (1, 'غداً'),
  (2, 'بعد يومين'),
  (7, 'خلال أسبوع'),
  (14, 'خلال أسبوعين'),
];

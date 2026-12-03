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

/// Delivery choices shown as big buttons (days from today).
const deliveryChoices = <(int, String)>[
  (0, 'اليوم'),
  (1, 'غداً'),
  (2, 'بعد يومين'),
  (7, 'خلال أسبوع'),
  (14, 'خلال أسبوعين'),
];

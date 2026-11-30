// Payment methods, packaging and delivery, business types and delivery days.
// Places (governorates and cities) are in egypt_places.dart.

import 'package:flutter/material.dart';

const payments = {'cash': 'كاش', 'transfer': 'تحويل بنكي', 'deferred': 'آجل'};
const paymentIcons = {'cash': Icons.payments_outlined, 'transfer': Icons.account_balance, 'deferred': Icons.event_note};

/// Packaging and delivery, as traders write it: "صب أرضه" = bulk, collected from the seller.
const packagings = {
  'bulk': (label: 'صب أرضه', sub: 'سائب، يستلمه المشتري من مخزن البائع', icon: Icons.warehouse_outlined),
  'bagged': (label: 'معبأ أرضه', sub: 'في أجولة، يستلمه المشتري من مخزن البائع', icon: Icons.inventory_2_outlined),
  'delivered': (label: 'معبأ واصل', sub: 'في أجولة، ويوصله البائع إلى مكان المشتري', icon: Icons.local_shipping_outlined),
};

String packagingLabel(Object? key) => packagings[key]?.label ?? '';

/// Who the business is, chosen at sign-up. Each kind sets `role` (buy / sell / both), which matching uses.
const kinds = {
  'factory': (label: 'صاحب مصنع', sub: 'تشتري خامات لمصنع الأعلاف', role: 'buy', icon: Icons.factory_outlined),
  'trader': (label: 'تاجر', sub: 'تشتري وتبيع خامات الأعلاف', role: 'both', icon: Icons.storefront_outlined),
  'supplier': (label: 'مورد', sub: 'تورّد الخامات للمصانع والتجار', role: 'sell', icon: Icons.local_shipping_outlined),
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

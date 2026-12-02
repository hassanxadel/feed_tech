// The product catalogue (the `materials` collection). A grade such as 44% is part of the product,
// so "كسب صويا 44%" and "كسب صويا 46%" are separate products, each with its own origin/type options.

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/services/firebase_service.dart';
import 'package:feedtech/shared/constants/app_theme.dart';

class Commodity {
  Commodity(this.id, Json m)
      : name = (m['name'] ?? id) as String,
        icon = (m['icon'] ?? '') as String,
        origins = List<String>.from((m['origins'] ?? const []) as List);
  final String id, name, icon;
  final List<String> origins; // origin or type, e.g. أرجنتيني / برازيلي, or خام / مكرر for oils
}

class Catalog {
  static List<Commodity> all = [];
  static Future<void> load() async {
    final q = await db.collection('materials').orderBy('order').get();
    all = [for (final d in q.docs) Commodity(d.id, d.data())];
  }

  static Commodity byId(String id) => all.firstWhere((c) => c.id == id, orElse: () => Commodity(id, {'name': id}));
}

IconData commodityIcon(String key) => switch (key) {
      'corn' => Symbols.grass_rounded,
      'soy' => Symbols.eco_rounded,
      'meal' => Symbols.grain_rounded,
      'wheat' => Symbols.agriculture_rounded,
      'flour' => Symbols.bakery_dining_rounded,
      'oil' => Symbols.water_drop_rounded,
      'bran' => Symbols.scatter_plot_rounded,
      _ => Symbols.inventory_2_rounded,
    };

/// One colour per product family, like a printed price bulletin (all ≥ 4.5:1 on their tint).
(Color, Color) commodityColors(String key) => switch (key) {
      'corn' => (const Color(0xFF8A5A00), const Color(0xFFFBF1DC)),
      'oil' => (const Color(0xFFB4470A), const Color(0xFFFDEDE3)),
      'wheat' || 'flour' || 'bran' => (const Color(0xFF6B5B16), const Color(0xFFF5F1DC)),
      _ => (C.green, C.greenBg),
    };

/// Free-text specifications. Older ads and requests saved a map of choices; show its values.
String specsText(Object? specs) => switch (specs) {
      String s => s.trim(),
      Map m => m.values.where((v) => v != null).join(' · '),
      _ => '',
    };

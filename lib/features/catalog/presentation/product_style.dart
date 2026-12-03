// How each product family looks: its icon and colours.

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/core/theme/app_theme.dart';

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

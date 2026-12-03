// The product catalogue (the `materials` collection). A grade such as 44% is part of the product,
// so "كسب صويا 44%" and "كسب صويا 46%" are separate products, each with its own origin/type options.

class Commodity {
  const Commodity(this.id, this.name, {this.icon = '', this.origins = const []});
  final String id, name, icon;
  final List<String> origins; // origin or type, e.g. أرجنتيني / برازيلي, or خام / مكرر for oils
}

/// The products, loaded once per session (see CatalogRepository).
abstract final class Catalog {
  static List<Commodity> all = [];
  static Commodity byId(String id) => all.firstWhere((c) => c.id == id, orElse: () => Commodity(id, id));
  static String nameOf(String id) => byId(id).name;
}

abstract class CatalogRepository {
  /// Fills [Catalog.all].
  Future<void> load();
}

/// Free-text specifications. Older ads and requests saved a map of choices; show its values.
String specsText(Object? specs) => switch (specs) {
      String s => s.trim(),
      Map m => m.values.where((v) => v != null).join(' · '),
      _ => '',
    };

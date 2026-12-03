import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/features/catalog/domain/product.dart';

class FirebaseCatalogRepository implements CatalogRepository {
  @override
  Future<void> load() async {
    final q = await db.collection('materials').orderBy('order').get();
    Catalog.all = [
      for (final d in q.docs)
        Commodity(d.id, (d.data()['name'] ?? d.id) as String,
            icon: strOf(d.data()['icon']), origins: strings(d.data()['origins'])),
    ];
  }
}

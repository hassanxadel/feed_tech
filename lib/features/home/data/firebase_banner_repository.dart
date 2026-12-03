import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/features/home/domain/promo_banner.dart';

class FirebaseBannerRepository implements BannerRepository {
  @override
  Stream<List<PromoBanner>> watch() => liveList(db.collection('banners').orderBy('order'), (d) {
        final b = d.data();
        return PromoBanner(
          id: d.id,
          image: strOf(b['image']),
          title: b['title'] as String?,
          sub: b['sub'] as String?,
          button: b['button'] as String?,
          link: b['link'] as String?,
          alt: strOf(b['alt']),
          active: b['active'] == true,
          start: timeOrNull(b['start']),
          end: timeOrNull(b['end']),
        );
      });
}

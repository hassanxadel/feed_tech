// What a business's profile is still missing: the one answer behind the home card, حسابي and the "كمّل بياناتك"
// notification.

import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/features/profile/domain/business.dart';

/// Everything a profile can hold, in the order it is asked for. The names are kept in notifications
/// (firestore.rules lists them), so never rename one.
enum ProfileItem {
  photo('صورة أو لوجو الشركة', 'صورة الشركة'),
  products('المنتجات التي تتعاملون فيها', 'المنتجات'),
  years('منذ كام سنة في السوق', 'سنين السوق'),
  about('نبذة عن الشركة', 'نبذة عن الشركة'),
  papers('البطاقة الضريبية والسجل التجاري', 'أوراق التوثيق'),
  gallery('صور منتجاتك', 'صور منتجاتك'),
  company('اسم الشركة', 'اسم الشركة'),
  name('اسمك', 'اسمك'),
  place('المدينة والمحافظة', 'المكان');

  const ProfileItem(this.label, this.short);
  final String label;
  final String short; // for the card's chips
}

/// What is [missing], and how much of the profile is there. Papers under review count as sent; refused ones do not.
({List<ProfileItem> missing, int percent}) completeness(Business b, PaperReview? papers) {
  final done = {
    ProfileItem.photo: (b.logo ?? '').isNotEmpty,
    ProfileItem.products: b.materials.isNotEmpty,
    ProfileItem.years: b.years > 0,
    ProfileItem.about: b.about.trim().isNotEmpty,
    if (FeatureFlags.papers) ProfileItem.papers: b.verified || const ['pending', 'approved'].contains(papers?.status),
    if (b.sells) ProfileItem.gallery: b.gallery.isNotEmpty, // photos of the goods: only for who has goods
    ProfileItem.company: b.company.trim().isNotEmpty,
    ProfileItem.name: b.name.trim().isNotEmpty,
    ProfileItem.place: b.area.isNotEmpty && b.gov.isNotEmpty,
  };
  final missing = [for (final MapEntry(:key, :value) in done.entries) if (!value) key];
  return (missing: missing, percent: (done.length - missing.length) * 100 ~/ done.length);
}

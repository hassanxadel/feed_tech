// Home banners, managed from the `banners` collection so paid banners can be added without an app update.

class PromoBanner {
  const PromoBanner({
    required this.id,
    required this.image,
    this.title,
    this.sub,
    this.button,
    this.link,
    this.alt = '',
    this.active = true,
    this.start,
    this.end,
  });
  final String id, image, alt;
  final String? title, sub, button, link;
  final bool active;
  final DateTime? start, end;

  bool showingAt(DateTime now) =>
      active && (start == null || !start!.isAfter(now)) && (end == null || end!.isAfter(now));
}

abstract class BannerRepository {
  Stream<List<PromoBanner>> watch();
}

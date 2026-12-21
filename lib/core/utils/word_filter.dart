// The word filter on everything people type that others read (App Store guideline 1.2): Validate.text refuses
// these words before anything is published.

/// Words FeedTech does not publish (insults and obscenities, Arabic and English), matched as whole words after
/// folding the letters people write in several ways. Short on purpose: staff act on reports for the rest.
const _banned = {
  // Arabic insults and obscenities (Egyptian and common forms).
  'شرموط', 'شرموطه', 'شرموطة', 'متناك', 'متناكه', 'منيك', 'منيوك', 'خول', 'عرص', 'معرص', 'كسمك', 'كس', 'زبر', 'طيز',
  'لبوه', 'لبوة', 'قحبه', 'قحبة', 'وسخه', 'ابن الكلب', 'يلعن', 'كلب ابن كلب', 'ابن الوسخه', 'ابن المتناكه', 'نيك',
  'نيكه', 'زانيه', 'زانية', 'عاهره', 'عاهرة', 'خوَل',
  // English.
  'fuck', 'fucking', 'shit', 'bitch', 'asshole', 'bastard', 'dick', 'pussy', 'whore', 'slut', 'cunt', 'motherfucker',
  'nigger', 'faggot',
};

String _fold(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[\u064B-\u0652\u0640]', unicode: true), '') // diacritics and tatweel
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll(RegExp(r'[\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]', unicode: true), ''); // invisible and direction marks

final _foldedBanned = {for (final w in _banned) _fold(w)};

/// Whether [text] contains a word FeedTech does not publish.
bool objectionable(String text) {
  final t = ' ${_fold(text).replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')} ';
  for (final w in _foldedBanned) {
    if (t.contains(' $w ')) return true;
  }
  return false;
}

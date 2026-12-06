// Phone numbers for the call and WhatsApp buttons: one formatter, so both always dial the same number.

import 'package:feedtech/core/utils/arabic.dart';

/// The number in international form without "+" or spaces, as wa.me and tel: need it:
/// "01012345678", "+20 101 234 5678", "٠١٠١٢٣٤٥٦٧٨", "0020…" → "201012345678". A number that already has
/// a country code ("+966…", "20…") keeps it. Null when it is missing or cannot be a phone number.
String? intlDigits(String? raw) {
  final t = westernDigits(raw ?? '').trim();
  var d = t.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.startsWith('00')) {
    d = d.substring(2); // 00 = the international prefix
  } else if (!t.startsWith('+') && d.startsWith('0')) {
    d = '20${d.substring(1)}'; // an Egyptian number written locally
  } else if (!t.startsWith('+') && RegExp(r'^1[0125]\d{8}$').hasMatch(d)) {
    d = '20$d'; // an Egyptian mobile typed without its first 0
  }
  // Egypt (20): 11 digits for landlines, 12 for mobiles. Elsewhere: E.164 allows 8 to 15 digits.
  if (d.startsWith('20')) return d.length == 11 || d.length == 12 ? d : null;
  return d.length >= 8 && d.length <= 15 ? d : null;
}

/// The number the way people write it: "01012345678" in Egypt, "+966…" for others. Unreadable input is
/// returned trimmed, so staff still see what was stored.
String localPhone(String? raw) {
  final d = intlDigits(raw);
  if (d == null) return (raw ?? '').trim();
  return d.startsWith('20') ? '0${d.substring(2)}' : '+$d';
}

/// tel: link for [digits] from [intlDigits].
Uri callUri(String digits) => Uri(scheme: 'tel', path: '+$digits');

/// Opens a WhatsApp chat in the app, with [text] typed in.
Uri whatsappAppUri(String digits, String text) =>
    Uri.parse('whatsapp://send?phone=$digits&text=${Uri.encodeComponent(text)}');

/// The same chat through wa.me: WhatsApp when installed, otherwise the browser (WhatsApp Web or install).
Uri whatsappWebUri(String digits, String text) => Uri.parse('https://wa.me/$digits?text=${Uri.encodeComponent(text)}');

/// The first line of every WhatsApp message, so the other side knows where it comes from.
String contactMessage(String about) => 'السلام عليكم، أتواصل معك من تطبيق FeedTech بخصوص $about';

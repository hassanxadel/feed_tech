import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/core/utils/phone.dart';
import 'package:feedtech/features/profile/data/firebase_profile_repository.dart';

void main() {
  group('intlDigits: one international form for call and WhatsApp', () {
    test('TC-UNIT-008 Egyptian mobiles in every way people write them', () {
      for (final raw in [
        '01012345678',
        '+201012345678',
        '+20 101 234 5678',
        '010-1234-5678',
        '(010) 1234 5678',
        '٠١٠١٢٣٤٥٦٧٨',
        '+٢٠ ١٠١ ٢٣٤ ٥٦٧٨',
        '00201012345678',
        '201012345678',
        '1012345678',
        '  01012345678  ',
      ]) {
        expect(intlDigits(raw), '201012345678', reason: raw);
      }
    });

    test('TC-UNIT-009 Egyptian landlines', () {
      expect(intlDigits('02 2345 6789'), '20223456789');
      expect(intlDigits('040 1234567'), '20401234567');
    });

    test('TC-UNIT-010 a number with another country code keeps it', () {
      expect(intlDigits('+966 50 123 4567'), '966501234567');
      expect(intlDigits('00971501234567'), '971501234567');
    });

    test('TC-UNIT-011 missing or impossible numbers give null', () {
      for (final raw in [null, '', '   ', 'لا يوجد', '0123', '+20 10 123', '0101234567890', '+1234567890123456']) {
        expect(intlDigits(raw), isNull, reason: '$raw');
      }
    });
  });

  test('TC-UNIT-012 localPhone: 010… in Egypt, +code elsewhere, stored text kept when unreadable', () {
    expect(localPhone('+201012345678'), '01012345678');
    expect(localPhone('201012345678'), '01012345678');
    expect(localPhone('+966501234567'), '+966501234567');
    expect(localPhone('غير معروف'), 'غير معروف');
    expect(localPhone(null), '');
  });

  group('links', () {
    const text = 'السلام عليكم، بخصوص طلبية كسب صويا 46% - 70 طن';

    test('TC-UNIT-013 call dials the full international number', () {
      expect(callUri('201012345678').toString(), 'tel:+201012345678');
    });

    test('TC-UNIT-014 wa.me has digits only and the message encoded (spaces as %20, % as %25)', () {
      final u = whatsappWebUri('201012345678', text);
      expect(u.toString(), startsWith('https://wa.me/201012345678?text='));
      expect(u.toString(), isNot(contains(' ')));
      expect(u.toString(), contains('%20'));
      expect(u.toString(), contains('46%25'));
      expect(u.queryParameters['text'], text);
    });

    test('TC-UNIT-015 the WhatsApp app link carries the same number and message', () {
      final u = whatsappAppUri('201012345678', text);
      expect(u.scheme, 'whatsapp');
      expect(u.queryParameters['phone'], '201012345678');
      expect(u.queryParameters['text'], text);
    });
  });

  test('TC-UNIT-016 every message says where it comes from', () {
    expect(contactMessage('طلبية ذرة صفراء - 70 طن'),
        'السلام عليكم، أتواصل معك من تطبيق FeedTech بخصوص طلبية ذرة صفراء - 70 طن');
  });

  test('TC-UNIT-117 a saved sign-in keeps its phone: the login name counts when Android gives an empty number', () {
    const login = '201000000002@phone.feedtech.invalid';
    expect(phoneOf('', login), '+201000000002'); // the app opened again on Android
    expect(phoneOf(null, login), '+201000000002'); // just signed in
    expect(phoneOf('+201000000009', login), '+201000000009');
    // Google or Apple without a password: proves a phone first.
    expect(phoneOf('', 'someone@gmail.com'), '');
    expect(phoneOf(null, null), '');
  });
}

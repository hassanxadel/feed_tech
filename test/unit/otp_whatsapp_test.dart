// The dashboard's WhatsApp button for sign-up codes (lib/admin/pages/otp_requests.dart): its link, and when the
// request's page gets the code, which must be ready before the tap (phones open WhatsApp only inside the tap).

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/admin/data.dart';

final now = DateTime.now();

OtpReq req({String status = 'coded', Duration age = const Duration(minutes: 5), DateTime? ends}) => OtpReq('r1', {
      'phone': '+201012345678',
      'status': status,
      'createdAt': Timestamp.fromDate(now.subtract(age)),
      if (ends != null) 'expiresAt': Timestamp.fromDate(ends),
    });

void main() {
  test('TC-UNIT-107 the WhatsApp link: wa.me, the number as 20 and digits only, the message with the code', () {
    final link = otpWhatsApp(req(), '482913');
    expect('${link.scheme}://${link.host}', 'https://wa.me');
    expect(link.path, '/201012345678'); // no +, no leading 0, no spaces
    expect(link.queryParameters['text'], otpMessage('482913'));
    expect(link.queryParameters['text'], contains('482913'));
    expect('$link', isNot(contains(' '))); // the Arabic message is encoded (encodeURIComponent)
  });

  test('TC-UNIT-108 the page gets the code before any tap: none held, run out, or replaced by a newer one', () {
    final ends = now.add(const Duration(minutes: 20));
    expect(needsCode(req(status: 'pending'), null, renew: false), isTrue); // just opened: no code yet
    expect(needsCode(req(ends: ends), null, renew: false), isTrue); // the Apps Script made one: read it
    expect(needsCode(req(ends: ends), ends, renew: false), isFalse); // held, and still the request's code
    final newer = ends.add(const Duration(minutes: 3));
    expect(needsCode(req(ends: newer), ends, renew: false), isTrue); // another staff member made a newer one
    expect(needsCode(req(status: 'sent', ends: ends), ends, renew: false), isFalse); // sent: the same code
    for (final ended in ['verified', 'replaced']) {
      expect(needsCode(req(status: ended, ends: ends), null, renew: true), isFalse, reason: ended);
    }
    // Opened after its code ran out: left alone (the person asks again from the app).
    final ran = now.subtract(const Duration(minutes: 1));
    expect(needsCode(req(ends: ran), null, renew: false), isFalse);
  });

  test('TC-UNIT-109 a code that runs out while its page is open is made again, but not for a request a day old', () {
    final ran = now.subtract(const Duration(seconds: 1));
    expect(otpLive(req(ends: ran), renew: false), isFalse);
    expect(needsCode(req(ends: ran), ran, renew: true), isTrue);
    expect(needsCode(req(status: 'sent', ends: ran), ran, renew: true), isTrue);
    expect(needsCode(req(ends: ran, age: const Duration(days: 2)), ran, renew: true), isFalse);
    expect(needsCode(req(status: 'verified', ends: ran), ran, renew: true), isFalse);
  });
}

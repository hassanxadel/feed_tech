import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/features/profile/domain/account.dart';
import 'package:feedtech/features/profile/domain/business.dart' show signedInRecently;

void main() {
  final now = DateTime(2026, 12, 10, 12);

  test('TC-UNIT-110 linking or unlinking a way in needs a sign-in from the last 5 minutes', () {
    expect(signedInRecently(now.subtract(const Duration(minutes: 4, seconds: 59)), now), isTrue);
    expect(signedInRecently(now.subtract(const Duration(minutes: 5)), now), isFalse);
    expect(signedInRecently(now.subtract(const Duration(days: 3)), now), isFalse);
    expect(signedInRecently(null, now), isFalse, reason: 'Firebase does not know when');
    expect(signedInRecently(now, null), isFalse, reason: 'no fresh token');
    expect(signedInRecently(now.add(const Duration(minutes: 1)), now), isFalse, reason: 'times out of order');
  });
  Access of(AccountStatus s, {DateTime? until}) => accessFor(Account(s, expiresAt: until), now);

  test('TC-UNIT-081 only an active account, with no end or one still ahead, opens the market', () {
    expect(accessFor(null, now), Access.pending);
    expect(of(AccountStatus.pending), Access.pending);
    expect(of(AccountStatus.rejected), Access.rejected);
    expect(of(AccountStatus.active), Access.home);
    expect(of(AccountStatus.active, until: now.add(const Duration(minutes: 1))), Access.home);
  });

  test('TC-UNIT-082 an account past its end or expired is asked to renew; a suspended one is not active', () {
    expect(of(AccountStatus.active, until: now), Access.expired);
    expect(of(AccountStatus.active, until: now.subtract(const Duration(days: 1))), Access.expired);
    expect(of(AccountStatus.expired), Access.expired);
    expect(of(AccountStatus.suspended), Access.inactive);
  });

  test('TC-UNIT-084 days left count calendar days, so an end later today is 0', () {
    expect(daysLeft(DateTime(2026, 12, 10, 23), now), 0);
    expect(daysLeft(DateTime(2026, 12, 11, 1), now), 1);
    expect(daysLeft(DateTime(2026, 12, 13, 9), now), 3);
    expect(daysLeft(DateTime(2027, 1, 10), now), 31);
  });

  test('TC-UNIT-085 the plan reads config/subscription and tolerates missing fields', () {
    final p = Plan.fromMap({
      'planName': 'اشتراك فيد تك الشهري',
      'price': 1800,
      'features': ['أ', 'ب'],
      'instapayUrl': 'https://ipn.eg/S/x',
    });
    expect([p.name, p.price, p.months, p.features, p.instapayUrl], ['اشتراك فيد تك الشهري', 1800, 1, ['أ', 'ب'], 'https://ipn.eg/S/x']);
    expect(Plan.fromMap({}).price, 0);
  });

  test('TC-UNIT-083 an unknown or missing status opens nothing', () {
    expect(Account.statusOf('paid'), AccountStatus.pending);
    expect(Account.statusOf(null), AccountStatus.pending);
    expect(Account.statusOf('suspended'), AccountStatus.suspended);
  });
}

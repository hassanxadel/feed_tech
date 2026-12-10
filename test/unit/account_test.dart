import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/features/profile/domain/account.dart';

void main() {
  final now = DateTime(2026, 12, 10, 12);
  Access of(AccountStatus s, {DateTime? until}) => accessFor(Account(s, expiresAt: until), now);

  test('TC-UNIT-081 only an active account, with no end or one still ahead, opens the market', () {
    expect(accessFor(null, now), Access.pending);
    expect(of(AccountStatus.pending), Access.pending);
    expect(of(AccountStatus.rejected), Access.rejected);
    expect(of(AccountStatus.active), Access.home);
    expect(of(AccountStatus.active, until: now.add(const Duration(minutes: 1))), Access.home);
  });

  test('TC-UNIT-082 an account past its end, expired or suspended is not active', () {
    expect(of(AccountStatus.active, until: now), Access.inactive);
    expect(of(AccountStatus.active, until: now.subtract(const Duration(days: 1))), Access.inactive);
    expect(of(AccountStatus.expired), Access.inactive);
    expect(of(AccountStatus.suspended), Access.inactive);
  });

  test('TC-UNIT-083 an unknown or missing status opens nothing', () {
    expect(Account.statusOf('paid'), AccountStatus.pending);
    expect(Account.statusOf(null), AccountStatus.pending);
    expect(Account.statusOf('suspended'), AccountStatus.suspended);
  });
}

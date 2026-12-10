// Whether a business may use the app. Staff activate it in the dashboard after it signs up (accounts/{uid});
// the security rules enforce the same, so this only decides which screen to show.

enum AccountStatus { pending, active, expired, suspended, rejected }

/// What the app shows: the market, or one of the three waiting screens.
enum Access { home, pending, inactive, rejected }

class Account {
  const Account(this.status, {this.expiresAt});
  final AccountStatus status;
  final DateTime? expiresAt;

  /// An unknown or missing status counts as pending: nothing opens until staff say so.
  static AccountStatus statusOf(Object? s) =>
      AccountStatus.values.firstWhere((v) => v.name == s, orElse: () => AccountStatus.pending);
}

/// [a] null = no account record yet (signed up before staff saw it) = pending.
Access accessFor(Account? a, DateTime now) => switch (a?.status ?? AccountStatus.pending) {
      AccountStatus.pending => Access.pending,
      AccountStatus.rejected => Access.rejected,
      AccountStatus.active when a!.expiresAt == null || a.expiresAt!.isAfter(now) => Access.home,
      _ => Access.inactive, // expired by date or by staff, or suspended
    };

// Whether a business may use the app. It signs up with a WhatsApp code (backend/), then waits as pending until
// staff activate it for the plan's months (accounts/{uid}); the security rules enforce the same, so this only
// decides which screen to show.

enum AccountStatus { pending, active, expired, suspended, rejected }

/// What the app shows: the market, or one of the waiting screens.
enum Access { home, pending, expired, inactive, rejected }

class Account {
  const Account(this.status, {this.expiresAt, this.claimedAt});
  final AccountStatus status;
  final DateTime? expiresAt;

  /// When the business pressed "دفعت" (web app), for staff to check the transfer.
  final DateTime? claimedAt;

  /// An unknown or missing status counts as pending: nothing opens until staff say so.
  static AccountStatus statusOf(Object? s) =>
      AccountStatus.values.firstWhere((v) => v.name == s, orElse: () => AccountStatus.pending);
}

/// [a] null = no account record yet = pending.
Access accessFor(Account? a, DateTime now) => switch (a?.status ?? AccountStatus.pending) {
      AccountStatus.pending => Access.pending,
      AccountStatus.rejected => Access.rejected,
      AccountStatus.active when a!.expiresAt == null || a.expiresAt!.isAfter(now) => Access.home,
      AccountStatus.active || AccountStatus.expired => Access.expired, // the subscription ended
      AccountStatus.suspended => Access.inactive,
    };

/// Whole days until [end], counted by calendar day (ends today = 0).
int daysLeft(DateTime end, DateTime now) =>
    DateTime(end.year, end.month, end.day).difference(DateTime(now.year, now.month, now.day)).inDays;

/// The single plan (config/subscription, edited by the owner in the dashboard; the backend reads the same).
class Plan {
  const Plan({
    this.name = '',
    this.price = 0,
    this.months = 1,
    this.features = const [],
    this.instapayUrl = '',
    this.instapayHandle = '',
    this.supportPhone = '',
    this.supportEmail = '',
  });
  final String name, instapayUrl, instapayHandle, supportPhone, supportEmail;
  final int price, months;
  final List<String> features;

  static Plan fromMap(Map<String, dynamic> m) => Plan(
        name: (m['planName'] as String?) ?? '',
        price: (m['price'] as num?)?.toInt() ?? 0,
        months: (m['months'] as num?)?.toInt() ?? 1,
        features: [for (final f in (m['features'] as List?) ?? const []) '$f'],
        instapayUrl: (m['instapayUrl'] as String?) ?? '',
        instapayHandle: (m['instapayHandle'] as String?) ?? '',
        supportPhone: (m['supportPhone'] as String?) ?? '',
        supportEmail: (m['supportEmail'] as String?) ?? '',
      );
}

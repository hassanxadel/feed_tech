// Whether a business may use the market and the requests. It signs up with a WhatsApp code, then waits as pending
// until staff activate it (accounts/{uid}), for a period or with no end; the security rules enforce the same, so this
// only decides what to show. Home, البورصة and حسابي are open to every account (activation.dart).

enum AccountStatus { pending, active, expired, suspended, rejected }

/// What the app opens: everything (home = active), the free part only (pending, expired), or a wall (staff decisions).
enum Access { home, pending, expired, inactive, rejected }

class Account {
  const Account(this.status, {this.expiresAt, this.requestedAt});
  final AccountStatus status;
  final DateTime? expiresAt;

  /// When the business last opened "اطلب التفعيل على واتساب", for staff ("طلب تفعيل" in the dashboard).
  final DateTime? requestedAt;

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

/// Customer service's contacts, from config/subscription (the owner edits it in the dashboard). The rest of that
/// document (plan, price, payment link) is for the WhatsApp messages sent outside the app; the app never reads it.
class Plan {
  const Plan({this.supportPhone = '', this.supportEmail = ''});
  final String supportPhone, supportEmail;

  static Plan fromMap(Map<String, dynamic> m) => Plan(
        supportPhone: (m['supportPhone'] as String?) ?? '',
        supportEmail: (m['supportEmail'] as String?) ?? '',
      );
}

// What is switched off while the Firebase projects are on the free Spark plan. The code behind each flag
// stays ready: docs/PRODUCTION.md, "Running on Spark", says what to do on Blaze before turning one on.

/// Not const, so a test can turn one on.
abstract final class FeatureFlags {
  /// Uploading the tax card and commercial register for the "موثّق" badge. Free: the photos are kept in
  /// Firestore. While off, staff still give and remove the badge from a business's page in the dashboard.
  static bool papers = true;

  /// After a Blaze upgrade only: new paper photos go to Cloud Storage instead of Firestore
  /// (lib/features/profile/data/verification_store.dart). Pages already sent stay where they are.
  static bool papersInStorage = false;

  /// The monthly subscription in the dashboard: payments recorded by activate and renew (backend/), the price,
  /// and each business's payment history. Reminders before an end come from backend/ /cron/daily.
  static bool subscriptions = true;

  /// Adding and disabling staff from the dashboard. Needs Cloud Functions; while off, use tool/admins.mjs.
  static bool staffFunctions = false;

  /// Who writes the notifications: the app (free plan) or the Cloud Functions (Blaze). Not set here: it is read
  /// live from the Firestore document config/app, `notifications`, so it changes for every installed app at once and
  /// nothing is sent twice. `functions`: they write and push. Anything else: the app writes, and the Apps Script pushes
  /// (`appsScript`, or its older name `app`) or nobody does (`off`). Without the document it stays off
  /// (docs/NOTIFICATIONS.md).
  static bool appNotifies = false;
}

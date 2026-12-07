// What is switched off while the Firebase projects are on the free Spark plan. The code behind each flag
// stays ready: docs/PRODUCTION.md, "Running on Spark", says what to do on Blaze before turning one on.

/// Not const, so a test can turn one on.
abstract final class FeatureFlags {
  /// Uploading the commercial register and tax card. Needs Cloud Storage. While off, staff still give and
  /// remove the "موثّق" badge from a business's page in the dashboard.
  static bool papers = false;

  /// Paid subscriptions in the dashboard (the app itself never limits anyone). The reminder before one ends
  /// needs Cloud Functions.
  static bool subscriptions = false;

  /// Adding and disabling staff from the dashboard. Needs Cloud Functions; while off, use tool/admins.mjs.
  static bool staffFunctions = false;

  /// Who writes the notifications: the app (free plan) or the Cloud Functions (Blaze). Not set here: it is read
  /// live from the Firestore document config/app, `notifications: 'app'` or `'functions'`, so it changes for
  /// every installed app at once and nothing is sent twice. Without the document it stays off.
  static bool appNotifies = false;
}

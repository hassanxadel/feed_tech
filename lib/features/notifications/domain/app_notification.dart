// Notifications. On the free plan the phone that changes the data writes them in the same batch (data/notify.dart); on
// Blaze the Cloud Functions create them (functions/notify.js). A server then pushes each one (docs/NOTIFICATIONS.md).

import 'package:feedtech/features/notifications/domain/reminders.dart';

class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.text,
    required this.kind,
    required this.target,
    required this.read,
    required this.at,
    this.title = '',
  });
  final String id, type, title, text, kind, target;
  final bool read;
  final DateTime at;
}

/// Kinds of phone notifications a business can switch off (Profile → التنبيهات). In-app notifications
/// are always kept. Which type belongs to which key: topicOf in functions/push-payload.js.
const pushTopics = <String, (String, String)>{
  'requests': ('طلبات شراء جديدة', 'عندما يطلب مشترٍ منتجاً تبيعه'),
  'offers': ('العروض والتفاوض', 'عرض جديد، رد بسعر جديد، قبول أو رفض'),
  'prices': ('طلبات الأسعار', 'طلب سعر على إعلانك، أو رد البائع على طلبك'),
  'orders': ('الطلبيات', 'طلبية جديدة وكل تغيير في حالتها'),
  'ads': ('انتهاء الإعلانات', 'قبل انتهاء إعلانك بساعات لتجدده'),
  'searches': ('البحث المحفوظ', 'إعلان جديد يناسب بحثاً حفظته'),
  'account': ('الحساب', 'توثيق الحساب وما يخص حسابك'),
};

abstract class NotificationRepository {
  /// Newest first.
  Stream<List<AppNotification>> watchMine();
  Future<void> markRead(String id);
  Future<void> markAllRead(Iterable<String> ids);

  /// Topics whose phone notifications are off.
  Stream<Set<String>> watchMuted();
  Future<void> setMuted(String topic, bool muted);

  /// Whether this app writes the notifications ([FeatureFlags.appNotifies]).
  Stream<bool> watchAppNotifies();

  /// Writes a reminder to the signed-in business, unless it already has it.
  Future<void> remind(Reminder r);

  /// The one "كمّل بياناتك" of the signed-in business: written, its text changed when something else is missing (it
  /// stays read if it was), or, with null, removed.
  Future<void> setProfileReminder(Reminder? r);
}

/// Whether this phone or browser shows notifications while the app is closed.
enum PushStatus {
  on,

  /// Not asked yet.
  off,

  /// Refused: only the phone's or the browser's settings can change it now.
  blocked,

  /// Safari on an iPhone: only for a site added to the home screen.
  addToHome,
  unsupported,
}

/// Push notifications on this device (Firebase Cloud Messaging).
abstract class PushService {
  Future<PushStatus> status();

  /// Asks the phone for permission and saves this device. Throws when it was allowed but could not be saved.
  Future<PushStatus> enable();

  /// After sign-in: keeps this device's token current; [onOpen] runs when a notification is tapped, also the one that
  /// opened the app.
  Future<void> start({required void Function(String kind, String target, String id) onOpen});
  void stop();

  /// Before sign-out: this phone stops receiving the signed-out account's notifications.
  Future<void> forget();
}

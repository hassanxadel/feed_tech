// In-app notifications. On the free plan the phone that changes the data writes them in the same batch
// (data/notify.dart); on Blaze the Cloud Functions create them (functions/notify.js).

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
/// are always kept. The Cloud Functions use the same keys (topicOf in functions/index.js).
const pushTopics = <String, (String, String)>{
  'requests': ('طلبات شراء جديدة', 'عندما يطلب مشترٍ منتجاً تبيعه'),
  'offers': ('العروض والتفاوض', 'عرض جديد، رد بسعر جديد، قبول أو رفض'),
  'prices': ('طلبات الأسعار', 'طلب سعر على إعلانك، أو رد البائع على طلبك'),
  'orders': ('الطلبيات', 'طلبية جديدة وكل تغيير في حالتها'),
  'ads': ('انتهاء الإعلانات', 'قبل انتهاء إعلانك بساعات لتجدده'),
  'searches': ('البحث المحفوظ', 'إعلان جديد يناسب بحثاً حفظته'),
  'account': ('الحساب', 'توثيق الحساب وما يخص حسابك'),
};

/// The [pushTopics] key of a notification type.
String topicOf(String type) => switch (type) {
      'request' => 'requests',
      'offer' || 'counter' || 'accept' || 'decline' || 'cancel' => 'offers',
      'price-request' || 'price-reply' => 'prices',
      _ when type.startsWith('order') => 'orders',
      'expiry' => 'ads',
      'search' => 'searches',
      _ => 'account',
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
}

/// Phone notifications on this device: pushed by the Cloud Functions (Firebase Cloud Messaging), or shown by
/// the app itself while it still runs.
abstract class PushService {
  Future<bool> allowed();

  /// Asks the phone for permission. Returns null on success, or what the user should do.
  Future<String?> enable();

  /// After sign-in: keeps this phone's token current; [onOpen] runs when a notification is tapped.
  Future<void> start({required void Function(String kind, String target, String id) onOpen});

  /// Shows [n] in the phone's notification list.
  Future<void> show(AppNotification n);
  void stop();

  /// Before sign-out: this phone stops receiving the signed-out account's notifications.
  Future<void> forget();
}

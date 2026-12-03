// In-app notifications. Cloud Functions create them when the data changes (functions/notify.js);
// the app only reads them and marks them read.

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
/// are always kept. The Cloud Functions use the same keys (functions/notify.js, TOPIC_OF).
const pushTopics = <String, (String, String)>{
  'requests': ('طلبات شراء جديدة', 'عندما يطلب مشترٍ منتجاً تبيعه'),
  'offers': ('العروض والتفاوض', 'عرض جديد، رد بسعر جديد، قبول أو رفض'),
  'prices': ('طلبات الأسعار', 'طلب سعر على إعلانك، أو رد البائع على طلبك'),
  'orders': ('الطلبيات', 'طلبية جديدة وكل تغيير في حالتها'),
  'ads': ('انتهاء الإعلانات', 'قبل انتهاء إعلانك بساعات لتجدده'),
  'searches': ('البحث المحفوظ', 'إعلان جديد يناسب بحثاً حفظته'),
  'account': ('الحساب', 'نتيجة التوثيق وموعد انتهاء الاشتراك'),
};

abstract class NotificationRepository {
  /// Newest first.
  Stream<List<AppNotification>> watchMine();
  Future<void> markRead(String id);
  Future<void> markAllRead(Iterable<String> ids);

  /// Topics whose phone notifications are off.
  Stream<Set<String>> watchMuted();
  Future<void> setMuted(String topic, bool muted);
}

/// Phone notifications on this device (Firebase Cloud Messaging).
abstract class PushService {
  Future<bool> allowed();

  /// Asks the phone for permission. Returns null on success, or what the user should do.
  Future<String?> enable();

  /// After sign-in: keeps this phone's token current; [onOpen] runs when a notification is tapped.
  Future<void> start({required void Function(String kind, String target) onOpen});
  void stop();

  /// Before sign-out: this phone stops receiving the signed-out account's notifications.
  Future<void> forget();
}

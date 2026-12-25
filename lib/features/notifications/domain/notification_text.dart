// The sentence of a notification written by another phone. It carries only figures that firestore.rules can
// check, never text, so the reader's phone writes the words. Keep the wording in step with functions/notify.js.

import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/core/utils/formatters.dart';

/// Title and text of a [type]. [product] is the product's name; [toBuyer]: the reader is the buyer.
(String, String) notificationText(
  String type, {
  String company = '',
  String product = '',
  int price = 0,
  int qty = 0,
  bool toBuyer = false,
  String reason = '',
  DateTime? until,
}) {
  final who = company.isEmpty ? 'الطرف الآخر' : company;
  final deal = '${tons(qty)} $product', order = 'طلبية $deal';
  final why = reason.isEmpty ? '' : ' السبب: $reason.';
  // Account notices say "تفعيل", never prices or payment: the phone apps may not point to paying outside the stores.
  final end = until == null ? '' : '${dateText(until)} ${until.year}';
  return switch (type) {
    'offer' when toBuyer => ('عرض جديد على طلبك', '$who يعرض $deal بسعر ${perTon(price)}. اضغط لترى العرض وترد عليه.'),
    'offer' => ('عرض جديد على إعلانك', '$who يعرض ${perTon(price)} لشراء $deal. اضغط لترد عليه.'),
    'counter' => ('رد بسعر جديد', '$who يقترح ${perTon(price)} لـ $deal. اضغط لتقبل أو ترد.'),
    'accept' => (
        'تم قبول العرض',
        '$who وافق على ${perTon(price)} لـ $deal. ${toBuyer ? 'أكمل الطلبية الآن.' : 'سيرسل لك المشتري الطلبية.'}'
      ),
    'decline' => ('تم رفض العرض', '$who رفض العرض على $deal. يمكنك البحث عن عروض أخرى.'),
    'cancel' => ('أُلغي التفاوض', '$who أنهى التفاوض على $deal.'),
    'price-request' => ('طلب سعر على إعلانك', '$who يسأل عن سعر $product. اضغط لترسل له السعر.'),
    'price-reply' => ('وصلك السعر', '$who: سعر $product ${perTon(price)}. اضغط لترى الإعلان وترسل عرضك.'),
    'order-new' => ('طلبية جديدة', '$who أرسل $order بإجمالي ${fmt(price * qty)} جنيه. اضغط لتأكيدها.'),
    'order-confirmed' => ('تم تأكيد طلبيتك', '$who أكد $order. يمكنك الآن رؤية رقم هاتفه للتنسيق.'),
    'order-delivered' => ('تم تسليم الطلبية', 'سجّل $who أن $order تم تسليمها.'),
    'order-cancelled' => ('أُلغيت الطلبية', '$who ألغى $order.'),
    'activated' when until != null => ('تم تفعيل حسابك', 'أهلاً بك في سوق فيد تك. حسابك مفعّل حتى $end.'),
    'activated' => ('تم تفعيل حسابك', 'تم تفعيل حسابك بنجاح، يمكنك الآن تسجيل الدخول.'),
    'renewed' => ('تم تمديد تفعيل حسابك', 'حسابك مفعّل حتى $end.'),
    // The same words everywhere: no price and no call to pay (Google Play payments policy, App Store 3.1.1).
    'renew-soon' => ('حسابك هيحتاج إعادة تفعيل بعد 3 أيام', 'تفعيل حسابك ينتهي يوم $end. كلّمنا على واتساب.'),
    'renew-today' => ('حسابك محتاج إعادة تفعيل النهارده', 'تفعيل حسابك ينتهي اليوم. كلّمنا على واتساب.'),
    'verified' => ('مبروك! تم توثيق حسابك', 'أصبحت علامة "موثّق" تظهر بجانب اسمك وعلى إعلاناتك وعروضك.'),
    'revoked' => (
        'أُزيلت علامة "موثّق"',
        'أُزيلت علامة التوثيق من حسابك.$why${FeatureFlags.papers ? ' يمكنك رفع المستندات مرة أخرى من حسابك.' : ''}'
      ),
    'papers' => (
        'لم نتمكن من توثيق حسابك',
        'راجعنا مستنداتك ولم نتمكن من توثيق حسابك.$why${FeatureFlags.papers ? ' أعد رفع المستندات من حسابك.' : ''}'
      ),
    _ => ('', ''),
  };
}

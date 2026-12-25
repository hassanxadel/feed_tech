// Reads and writes of the admin dashboard. Every change to a business, a subscription or a setting is
// written in one batch with its activity entry: firestore.rules refuse the change without it.

import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'package:feedtech/admin/stats.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/features/catalog/data/firebase_catalog_repository.dart';
import 'package:feedtech/features/notifications/data/notify.dart';
import 'package:feedtech/features/profile/domain/business.dart' show PapersStatus, AuthFailure;
import 'package:feedtech/core/constants/app_constants.dart';
import 'package:feedtech/core/data/backend.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/core/constants/egypt_places.dart';
import 'package:feedtech/core/utils/phone.dart';

export 'package:feedtech/core/data/firebase.dart' show db, Json, Doc, QDoc, watchAppNotifies;
export 'package:feedtech/core/utils/phone.dart' show localPhone;
export 'package:feedtech/features/profile/domain/business.dart' show papers, PapersStatus;

/// A business's papers status from the raw profile and its review record (verification/{uid}).
PapersStatus papersStatus(Json user, Json? review) => user['verified'] == true
    ? PapersStatus.verified
    : switch (review?['status']) { 'pending' => PapersStatus.review, 'rejected' => PapersStatus.rejected, _ => PapersStatus.none };

/// Used only until the owner saves the fee once (tool/admins.mjs also creates settings/app with it).
const defaultFee = 1800;

/// Sign-out after this long without a click, scroll or key press.
const idleLimit = Duration(minutes: 30);

/// The signed-in staff member.
class Staff {
  Staff(this.uid, this.role, this.data);
  static Staff? current;
  static Staff get me => current!;

  final String uid, role;
  final Json data;
  String get name => (data['name'] ?? '') as String;
  String get email => (data['email'] ?? '') as String;
  bool get isOwner => role == 'owner';
  bool get mustChangePassword => data['mustChangePassword'] == true;
  String get roleLabel => roleName(role);

  /// The staff profile of [u], or null when it is not (or no longer) a staff account. The role comes from
  /// the token's custom claim, refreshed here so a role given a minute ago counts.
  static Future<Staff?> load(User u) async {
    final role = (await u.getIdTokenResult(true)).claims?['role'];
    if (role != 'owner' && role != 'manager') return null;
    try {
      final d = await db.doc('admins/${u.uid}').get();
      if (!d.exists || d.data()!['disabled'] == true) return null;
      return Staff(u.uid, role as String, d.data()!);
    } on FirebaseException {
      return null; // rules refuse a disabled or unknown account
    }
  }
}

String roleName(String? role) => switch (role) { 'owner' => 'صاحب التطبيق', 'manager' => 'المدير العام', _ => '' };

/// Adds an activity entry to [b] and returns its id, which the changed document names in `adminLog`.
String addLog(WriteBatch b,
    {required String kind,
    required String action,
    required String target,
    required String targetName,
    String? reason,
    Json? extra}) {
  final ref = db.collection('activity').doc();
  final s = Staff.me;
  b.set(ref, {
    'by': s.uid,
    'byName': s.name,
    'role': s.role,
    'kind': kind,
    'action': action,
    'target': target,
    'targetName': targetName,
    if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    ...?extra,
    'at': FieldValue.serverTimestamp(),
  });
  return ref.id;
}

/// What each logged action is called in the activity log.
const actionNames = {
  'verify': 'توثيق حساب',
  'reject': 'رفض التوثيق',
  'revoke': 'إزالة التوثيق',
  'suspend': 'إيقاف حساب',
  'reactivate': 'إعادة تفعيل حساب',
  'activate': 'تفعيل حساب',
  'extend': 'تمديد تفعيل حساب',
  'refuse': 'رفض طلب تفعيل',
  'add': 'تسجيل اشتراك',
  'cancel': 'إلغاء اشتراك',
  'fee': 'تغيير رسوم الاشتراك',
  'staff-create': 'إضافة مشرف',
  'staff-disable': 'إيقاف مشرف',
  'staff-enable': 'تفعيل مشرف',
  'staff-reset': 'كلمة مرور مؤقتة جديدة لمشرف',
  'hide': 'إخفاء محتوى بعد بلاغ',
  'unhide': 'إظهار محتوى أُخفي',
  'dismiss': 'إغلاق بلاغ بلا مخالفة',
};

// ── Account activation (accounts/{uid}) ─────────────────────────────────────

/// A business's activation record. The staff note lives apart, in accounts/{uid}/staff/note, which only staff read.
class AccountRec {
  AccountRec(this.uid, Json d)
      : status = (d['accountStatus'] as String?) ?? 'pending',
        createdAt = timeOrNull(d['createdAt']),
        activatedAt = timeOrNull(d['activatedAt']),
        expiresAt = timeOrNull(d['expiresAt']),
        activatedBy = d['activatedBy'] as String?,
        updatedAt = timeOrNull(d['statusUpdatedAt']),
        // The old web app's "دفعت" (paymentClaimedAt) counts as a request too.
        requestedAt = timeOrNull(d['activationRequestedAt']) ?? timeOrNull(d['paymentClaimedAt']);
  final String uid, status;
  final String? activatedBy;

  /// requestedAt: when the business last opened "اطلب التفعيل على واتساب" in the app, so staff answer it first.
  final DateTime? createdAt, activatedAt, expiresAt, updatedAt, requestedAt;

  /// Active, but its end has passed: shown and treated as expired until the record is marked.
  bool get overdue => status == 'active' && expiresAt != null && !expiresAt!.isAfter(DateTime.now());
  String get shown => overdue ? 'expired' : status;
  bool endsWithin(Duration d) =>
      shown == 'active' && expiresAt != null && expiresAt!.isBefore(DateTime.now().add(d));

  /// What "activate" means from here: a first activation, an extension, or (owner) a reactivation.
  String get activation => switch (shown) { 'active' => 'extend', 'suspended' || 'rejected' => 'reactivate', _ => 'activate' };

  /// An extension adds to the current end while it is still ahead; anything else starts today.
  DateTime get renewFrom => shown == 'active' && expiresAt != null ? expiresAt! : DateTime.now();
}

const accountStatusNames = {
  'pending': 'في انتظار الدفع',
  'active': 'مفعّل',
  'expired': 'منتهي',
  'suspended': 'موقوف',
  'rejected': 'مرفوض',
};

Stream<List<AccountRec>> watchAccounts() =>
    db.collection('accounts').snapshots().map((q) => [for (final d in q.docs) AccountRec(d.id, d.data())]);

Stream<AccountRec?> watchAccount(String uid) =>
    db.doc('accounts/$uid').snapshots().map((d) => d.exists ? AccountRec(uid, d.data()!) : null);

/// Activate, extend or reactivate until [until], in one batch with its activity entry. Activating and
/// reactivating also tell the business ("تم تفعيل حسابك…"); on Blaze the Cloud Functions push it to the phone.
Future<void> activateAccount(AccountRec a, String name, DateTime until) {
  final action = a.activation;
  final b = db.batch();
  final log = addLog(b,
      kind: 'activation', action: action, target: a.uid, targetName: name, extra: {'until': Timestamp.fromDate(until)});
  b.set(
      db.doc('accounts/${a.uid}'),
      {
        'accountStatus': 'active',
        'activatedAt': action == 'extend' && a.activatedAt != null
            ? Timestamp.fromDate(a.activatedAt!)
            : FieldValue.serverTimestamp(),
        'expiresAt': Timestamp.fromDate(until),
        'activatedBy': Staff.me.uid,
        'statusUpdatedAt': FieldValue.serverTimestamp(),
        'adminLog': log,
      },
      SetOptions(merge: true));
  if (action != 'extend') {
    addNotification(b, '${a.uid}_$log', to: a.uid, type: 'activated', kind: 'account', target: a.uid, figures: const {});
  }
  return b.commit();
}

/// Owner only: [status] 'suspended' or 'rejected'. The business sees the matching waiting screen at once;
/// suspending also takes its live ads off the market.
Future<void> stopAccount(AccountRec a, String name, String status, {String reason = '', ReportRec? report}) async {
  final b = db.batch();
  final log = addLog(b,
      kind: 'activation',
      action: status == 'suspended' ? 'suspend' : 'refuse',
      target: a.uid,
      targetName: name,
      reason: reason);
  if (report != null) b.update(db.doc('reports/${report.id}'), {'status': 'suspended', ..._handled(log)});
  b.set(db.doc('accounts/${a.uid}'),
      {'accountStatus': status, 'statusUpdatedAt': FieldValue.serverTimestamp(), 'adminLog': log}, SetOptions(merge: true));
  if (status == 'suspended') {
    final now = DateTime.now();
    for (final ad in (await db.collection('ads').where('sellerId', isEqualTo: a.uid).get()).docs) {
      if (timeOrNull(ad.data()['expiresAt'])?.isAfter(now) ?? false) {
        b.update(ad.reference, {'expiresAt': FieldValue.serverTimestamp()});
      }
    }
  }
  await b.commit();
}

// ── Reports (App Store guideline 1.2) ──────────────────────────────────────────────────────────────────────────

class ReportRec {
  ReportRec(this.id, Json d)
      : type = (d['type'] ?? '') as String,
        target = (d['target'] ?? '') as String,
        owner = (d['owner'] ?? '') as String,
        reason = (d['reason'] ?? '') as String,
        note = (d['note'] ?? '') as String,
        status = (d['status'] as String?) ?? 'open',
        at = timeOrNull(d['at']);
  final String id, type, target, owner, reason, note, status;
  final DateTime? at;
  bool get open => status == 'open';

  /// The ad or request it is about; null for a report about a business.
  String? get path => switch (type) { 'ad' => 'ads/$target', 'request' => 'requests/$target', _ => null };
}

const reportReasons = {
  'spam': 'مزعج أو مكرر',
  'fraud': 'احتيال أو نصب',
  'offensive': 'محتوى أو ألفاظ مسيئة',
  'fake': 'بيانات أو أسعار غير حقيقية',
  'other': 'سبب آخر',
};
const reportTypes = {'ad': 'إعلان', 'request': 'طلب شراء', 'user': 'نشاط تجاري'};
const reportStatuses = {'open': 'جديد', 'hidden': 'أُخفي', 'dismissed': 'لا مخالفة', 'suspended': 'أوقف الحساب'};

Stream<List<ReportRec>> watchReports() => db
    .collection('reports')
    .orderBy('at', descending: true)
    .limit(300)
    .snapshots()
    .map((q) => [for (final d in q.docs) ReportRec(d.id, d.data())]);

Json _handled(String log) =>
    {'handledBy': Staff.me.uid, 'handledAt': FieldValue.serverTimestamp(), 'adminLog': log};

/// Takes the reported ad or request off the market (its owner still sees it, marked hidden), or closes the report
/// as no violation. Logged against the owner, in one batch the rules check.
Future<void> decideReport(ReportRec r, String ownerName, {required bool hide}) async {
  final b = db.batch();
  final log = addLog(b,
      kind: 'moderation', action: hide ? 'hide' : 'dismiss', target: r.owner, targetName: ownerName, extra: {'item': r.path ?? 'users/${r.owner}'});
  if (hide) b.update(db.doc(r.path!), {'hidden': true, 'adminLog': log});
  b.update(db.doc('reports/${r.id}'), {'status': hide ? 'hidden' : 'dismissed', ..._handled(log)});
  await b.commit();
}

/// Puts back an ad or request that was hidden by mistake.
Future<void> unhide(ReportRec r, String ownerName) async {
  final b = db.batch();
  final log = addLog(b, kind: 'moderation', action: 'unhide', target: r.owner, targetName: ownerName, extra: {'item': r.path});
  b.update(db.doc(r.path!), {'hidden': false, 'adminLog': log});
  await b.commit();
}

Future<String> loadNote(String uid) async =>
    ((await db.doc('accounts/$uid/staff/note').get()).data()?['statusNote'] as String?) ?? '';

Future<void> saveNote(String uid, String note) => db
    .doc('accounts/$uid/staff/note')
    .set({'statusNote': note.trim(), 'by': Staff.me.uid, 'at': FieldValue.serverTimestamp()});

/// Marks active accounts whose end has passed as expired; the dashboard runs it when it opens (on Blaze the
/// daily Cloud Function does too). The rules already block them from that moment, so this only updates the label.
Future<void> sweepExpired() async {
  final q = await db.collection('accounts').where('accountStatus', isEqualTo: 'active').get();
  for (final d in q.docs) {
    if (!AccountRec(d.id, d.data()).overdue) continue;
    await d.reference
        .update({'accountStatus': 'expired', 'statusUpdatedAt': FieldValue.serverTimestamp()})
        .catchError((Object e) => debugPrint('expire ${d.id}: $e')); // e.g. this computer's clock runs ahead
  }
}

// ── Sign-up codes sent by hand (docs/MANUAL_OTP.md) ─────────────────────────

/// How long a code stays good (firestore.rules accept 25 to 35 minutes).
const otpValidity = Duration(minutes: 30);

/// A request for a sign-up code (otpRequests/{id}), asked from the app while signed in anonymously.
class OtpReq {
  OtpReq(this.id, Json d)
      : phone = (d['phone'] ?? '') as String,
        status = (d['status'] as String?) ?? 'pending',
        createdAt = timeOrNull(d['createdAt']),
        expiresAt = timeOrNull(d['expiresAt']),
        sentAt = timeOrNull(d['sentAt']);
  final String id, phone, status;
  final DateTime? createdAt, expiresAt, sentAt;

  /// Its code was made and has run out, or nobody made one within a day.
  bool get late =>
      (expiresAt != null && !expiresAt!.isAfter(DateTime.now())) ||
      (expiresAt == null && createdAt != null && DateTime.now().difference(createdAt!) > const Duration(days: 1));

  /// Still waiting for staff or for the business: no code yet, or a code not yet used and still good.
  bool get open => const ['pending', 'emailed', 'coded', 'sent'].contains(status) && !late;

  /// Waiting for staff: nobody has sent its code yet.
  bool get waiting => open && status != 'sent';
  String get shown => open ? status : (status == 'verified' || status == 'replaced' ? status : 'expired');
}

const otpStatusNames = {
  'pending': 'جديد',
  'emailed': 'الكود جاهز (بالبريد)',
  'coded': 'الكود جاهز',
  'sent': 'اتبعت',
  'verified': 'تم التفعيل',
  'replaced': 'طلب أحدث',
  'expired': 'انتهى',
};

/// The newest requests first: the page and the badge. shortcut: the newest 300 only; "تنظيف" keeps it short.
Stream<List<OtpReq>> watchOtpRequests() => db
    .collection('otpRequests')
    .orderBy('createdAt', descending: true)
    .limit(300)
    .snapshots()
    .map((q) => [for (final d in q.docs) OtpReq(d.id, d.data())]);

Stream<OtpReq?> watchOtpRequest(String id) =>
    db.doc('otpRequests/$id').snapshots().map((d) => d.exists ? OtpReq(id, d.data()!) : null);

/// 6 digits from the browser's cryptographic random source (crypto.getRandomValues).
String newOtpCode() {
  final r = Random.secure();
  return [for (var i = 0; i < 6; i++) r.nextInt(10)].join();
}

/// The message staff send on WhatsApp.
String otpMessage(String code) =>
    'كود تفعيل حسابك في فيد تك هو: $code. صالح لمدة ${otpValidity.inMinutes} دقيقة. متشاركهوش مع أي حد.';

/// The WhatsApp link with the message: https://wa.me/20xxxxxxxxxx?text=… (digits only: 20, no +, no leading 0).
/// wa.me, not whatsapp://, so Android offers WhatsApp or WhatsApp Business, and a laptop opens WhatsApp Web.
Uri otpWhatsApp(OtpReq r, String code) => whatsappWebUri(intlDigits(r.phone)!, otpMessage(code));

/// Still to be sent: waiting, or (with [renew], once its page saw it waiting) its code ran out there today.
bool otpLive(OtpReq r, {required bool renew}) =>
    r.open ||
    (renew &&
        const ['pending', 'emailed', 'coded', 'sent'].contains(r.status) &&
        (r.createdAt == null || DateTime.now().difference(r.createdAt!) < const Duration(days: 1)));

/// The request's page must get its code (codeFor) before any tap: it holds none, or one that ran out, or one a newer
/// code replaced (another staff member, or the Apps Script). [held]: when the code the page holds ends.
bool needsCode(OtpReq r, DateTime? held, {required bool renew}) =>
    otpLive(r, renew: renew) &&
    (held == null ||
        !held.isAfter(DateTime.now()) ||
        r.expiresAt == null ||
        r.expiresAt!.difference(held).abs() > const Duration(seconds: 1));

/// The request's code and when it ends: the one already made while it is still good and unused, otherwise a new
/// one, in one transaction (two staff members, or the Apps Script, never make two). A new code starts the tries again.
Future<({String code, DateTime ends})> codeFor(OtpReq r) => db.runTransaction((t) async {
      final ref = db.doc('otpSecrets/${r.id}');
      final s = (await t.get(ref)).data();
      final ends = timeOrNull(s?['expiresAt']);
      if (s != null && s['used'] != true && ends != null && ends.isAfter(DateTime.now())) {
        return (code: s['code'] as String, ends: ends);
      }
      final code = newOtpCode();
      final until = Timestamp.fromDate(DateTime.now().add(otpValidity));
      t.set(ref, {
        'code': code,
        'phone': r.phone,
        'expiresAt': until,
        'attempts': 0,
        'used': false,
        'by': Staff.me.uid,
        'at': FieldValue.serverTimestamp(),
      });
      t.delete(db.doc('otpAttempts/${r.id}'));
      t.update(db.doc('otpRequests/${r.id}'), {'status': 'coded', 'expiresAt': until, 'codeAt': FieldValue.serverTimestamp()});
      return (code: code, ends: until.toDate());
    });

/// "اتبعت": the code went out on WhatsApp; the business sees it in the app at once.
Future<void> markOtpSent(String id) =>
    db.doc('otpRequests/$id').update({'status': 'sent', 'sentAt': FieldValue.serverTimestamp()});

/// "تنظيف": requests that ended more than a day ago, with their codes and tries. Returns how many.
Future<int> cleanUpOtp() async {
  final dayAgo = DateTime.now().subtract(const Duration(days: 1));
  final old = await db.collection('otpRequests').where('createdAt', isLessThan: Timestamp.fromDate(dayAgo)).get();
  final done = [for (final d in old.docs) if (!OtpReq(d.id, d.data()).open) d.id];
  for (var i = 0; i < done.length; i += 150) {
    final b = db.batch();
    for (final id in done.skip(i).take(150)) {
      b
        ..delete(db.doc('otpRequests/$id'))
        ..delete(db.doc('otpSecrets/$id'))
        ..delete(db.doc('otpAttempts/$id'));
    }
    await b.commit();
  }
  return done.length;
}

// ── Businesses ──────────────────────────────────────────────────────────────

String company(Json u) => ((u['company'] ?? '') as String).isEmpty ? 'بدون اسم' : u['company'] as String;
String kindName(Json u) => [for (final k in kindsOf(u)) kinds[k]?.label ?? ''].join('، ');
String govName(Json u) => (u['gov'] as String?) ?? govOf((u['area'] ?? '') as String);
DateTime? timeOrNull(Object? v) => v is Timestamp ? v.toDate() : null;

/// Phone numbers of every business, by uid (staff may read users/{uid}/private/contact).
Future<Map<String, String>> loadPhones() async {
  final s = await db.collectionGroup('private').orderBy('phone').get();
  return {for (final d in s.docs) d.reference.parent.parent!.id: (d.data()['phone'] ?? '') as String};
}

/// Verify, reject, or remove the badge. The business is told in the app in the same batch, then on WhatsApp.
/// The badge (verified, verifiedAt) goes on the public profile; the decision, signed by this staff member, and its
/// reason stay in the private verification/{uid}. A removed badge counts as refused, so the business can send
/// its papers again.
Future<void> decidePapers(String uid, String name, {required String action, String reason = ''}) async {
  final approve = action == 'verify';
  final b = db.batch();
  final log = addLog(b, kind: 'verification', action: action, target: uid, targetName: name, reason: reason);
  final now = FieldValue.serverTimestamp();
  b.update(db.doc('users/$uid'),
      {'verified': approve, 'verifiedAt': approve ? now : FieldValue.delete(), 'adminLog': log});
  b.set(
      db.doc('verification/$uid'),
      {
        'status': approve ? 'approved' : 'rejected',
        'decidedAt': now,
        'decidedBy': Staff.me.uid,
        'rejectReason': approve ? FieldValue.delete() : reason.trim(),
        'adminLog': log,
      },
      SetOptions(merge: true));
  addNotification(b, '${uid}_$log',
      to: uid,
      type: const {'verify': 'verified', 'reject': 'papers', 'revoke': 'revoked'}[action]!,
      kind: 'verification',
      target: uid,
      figures: {if (!approve) 'reason': reason.trim()});
  await b.commit();
  if (!AppEnv.usesBackend) return; // codes sent by hand: no backend, staff write on WhatsApp themselves
  // And on WhatsApp, through the backend (backend/src/admin.mjs). Extra: the decision is saved either way.
  try {
    final token = await FirebaseAuth.instance.currentUser!.getIdToken();
    await Backend().post('/admin/papers-notice', {'uid': uid, 'log': log}, idToken: token);
  } catch (e) {
    debugPrint('papers notice: $e');
  }
}

/// A business's logged decisions, newest first ([papersOnly]: only verification decisions). The head manager
/// may only read verification entries, so the query has to say so for the rules to allow it.
Future<List<Json>> historyOf(String uid, {bool papersOnly = false}) async {
  Query<Json> q = db.collection('activity').where('target', isEqualTo: uid);
  if (papersOnly || !Staff.me.isOwner) q = q.where('kind', isEqualTo: 'verification');
  final list = [for (final d in (await q.get()).docs) d.data()];
  DateTime at(Json e) => timeOrNull(e['at']) ?? DateTime(2000);
  return list..sort((a, b) => at(b).compareTo(at(a)));
}

// ── Subscriptions ───────────────────────────────────────────────────────────

const plans = {1: 'شهري', 3: '3 أشهر', 6: '6 أشهر', 12: 'سنوي'};

Sub subOf(Json d) => Sub(
      uid: d['uid'] as String,
      start: timeOrNull(d['start']) ?? DateTime(2000),
      end: timeOrNull(d['end']) ?? DateTime(2000),
      months: (d['months'] ?? 1) as int,
      monthly: (d['monthly'] ?? 0) as int,
      cancelled: d['cancelled'] == true,
    );

const subStatusNames = {
  SubStatus.active: 'نشط',
  SubStatus.expired: 'منتهي',
  SubStatus.upcoming: 'لم يبدأ',
  SubStatus.cancelled: 'ملغي',
};

/// Owner only: records a payment. The amount is the current fee × the plan's months.
Future<void> addSubscription(String uid, Json user, String phone,
    {required int months, required DateTime start, required int fee}) {
  final b = db.batch();
  final name = company(user);
  final log = addLog(b,
      kind: 'subscription',
      action: 'add',
      target: uid,
      targetName: name,
      extra: {'amount': fee * months, 'months': months});
  b.set(db.collection('subscriptions').doc(), {
    'uid': uid,
    'company': name,
    'name': (user['name'] ?? '') as String,
    'phone': phone,
    'gov': govName(user),
    'months': months,
    'start': Timestamp.fromDate(start),
    'end': Timestamp.fromDate(plusMonths(start, months)),
    'monthly': fee,
    'amount': fee * months,
    'cancelled': false,
    'createdBy': Staff.me.uid,
    'createdAt': FieldValue.serverTimestamp(),
    'adminLog': log,
  });
  return b.commit();
}

/// Owner only: a wrong entry is cancelled (kept for the record) and stops counting in the numbers.
Future<void> cancelSubscription(QDoc s, String reason) {
  final b = db.batch();
  final d = s.data();
  final log = addLog(b,
      kind: 'subscription',
      action: 'cancel',
      target: d['uid'] as String,
      targetName: (d['company'] ?? '') as String,
      reason: reason);
  b.update(s.reference, {'cancelled': true, 'adminLog': log});
  return b.commit();
}

// ── Settings ────────────────────────────────────────────────────────────────

/// The monthly price, from the plan (config/subscription), which the app and the backend read too.
Future<int> loadFee() async => ((await db.doc('config/subscription').get()).data()?['price'] as num?)?.toInt() ?? defaultFee;

/// Owner only. Past revenue keeps the fee each subscription was paid at.
Future<void> saveFee(int from, int to) {
  final b = db.batch();
  final log = addLog(b,
      kind: 'settings',
      action: 'fee',
      target: 'config',
      targetName: 'سعر الاشتراك الشهري',
      extra: {'from': from, 'to': to});
  b.set(db.doc('config/subscription'), {'price': to, 'updatedAt': FieldValue.serverTimestamp(), 'adminLog': log},
      SetOptions(merge: true));
  return b.commit();
}

/// Activate (+ the plan's months), renew (from the current end if still ahead, else from today) or reject, through
/// the backend (backend/src/admin.mjs): it checks the staff role, records the payment and the log, and tells the
/// business in the app and on WhatsApp. False when the decision was saved but the WhatsApp message failed.
Future<bool> staffDecide(String action, String uid, {String reason = ''}) async {
  if (!AppEnv.usesBackend) {
    await _decideHere(action, uid, reason);
    return false; // no WhatsApp message: staff send it themselves
  }
  final token = await FirebaseAuth.instance.currentUser!.getIdToken();
  final r = await Backend().post('/admin/$action', {'uid': uid, if (reason.isNotEmpty) 'reason': reason}, idToken: token);
  return r['whatsapp'] != 'failed';
}

/// Without the backend (codes sent by hand, docs/MANUAL_OTP.md): the same decision as backend/src/admin.mjs, in one
/// transaction that firestore.rules check: the log entry, the account, the payment record and the in-app notice.
Future<void> _decideHere(String action, String uid, String reason) async {
  const from = {'activate': ['pending', 'rejected', 'expired'], 'renew': ['active', 'expired'], 'reject': ['pending', 'expired']};
  const logged = {'activate': 'activate', 'renew': 'extend', 'reject': 'refuse'};
  final plan = (await db.doc('config/subscription').get()).data() ?? const <String, Object?>{};
  final months = (plan['months'] as num?)?.toInt() ?? 1, price = (plan['price'] as num?)?.toInt() ?? 0;
  if (action != 'reject' && price <= 0) throw const AuthFailure('not-configured');
  final phone = ((await db.doc('users/$uid/private/contact').get()).data()?['phone'] ?? '') as String;
  final accRef = db.doc('accounts/$uid'), userRef = db.doc('users/$uid'), log = db.collection('activity').doc();
  final s = Staff.me, now = FieldValue.serverTimestamp();
  try {
    await db.runTransaction((t) async {
      final acc = await t.get(accRef), user = await t.get(userRef);
      if (!user.exists) throw const AuthFailure('no-profile');
      final a = AccountRec(uid, acc.data() ?? const {});
      if (!from[action]!.contains(a.shown)) throw const AuthFailure('wrong-status');
      final u = user.data()!, name = company(u);
      final entry = {'by': s.uid, 'byName': s.name, 'role': s.role, 'kind': 'activation', 'action': logged[action],
          'target': uid, 'targetName': name, 'at': now};
      if (action == 'reject') {
        t.set(log, {...entry, if (reason.trim().isNotEmpty) 'reason': reason.trim()});
        t.set(accRef, {'accountStatus': 'rejected', 'statusUpdatedAt': now, 'adminLog': log.id}, SetOptions(merge: true));
        return;
      }
      // Renewing a running subscription adds to its end; anything else starts today.
      final start = action == 'renew' ? a.renewFrom : DateTime.now();
      final until = Timestamp.fromDate(plusMonths(start, months));
      t.set(log, {...entry, 'until': until, 'amount': price * months});
      t.set(
          accRef,
          {
            'accountStatus': 'active',
            'activatedAt': action == 'renew' && a.activatedAt != null ? Timestamp.fromDate(a.activatedAt!) : now,
            'activatedBy': s.uid,
            'expiresAt': until,
            'statusUpdatedAt': now,
            'adminLog': log.id,
          },
          SetOptions(merge: true));
      t.set(db.collection('subscriptions').doc(), {
        'uid': uid, 'company': name, 'name': (u['name'] ?? '') as String, 'phone': phone, 'gov': govName(u),
        'months': months, 'start': Timestamp.fromDate(start), 'end': until, 'monthly': price, 'amount': price * months,
        'cancelled': false, 'createdBy': s.uid, 'createdAt': now, 'adminLog': log.id,
      });
      if (FeatureFlags.appNotifies) {
        t.set(db.doc('notifications/${uid}_${log.id}'), {
          'to': uid, 'from': s.uid, 'type': action == 'renew' ? 'renewed' : 'activated', 'kind': 'account',
          'target': uid, 'until': until, 'read': false, 'at': now,
        });
      }
    });
  } on FirebaseException catch (e) {
    throw AuthFailure(e.code == 'permission-denied' ? 'not-staff' : e.code);
  }
}

/// The backend's refusals in staff words (lib/core/data/backend.dart throws them with their code).
String? staffDecisionProblem(Object e) => e is AuthFailure
    ? switch (e.code) {
        'not-staff' || 'not-signed-in' => 'ليست لديك صلاحية لهذا الإجراء.',
        'wrong-status' => 'حالة الحساب تغيّرت في هذه الأثناء. حدّث الصفحة.',
        'no-profile' => 'لم يكمل صاحب الحساب بيانات شركته بعد.',
        'not-configured' => 'إعدادات الاشتراك أو الخادم غير مكتملة (docs/PRODUCTION.md).',
        'network-request-failed' => 'تعذّر الوصول إلى الخادم. تأكد من الاتصال ثم حاول مرة أخرى.',
        _ => null,
      }
    : null;

// ── Everything the numbers and tables need ──────────────────────────────────

/// One read of the marketplace, kept for the session until someone presses "تحديث".
/// shortcut: reads whole collections, fine for a few thousand businesses; move the counts into
/// Cloud Functions totals when the reads become slow or costly.
class Snapshot {
  Snapshot._(this.at, this.users, this.reviews, this.phones, this.subDocs, this.ads, this.requests, this.negotiations,
      this.orders, this.accounts)
      : subs = [for (final d in subDocs) subOf(d.data())];
  final DateTime at;
  final Map<String, Json> users;
  final Map<String, Json> reviews; // verification/{uid} without its pages: status, numbers, decision
  final Map<String, AccountRec> accounts; // accounts/{uid}: activation
  final Map<String, String> phones;
  final List<QDoc> subDocs, ads, requests, negotiations, orders;
  final List<Sub> subs;

  static Future<Snapshot>? _cache;

  static Future<Snapshot> get({bool fresh = false}) {
    if (fresh || _cache == null) {
      final f = _load();
      _cache = f;
      f.then((_) {}, onError: (_) => identical(_cache, f) ? _cache = null : null); // a failed read is retried next time
    }
    return _cache!;
  }

  static void forget() => _cache = null;

  static Future<Snapshot> _load() async {
    if (Catalog.all.isEmpty) await FirebaseCatalogRepository().load();
    final r = await Future.wait([
      for (final c in ['users', 'subscriptions', 'ads', 'requests', 'negotiations', 'orders', 'verification', 'accounts'])
        db.collection(c).get(),
    ]);
    return Snapshot._(
        DateTime.now(),
        {for (final d in r[0].docs) d.id: d.data()},
        {for (final d in r[6].docs) d.id: d.data()},
        await loadPhones(),
        r[1].docs,
        r[2].docs,
        r[3].docs,
        r[4].docs,
        r[5].docs,
        {for (final d in r[7].docs) d.id: AccountRec(d.id, d.data())});
  }

  String phoneOf(String uid) => localPhone(phones[uid]);
  Json reviewOf(String uid) => reviews[uid] ?? const {};
  AccountRec accountOf(String uid) => accounts[uid] ?? AccountRec(uid, const {});
}

/// Bumped after "تحديث" and after every staff action, so open pages read the new numbers.
final dataVersion = ValueNotifier(0);

void refreshData() {
  Snapshot.get(fresh: true);
  dataVersion.value++;
}

String materialName(Object? id) => id is String ? Catalog.byId(id).name : '';

/// Reasons offered when refusing papers (a written one is always possible too).
const rejectReasons = [
  'صورة غير واضحة',
  'المستند منتهي الصلاحية',
  'البيانات غير مطابقة لبيانات الحساب',
  'مستند ناقص',
];

// ── Staff accounts (Cloud Functions, Blaze plan) ────────────────────────────

/// Calls a staff function (functions/index.js). Throws [FirebaseFunctionsException].
Future<Json> callStaff(String name, Json data) async => Map<String, dynamic>.from(
    (await FirebaseFunctions.instance.httpsCallable(name).call<Object?>(data)).data as Map? ?? {});

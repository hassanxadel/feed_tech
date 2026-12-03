// Reads and writes of the admin dashboard. Every change to a business, a subscription or a setting is
// written in one batch with its activity entry: firestore.rules refuse the change without it.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import 'package:feedtech/admin/stats.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/features/catalog/data/firebase_catalog_repository.dart';
import 'package:feedtech/features/profile/domain/business.dart' show papers, PapersStatus;
import 'package:feedtech/core/constants/app_constants.dart';
import 'package:feedtech/core/constants/egypt_places.dart';

export 'package:feedtech/core/data/firebase.dart' show db, Json, Doc, QDoc;
export 'package:feedtech/features/profile/domain/business.dart' show papers, PapersStatus;

/// A business's papers status from the raw profile and its private review record.
PapersStatus papersStatus(Json user, Json? review) => user['verified'] == true
    ? PapersStatus.verified
    : switch (review?['papers']) { 'sent' => PapersStatus.review, 'rejected' => PapersStatus.rejected, _ => PapersStatus.none };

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
  'add': 'تسجيل اشتراك',
  'cancel': 'إلغاء اشتراك',
  'fee': 'تغيير رسوم الاشتراك',
  'staff-create': 'إضافة مشرف',
  'staff-disable': 'إيقاف مشرف',
  'staff-enable': 'تفعيل مشرف',
  'staff-reset': 'كلمة مرور مؤقتة جديدة لمشرف',
};

// ── Businesses ──────────────────────────────────────────────────────────────

String company(Json u) => ((u['company'] ?? '') as String).isEmpty ? 'بدون اسم' : u['company'] as String;
String kindName(Json u) => kinds[kindOf(u)]?.label ?? '';
String govName(Json u) => (u['gov'] as String?) ?? govOf((u['area'] ?? '') as String);
DateTime? timeOrNull(Object? v) => v is Timestamp ? v.toDate() : null;

/// Phone numbers of every business, by uid (staff may read users/{uid}/private/contact).
Future<Map<String, String>> loadPhones() async {
  final s = await db.collectionGroup('private').orderBy('phone').get();
  return {for (final d in s.docs) d.reference.parent.parent!.id: (d.data()['phone'] ?? '') as String};
}

/// "+201000000002" as Egyptians write it: 01000000002.
String localPhone(String? p) => p == null || p.isEmpty ? '' : (p.startsWith('+20') ? '0${p.substring(3)}' : p);

/// Verify, reject, or remove the badge. The business gets an in-app notification (and a push on Blaze).
/// The badge goes on the public profile; the decision and its reason stay in the private moderation/{uid}.
Future<void> decidePapers(String uid, String name, {required String action, String reason = ''}) {
  final approve = action == 'verify';
  final b = db.batch();
  final log = addLog(b, kind: 'verification', action: action, target: uid, targetName: name, reason: reason);
  b.update(db.doc('users/$uid'), {'verified': approve, 'adminLog': log});
  b.set(
      db.doc('moderation/$uid'),
      {
        'papers': approve ? 'approved' : 'rejected',
        'papersReason': approve ? FieldValue.delete() : reason.trim(),
        'adminLog': log,
      },
      SetOptions(merge: true));
  b.set(db.collection('notifications').doc(), {
    'to': uid,
    'from': Staff.me.uid,
    'type': approve ? 'verified' : 'papers',
    'text': switch (action) {
      'verify' => 'مبروك! تم توثيق حسابك، وأصبحت علامة "موثّق" تظهر بجانب اسمك وعلى إعلاناتك وعروضك',
      'revoke' => 'أُزيلت علامة "موثّق" من حسابك. السبب: ${reason.trim()}. يمكنك رفع المستندات مرة أخرى من حسابك',
      _ => 'لم نتمكن من توثيق حسابك. السبب: ${reason.trim()}. أعد رفع المستندات من حسابك',
    },
    'kind': 'profile',
    'target': uid,
    'read': false,
    'at': FieldValue.serverTimestamp(),
  });
  return b.commit();
}

/// Owner only. Suspending also takes the business's live ads off the market.
Future<void> setSuspended(String uid, String name, {required bool suspend, String reason = ''}) async {
  final b = db.batch();
  final log = addLog(b,
      kind: 'account', action: suspend ? 'suspend' : 'reactivate', target: uid, targetName: name, reason: reason);
  b.update(db.doc('users/$uid'), {'suspended': suspend, 'adminLog': log});
  b.set(db.doc('moderation/$uid'), {'suspendReason': suspend ? reason.trim() : FieldValue.delete(), 'adminLog': log},
      SetOptions(merge: true));
  if (suspend) {
    final now = DateTime.now();
    for (final a in (await db.collection('ads').where('sellerId', isEqualTo: uid).get()).docs) {
      if (timeOrNull(a.data()['expiresAt'])?.isAfter(now) ?? false) {
        b.update(a.reference, {'expiresAt': FieldValue.serverTimestamp()});
      }
    }
  }
  await b.commit();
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

// ── Documents ───────────────────────────────────────────────────────────────

/// A paper in Cloud Storage: its download link and type, or null when it was never uploaded.
Future<({String url, String type, DateTime? at})?> paperFile(String uid, String key) async {
  final ref = FirebaseStorage.instance.ref('verification/$uid/$key');
  try {
    final meta = await ref.getMetadata();
    return (url: await ref.getDownloadURL(), type: meta.contentType ?? '', at: meta.updated);
  } on FirebaseException catch (e) {
    if (e.code == 'object-not-found') return null;
    rethrow;
  }
}

List<String> get paperKeys => papers.keys.toList();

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

Future<int> loadFee() async => ((await db.doc('settings/app').get()).data()?['fee'] as int?) ?? defaultFee;

/// Owner only. Past revenue keeps the fee each subscription was paid at.
Future<void> saveFee(int from, int to) {
  final b = db.batch();
  final log = addLog(b,
      kind: 'settings',
      action: 'fee',
      target: 'settings',
      targetName: 'رسوم الاشتراك الشهري',
      extra: {'from': from, 'to': to});
  b.set(db.doc('settings/app'), {'fee': to, 'updatedAt': FieldValue.serverTimestamp(), 'adminLog': log});
  return b.commit();
}

// ── Everything the numbers and tables need ──────────────────────────────────

/// One read of the marketplace, kept for the session until someone presses "تحديث".
/// shortcut: reads whole collections, fine for a few thousand businesses; move the counts into
/// Cloud Functions totals when the reads become slow or costly.
class Snapshot {
  Snapshot._(this.at, this.users, this.reviews, this.phones, this.subDocs, this.ads, this.requests, this.negotiations,
      this.orders)
      : subs = [for (final d in subDocs) subOf(d.data())];
  final DateTime at;
  final Map<String, Json> users;
  final Map<String, Json> reviews; // moderation/{uid}: papers status and staff reasons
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
      for (final c in ['users', 'subscriptions', 'ads', 'requests', 'negotiations', 'orders', 'moderation'])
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
        r[5].docs);
  }

  String phoneOf(String uid) => localPhone(phones[uid]);
  Json reviewOf(String uid) => reviews[uid] ?? const {};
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
  'صورة المستند غير واضحة',
  'المستند منتهي الصلاحية',
  'الاسم في المستند لا يطابق اسم النشاط في الحساب',
  'المستند المرفوع ليس السجل التجاري أو البطاقة الضريبية',
];

// ── Staff accounts (Cloud Functions, Blaze plan) ────────────────────────────

/// Calls a staff function (functions/index.js). Throws [FirebaseFunctionsException].
Future<Json> callStaff(String name, Json data) async => Map<String, dynamic>.from(
    (await FirebaseFunctions.instance.httpsCallable(name).call<Object?>(data)).data as Map? ?? {});

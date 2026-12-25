// A business's profile, its verification review, and the sign-in and profile repositories.

import 'dart:typed_data';

import 'package:feedtech/core/utils/validators.dart';
import 'package:feedtech/features/profile/domain/account.dart';

/// The public profile (`users/{uid}`), which every app user may read.
class Business {
  const Business({
    required this.id,
    this.company = '',
    this.name = '',
    this.area = '',
    this.gov = '',
    this.logo,
    this.kinds = const ['trader'],
    this.role = 'both',
    this.verified = false,
    this.suspended = false,
    this.materials = const [],
    this.gallery = const [],
    this.years = 0,
    this.about = '',
  });
  static const empty = Business(id: '');

  final String id, company, name, area, gov, role, about;
  final String? logo;
  final bool verified, suspended;
  final List<String> materials, gallery;
  final int years;

  /// Factory, trader and/or supplier: one or more (sign-up asks "من أنت؟" with several answers allowed).
  final List<String> kinds;

  /// The first of [kinds], for the avatar's icon and the questions worded for one kind.
  String get kind => kinds.isEmpty ? 'trader' : kinds.first;

  bool get sells => role != 'buy';
  bool get buys => role != 'sell';
}

/// What the sign-up and edit forms send.
class BusinessInput {
  const BusinessInput({
    required this.company,
    required this.name,
    required this.kinds,
    required this.role,
    required this.area,
    required this.gov,
    required this.materials,
    this.logo,
    this.years = 0,
    this.about = '',
  });
  final String company, name, role, area, gov, about;
  final String? logo;
  final List<String> materials, kinds;
  final int years;
  String get kind => kinds.isEmpty ? '' : kinds.first;

  String? problem() =>
      Validate.text(company, required: 'اكتب اسم الشركة أو النشاط', max: Limits.company, min: 2) ??
      Validate.text(name, required: 'اكتب اسمك', max: Limits.name, min: 2) ??
      (kinds.isEmpty ? 'اختر نوع نشاطك' : null) ??
      Validate.chosen(area, 'اختر مدينتك') ??
      (years < 0 || years > 100 ? 'عدد سنوات الخبرة غير مقبول' : null) ??
      Validate.text(about, max: Limits.about);
}

/// What the business sees about its papers on its profile.
enum PapersStatus { none, review, verified, rejected }

/// The private moderation record (`moderation/{uid}`), seen only by the business and staff.
class Review {
  const Review({this.suspendReason});
  final String? suspendReason;
}

/// The review of the papers (`verification/{uid}`), seen only by the business and staff.
class PaperReview {
  const PaperReview({this.status = 'none', this.reason = '', this.taxNumber = '', this.registerNumber = ''});
  final String status; // none | pending | approved | rejected
  final String reason, taxNumber, registerNumber;

  factory PaperReview.fromMap(Map<String, dynamic> m) => PaperReview(
        status: (m['status'] as String?) ?? 'none',
        reason: (m['rejectReason'] as String?) ?? '',
        taxNumber: (m['taxNumber'] as String?) ?? '',
        registerNumber: (m['registerNumber'] as String?) ?? '',
      );
}

PapersStatus papersStatus(Business b, PaperReview? r) => b.verified
    ? PapersStatus.verified
    : switch (r?.status) { 'pending' => PapersStatus.review, 'rejected' => PapersStatus.rejected, _ => PapersStatus.none };

/// One page of a paper, ready to send: a watermarked JPEG without metadata (paper_image.dart).
class PaperPage {
  const PaperPage(this.type, this.page, this.bytes, {required this.width, required this.height});
  final String type; // a key of [papers]
  final int page; // 1 front, 2 back
  final Uint8List bytes;
  final int width, height;
  String get id => '${type}_$page';
}

/// The papers, in the order they are asked for; each has a front and, if needed, a back.
const papers = {'taxCard': 'البطاقة الضريبية', 'commercialRegister': 'السجل التجاري'};
const maxPages = 2;

/// A sign-in or backend call that failed, with the reason code (see authMessage) and, from the backend,
/// figures such as retryAfter (seconds) or attemptsLeft.
class AuthFailure implements Exception {
  const AuthFailure(this.code, [this.extra = const {}]);
  final String code;
  final Map<String, Object?> extra;
}

/// Linking or unlinking a way in needs a sign-in from the last 5 minutes (Firebase's own window for a new
/// password): an unlocked phone left signed in cannot add someone else's Google or Apple for later. [at] and [now]
/// are the server's (a fresh ID token's auth_time and iat), never the phone's clock, which its holder can change.
bool signedInRecently(DateTime? at, DateTime? now) {
  if (at == null || now == null) return false;
  final d = now.difference(at);
  return !d.isNegative && d < const Duration(minutes: 5);
}

abstract class AuthRepository {
  /// The signed-in user's id, or null when signed out.
  Stream<String?> watchUser();
  String? get uid;

  /// "+201000000001", from the hidden login name.
  String get phone;

  /// Phone + password. Accounts made before passwords keep their 6-digit PIN as the password.
  Future<void> signIn(String e164, String password);

  /// A 6-digit code on WhatsApp for [purpose] 'signup' or 'reset' (backend/).
  Future<void> sendCode(String e164, String purpose);

  /// The code typed → a 10-minute token, good once for [createAccount] or [resetPassword].
  Future<String> verifyCode(String e164, String code, String purpose);

  /// A new account for the verified phone (made by the backend), signed in at once.
  Future<void> createAccount(String otpToken, String password);

  /// Without OTP_ENABLED (runs against the emulators only): the sign-in is created here, with no code.
  Future<void> createAccountDirect(String e164, String password);

  /// A new password for the verified phone; sign in with it afterwards.
  Future<void> resetPassword(String otpToken, String password);

  /// A new password for the signed-in account.
  Future<void> changePassword(String password);
  Future<void> signOut();

  // Sign in with Google or Apple (docs/APPLE_SIGN_IN.md): [provider] 'google.com' or 'apple.com'. Such an account has
  // no login name: its phone is the one it proves with a code (phoneVerifications/{uid}), and it cannot use the app
  // before.

  /// Which of 'google.com' and 'apple.com' are switched on (config/auth, set in the Firebase console). Google alone
  /// when the switch cannot be read.
  Future<Set<String>> providers();

  /// Google's or Apple's own sheet on phones. On the web a popup on Windows and Linux computers, and the whole page
  /// everywhere else (Safari blocks popups), which comes back signed in.
  Future<void> signInWith(String provider);

  /// Back from Google's or Apple's page in a browser: Firebase finishes the sign-in or link itself; this says why not.
  Future<void> finishRedirect();

  /// The phone this sign-in proved, live; null until it proves one.
  Stream<String?> watchProvedPhone(String uid);

  /// The name Google or Apple gave (empty if none), to fill in the profile.
  String get displayName;

  /// How the account signs in: 'password' (phone + password), 'google.com', 'apple.com'.
  List<String> get methods;

  /// A password for the account's proved phone [e164], so it can also sign in with phone + password.
  Future<void> addPassword(String e164, String password);
  Future<void> link(String provider);

  /// Never the last way in ('last-method').
  Future<void> unlink(String method);

  /// [e164] already has an account: this Google or Apple sign-in, still at its phone step with nothing saved, is
  /// deleted, the account is signed in with [password], and [provider] is linked to it.
  Future<void> moveTo(String provider, String e164, String password);
}

abstract class ProfileRepository {
  /// The profile, or null when this user has not finished sign-up.
  Stream<Business?> watch(String uid);
  Future<void> create(BusinessInput input);
  Future<void> update(BusinessInput input);
  Future<void> addToGallery(String photoId);
  Future<void> removeFromGallery(String photoId);

  Stream<Review?> watchReview();
  Stream<PaperReview?> watchPapers();

  /// Sends every page and both numbers for review in one go, replacing what was sent before.
  Future<void> submitPapers(String taxNumber, String registerNumber, List<PaperPage> pages);

  /// Ids of verified businesses (badges), loaded once per session.
  Future<Set<String>> verifiedIds();

  /// The activation record (accounts/{uid}) as the server has it, never a cached copy; null = none yet.
  Stream<Account?> watchAccount(String uid);

  /// Customer service's contacts (config/subscription).
  Future<Plan> plan();

  /// "اطلب التفعيل على واتساب" was opened: staff see "طلب تفعيل" (accounts/{uid}.activationRequestedAt).
  Future<void> requestActivation();

  /// Asks the backend (Cloud API mode only) for the WhatsApp welcome message, which carries the activation details
  /// outside the app. It is sent once; asking again is harmless.
  Future<void> askWelcome();

  /// True while [deleteAccount] runs, so the app does not offer sign-up for the vanished profile.
  bool get deleting;

  /// Deletes everything this user owns, then the sign-in itself. Throws [AuthFailure] on a wrong password.
  Future<void> deleteAccount(String password);
}

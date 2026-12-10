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
    this.kind = 'trader',
    this.role = 'both',
    this.verified = false,
    this.suspended = false,
    this.materials = const [],
    this.gallery = const [],
    this.years = 0,
    this.about = '',
  });
  static const empty = Business(id: '');

  final String id, company, name, area, gov, kind, role, about;
  final String? logo;
  final bool verified, suspended;
  final List<String> materials, gallery;
  final int years;

  bool get sells => role != 'buy';
  bool get buys => role != 'sell';
}

/// What the sign-up and edit forms send.
class BusinessInput {
  const BusinessInput({
    required this.company,
    required this.name,
    required this.kind,
    required this.role,
    required this.area,
    required this.gov,
    required this.materials,
    this.logo,
    this.years = 0,
    this.about = '',
  });
  final String company, name, kind, role, area, gov, about;
  final String? logo;
  final List<String> materials;
  final int years;

  String? problem() =>
      Validate.text(company, required: 'اكتب اسم الشركة أو النشاط', max: Limits.company, min: 2) ??
      Validate.text(name, required: 'اكتب اسمك', max: Limits.name, min: 2) ??
      Validate.chosen(kind, 'اختر نوع نشاطك') ??
      Validate.chosen(area, 'اختر مدينتك') ??
      (years < 0 || years > 100 ? 'عدد سنوات الخبرة غير مقبول' : null) ??
      Validate.text(about, max: Limits.about);
}

/// What the business sees about its papers on its profile.
enum PapersStatus { none, review, verified, rejected }

/// The private review record (`moderation/{uid}`), seen only by the business and staff.
class Review {
  const Review({this.papers, this.papersReason, this.suspendReason});
  final String? papers; // sent | approved | rejected
  final String? papersReason, suspendReason;
}

PapersStatus papersStatus(Business b, Review? r) => b.verified
    ? PapersStatus.verified
    : switch (r?.papers) { 'sent' => PapersStatus.review, 'rejected' => PapersStatus.rejected, _ => PapersStatus.none };

/// A chosen paper: a photo (JPEG/PNG) or a PDF.
class PaperFile {
  const PaperFile(this.bytes, this.type, [this.name = '']);
  final Uint8List bytes;
  final String type; // MIME type
  final String name;
  bool get isPdf => type == 'application/pdf';
}

/// The papers, in the order they are asked for.
const papers = {'register': 'السجل التجاري', 'taxCard': 'البطاقة الضريبية'};

/// A sign-in that failed, with Firebase's reason code (see authMessage).
class AuthFailure implements Exception {
  const AuthFailure(this.code);
  final String code;
}

abstract class AuthRepository {
  /// The signed-in user's id, or null when signed out.
  Stream<String?> watchUser();
  String? get uid;

  /// "+201000000001", from the hidden login name.
  String get phone;
  Future<void> signIn(String e164, String pin);
  Future<void> createAccount(String e164, String pin);
  Future<void> signOut();
}

abstract class ProfileRepository {
  /// The profile, or null when this user has not finished sign-up.
  Stream<Business?> watch(String uid);
  Future<void> create(BusinessInput input);
  Future<void> update(BusinessInput input);
  Future<void> addToGallery(String photoId);
  Future<void> removeFromGallery(String photoId);

  Stream<Review?> watchReview();
  Future<void> uploadPapers(Map<String, PaperFile> files, {void Function(double)? onProgress});
  Future<void> sendPapers();

  /// Ids of verified businesses (badges), loaded once per session.
  Future<Set<String>> verifiedIds();

  /// The activation record (accounts/{uid}) as the server has it, never a cached copy; null = none yet.
  Stream<Account?> watchAccount(String uid);

  /// Customer service phone and e-mail for the waiting screens (config/app supportPhone, supportEmail); only those set.
  Future<List<String>> supportContacts();

  /// True while [deleteAccount] runs, so the app does not offer sign-up for the vanished profile.
  bool get deleting;

  /// Deletes everything this user owns, then the sign-in itself. Throws [AuthFailure] on a wrong PIN.
  Future<void> deleteAccount(String pin);
}

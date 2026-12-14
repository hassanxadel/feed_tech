// The signed-in business, kept current by the profile gate (lib/app/auth_gate.dart).

import 'package:feedtech/features/profile/domain/business.dart';

abstract final class Me {
  static String uid = '';
  static String phone = '';
  static Business profile = Business.empty;

  /// Signed in with an old 6-digit PIN: the app offers a stronger password once (askStrongerPassword).
  static bool weakPassword = false;

  static String get company => profile.company;
  static String get name => profile.name;
  static String get area => profile.area; // city or area
  static String get gov => profile.gov;
  static String? get logo => profile.logo;
  static String get kind => profile.kind;
  static bool get verified => profile.verified;
  static bool get sells => profile.sells;
  static bool get buys => profile.buys;
  static List<String> get materials => profile.materials;

  static void clear() {
    uid = phone = '';
    profile = Business.empty;
    weakPassword = false;
  }
}

/// Verified businesses (the "موثّق" badge): your own live from your profile, the others loaded once per session.
/// shortcut: another business verified while someone has the app open gets its badge on their screens after
/// their next start; read `users/{uid}.verified` live if that ever matters.
abstract final class Verified {
  static var ids = <String>{};
  static bool has(String? uid) => uid != null && uid.isNotEmpty && uid == Me.uid ? Me.verified : ids.contains(uid);
}

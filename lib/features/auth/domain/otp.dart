// How sign-up proves the phone with a 6-digit WhatsApp code (AppEnv.otpProvider, docs/MANUAL_OTP.md).

import 'package:feedtech/features/profile/domain/business.dart';

/// The sign-up and reset screens (PhoneCodeFlow) talk only to this.
abstract class OtpService {
  /// How long a code stays good, and how long before another may be asked for.
  Duration get validity;
  Duration get resendAfter;

  /// A person sends the code by hand, so it may take minutes: the screen shows the request's live status.
  bool get manual;

  /// Asks for a code for [purpose] 'signup' or 'reset'; returns the request to watch and to verify.
  Future<String> request(String e164, String purpose);

  /// The request's status: pending, emailed, coded, sent, verified, replaced or expired (manual only).
  Stream<String> status(String request);

  /// Checks [code]; returns the proof that [createAccount] or [resetPassword] takes.
  Future<String> verify(String request, String e164, String code, String purpose);

  /// The sign-in for the proved phone, with [password]; signed in afterwards.
  Future<void> createAccount(String e164, String proof, String password);

  /// A new password for the proved phone; signed in with it afterwards.
  Future<void> resetPassword(String e164, String proof, String password);
}

/// Codes through the backend (backend/) and the WhatsApp Cloud API: the request is the phone itself.
class CloudApiOtpService implements OtpService {
  CloudApiOtpService(this.auth);
  final AuthRepository auth;

  @override
  Duration get validity => const Duration(minutes: 5);
  @override
  Duration get resendAfter => const Duration(seconds: 60);
  @override
  bool get manual => false;

  @override
  Future<String> request(String e164, String purpose) async {
    await auth.sendCode(e164, purpose);
    return e164;
  }

  @override
  Stream<String> status(String request) => const Stream.empty();

  @override
  Future<String> verify(String request, String e164, String code, String purpose) => auth.verifyCode(e164, code, purpose);

  @override
  Future<void> createAccount(String e164, String proof, String password) => auth.createAccount(proof, password);

  @override
  Future<void> resetPassword(String e164, String proof, String password) async {
    await auth.resetPassword(proof, password);
    await auth.signIn(e164, password);
  }
}

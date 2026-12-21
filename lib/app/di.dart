// The composition root: the one place that decides which implementation each repository uses.
// main() sets [deps] to the Firebase versions; tests set it to in-memory fakes.

import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/features/moderation/data/firebase_moderation_repository.dart';
import 'package:feedtech/features/moderation/domain/moderation.dart';
import 'package:feedtech/features/auth/data/manual_otp_service.dart';
import 'package:feedtech/features/auth/domain/otp.dart';
import 'package:feedtech/features/catalog/data/firebase_catalog_repository.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/deals/data/firebase_deal_repository.dart';
import 'package:feedtech/features/deals/data/firebase_payment_repository.dart';
import 'package:feedtech/features/deals/domain/deal.dart';
import 'package:feedtech/features/deals/domain/payment.dart';
import 'package:feedtech/features/home/data/firebase_banner_repository.dart';
import 'package:feedtech/features/home/domain/promo_banner.dart';
import 'package:feedtech/features/market/data/firebase_ad_repository.dart';
import 'package:feedtech/features/market/data/firebase_search_repository.dart';
import 'package:feedtech/features/market/domain/ad.dart';
import 'package:feedtech/features/market/domain/ad_search.dart';
import 'package:feedtech/features/notifications/data/firebase_notification_repository.dart';
import 'package:feedtech/features/notifications/data/push_service.dart';
import 'package:feedtech/features/notifications/domain/app_notification.dart';
import 'package:feedtech/features/prices/data/firebase_price_repository.dart';
import 'package:feedtech/features/prices/domain/prices.dart';
import 'package:feedtech/features/profile/data/firebase_profile_repository.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/reports/data/firebase_report_repository.dart';
import 'package:feedtech/features/reports/domain/report.dart';
import 'package:feedtech/features/requests/data/firebase_request_repository.dart';
import 'package:feedtech/features/requests/domain/buy_request.dart';

class Deps {
  Deps({
    required this.auth,
    required this.profiles,
    required this.catalog,
    required this.ads,
    required this.searches,
    required this.requests,
    required this.deals,
    required this.notifications,
    required this.push,
    required this.prices,
    required this.banners,
    required this.payments,
    required this.reports,
    required this.moderation,
    OtpService? manualOtp,
  }) : _manualOtp = manualOtp;

  factory Deps.firebase() => Deps(
        manualOtp: ManualOtpService(),
        auth: FirebaseAuthRepository(),
        profiles: FirebaseProfileRepository(),
        catalog: FirebaseCatalogRepository(),
        ads: FirebaseAdRepository(),
        searches: FirebaseSearchRepository(),
        requests: FirebaseRequestRepository(),
        deals: FirebaseDealRepository(),
        notifications: FirebaseNotificationRepository(),
        push: FcmPushService(),
        prices: FirebasePriceRepository(),
        banners: FirebaseBannerRepository(),
        payments: FirebasePaymentRepository(),
        reports: FirebaseReportRepository(),
        moderation: FirebaseModerationRepository(),
      );

  final AuthRepository auth;
  final ProfileRepository profiles;
  final CatalogRepository catalog;
  final AdRepository ads;
  final SearchRepository searches;
  final RequestRepository requests;
  final DealRepository deals;
  final NotificationRepository notifications;
  final PushService push;
  final PriceRepository prices;
  final BannerRepository banners;
  final PaymentRepository payments;
  final ReportRepository reports;
  final ModerationRepository moderation;

  /// How sign-up proves the phone (AppEnv.otpProvider): codes sent by hand, or the backend's.
  OtpService get otp => AppEnv.otpProvider == OtpProvider.cloudApi ? CloudApiOtpService(auth) : _manualOtp!;
  final OtpService? _manualOtp;
}

/// Set once in main() (or by a test) before the first screen is built.
late Deps deps;

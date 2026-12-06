import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

/// RevenueCat configuration (injected at build time):
///
///   --dart-define=RC_IOS_KEY=appl_xxx
///   --dart-define=RC_ANDROID_KEY=goog_xxx
///   --dart-define=TERMS_URL=https://…   --dart-define=PRIVACY_URL=https://…
///
/// RevenueCat dashboard setup:
///   • Entitlement:  premium
///   • Offering "default" with packages:
///       $rc_annual   → yearly subscription, $24.99/yr, 3-day free trial (introductory offer)
///       $rc_lifetime → non-consumable, $49.99 one-time
abstract final class PurchaseConfig {
  static const iosKey = String.fromEnvironment('RC_IOS_KEY');
  static const androidKey = String.fromEnvironment('RC_ANDROID_KEY');
  static const entitlementId = 'premium';
  static const termsUrl = String.fromEnvironment(
    'TERMS_URL',
    defaultValue: 'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/',
  );
  static const privacyUrl = String.fromEnvironment('PRIVACY_URL');

  static String get apiKey {
    if (kIsWeb) return '';
    if (Platform.isIOS || Platform.isMacOS) return iosKey;
    if (Platform.isAndroid) return androidKey;
    return '';
  }
}

enum PlanKind { yearly, lifetime }

class PlanOffer {
  const PlanOffer({required this.kind, required this.priceString, required this.package, this.trialDays});

  final PlanKind kind;
  final String priceString;
  final Package package;

  /// Free-trial length from the store's introductory offer, if any.
  final int? trialDays;

  double get price => package.storeProduct.price;
  String get currencyCode => package.storeProduct.currencyCode;
}

enum PurchaseOutcome { success, cancelled, pending, failed }

class PremiumStatus {
  const PremiumStatus({required this.active, this.lifetime = false, this.managementUrl, this.expires});

  final bool active;
  final bool lifetime;
  final String? managementUrl;
  final DateTime? expires;

  static const none = PremiumStatus(active: false);
}

class PurchaseService {
  bool _configured = false;

  bool get isConfigured => _configured;

  Future<void> init({required void Function(PremiumStatus) onChange}) async {
    final key = PurchaseConfig.apiKey;
    if (key.isEmpty) return;
    try {
      await Purchases.setLogLevel(kDebugMode ? LogLevel.debug : LogLevel.warn);
      await Purchases.configure(PurchasesConfiguration(key));
      _configured = true;
      Purchases.addCustomerInfoUpdateListener((info) => onChange(_statusFrom(info)));
    } catch (e) {
      debugPrint('RevenueCat init failed: $e');
    }
  }

  Future<PremiumStatus> status() async {
    if (!_configured) return PremiumStatus.none;
    try {
      return _statusFrom(await Purchases.getCustomerInfo());
    } catch (_) {
      return PremiumStatus.none;
    }
  }

  PremiumStatus _statusFrom(CustomerInfo info) {
    final ent = info.entitlements.active[PurchaseConfig.entitlementId];
    if (ent == null) return PremiumStatus(active: false, managementUrl: info.managementURL);
    final expires = ent.expirationDate == null ? null : DateTime.tryParse(ent.expirationDate!);
    return PremiumStatus(
      active: true,
      lifetime: ent.expirationDate == null,
      managementUrl: info.managementURL,
      expires: expires,
    );
  }

  Future<List<PlanOffer>> offers() async {
    if (!_configured) return const [];
    final offerings = await Purchases.getOfferings();
    final current = offerings.current;
    if (current == null) return const [];
    final result = <PlanOffer>[];
    final annual = current.annual;
    if (annual != null) {
      result.add(PlanOffer(
        kind: PlanKind.yearly,
        priceString: annual.storeProduct.priceString,
        package: annual,
        trialDays: _trialDays(annual.storeProduct),
      ));
    }
    final lifetime = current.lifetime;
    if (lifetime != null) {
      result.add(PlanOffer(kind: PlanKind.lifetime, priceString: lifetime.storeProduct.priceString, package: lifetime));
    }
    return result;
  }

  int? _trialDays(StoreProduct product) {
    // Google Play: the free trial lives on the default subscription option.
    final free = product.defaultOption?.freePhase?.billingPeriod;
    if (free != null) {
      final unitDays = switch (free.unit) {
        PeriodUnit.day => 1,
        PeriodUnit.week => 7,
        PeriodUnit.month => 30,
        PeriodUnit.year => 365,
        _ => 0,
      };
      if (free.value * unitDays > 0) return free.value * unitDays;
    }
    final intro = product.introductoryPrice;
    if (intro == null || intro.price > 0) return null;
    final perUnit = switch (intro.periodUnit) {
      PeriodUnit.day => 1,
      PeriodUnit.week => 7,
      PeriodUnit.month => 30,
      PeriodUnit.year => 365,
      _ => 0,
    };
    final days = intro.periodNumberOfUnits * perUnit;
    return days > 0 ? days : null;
  }

  Future<(PurchaseOutcome, PremiumStatus)> buy(PlanOffer offer) async {
    try {
      final info = await Purchases.purchasePackage(offer.package);
      final status = _statusFrom(info);
      return (status.active ? PurchaseOutcome.success : PurchaseOutcome.failed, status);
    } on PlatformException catch (e) {
      final code = PurchasesErrorHelper.getErrorCode(e);
      if (code == PurchasesErrorCode.purchaseCancelledError) return (PurchaseOutcome.cancelled, PremiumStatus.none);
      if (code == PurchasesErrorCode.paymentPendingError) return (PurchaseOutcome.pending, PremiumStatus.none);
      return (PurchaseOutcome.failed, PremiumStatus.none);
    }
  }

  Future<PremiumStatus> restore() async {
    if (!_configured) return PremiumStatus.none;
    return _statusFrom(await Purchases.restorePurchases());
  }
}

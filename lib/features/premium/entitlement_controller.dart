import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/purchase_service.dart';

/// Single source of truth for Premium access.
///
/// Free plan: current weather for the 3 nearest spots, basic fish library,
/// gear checklist, trip briefing, community and up to 3 custom spots.
/// Free users also see the [freeAtlasSpots] nearest atlas spots; Premium shows them all.
/// Premium: sonar/UV visualizer, solunar tables, 15-day forecast, unlimited
/// custom spots, live data for every spot and full rigging guides.
class EntitlementController extends ChangeNotifier {
  EntitlementController({required PurchaseService service, required SharedPreferences prefs})
      : _service = service,
        _prefs = prefs {
    _debugPremium = kDebugMode && (prefs.getBool(_kDebug) ?? false);
  }

  static const freeCustomSpots = 3;
  static const freeLiveSpots = 3;

  /// Atlas spots (country database) a free user sees around the map centre.
  static const freeAtlasSpots = 10;
  static const _kDebug = 'premium.debug_override';

  final PurchaseService _service;
  final SharedPreferences _prefs;

  PremiumStatus _status = PremiumStatus.none;
  bool _debugPremium = false;
  List<PlanOffer> _offers = const [];
  bool _loadingOffers = false;
  bool _busy = false;

  /// Preview builds (--dart-define=PREVIEW_PREMIUM=true) unlock everything so the
  /// owner and testers can see every Premium feature without buying.
  static const previewPremium = bool.fromEnvironment('PREVIEW_PREMIUM');

  bool get isPremium => _status.active || _debugPremium || previewPremium;
  bool get isLifetime => _status.lifetime;
  PremiumStatus get status => _status;
  List<PlanOffer> get offers => _offers;
  bool get loadingOffers => _loadingOffers;
  bool get busy => _busy;
  bool get storeConfigured => _service.isConfigured;
  bool get debugOverride => _debugPremium;

  Future<void> init() async {
    await _service.init(onChange: (s) {
      _status = s;
      notifyListeners();
    });
    _status = await _service.status();
    notifyListeners();
  }

  Future<void> loadOffers() async {
    if (_loadingOffers) return;
    _loadingOffers = true;
    notifyListeners();
    try {
      _offers = await _service.offers();
    } catch (e) {
      debugPrint('Offerings failed: $e');
      _offers = const [];
    } finally {
      _loadingOffers = false;
      notifyListeners();
    }
  }

  Future<PurchaseOutcome> purchase(PlanOffer offer) async {
    _busy = true;
    notifyListeners();
    try {
      final (outcome, status) = await _service.buy(offer);
      if (outcome == PurchaseOutcome.success) _status = status;
      return outcome;
    } catch (_) {
      return PurchaseOutcome.failed;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Returns true when an active entitlement was found.
  Future<bool> restore() async {
    _busy = true;
    notifyListeners();
    try {
      _status = await _service.restore();
      return _status.active;
    } catch (_) {
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Debug builds only: flip Premium on/off to test gated screens.
  Future<void> toggleDebugPremium() async {
    if (!kDebugMode) return;
    _debugPremium = !_debugPremium;
    notifyListeners();
    await _prefs.setBool(_kDebug, _debugPremium);
  }
}

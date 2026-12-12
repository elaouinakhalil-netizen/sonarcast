import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;


import 'core/services/atlas_service.dart';
import 'core/services/cached_http_client.dart';
import 'core/services/osm_spot_service.dart';

import 'app.dart';
import 'core/localization/locale_controller.dart';
import 'core/services/community_repository.dart';
import 'core/services/forecast_service.dart';
import 'core/services/location_service.dart';
import 'core/services/marine_weather_service.dart';
import 'core/services/purchase_service.dart';
import 'core/services/spot_conditions_service.dart';
import 'core/services/species_photo_service.dart';
import 'core/services/spot_store.dart';
import 'core/settings/settings_controller.dart';
import 'features/community/community_controller.dart';
import 'features/forecast/forecast_controller.dart';
import 'features/home/home_controller.dart';
import 'features/library/library_controller.dart';
import 'features/lunar/lunar_controller.dart';
import 'features/map/spots_controller.dart';
import 'features/premium/entitlement_controller.dart';
import 'features/shell/shell_controller.dart';
import 'features/trip/gear_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  final prefs = await SharedPreferences.getInstance();
  // One shared, cached HTTP client for every data source (instant repeat
  // loads, offline fallback, request sharing between screens).
  final http = await CachedHttpClient.create();
  unawaited(http.prune());
  final locationService = LocationService(prefs: prefs);
  // Fish photos ship inside the app; only their credits need reading.
  final speciesPhotos = SpeciesPhotoService(prefs, client: http);
  await speciesPhotos.loadBundled();

  final settings = SettingsController(prefs)..load();
  final localeController = LocaleController(prefs: prefs, locationService: locationService);
  final homeController = HomeController(
    locationService: locationService,
    weatherService: MarineWeatherService(client: http),
  );
  final forecastService = ForecastService(client: http);
  final spotConditions = SpotConditionsService(client: http);
  final forecastController = ForecastController(
    locationService: locationService,
    forecastService: forecastService,
  );
  final lunarController = LunarController(locationService: locationService);
  // Community backend: Supabase when configured, otherwise on-device mode.
  CommunityRepository communityRepo = LocalCommunityRepository(prefs);
  if (SupabaseCommunityRepository.isConfigured) {
    try {
      await Supabase.initialize(url: SupabaseCommunityRepository.url, anonKey: SupabaseCommunityRepository.anonKey);
      communityRepo = SupabaseCommunityRepository(Supabase.instance.client);
    } catch (e) {
      debugPrint('Supabase init failed, using on-device community: $e');
    }
  }
  final communityController = CommunityController(repository: communityRepo, prefs: prefs);

  // Spots: world atlas from Supabase when configured, bundled Morocco atlas otherwise.
  final spotsController = SpotsController(
    locationService: locationService,
    store: SpotStore(prefs),
    conditionsService: spotConditions,
    osmService: OsmSpotService(client: http),
    atlasService: AtlasService(client: communityRepo is SupabaseCommunityRepository ? Supabase.instance.client : null),
  );

  // RevenueCat subscriptions: started after the first frame so the store
  // never delays opening the app.
  final entitlements = EntitlementController(service: PurchaseService(), prefs: prefs);
  spotsController.setPremium(entitlements.isPremium);
  entitlements.addListener(() => spotsController.setPremium(entitlements.isPremium));

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsController>.value(value: settings),
        ChangeNotifierProvider<LocaleController>.value(value: localeController),
        ChangeNotifierProvider<HomeController>.value(value: homeController),
        ChangeNotifierProvider<ForecastController>.value(value: forecastController),
        ChangeNotifierProvider<LunarController>.value(value: lunarController),
        ChangeNotifierProvider<SpotsController>.value(value: spotsController),
        ChangeNotifierProvider<ShellController>(create: (_) => ShellController()),
        ChangeNotifierProvider<EntitlementController>.value(value: entitlements),
        ChangeNotifierProvider<CommunityController>.value(value: communityController),
        ChangeNotifierProvider<GearController>(create: (_) => GearController(prefs)),
        ChangeNotifierProvider<LibraryController>(create: (_) => LibraryController(locationService: locationService)),
        Provider<LocationService>.value(value: locationService),
        Provider<ForecastService>.value(value: forecastService),
        Provider<SpotConditionsService>.value(value: spotConditions),
        Provider<SpeciesPhotoService>.value(value: speciesPhotos),
      ],
      child: const SonarCastApp(),
    ),
  );

  // Both share one in-flight GPS request, so the permission prompt appears once.
  localeController.initialize();
  homeController.refresh();
  unawaited(entitlements.init());
}

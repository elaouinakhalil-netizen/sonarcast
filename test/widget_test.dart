import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:sonarcast/core/engine/feeding_engine.dart';
import 'package:sonarcast/core/engine/moon_calculator.dart';
import 'package:sonarcast/core/engine/underwater_engine.dart';
import 'package:sonarcast/core/localization/app_localizations.dart';
import 'package:sonarcast/core/localization/geo_locale_engine.dart';
import 'package:sonarcast/core/localization/strings.dart';
import 'package:sonarcast/core/localization/strings_forecast.dart';
import 'package:sonarcast/core/engine/lunar_engine.dart';
import 'package:sonarcast/core/models/tide.dart';
import 'package:sonarcast/core/models/fishing_spot.dart';
import 'package:sonarcast/core/data/featured_spots.dart';
import 'package:sonarcast/core/data/atlas_morocco.dart';
import 'package:sonarcast/core/services/atlas_service.dart';
import 'package:sonarcast/core/utils/geo.dart';
import 'package:sonarcast/core/services/osm_spot_service.dart';
import 'package:sonarcast/core/localization/strings_map.dart';
import 'package:sonarcast/core/localization/strings_premium.dart';
import 'package:sonarcast/core/data/encyclopedia_data.dart';
import 'package:sonarcast/core/models/species.dart';
import 'package:sonarcast/core/models/forecast.dart';
import 'package:sonarcast/core/models/community.dart';
import 'package:sonarcast/core/engine/activity_engine.dart';
import 'package:sonarcast/features/trip/trip_advisor.dart';
import 'package:sonarcast/features/trip/gear_controller.dart';
import 'package:sonarcast/core/models/marine_conditions.dart';

MarineConditions _conditions({
  DateTime? now,
  double pressureTrend = 0,
  double uv = 5,
  double wind = 12,
  double? wave = 0.5,
  bool isDay = true,
}) {
  final local = now ?? DateTime(2026, 6, 1, 12);
  return MarineConditions(
    latitude: 33.6,
    longitude: -7.6,
    fetchedAt: DateTime.now(),
    localNow: local,
    airTemp: 22,
    apparentTemp: 22,
    humidity: 60,
    pressure: 1015,
    pressureTrend3h: pressureTrend,
    windSpeed: wind,
    windDirection: 270,
    windGusts: wind * 1.4,
    cloudCover: 20,
    isDay: isDay,
    uvIndex: uv,
    waveHeight: wave,
    wavePeriod: 9,
    waterTemp: 19,
    sunrise: DateTime(2026, 6, 1, 6, 10),
    sunset: DateTime(2026, 6, 1, 20, 40),
    next24h: const [],
  );
}

void main() {
  group('GeoLocaleEngine', () {
    test('Arab countries default to English', () {
      for (final code in ['MA', 'SA', 'AE', 'EG', 'DZ', 'TN', 'QA']) {
        expect(GeoLocaleEngine.localeForCountry(code), const Locale('en'), reason: code);
      }
    });

    test('Primary local languages are applied', () {
      expect(GeoLocaleEngine.localeForCountry('FR'), const Locale('fr'));
      expect(GeoLocaleEngine.localeForCountry('ES'), const Locale('es'));
      expect(GeoLocaleEngine.localeForCountry('DE'), const Locale('de'));
      expect(GeoLocaleEngine.localeForCountry('BR'), const Locale('pt'));
      expect(GeoLocaleEngine.localeForCountry('JP'), const Locale('ja'));
      expect(GeoLocaleEngine.localeForCountry('AU'), const Locale('en'));
    });

    test('Unknown countries fall back to English', () {
      expect(GeoLocaleEngine.localeForCountry('XX'), const Locale('en'));
      expect(GeoLocaleEngine.localeForCountry(null), const Locale('en'));
    });

    test('Arabic device without region starts in English', () {
      expect(GeoLocaleEngine.fromDeviceLocale(const Locale('ar')), const Locale('en'));
    });
  });

  group('Localization tables', () {
    test('Every language defines every key', () {
      for (final entry in appStrings.entries) {
        final missing = S.values.where((k) => !entry.value.containsKey(k)).toList();
        expect(missing, isEmpty, reason: 'Missing in ${entry.key}: $missing');
      }
    });

    test('Placeholders are substituted', () {
      final l = AppLocalizations(const Locale('en'));
      expect(l.t(S.updatedAt, {'time': '06:30'}), 'Updated 06:30');
    });
  });

  group('MoonCalculator', () {
    test('Known full moon (2024-01-25 17:54 UTC)', () {
      final info = MoonCalculator.at(DateTime.utc(2024, 1, 25, 17, 54));
      expect(info.phase, MoonPhaseName.fullMoon);
      expect(info.illumination, greaterThan(0.97));
    });

    test('Known new moon (2024-01-11 11:57 UTC)', () {
      final info = MoonCalculator.at(DateTime.utc(2024, 1, 11, 11, 57));
      expect(info.phase, MoonPhaseName.newMoon);
      expect(info.illumination, lessThan(0.03));
    });
  });

  group('FeedingEngine', () {
    final quarterMoon = MoonCalculator.at(DateTime.utc(2024, 1, 18, 3, 53));

    test('Dawn + falling barometer is a prime window', () {
      final a = FeedingEngine.analyze(
        conditions: _conditions(now: DateTime(2026, 6, 1, 6, 30), pressureTrend: -1.6, uv: 1),
        moon: quarterMoon,
      );
      expect(a.tier, FeedingTier.prime);
      expect(a.highlights, contains(FeedingFactor.dawn));
    });

    test('Storm wind at bright midday is slow', () {
      final a = FeedingEngine.analyze(
        conditions: _conditions(pressureTrend: 2.5, uv: 9, wind: 45),
        moon: quarterMoon,
      );
      expect(a.tier, FeedingTier.slow);
    });
  });

  group('Underwater engine', () {
    test('Big swell reads as murky and recommends high-visibility lures', () {
      final c = _conditions(wave: 2.4);
      final clarity = ClarityEstimator.estimate(c);
      expect(clarity, WaterClarity.murky);
      expect(
        LureAdvisor.advise(isDay: true, lowLight: false, uvIndex: c.uvIndex, clarity: clarity),
        LureAdvice.highVisibility,
      );
    });

    test('Active zone stays within the water column', () {
      final c = _conditions(uv: 11, wave: 0.2);
      final feeding = FeedingEngine.analyze(conditions: c, moon: MoonCalculator.at(DateTime.utc(2024, 1, 18)));
      final env = SonarEnvironment.derive(conditions: c, clarity: ClarityEstimator.estimate(c), feeding: feeding);
      expect(env.zoneTop, greaterThanOrEqualTo(1));
      expect(env.zoneBottom, lessThanOrEqualTo(env.maxDepth - 6));
      expect(env.zoneBottom, greaterThan(env.zoneTop));
    });
  });

  group('Phase 2 · translations', () {
    test('Every language defines every forecast key', () {
      for (final entry in forecastStrings.entries) {
        final missing = F.values.where((k) => !entry.value.containsKey(k)).toList();
        expect(missing, isEmpty, reason: 'Missing in ${entry.key}: $missing');
      }
    });
  });

  group('Phase 2 · TideSeries', () {
    // Semidiurnal tide: 1.5 m amplitude, 12.42 h period, hourly samples.
    final start = DateTime.utc(2026, 6, 1);
    const period = 12.42;
    final samples = [
      for (var h = 0; h <= 72; h++)
        TidePoint(start.add(Duration(hours: h)), 1.5 * math.cos(2 * math.pi * h / period)),
    ];
    final series = TideSeries.fromSamples(samples: samples, source: 'test', isModel: true);

    test('Interpolates between hourly samples', () {
      final t = start.add(const Duration(minutes: 90));
      final expected = 1.5 * math.cos(2 * math.pi * 1.5 / period);
      expect(series.heightAt(t)!, closeTo(expected, 0.02));
    });

    test('Detects highs and lows to the minute', () {
      final highs = series.extremes.where((e) => e.type == TideType.high).toList();
      final lows = series.extremes.where((e) => e.type == TideType.low).toList();
      expect(highs, isNotEmpty);
      expect(lows, isNotEmpty);
      final firstLow = lows.first.time.difference(start).inMinutes;
      expect(firstLow, closeTo(period / 2 * 60, 6));
      final secondHigh = highs.firstWhere((e) => e.time.isAfter(start.add(const Duration(hours: 6)))).time.difference(start).inMinutes;
      expect(secondHigh, closeTo(period * 60, 6));
    });

    test('Rate is positive while the tide rises', () {
      final rising = start.add(Duration(minutes: (period * 0.75 * 60).round()));
      expect(series.rateAt(rising)!, greaterThan(0));
    });
  });

  group('Phase 2 · LunarEngine', () {
    test('Full moon 2024-01-25 is ~100% illuminated', () {
      final m = LunarEngine.illumination(DateTime.utc(2024, 1, 25, 17, 54));
      expect(m.fraction, greaterThan(0.98));
      expect(m.phaseName, MoonPhaseName.fullMoon);
    });

    test('Moon day has two major and up to two minor windows', () {
      final day = LunarEngine.day(day: DateTime.utc(2026, 6, 1), utcOffsetSeconds: 0, latitude: 33.6, longitude: -7.6);
      expect(day.majors.length, 2);
      expect(day.minors.length, lessThanOrEqualTo(2));
      expect(day.transit, isNotNull);
    });

    test('Next full moon is within one synodic month', () {
      final from = DateTime.utc(2026, 6, 1);
      final next = LunarEngine.nextPhase(from, 0.5);
      expect(next.difference(from).inDays, lessThanOrEqualTo(30));
      expect(LunarEngine.illumination(next).fraction, greaterThan(0.97));
    });
  });

  group('Phase 3 · spots & proximity', () {
    test('Every language defines every map key', () {
      for (final entry in mapStrings.entries) {
        final missing = M.values.where((k) => !entry.value.containsKey(k)).toList();
        expect(missing, isEmpty, reason: 'Missing in ${entry.key}: $missing');
      }
    });

    test('Haversine: Paris → London ≈ 344 km', () {
      expect(Geo.distanceKm(48.8566, 2.3522, 51.5074, -0.1278), closeTo(344, 3));
    });

    test('Proximity tiers', () {
      expect(Geo.tierFor(12), ProximityTier.nearby);
      expect(Geo.tierFor(320), ProximityTier.regional);
      expect(Geo.tierFor(4200), ProximityTier.worldwide);
    });

    test('Environment decides water type', () {
      expect(WaterEnvironment.reef.waterType, WaterType.saltwater);
      expect(WaterEnvironment.dam.waterType, WaterType.freshwater);
      expect(WaterEnvironment.forWater(WaterType.freshwater), contains(WaterEnvironment.stream));
    });

    test('Spot JSON round-trip', () {
      final spot = FishingSpot(
        id: 'm_1',
        name: 'North jetty',
        latitude: 33.61,
        longitude: -7.63,
        environment: WaterEnvironment.harbor,
        terrain: TerrainType.mixed,
        origin: SpotOrigin.mine,
        visibility: SpotVisibility.private,
        notes: 'Best on the flood',
        createdAt: DateTime.utc(2026, 12, 5),
      );
      final back = FishingSpot.fromJson(spot.toJson())!;
      expect(back.name, spot.name);
      expect(back.environment, WaterEnvironment.harbor);
      expect(back.visibility, SpotVisibility.private);
      expect(back.notes, 'Best on the flood');
    });

    test('Featured spots have valid coordinates and unique ids', () {
      final ids = <String>{};
      for (final s in featuredSpots) {
        expect(s.latitude, inInclusiveRange(-90, 90));
        expect(s.longitude, inInclusiveRange(-180, 180));
        expect(ids.add(s.id), isTrue, reason: 'duplicate ${s.id}');
      }
    });
  });

  group('Phase 4 · library, trip, community', () {
    test('Every language defines every Phase 4 key', () {
      for (final entry in premiumStrings.entries) {
        final missing = P.values.where((k) => !entry.value.containsKey(k)).toList();
        expect(missing, isEmpty, reason: 'Missing in ${entry.key}: $missing');
      }
    });

    test('Species baits and lures exist in the bait library', () {
      final ids = baitLibrary.map((b) => b.id).toSet();
      for (final s in speciesLibrary) {
        for (final b in [...s.naturalBaits, ...s.lures]) {
          expect(ids, contains(b), reason: '${s.id} → $b');
        }
      }
    });

    test('Temperate seasons flip in the Southern Hemisphere', () {
      final bass = speciesLibrary.firstWhere((s) => s.id == 'seabass');
      expect(bass.inSeason(7, southern: false), isTrue);
      expect(bass.inSeason(1, southern: true), isTrue);
      final tarpon = speciesLibrary.firstWhere((s) => s.id == 'tarpon');
      expect(tarpon.peakFor(southern: true), tarpon.peakMonths);
    });

    ForecastDay day({required double temp, double wind = 10, double uv = 2, double wave = 0.5, int code = 1}) {
      final date = DateTime.utc(2026, 7, 1);
      return ForecastDay(
        date: date,
        sunrise: DateTime.utc(2026, 7, 1, 6, 30),
        sunset: DateTime.utc(2026, 7, 1, 21, 0),
        hours: [
          for (var h = 0; h < 24; h++)
            ForecastHour(
              time: date.add(Duration(hours: h)),
              isDay: h > 6 && h < 21,
              airTemp: temp,
              apparentTemp: temp,
              windSpeed: wind,
              windGusts: wind * 1.3,
              uvIndex: uv,
              waveHeight: wave,
              precipProbability: 10,
              weatherCode: code,
            ),
        ],
      );
    }

    const noActivity = DayActivity(score: 50, level: ActivityLevel.fair, hours: []);

    test('Heat + UV briefing suggests sun protection', () {
      final b = TripAdvisor.brief(day: day(temp: 33, uv: 9), departure: DateTime.utc(2026, 7, 1, 12), activity: noActivity)!;
      expect(b.advices.map((a) => a.kind), contains(AdviceKind.heat));
      expect(b.suggestedGear, containsAll([GearPreset.uvShirt, GearPreset.sunglasses, GearPreset.water]));
    });

    test('Cold windy night briefing suggests thermals and a headlamp', () {
      final b = TripAdvisor.brief(day: day(temp: 9, wind: 28), departure: DateTime.utc(2026, 7, 1, 4), activity: noActivity)!;
      final kinds = b.advices.map((a) => a.kind);
      expect(kinds, containsAll([AdviceKind.cold, AdviceKind.night]));
      expect(b.suggestedGear, containsAll([GearPreset.thermal, GearPreset.windproof, GearPreset.headlamp]));
    });

    test('Storm and heavy swell are flagged as danger first', () {
      final b = TripAdvisor.brief(day: day(temp: 20, wave: 3.4, code: 95), departure: DateTime.utc(2026, 7, 1, 14), activity: noActivity)!;
      expect(b.advices.first.level, AdviceLevel.danger);
      expect(b.advices.map((a) => a.kind), containsAll([AdviceKind.storm, AdviceKind.wavesSevere]));
    });

    test('Catch post JSON round-trip keeps logged conditions', () {
      final post = CatchPost(
        id: '1',
        authorId: 'u1',
        authorName: 'Sam',
        createdAt: DateTime.utc(2026, 12, 5, 7),
        conditions: const CatchConditions(airTemp: 17, waterTemp: 16, pressure: 1012, tideRising: true, moonPhase: 0.5),
        speciesName: 'European sea bass',
        weightKg: 3.2,
      );
      final back = CatchPost.fromJson(post.toJson());
      expect(back.conditions.waterTemp, 16);
      expect(back.conditions.tideRising, isTrue);
      expect(back.weightKg, 3.2);
    });
  });

  group('Spots worldwide & OpenStreetMap discovery', () {
    test('Curated list covers Moroccan coast, rivers and dams', () {
      final morocco = featuredSpots.where((s) => (s.region ?? '').contains('Morocco')).toList();
      expect(morocco.length, greaterThan(40));
      expect(morocco.any((s) => s.environment == WaterEnvironment.dam), isTrue);
      expect(morocco.any((s) => s.environment == WaterEnvironment.river), isTrue);
      expect(featuredSpots.length, greaterThan(200));
    });

    test('OSM tags are classified into water environments and terrain', () {
      expect(OsmSpotService.classify({'natural': 'beach'}), (WaterEnvironment.beach, TerrainType.sandy));
      expect(OsmSpotService.classify({'natural': 'beach', 'surface': 'pebbles'}), (WaterEnvironment.beach, TerrainType.rocky));
      expect(OsmSpotService.classify({'man_made': 'breakwater'}), (WaterEnvironment.harbor, TerrainType.rocky));
      expect(OsmSpotService.classify({'waterway': 'river'})?.$1, WaterEnvironment.river);
      expect(OsmSpotService.classify({'natural': 'water', 'water': 'reservoir'})?.$1, WaterEnvironment.reservoir);
      expect(OsmSpotService.classify({'waterway': 'dam'})?.$1, WaterEnvironment.dam);
      expect(OsmSpotService.classify({'amenity': 'cafe'}), isNull);
    });

    test('Overpass JSON → named, de-duplicated spots nearest first', () {
      final json = {
        'elements': [
          {'type': 'way', 'id': 1, 'center': {'lat': 34.02, 'lon': -6.83}, 'tags': {'waterway': 'river', 'name': 'Bou Regreg'}},
          {'type': 'way', 'id': 2, 'center': {'lat': 34.10, 'lon': -6.70}, 'tags': {'waterway': 'river', 'name': 'Bou Regreg'}},
          {'type': 'node', 'id': 3, 'lat': 34.03, 'lon': -6.84, 'tags': {'natural': 'beach', 'name': 'Plage de Salé', 'name:ar': 'شاطئ سلا'}},
          {'type': 'node', 'id': 4, 'lat': 34.00, 'lon': -6.85, 'tags': {'leisure': 'fishing'}},
          {'type': 'node', 'id': 5, 'lat': 34.0, 'lon': -6.8, 'tags': {'shop': 'bakery'}},
        ],
      };
      final spots = OsmSpotService.parse(json, language: 'ar', unnamedLabel: 'مكان صيد', latitude: 34.02, longitude: -6.83);
      expect(spots.length, 3);
      expect(spots.where((s) => s.environment == WaterEnvironment.river).length, 1);
      expect(spots.any((s) => s.name == 'شاطئ سلا'), isTrue);
      expect(spots.any((s) => s.name == 'مكان صيد'), isTrue);
      expect(spots.every((s) => s.origin == SpotOrigin.discovered), isTrue);
    });
  });

  group('Morocco atlas', () {
    test('has hundreds of spots with unique ids inside Morocco', () {
      expect(atlasMorocco.length, greaterThan(300));
      expect(atlasMorocco.map((s) => s.id).toSet().length, atlasMorocco.length);
      for (final s in atlasMorocco) {
        expect(s.origin, SpotOrigin.atlas);
        expect(s.latitude, inInclusiveRange(27.0, 36.0));
        expect(s.longitude, inInclusiveRange(-13.6, -1.0));
      }
    });

    test('covers Casablanca coast, wadis and dams', () {
      final casa = atlasMorocco.where((s) => Geo.distanceKm(33.59, -7.62, s.latitude, s.longitude) < 25);
      expect(casa.length, greaterThanOrEqualTo(4));
      expect(atlasMorocco.where((s) => s.environment == WaterEnvironment.river).length, greaterThan(50));
      expect(atlasMorocco.where((s) => s.environment == WaterEnvironment.dam).length, greaterThan(40));
    });

    test('Arabic display name when available', () {
      final s = atlasMorocco.firstWhere((s) => s.nameAr != null);
      expect(s.displayName('ar'), s.nameAr);
      expect(s.displayName('fr'), s.name);
    });
  });

  test('v7 premium strings exist in all languages', () {
    for (final lang in premiumStrings.keys) {
      for (final k in [P.featAtlas, P.lockedSpots, P.unlockSpots, P.perMonth, P.trialBill, P.layerSatellite]) {
        expect(premiumStrings[lang]![k], isNotNull, reason: '$lang $k');
      }
    }
  });

  group('World atlas rows', () {
    test('parses a Supabase row', () {
      final s = AtlasService.fromRow({
        'id': 'osm_w123', 'country': 'FR', 'name': '', 'name_ar': null, 'region': 'Marseille',
        'lat': 43.29, 'lon': 5.36, 'env': 'harbor', 'terrain': 'rocky', 'species': <String>[],
      })!;
      expect(s.origin, SpotOrigin.atlas);
      expect(s.environment, WaterEnvironment.harbor);
      expect(s.name, isEmpty);
      expect(s.region, 'Marseille');
    });

    test('offline service still has the Morocco atlas', () async {
      final atlas = AtlasService();
      expect(atlas.online, isFalse);
      expect(atlas.count, atlasMorocco.length);
      expect(await atlas.loadBox(south: 43, west: 5, north: 44, east: 6), 0);
    });
  });

  group('Launch readiness', () {
    test('every shipped language has every key (no English fallback)', () {
      for (final lang in AppLocalizations.supportedLanguageCodes) {
        expect(appStrings[lang]!.length, S.values.length, reason: 'S $lang');
        expect(forecastStrings[lang]!.length, F.values.length, reason: 'F $lang');
        expect(mapStrings[lang]!.length, M.values.length, reason: 'M $lang');
        expect(premiumStrings[lang]!.length, P.values.length, reason: 'P $lang');
      }
    });

    test('placeholders survive translation', () {
      final ph = RegExp(r'\{(\w+)\}');
      Set<String> names(String s) => ph.allMatches(s).map((m) => m[1]!).toSet();
      for (final table in <Map<String, Map<Enum, String>>>[appStrings, forecastStrings, mapStrings, premiumStrings]) {
        for (final entry in table['en']!.entries) {
          for (final lang in table.keys) {
            final v = table[lang]![entry.key];
            if (v != null) expect(names(v), names(entry.value), reason: '$lang ${entry.key}');
          }
        }
      }
    });

    test('Russia, Italy and Korea open in their language; Gulf opens in English', () {
      expect(GeoLocaleEngine.localeForCountry('RU').languageCode, 'ru');
      expect(GeoLocaleEngine.localeForCountry('IT').languageCode, 'it');
      expect(GeoLocaleEngine.localeForCountry('KR').languageCode, 'ko');
      expect(GeoLocaleEngine.localeForCountry('AE').languageCode, 'en');
      expect(GeoLocaleEngine.localeForCountry('BG').languageCode, 'en');
    });
  });
}

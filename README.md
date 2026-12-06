# SonarCast — Phases 1–4

Futuristic saltwater & freshwater fishing companion for iOS and Android, built with Flutter.

**Phase 1 includes:** project architecture, Dark/Daylight theme system, the Smart Geo-Localization & Language Engine (with the Arab-countries rule), live conditions from Open-Meteo, and the Home Dashboard with the animated Sonar / UV visualizer.

---

## 1. Setup (one time)

Requires Flutter **3.27 or newer**.

```bash
cd sonarcast
# Generate the native iOS/Android folders. Existing files (lib/, pubspec.yaml, test/) are NOT overwritten.
flutter create --project-name sonarcast --org com.yourcompany --platforms=ios,android .
flutter pub get
```

### Android — `android/app/src/main/AndroidManifest.xml`
Add these lines inside `<manifest>`, above `<application>`:

```xml
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
```

### iOS — `ios/Runner/Info.plist`
Add inside the top-level `<dict>`:

```xml
<key>NSLocationWhenInUseUsageDescription</key>
<string>SonarCast uses your location to load live weather, swell and tide conditions for your fishing spot and to pick your language.</string>
<key>CFBundleLocalizations</key>
<array>
  <string>en</string><string>ar</string><string>fr</string><string>es</string>
  <string>de</string><string>pt</string><string>ja</string>
</array>
```

### Run

```bash
flutter run
flutter test        # geo-locale rule, translations, moon, feeding, underwater, tide, lunar, proximity, library, trip briefing and community models
```

### Optional hero photo
Put a photorealistic image at `assets/images/hero.jpg` (≈1600×1000). Without it, the animated vector golden-hour scene is shown.

---

## 2. Architecture

```
lib/
├── main.dart                     # Bootstraps prefs, services and controllers (Provider)
├── app.dart                      # MaterialApp: themes, locale, localization delegates
├── core/
│   ├── theme/                    # AppColors, SonarPalette (ThemeExtension), AppTheme (dark/light)
│   ├── localization/             # S keys + 7 languages, AppLocalizations, GeoLocaleEngine, LocaleController
│   ├── services/                 # LocationService (GPS + reverse geocode), MarineWeatherService (Open-Meteo)
│   ├── models/                   # MarineConditions, HourlyPoint
│   ├── engine/                   # MoonCalculator, FeedingEngine, Clarity / Sonar / Lure engines
│   ├── settings/                 # SettingsController (theme mode, units)
│   └── utils/                    # UnitFormatter (metric / imperial)
├── features/
│   ├── home/                     # HomeController + HomeScreen + widgets (hero, status bar, grid, sonar, sheets)
│   └── settings/                 # Theme, language switcher (Auto + 7 languages, Arabic RTL), units
└── shared/widgets/               # GlassCard, SectionHeader, MoonGlyph, HourlyChart (scrubbable)
```

**State:** `provider` + `ChangeNotifier` controllers. **Data:** Open-Meteo Forecast + Marine APIs (no API key). Marine data is optional, so inland lakes and rivers show an "inland water" state instead of failing.

## 3. Smart Geo-Localization rules

1. At startup the language is guessed from the device region, then replaced as soon as GPS + reverse geocoding resolve the **physical country**.
2. The country maps to its primary language (fr, es, de, pt, ja, en). Unsupported languages fall back to English.
3. **Arab League countries → English by default.** Settings → Language lets the user switch to العربية (full RTL) or any other language. A manual choice is saved and wins over auto-detection; "Automatic" returns to detection.

## 4. Interactivity in Phase 1

| Element | Tap opens |
|---|---|
| Status bar | Bite-score ring + every factor with its +/− points |
| Air / Water / Wind / Barometer / UV / Swell tiles | Big readout, scrubbable 24h chart, angler explanation, sunrise/sunset |
| Moon tile | Moon phase disc, illumination, lunar day, feeding impact |
| Fish in the sonar | "Target detected" at its depth + zone stats + lure pick |
| Water column | Depth at the tapped point + zone / UV reach / clarity |
| Legend chips / lure card | Sonar explanation / all 4 lure color strategies |
| Location chip | Forced refresh of GPS + data |

## 5. Phase 2 — Tides, 15-day forecast & lunar tracker

New bottom navigation: **Home · Tides · Moon**.

**Tides & 15-day forecast tab**
- 15-day calendar bar: weekday, weather icon, max/min, moon phase and a fish-activity dot per day. Tap any day.
- Day overview: max/min, sunrise/sunset, wind, swell, UV, rain chance, peak fishing hour and the day's activity score.
- **Minute-by-minute tide curve**: drag along it to read any minute: height, rising/falling, flow rate (m/h), plus swell height and period, water temperature, pressure and wind speed/direction interpolated for that exact minute. Highs and lows are labelled to the minute (tap a chip to jump to it, with haptic ticks as you scrub past them). Night hours are shaded and "now" is marked.
- Solunar timeline: major (≈2 h, moon overhead/underfoot) and minor (≈1 h, moonrise/moonset) windows on a 24 h bar.
- Hour-by-hour cards. Tap one for every metric plus the activity score and the reasons behind it.

**Moon tab**
- Live phase, illumination, lunar day and distance. Moonrise, overhead transit and moonset for your spot.
- Countdown to the next full and new moon.
- How the moon affects feeding, with a tip for the current phase.
- 30-day moon calendar, rated 1–3 by phase strength. Tap a day for its rise/set times and solunar windows.

**Tide data sources** (`lib/core/services/tide_service.dart`)
- Default, no key needed: Open-Meteo `sea_level_height_msl` (global ocean model, ~8 km). Highs and lows are found by cubic Hermite interpolation to the minute. Labelled "not for navigation".
- Optional harbour-station predictions, used for the next 7 days when a key is provided:

```bash
flutter run --dart-define=WORLDTIDES_KEY=your_key      # worldtides.info
flutter run --dart-define=STORMGLASS_KEY=your_key      # stormglass.io
```

**Engines**
- `LunarEngine`: moon position, illumination, rise/set, transits and solunar windows (port of the SunCalc formulas, fully offline).
- `ActivityEngine`: hourly fish-activity score from solunar windows, dawn/dusk, moon phase, tidal flow, pressure trend and wind.

## 6. Phase 3 — Global map, pin drop & proximity

New tab order: **Home · Tides · Map · Moon**.

- **Interactive world map** (`flutter_map`, OpenStreetMap data, CARTO dark/light tiles that follow the app theme). Pins glow cyan for saltwater and green for freshwater. Your own pins get an amber ring (private) or violet ring (public).
- **Proximity-first list**: a pull-up sheet sorted by distance from your GPS position (km or miles, following your unit setting), grouped into **Nearby (≤ 50 km) · Regional (≤ 500 km) · Worldwide**.
- **Filters**: All / Saltwater / Freshwater / My spots, plus the terrain badges.
- **Water environments**: saltwater (ocean, sea, beach, coastal cliffs, harbor, reef, offshore boat zone) and freshwater (river, stream/wadi, lake, reservoir, dam).
- **Terrain & bottom badges**, each with an angler tip: Rocky / Reefs (snag warning) · Sandy Beach (surfcasting) · Mountainous / Cliffs / Highland Rivers · Muddy / Mixed / Pier & Marina.
- **Drop a pin**: long-press anywhere, then name it and choose water type, environment, terrain, Private or Public, and notes. Live data for those exact coordinates loads immediately in the form: weather, swell, water temperature, current tide plus next high/low (saltwater), or river discharge against its normal level (freshwater, Open-Meteo GloFAS flood API). If the ocean model has no data at that point, the form switches to freshwater automatically.
- **Spot sheet**: badges, terrain tip, signature species, live conditions, **Directions** (opens Google Maps) and **15-day forecast** (opens the Tides tab for that spot, with a "Use my location" button to switch back). Your own spots can be made public or private, or deleted.
- 42 featured spots worldwide (approximate public locations) in `lib/core/data/featured_spots.dart`.
- Your pins are saved on the device (`SpotStore`). Public pins carry `visibility: public`, ready for the community backend.

**Production map tiles.** The CARTO basemaps are fine for development. For a store release, use a provider plan that allows commercial use and pass its URLs:

```bash
flutter run --dart-define=MAP_TILES_DARK="https://.../{z}/{x}/{y}.png?key=KEY" \
            --dart-define=MAP_TILES_LIGHT="https://.../{z}/{x}/{y}.png?key=KEY"
```

**Android:** to let "Directions" open Google Maps on Android 11+, add inside `<manifest>` in `AndroidManifest.xml`:

```xml
<queries>
  <intent>
    <action android:name="android.intent.action.VIEW" />
    <data android:scheme="https" />
  </intent>
</queries>
```

## 7. Phase 4 — Library, community, trip briefing, gear & Premium

Bottom navigation: **Home · Tides · Map · Library · Community**. The Moon screen opens from the Home moon tile and from the moon button in the Tides header.

### Fish & bait library (`lib/features/library`)
- 21 saltwater and freshwater species: region, typical size, a 12-month season bar (peak season plus **spawning months with a conservation alert**), natural baits, artificial lures, step-by-step rigging and a casting tip.
- 20 baits and lures, each with a description and tip, and links back to the species that take them.
- Search plus filters for Saltwater, Freshwater and "In season now". Seasons flip automatically south of the equator.
- Closed seasons are legal rules that differ by country, so the app shows biological spawning periods and tells anglers to check local regulations. It never invents closure dates.
- Fish are drawn as vector art. To use photos, add `assets/images/species/<id>.jpg` and declare `- assets/images/species/` in `pubspec.yaml`.
- Species texts are English for now; the whole interface around them is translated.

### Start fishing trip & gear checklist (`lib/features/trip`)
- "Start fishing trip" (on Home and in every spot sheet): pick a spot and departure time within 15 days. The app loads that spot's forecast and builds a briefing covering heat and UV, cold and wind chill, rain, wind, swell (with extra danger levels on rocks), thunderstorms, darkness, tide direction at departure, and the best bite window nearby.
- "Open gear checklist" adds the suggested items (UV shirt, thermals, headlamp, life jacket…) marked ★.
- Checklist: Rods, Reels, Landing net, Baits, Elastic thread, Lures, Pliers, Headlamp, First aid and more, grouped by category. Tick items off, add your own, swipe to delete. Saved on the device.

### Premium (RevenueCat) (`lib/features/premium`)
| Free plan | Premium |
|---|---|
| Current weather for your 3 nearest spots and your own pins | Live conditions for every spot |
| Today's tides and hourly forecast | Full 15-day forecast |
| Basic fish library | Full rigging & technique guides |
| Up to 3 custom spots | Unlimited custom spots |
| Gear checklist, trip briefing, community | Sonar & UV visualizer, solunar tables |

Setup:
1. In App Store Connect / Google Play Console create a **yearly auto-renewing subscription ($24.99)** with a **3-day free-trial introductory offer**, and a **non-consumable lifetime product ($49.99)**. (Stores use .99 price points; if you want exactly $25 / $50, pick the nearest tier available in each country.)
2. In RevenueCat create the entitlement `premium` and an offering `default` with the `$rc_annual` and `$rc_lifetime` packages.
3. Build with your keys:
```bash
flutter run --dart-define=RC_IOS_KEY=appl_xxx --dart-define=RC_ANDROID_KEY=goog_xxx \
            --dart-define=PRIVACY_URL=https://your-site/privacy --dart-define=TERMS_URL=https://your-site/terms
```
4. iOS: enable the **In-App Purchase** capability in Xcode.

The paywall shows live store prices, the trial length read from the store, auto-renewal terms, **Restore purchases**, **Manage subscription**, Terms and Privacy links, as Apple and Google require. Debug builds have a "toggle Premium" switch in Settings for testing.

### Community (`lib/features/community`)
- **Catch feed**: photo (camera or gallery), species, weight and length (in your units), bait or lure, tackle setup, caption and a spot *name*. Exact coordinates are never shared. **Conditions are logged automatically** at catch time: air and water temperature, wind, pressure trend, swell, tide direction and moon phase. Likes and comments.
- **Forum**: topics with replies.
- **Moderation** (required by the App Store for user content): Report hides the item immediately and sends it to the `reports` table. Block user hides all of that angler's content. Users can delete their own posts. Community rules are shown when picking a display name.
- **Backend**: Supabase. Run `supabase/schema.sql`, enable Anonymous sign-ins, create the public storage bucket `catch-photos`, then:
```bash
flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=eyJ...
```
  Without these keys the community runs in on-device mode: everything works, a banner explains that posts stay on the phone, and no fake posts are shown.

### Extra platform setup
iOS `Info.plist`:
```xml
<key>NSCameraUsageDescription</key>
<string>Take photos of your catches to share with the community.</string>
<key>NSPhotoLibraryUsageDescription</key>
<string>Choose catch photos to share with the community.</string>
```

## 8. Spots everywhere & real fish photos

**Spots in every country.** 219 curated spots: every Moroccan coastal city from Saïdia to the far south, its river mouths (Moulouya, Loukkos, Sebou, Bou Regreg, Oum Er-Rbia, Souss, Massa), dams and lakes (Al Massira, Al Wahda, Lalla Takerkoust, SMBA, Aguelmam Azigza, Dayet Aoua, Tislit…), plus coastal and river cities across North Africa, the Middle East, Europe, the Americas, Africa, Asia and Oceania.
On top of that, the map **discovers spots automatically** around you and wherever you move it (zoom ≥ 8.5), from OpenStreetMap: fishing places, beaches, capes, piers, breakwaters, marinas, rivers, lakes, lagoons, reservoirs and dams. This works in any city in the world (`lib/core/services/osm_spot_service.dart`), with names in the user's language when OSM has them. For production traffic use your own Overpass server: `--dart-define=OVERPASS_URL=…`.

**Real fish photos.** The library and the catch feed show real photos of every species, loaded from Wikimedia Commons through the Wikipedia API. Only free-licence images are used, and the author and licence appear on the photo (tap them to open the original). They are cached on the device for 30 days, and the vector fish stays as an offline fallback. The species page also shows a short Wikipedia description in the user's language when one exists. To ship your own photos, add `assets/images/species/<id>.jpg` and declare that folder in `pubspec.yaml`; bundled photos take priority.

## 9. Status
All four phases are implemented. Before store submission: test on real devices, connect RevenueCat and Supabase, add production map tiles, write your privacy policy, and test purchases with sandbox accounts.

## 10. Directions & live demo

- Spot detail sheet: **Google Maps** and **Waze** buttons (plus Apple Maps on iOS) open turn-by-turn navigation to the exact coordinates via `url_launcher`. On Android, add to `AndroidManifest.xml` inside `<queries>`:
  `<intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent>`
- Featured spots: 223 worldwide, incl. Casablanca port (Moulay Youssef jetty), El Hank, Aïn Diab, Sidi Abderrahmane and Aïn Sebaâ. OpenStreetMap discovery adds beaches, piers, jetties, marinas, rivers/wadis, dams and lakes around any city once you zoom in (zoom ≥ 8.5).
- `SonarCast Live Demo.html`: a browser demo (no Flutter needed) with satellite map, live OSM spots, Open-Meteo conditions, Waze/Google Maps buttons and real Wikimedia Commons fish photos.

## 11. Spot atlas & Premium conversion (v7)

**Morocco atlas** – `lib/core/data/atlas_morocco.dart` bundles 341 spots built from OpenStreetMap
(127 beaches, 104 wadi/river points, 64 dams, 29 lakes & reservoirs, 11 ports/marinas, 6 capes),
with Arabic names where OSM has them. It works offline and doesn't depend on Overpass (which is
often overloaded). `supabase/schema.sql` adds a read-only `atlas_spots` table and
`supabase/seed_atlas_morocco.sql` fills it, so you can grow the atlas (more countries, corrections)
without shipping an app update. Regenerate with `python3 gen/atlas.py` (data © OpenStreetMap
contributors, ODbL: keep the attribution in the app).

**Free vs Premium on the map**
- Free: the 10 nearest atlas spots around the map centre, featured spots, live OSM discovery, 3 saved spots.
- Premium: every atlas spot. Free users see locked padlock pins within 80 km plus a banner
  "N more spots in this area with Premium" → paywall.

**Paywall**
- New first benefit: "Every spot in your country".
- Free/Premium comparison table, "≈ price / month" under the yearly plan (store currency),
  and a clear trial timeline (today → cancel anytime → billing day).

**Map**: satellite imagery with roads and place names by default (Esri), switchable to the street map.
For a published app, use your own imagery key (`--dart-define=MAP_TILES_SAT=...`); Esri's public tile
URLs are fine for development but production use needs an ArcGIS Location Platform account (or swap to
MapTiler / Mapbox satellite).

## 12. World spot atlas (every country)

The Morocco atlas is bundled in the app. The rest of the world is too big for that (millions of
spots), so it lives in Supabase and the app loads it per map area.

**Pipeline** – `tools/atlas/build_atlas.py` downloads each country from Geofabrik (OpenStreetMap
extracts), keeps beaches, capes, piers, breakwaters, groynes, marinas, harbours, lagoons, dams,
reservoirs, named lakes, named rivers/wadis (one point every ~15 km, max 12 per river) and
leisure=fishing places, names unnamed jetties/beaches after the nearest town, removes duplicates
within 300 m and upserts into `atlas_spots`. Offline tests: `cd tools/atlas && python3 -m unittest`.

**Run it for the whole world (free, in the cloud)**
1. Push this project to a GitHub repository.
2. In Supabase run `supabase/schema.sql` (creates `atlas_spots` + `atlas_in_box`).
3. GitHub → Settings → Secrets → Actions: add `SUPABASE_URL` and `SUPABASE_SERVICE_KEY` (service_role).
4. GitHub → Actions → "World spot atlas" → Run workflow (continent `all`). One job per continent,
   ~1–5 h each. It re-runs on the 2nd of every month to pick up new OSM data.

Or locally for one country: `python3 tools/atlas/build_atlas.py --region europe/france --upload`
(needs `osmium-tool`). `--list` prints every available region.

**Storage**: expect roughly 1.5–3 million rows worldwide (~0.5–1 GB). That is above Supabase's free
500 MB, so plan for the Pro plan (8 GB) or start with the continents you launch in.

**App** – `AtlasService` calls `atlas_in_box` for each 1° tile in view (zoom ≥ 7), keeps what it
loaded, and falls back to the bundled Morocco atlas without Supabase. Free users see the 10 nearest
atlas spots plus locked pins; Premium sees them all. Markers are limited to the visible area.

## 13. Store-ready pieces (v10)

- **10 languages**: en, ar, fr, es, de, pt, it, ru, ja, ko (442 texts each, tested for missing keys and placeholders).
  Russia/Belarus/Kazakhstan open in Russian, Italy in Italian, Korea in Korean, Gulf countries in English with Arabic one tap away.
- **Legal**: Privacy Policy + Terms of Use (GDPR, CCPA, Gulf PDPL, store rules) in `assets/legal/`, shown in-app and
  published as web pages with `tools/build_site.py` (GitHub Pages, `docs/`).
- **Account & data deletion** in Settings (Supabase `delete_my_account()` + photo removal + local wipe), as Apple and Google require.
- **Safety notice** on first launch (fishing licence, protected areas, dangerous rocks, not for navigation).
- **Photos lose their GPS metadata** before upload (secret spots stay secret).
- **Native setup**: `python3 tools/setup_platforms.py` (permissions in 10 languages, Waze/Google Maps schemes, iOS 13, minSdk 23, icons).
- **App icon**: `assets/icon/` (sonar screen with fish), generated with flutter_launcher_icons.
- **Store listings**: `fastlane/metadata/` (App Store) and `fastlane/metadata/android/` (Play), 10 languages, within store length limits.
- **One config file**: `config.example.json` → `config.json` → `flutter run --dart-define-from-file=config.json`.
- **Step-by-step launch**: see `LAUNCH.md`.

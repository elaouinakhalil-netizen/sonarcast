# SonarCast — launch guide (App Store + Google Play, worldwide)

Everything in the code is ready. What's left are the steps only you can do (accounts, keys, payments).
Work through them in order; each one says how long it takes.

---

## 0. What you need (once)

| Account | Cost | Why |
|---|---|---|
| Apple Developer Program | $99 / year | Publish on the App Store, TestFlight |
| Google Play Console | $25 once | Publish on Google Play |
| RevenueCat | free until $2.5k/month revenue | Subscriptions on both stores |
| Supabase | free → Pro $25/month for the world atlas | Community, spot database |
| MapTiler (or Esri) | free tier → ~$25+/month at scale | Satellite map in production |
| A Mac with Xcode | — | Needed to build the iPhone version |
| GitHub | free | Hosting privacy/terms pages + the atlas pipeline |

Register as a **company** if you can (SARL / LLC / GmbH…): Apple shows the seller name on the store, and
some countries (EU, Korea) require a trader address and contact.

---

## 1. Build and test on your phone (day 1)

```bash
cp config.example.json config.json          # fill in what you already have
python3 tools/setup_platforms.py            # iOS/Android folders, permissions, icons
flutter analyze                             # send me any errors and I'll fix them
flutter test
flutter run --dart-define-from-file=config.json
```
Android phone: `flutter build apk --dart-define-from-file=config.json` and install the APK.

The app works without any key (demo mode): community stays on the phone, purchases show "store unavailable".

---

## 2. Legal pages (30 min)

1. Edit `config.json`: `PUBLISHER_NAME`, `SUPPORT_EMAIL`, `GOVERNING_LAW`.
2. `python3 tools/build_site.py` → creates `docs/privacy.html`, `terms.html`, `support.html`.
3. Push to GitHub → Settings → Pages → branch `main`, folder `/docs`.
4. Put the URLs in `config.json` (`PRIVACY_URL`, `TERMS_URL`) and in `fastlane/metadata/*/privacy_url.txt` & `support_url.txt`.

The same texts are bundled in the app (Settings → Account & privacy), so the app never shows a dead link.

---

## 3. Supabase (1 hour)

1. New project (region: **Frankfurt (eu-central-1)**: good for Europe, Gulf and Morocco; GDPR-friendly).
2. Authentication → Providers → enable **Anonymous sign-ins**.
3. Storage → new **public** bucket `catch-photos`.
4. SQL editor → run `supabase/schema.sql`, then `supabase/seed_atlas_morocco.sql`.
5. Settings → API → copy `URL` and `anon` key into `config.json`.
6. World atlas: see README §12 (GitHub Actions, one click). Start with Europe + Middle East if you stay on the free plan.

---

## 4. Products and prices (1–2 hours)

**App Store Connect** → your app → Monetization:
- Subscription group `SonarCast Premium` → auto-renewable **`sonarcast_premium_yearly`**, 1 year, **$24.99** (USD base; Apple converts to every country, you can adjust e.g. AED 89.99, SAR 89.99, EUR 24.99, GBP 21.99, AUD 39.99, RUB 1 990, KRW 33 000, JPY 3 900).
  Introductory offer: **Free trial, 3 days** (or 1 week, both convert well).
- In-App Purchase → **Non-consumable** **`sonarcast_premium_lifetime`**, **$49.99**.
- Fill the localized display names (EN, AR, FR, DE, ES, PT, IT, RU, JA, KO).

**Google Play Console** → Monetize → Products:
- Subscription `sonarcast_premium_yearly` → base plan `yearly` auto-renewing, $24.99, offer **free trial 3 days**.
- In-app product `sonarcast_premium_lifetime`, $49.99.
- Pricing: "Set prices for all countries" from USD, then round per country.

**RevenueCat**:
- Project → add iOS app (App Store Connect API key / shared secret) and Android app (Google service account JSON).
- Entitlement **`premium`** → attach both products.
- Offering **`default`** → packages: `$rc_annual` = yearly, `$rc_lifetime` = lifetime.
- Copy the public SDK keys (`appl_…`, `goog_…`) into `config.json`.
- Test with a Sandbox tester (iOS) and a License tester (Google).

Russia note: Apple and Google currently can't charge users in Russia; the app will still be listed
(Google) or need to be excluded (check App Store availability). Russian speakers elsewhere (Kazakhstan,
Belarus, Baltic states, Israel, Germany) can pay normally.

---

## 5. Store listing (2 hours)

Texts are ready in 10 languages: `fastlane/metadata/` (iOS) and `fastlane/metadata/android/` (Play).
Upload by hand or with fastlane (`fastlane deliver` / `fastlane supply`).

Screenshots (needed: iPhone 6.9" and 6.5", iPad 13" if you support iPad, Android phone):
the 6 best screens are: 1. satellite map with spots, 2. spot sheet with Waze/Google Maps, 3. home with bite score + sonar,
4. tides & 15-day forecast, 5. fish library with real photos, 6. paywall (Free vs Premium). Use `flutter run` on a simulator
and take them with Cmd+S (iOS Simulator) or the Android emulator camera button.

**Category**: Sports (primary), Weather or Navigation (secondary). **Age rating**: 12+ (user-generated content,
unrestricted web via Wikipedia links). Content rights: you use OpenStreetMap (ODbL), Wikimedia Commons and Esri/MapTiler,
all credited in the app.

---

## 6. Privacy forms

**Apple App Privacy** ("Data Not Linked to You" unless noted):
- Location → Precise location → App functionality. Not used for tracking.
- User Content → Photos, Other user content → App functionality (only if community is on).
- Identifiers → User ID (anonymous Supabase/RevenueCat ID) → App functionality.
- Purchases → Purchase history → App functionality.
- Tracking: **No**.

**Google Play Data safety**: Location (approximate & precise, processed ephemerally, not shared), Photos & user
content (collected, optional, deletable), App activity none, Device IDs (RevenueCat app user ID). Data encrypted
in transit: yes. Users can request deletion: yes (in-app + email).

**Account deletion URL** (Play requires one): `https://YOUR-SITE/support.html` (explains in-app deletion + email).

---

## 7. Review notes (paste in App Store Connect / Play)

> SonarCast needs location to show conditions near the user; it works with a manually chosen spot if location is denied.
> Premium can be tested with the sandbox account below. Community content can be reported and users blocked from every
> post's menu; reports are reviewed within 24 h. Account & data deletion: Settings → Account & privacy.

---

## 8. Release plan

1. **Internal test** (TestFlight + Play internal testing) with 10–20 friends: 1 week.
2. **Soft launch**: Morocco, UAE, Saudi Arabia, France, Spain → watch crashes, trial conversion, reviews.
3. **Worldwide**: USA, UK, Australia, Canada, Germany, Italy, Japan, Korea, Gulf, then all countries.
4. Ask happy users for a rating after their 3rd saved spot or first shared catch.

---

## 9. What still needs you (can't be done from code)

- [ ] Accounts in section 0 and payment of the fees
- [ ] `config.json` filled with your real keys
- [ ] Build on your machine (`flutter analyze` → send me errors)
- [ ] Products in App Store Connect / Play Console + RevenueCat
- [ ] Hosting the legal pages (GitHub Pages)
- [ ] Screenshots
- [ ] Run the world-atlas workflow once
- [ ] A production map key (MapTiler / Esri)

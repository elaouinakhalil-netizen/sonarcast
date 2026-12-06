import 'dart:ui';

import 'app_localizations.dart';

/// Member states of the Arab League (ISO 3166-1 alpha-2).
/// Rule: users located in these countries get English by default and can
/// switch to Arabic (RTL) or any other language in Settings.
const Set<String> arabCountries = {
  'DZ', 'BH', 'KM', 'DJ', 'EG', 'IQ', 'JO', 'KW', 'LB', 'LY', 'MR',
  'MA', 'OM', 'PS', 'QA', 'SA', 'SO', 'SD', 'SY', 'TN', 'AE', 'YE',
};

/// Primary local language per country, for languages the app ships.
/// Countries not listed (or whose language is not shipped) fall back to English.
const Map<String, String> countryPrimaryLanguage = {
  // French
  'FR': 'fr', 'BE': 'fr', 'LU': 'fr', 'MC': 'fr', 'SN': 'fr', 'CI': 'fr',
  'CM': 'fr', 'ML': 'fr', 'BF': 'fr', 'NE': 'fr', 'GN': 'fr', 'BJ': 'fr',
  'TG': 'fr', 'GA': 'fr', 'CG': 'fr', 'CD': 'fr', 'MG': 'fr', 'HT': 'fr',
  'PF': 'fr', 'NC': 'fr', 'RE': 'fr', 'GP': 'fr', 'MQ': 'fr', 'GF': 'fr',
  // Spanish
  'ES': 'es', 'MX': 'es', 'AR': 'es', 'CO': 'es', 'CL': 'es', 'PE': 'es',
  'VE': 'es', 'EC': 'es', 'GT': 'es', 'CU': 'es', 'BO': 'es', 'DO': 'es',
  'HN': 'es', 'PY': 'es', 'SV': 'es', 'NI': 'es', 'CR': 'es', 'PA': 'es',
  'UY': 'es', 'PR': 'es', 'GQ': 'es',
  // German
  'DE': 'de', 'AT': 'de', 'CH': 'de', 'LI': 'de',
  // Portuguese
  'PT': 'pt', 'BR': 'pt', 'AO': 'pt', 'MZ': 'pt', 'CV': 'pt', 'GW': 'pt',
  'ST': 'pt', 'TL': 'pt',
  // Italian
  'IT': 'it', 'SM': 'it', 'VA': 'it',
  // Russian (Russia and Russian-speaking neighbours)
  'RU': 'ru', 'BY': 'ru', 'KZ': 'ru', 'KG': 'ru',
  // Japanese & Korean
  'JP': 'ja', 'KR': 'ko',
  // English
  'US': 'en', 'GB': 'en', 'AU': 'en', 'NZ': 'en', 'IE': 'en', 'CA': 'en',
  'ZA': 'en', 'SG': 'en', 'PH': 'en', 'NG': 'en', 'KE': 'en', 'GH': 'en',
  'IN': 'en', 'MY': 'en', 'HK': 'en', 'MT': 'en', 'CY': 'en', 'JM': 'en',
  // Not shipped yet, English for now: BG, NL, SE, NO, DK, FI, PL, GR, TR, CN, TW, TH, ID, VN…
};

abstract final class GeoLocaleEngine {
  static bool isArabCountry(String? countryCode) =>
      countryCode != null && arabCountries.contains(countryCode.toUpperCase());

  /// Locale the UI should start in for a user located in [countryCode].
  static Locale localeForCountry(String? countryCode) {
    if (countryCode == null || countryCode.isEmpty) return const Locale('en');
    final code = countryCode.toUpperCase();
    if (arabCountries.contains(code)) return const Locale('en');
    final language = countryPrimaryLanguage[code] ?? 'en';
    return AppLocalizations.supportedLanguageCodes.contains(language)
        ? Locale(language)
        : const Locale('en');
  }

  /// Best guess before GPS resolves: use the device region if present,
  /// otherwise the device language (Arabic devices without a region start in English).
  static Locale fromDeviceLocale(Locale device) {
    final country = device.countryCode;
    if (country != null && country.isNotEmpty) return localeForCountry(country);
    final language = device.languageCode;
    if (language == 'ar') return const Locale('en');
    return AppLocalizations.supportedLanguageCodes.contains(language)
        ? Locale(language)
        : const Locale('en');
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'strings.dart';
import 'strings_forecast.dart';
import 'strings_map.dart';
import 'strings_premium.dart';

export 'strings.dart' show S;
export 'strings_forecast.dart' show F;
export 'strings_map.dart' show M;
export 'strings_premium.dart' show P;

class AppLocalizations {
  AppLocalizations(this.locale);

  final Locale locale;

  static const List<String> supportedLanguageCodes = ['en', 'ar', 'fr', 'es', 'de', 'pt', 'it', 'ru', 'ja', 'ko'];

  /// Native display names for the language switcher.
  static const Map<String, String> nativeNames = {
    'en': 'English',
    'ar': 'العربية',
    'fr': 'Français',
    'es': 'Español',
    'de': 'Deutsch',
    'pt': 'Português',
    'it': 'Italiano',
    'ru': 'Русский',
    'ja': '日本語',
    'ko': '한국어',
  };

  static List<Locale> get supportedLocales =>
      supportedLanguageCodes.map((code) => Locale(code)).toList(growable: false);

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) =>
      Localizations.of<AppLocalizations>(context, AppLocalizations)!;

  bool get isRtl => locale.languageCode == 'ar';

  /// Returns the translation for [key] (an [S], [F], [M] or [P] key), falling back to English, with
  /// `{placeholder}` substitution from [args].
  String t(Enum key, [Map<String, String> args = const {}]) {
    final Map<String, Map<Enum, String>> table = switch (key) {
      F() => forecastStrings,
      M() => mapStrings,
      P() => premiumStrings,
      _ => appStrings,
    };
    var value = table[locale.languageCode]?[key] ?? table['en']![key] ?? key.name;
    args.forEach((name, replacement) {
      value = value.replaceAll('{$name}', replacement);
    });
    return value;
  }
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      AppLocalizations.supportedLanguageCodes.contains(locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) =>
      SynchronousFuture<AppLocalizations>(AppLocalizations(locale));

  @override
  bool shouldReload(covariant LocalizationsDelegate<AppLocalizations> old) => false;
}

extension AppLocalizationsContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

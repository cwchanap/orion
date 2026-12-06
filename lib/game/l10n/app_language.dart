import 'dart:ui' show Locale;

/// The languages the game ships in.
///
/// Chinese is Traditional only. [label] is the language's own name and is
/// deliberately never translated: a player must always be able to find
/// their way back to a language they can read.
enum AppLanguage {
  en(locale: Locale('en'), label: 'English', storageValue: 'en'),
  ja(locale: Locale('ja'), label: '日本語', storageValue: 'ja'),
  zhHant(
    locale: Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
    label: '繁體中文',
    storageValue: 'zh_Hant',
  );

  const AppLanguage({
    required this.locale,
    required this.label,
    required this.storageValue,
  });

  /// The locale the app runs under. Chinese always carries the Hant script
  /// so CJK glyphs render with Traditional shapes.
  final Locale locale;

  /// The language's name in its own script.
  final String label;

  /// The value persisted under `orion.language`.
  final String storageValue;

  /// The language stored as [value], or null when it is absent or unknown.
  static AppLanguage? fromStorageValue(String? value) {
    for (final language in values) {
      if (language.storageValue == value) {
        return language;
      }
    }
    return null;
  }
}

/// Picks the game language for a device's preferred [locales], most
/// preferred first: the first locale that is English, Japanese or Chinese
/// (any script or region) wins, and Chinese maps to Traditional. A device
/// that prefers none of them gets English.
AppLanguage resolveDeviceLanguage(Iterable<Locale> locales) {
  for (final locale in locales) {
    switch (locale.languageCode) {
      case 'en':
        return AppLanguage.en;
      case 'ja':
        return AppLanguage.ja;
      case 'zh':
        return AppLanguage.zhHant;
    }
  }
  return AppLanguage.en;
}

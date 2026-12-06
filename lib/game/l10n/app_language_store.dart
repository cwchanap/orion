import 'package:shared_preferences/shared_preferences.dart';

import 'app_language.dart';

/// Persists the player's explicit language choice. No stored choice means
/// the game follows the device. Reset Campaign never touches it.
abstract interface class AppLanguageStore {
  /// The stored choice, or null when none was made (or it is unreadable).
  Future<AppLanguage?> load();
  Future<void> save(AppLanguage language);
}

class SharedPreferencesAppLanguageStore implements AppLanguageStore {
  SharedPreferencesAppLanguageStore({required this.preferences});

  static const key = 'orion.language';

  final SharedPreferences preferences;

  @override
  Future<AppLanguage?> load() async {
    try {
      return AppLanguage.fromStorageValue(preferences.getString(key));
    } on TypeError {
      // A non-string value under key makes getString throw.
      return null;
    }
  }

  @override
  Future<void> save(AppLanguage language) async {
    final persisted = await preferences.setString(key, language.storageValue);
    if (!persisted) {
      throw StateError('Failed to save the language.');
    }
  }
}

class InMemoryAppLanguageStore implements AppLanguageStore {
  InMemoryAppLanguageStore({this.value});

  AppLanguage? value;

  @override
  Future<AppLanguage?> load() async => value;

  @override
  Future<void> save(AppLanguage language) async {
    value = language;
  }
}

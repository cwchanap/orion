import 'package:flame_audio/flame_audio.dart' show AudioPlayer;
import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry, debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

import 'game/feedback/game_feedback.dart';
import 'game/l10n/app_language.dart';
import 'game/l10n/app_language_store.dart';
import 'game/l10n/l10n.dart';
import 'game/ui/orion_game_page.dart';
import 'game/ui/orion_theme_data.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await AudioPlayer.global.setAudioContext(gameAudioContext);
  } catch (error) {
    debugPrint('Orion: failed to configure shared audio context: $error');
  }
  _registerFontLicenses();
  // Read before the first frame so the app never opens in the wrong language.
  final languageStore = await _openLanguageStore();
  runApp(
    OrionApp(
      languageStore: languageStore,
      initialLanguage: await languageStore?.load(),
    ),
  );
}

/// The language store, or null when SharedPreferences is unavailable; the
/// game then follows the device and does not remember a change.
Future<AppLanguageStore?> _openLanguageStore() async {
  try {
    return SharedPreferencesAppLanguageStore(
      preferences: await SharedPreferences.getInstance(),
    );
  } catch (error) {
    debugPrint('Orion: failed to open the language store: $error');
    return null;
  }
}

/// `assets/fonts/` ships Oxanium and ChakraPetch under the OFL, which
/// requires the licence to accompany the distributed font. Registering them
/// here is what actually ships them in the binary that embeds the fonts —
/// declaring the .txt files as assets alone does not surface them anywhere.
void _registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    final oxanium = await rootBundle.loadString('assets/fonts/OFL-Oxanium.txt');
    yield LicenseEntryWithLineBreaks(['Oxanium'], oxanium);
    final chakraPetch = await rootBundle.loadString(
      'assets/fonts/OFL-ChakraPetch.txt',
    );
    yield LicenseEntryWithLineBreaks(['ChakraPetch'], chakraPetch);
  });
}

class OrionApp extends StatefulWidget {
  const OrionApp({super.key, this.languageStore, this.initialLanguage});

  /// Where a language change is saved; null keeps it for this session only.
  final AppLanguageStore? languageStore;

  /// The stored language choice; null follows the device.
  final AppLanguage? initialLanguage;

  @override
  State<OrionApp> createState() => _OrionAppState();
}

class _OrionAppState extends State<OrionApp> with WidgetsBindingObserver {
  /// The player's explicit choice; null follows the device.
  late AppLanguage? _chosen = widget.initialLanguage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (_chosen == null) {
      setState(() {});
    }
  }

  void _setLanguage(AppLanguage language) {
    if (language == _chosen) {
      return;
    }
    setState(() => _chosen = language);
    _saveLanguage(language);
  }

  Future<void> _saveLanguage(AppLanguage language) async {
    try {
      await widget.languageStore?.save(language);
    } catch (error) {
      // The choice still applies for this session.
      debugPrint('Orion: failed to save the language: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final language =
        _chosen ??
        resolveDeviceLanguage(
          WidgetsBinding.instance.platformDispatcher.locales,
        );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      // The app name stays English in every language.
      title: 'Last Hearth',
      theme: orionThemeData,
      locale: language.locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: OrionGamePage(language: language, onLanguageChanged: _setLanguage),
    );
  }
}

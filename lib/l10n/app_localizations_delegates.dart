import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import 'app_localizations.dart';

/// Delegates for `MaterialApp.localizationsDelegates`.
///
/// `flutter gen-l10n` still emits `AppLocalizations.localizationsDelegates`
/// against the deprecated `flutter_localizations` Material/Cupertino
/// delegates, whose types material_ui and cupertino_ui widgets cannot
/// resolve. This list swaps in the material_ui and cupertino_ui globals and
/// keeps the widgets delegate, which has not moved.
const appLocalizationsDelegates = <LocalizationsDelegate<dynamic>>[
  AppLocalizations.delegate,
  ...GlobalMaterialLocalizations.delegates,
  ...GlobalCupertinoLocalizations.delegates,
  GlobalWidgetsLocalizations.delegate,
];

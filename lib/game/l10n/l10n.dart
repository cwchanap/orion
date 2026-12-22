import 'package:flutter/widgets.dart';

import '../../l10n/app_localizations.dart';

export '../../l10n/app_localizations.dart' show AppLocalizations;
export '../../l10n/app_localizations_delegates.dart'
    show appLocalizationsDelegates;

/// English strings for code that has no [BuildContext] (and for tests).
final AppLocalizations englishL10n = lookupAppLocalizations(const Locale('en'));

extension L10nContext on BuildContext {
  /// The localized strings for this subtree.
  ///
  /// Falls back to English when no [AppLocalizations] is in scope, so a bare
  /// `MaterialApp` (the usual widget-test host) keeps rendering English
  /// without registering our delegates.
  AppLocalizations get l10n =>
      Localizations.of<AppLocalizations>(this, AppLocalizations) ?? englishL10n;
}

extension L10nLocale on AppLocalizations {
  /// The locale these strings were looked up for, for text the Flame layer
  /// paints itself. Chinese keeps its Hant script (see `AppLanguage.locale`).
  Locale get locale {
    final parts = localeName.split('_');
    return Locale.fromSubtags(
      languageCode: parts.first,
      scriptCode: parts.length > 1 ? parts[1] : null,
    );
  }
}

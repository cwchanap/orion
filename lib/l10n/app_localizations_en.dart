// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsSoundEffects => 'Sound Effects';

  @override
  String get settingsMusic => 'Music';

  @override
  String get settingsHaptics => 'Haptics';

  @override
  String get settingsReducedMotion => 'Reduced Motion';

  @override
  String get settingsReducedMotionFollowsOn => 'Follows system • On';

  @override
  String get settingsReducedMotionFollowsOff => 'Follows system • Off';

  @override
  String get settingsReducedMotionSemanticsOn => 'Reduced motion on';

  @override
  String get settingsReducedMotionSemanticsOff => 'Reduced motion off';

  @override
  String get settingsReplayTutorial => 'Replay Tutorial';

  @override
  String get settingsReplayTutorialConfirmed =>
      'Tutorial will replay on your next Ember Road run.';

  @override
  String get settingsResetCampaign => 'Reset Campaign';

  @override
  String get settingsDone => 'Done';

  @override
  String get resetCampaignWarning =>
      'Reset wipes the whole saved profile: recruited members, member levels, squad, route results (medals and blueprints), Endless records, and Scrip. This cannot be undone.';
}

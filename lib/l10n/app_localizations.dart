import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ja.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ja'),
    Locale('zh'),
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
  ];

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @settingsSoundEffects.
  ///
  /// In en, this message translates to:
  /// **'Sound Effects'**
  String get settingsSoundEffects;

  /// No description provided for @settingsMusic.
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get settingsMusic;

  /// No description provided for @settingsHaptics.
  ///
  /// In en, this message translates to:
  /// **'Haptics'**
  String get settingsHaptics;

  /// No description provided for @settingsReducedMotion.
  ///
  /// In en, this message translates to:
  /// **'Reduced Motion'**
  String get settingsReducedMotion;

  /// No description provided for @settingsReducedMotionFollowsOn.
  ///
  /// In en, this message translates to:
  /// **'Follows system • On'**
  String get settingsReducedMotionFollowsOn;

  /// No description provided for @settingsReducedMotionFollowsOff.
  ///
  /// In en, this message translates to:
  /// **'Follows system • Off'**
  String get settingsReducedMotionFollowsOff;

  /// No description provided for @settingsReducedMotionSemanticsOn.
  ///
  /// In en, this message translates to:
  /// **'Reduced motion on'**
  String get settingsReducedMotionSemanticsOn;

  /// No description provided for @settingsReducedMotionSemanticsOff.
  ///
  /// In en, this message translates to:
  /// **'Reduced motion off'**
  String get settingsReducedMotionSemanticsOff;

  /// No description provided for @settingsReplayTutorial.
  ///
  /// In en, this message translates to:
  /// **'Replay Tutorial'**
  String get settingsReplayTutorial;

  /// No description provided for @settingsReplayTutorialConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Tutorial will replay on your next Ember Road run.'**
  String get settingsReplayTutorialConfirmed;

  /// No description provided for @settingsResetCampaign.
  ///
  /// In en, this message translates to:
  /// **'Reset Campaign'**
  String get settingsResetCampaign;

  /// No description provided for @settingsDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get settingsDone;

  /// Shown in the settings sheet and again in the Reset Campaign confirmation dialog.
  ///
  /// In en, this message translates to:
  /// **'Reset wipes the whole saved profile: recruited members, member levels, squad, route results (medals and blueprints), Endless records, and Scrip. This cannot be undone.'**
  String get resetCampaignWarning;

  /// No description provided for @towerTypeLaser.
  ///
  /// In en, this message translates to:
  /// **'Direct Fire'**
  String get towerTypeLaser;

  /// No description provided for @towerTypeRocket.
  ///
  /// In en, this message translates to:
  /// **'Fire Blast'**
  String get towerTypeRocket;

  /// No description provided for @towerTypeCryo.
  ///
  /// In en, this message translates to:
  /// **'Frost'**
  String get towerTypeCryo;

  /// No description provided for @towerTypeRailgun.
  ///
  /// In en, this message translates to:
  /// **'Piercing Shot'**
  String get towerTypeRailgun;

  /// No description provided for @towerTypeIonChain.
  ///
  /// In en, this message translates to:
  /// **'Chain Lightning'**
  String get towerTypeIonChain;

  /// No description provided for @towerTypeNanite.
  ///
  /// In en, this message translates to:
  /// **'Corrosion'**
  String get towerTypeNanite;

  /// No description provided for @towerTypeGravityWell.
  ///
  /// In en, this message translates to:
  /// **'Gravity Field'**
  String get towerTypeGravityWell;

  /// No description provided for @towerTypeDroneBay.
  ///
  /// In en, this message translates to:
  /// **'Scrap Drones'**
  String get towerTypeDroneBay;

  /// No description provided for @specializationPulseLaser.
  ///
  /// In en, this message translates to:
  /// **'Pulse Laser'**
  String get specializationPulseLaser;

  /// No description provided for @specializationPulseLaserRole.
  ///
  /// In en, this message translates to:
  /// **'Maximized fire rate for concentrated single-target damage.'**
  String get specializationPulseLaserRole;

  /// No description provided for @specializationPrismLaser.
  ///
  /// In en, this message translates to:
  /// **'Prism Laser'**
  String get specializationPrismLaser;

  /// No description provided for @specializationPrismLaserRole.
  ///
  /// In en, this message translates to:
  /// **'Each shot splits to one nearby target at reduced damage.'**
  String get specializationPrismLaserRole;

  /// No description provided for @specializationSiegeRocket.
  ///
  /// In en, this message translates to:
  /// **'Siege Rocket'**
  String get specializationSiegeRocket;

  /// No description provided for @specializationSiegeRocketRole.
  ///
  /// In en, this message translates to:
  /// **'Heaviest single hit with the largest splash radius.'**
  String get specializationSiegeRocketRole;

  /// No description provided for @specializationClusterRocket.
  ///
  /// In en, this message translates to:
  /// **'Cluster Rocket'**
  String get specializationClusterRocket;

  /// No description provided for @specializationClusterRocketRole.
  ///
  /// In en, this message translates to:
  /// **'Detonates into clustered sub-explosions across the impact area.'**
  String get specializationClusterRocketRole;

  /// No description provided for @specializationDeepFreeze.
  ///
  /// In en, this message translates to:
  /// **'Deep Freeze'**
  String get specializationDeepFreeze;

  /// No description provided for @specializationDeepFreezeRole.
  ///
  /// In en, this message translates to:
  /// **'The strongest, longest slow; locks enemies down at the cost of raw damage.'**
  String get specializationDeepFreezeRole;

  /// No description provided for @specializationFrostbite.
  ///
  /// In en, this message translates to:
  /// **'Frostbite'**
  String get specializationFrostbite;

  /// No description provided for @specializationFrostbiteRole.
  ///
  /// In en, this message translates to:
  /// **'Balanced slow that deals bonus damage to already-slowed enemies.'**
  String get specializationFrostbiteRole;

  /// No description provided for @specializationLanceRailgun.
  ///
  /// In en, this message translates to:
  /// **'Lance Railgun'**
  String get specializationLanceRailgun;

  /// No description provided for @specializationLanceRailgunRole.
  ///
  /// In en, this message translates to:
  /// **'Maximum pierce — punches through the most targets in a line.'**
  String get specializationLanceRailgunRole;

  /// No description provided for @specializationMagneticRailgun.
  ///
  /// In en, this message translates to:
  /// **'Magnetic Railgun'**
  String get specializationMagneticRailgun;

  /// No description provided for @specializationMagneticRailgunRole.
  ///
  /// In en, this message translates to:
  /// **'Trades pierce for bonus damage versus Scrap-plated enemies.'**
  String get specializationMagneticRailgunRole;

  /// No description provided for @specializationStormRelay.
  ///
  /// In en, this message translates to:
  /// **'Storm Relay'**
  String get specializationStormRelay;

  /// No description provided for @specializationStormRelayRole.
  ///
  /// In en, this message translates to:
  /// **'The longest chain lightning, jumping to the most targets.'**
  String get specializationStormRelayRole;

  /// No description provided for @specializationOverloadRelay.
  ///
  /// In en, this message translates to:
  /// **'Overload Relay'**
  String get specializationOverloadRelay;

  /// No description provided for @specializationOverloadRelayRole.
  ///
  /// In en, this message translates to:
  /// **'Trades chain count for bonus damage versus Ice-shelled enemies.'**
  String get specializationOverloadRelayRole;

  /// No description provided for @specializationDissolverNanites.
  ///
  /// In en, this message translates to:
  /// **'Dissolver Nanites'**
  String get specializationDissolverNanites;

  /// No description provided for @specializationDissolverNanitesRole.
  ///
  /// In en, this message translates to:
  /// **'Peak corrosion and armor shred to strip the heaviest plating.'**
  String get specializationDissolverNanitesRole;

  /// No description provided for @specializationReplicatorNanites.
  ///
  /// In en, this message translates to:
  /// **'Replicator Nanites'**
  String get specializationReplicatorNanites;

  /// No description provided for @specializationReplicatorNanitesRole.
  ///
  /// In en, this message translates to:
  /// **'Balanced corrosion stream with sustained damage and lighter shred.'**
  String get specializationReplicatorNanitesRole;

  /// No description provided for @specializationSingularityWell.
  ///
  /// In en, this message translates to:
  /// **'Singularity Well'**
  String get specializationSingularityWell;

  /// No description provided for @specializationSingularityWellRole.
  ///
  /// In en, this message translates to:
  /// **'The largest, longest-lasting field — also slows enemies caught inside.'**
  String get specializationSingularityWellRole;

  /// No description provided for @specializationCrushWell.
  ///
  /// In en, this message translates to:
  /// **'Crush Well'**
  String get specializationCrushWell;

  /// No description provided for @specializationCrushWellRole.
  ///
  /// In en, this message translates to:
  /// **'A tighter, concentrated field for a focused kill zone.'**
  String get specializationCrushWellRole;

  /// No description provided for @specializationInterceptorBay.
  ///
  /// In en, this message translates to:
  /// **'Interceptor Bay'**
  String get specializationInterceptorBay;

  /// No description provided for @specializationInterceptorBayRole.
  ///
  /// In en, this message translates to:
  /// **'More, faster-firing drones for broad interception.'**
  String get specializationInterceptorBayRole;

  /// No description provided for @specializationHunterBay.
  ///
  /// In en, this message translates to:
  /// **'Hunter Bay'**
  String get specializationHunterBay;

  /// No description provided for @specializationHunterBayRole.
  ///
  /// In en, this message translates to:
  /// **'Fewer, harder-hitting drones that persist longer.'**
  String get specializationHunterBayRole;

  /// No description provided for @characterHikariFullName.
  ///
  /// In en, this message translates to:
  /// **'Hikari Amatsu, Dawnbringer'**
  String get characterHikariFullName;

  /// The name without the epithet; every member has a PlainName key even when it equals the full name.
  ///
  /// In en, this message translates to:
  /// **'Hikari Amatsu'**
  String get characterHikariPlainName;

  /// No description provided for @characterHikariShortName.
  ///
  /// In en, this message translates to:
  /// **'Hikari'**
  String get characterHikariShortName;

  /// No description provided for @characterHikariRole.
  ///
  /// In en, this message translates to:
  /// **'Prism laser vanguard'**
  String get characterHikariRole;

  /// No description provided for @characterHikariBio.
  ///
  /// In en, this message translates to:
  /// **'First light of the Last Hearth. Her split-beam volleys break the front of every assault.'**
  String get characterHikariBio;

  /// No description provided for @characterHikariSignature.
  ///
  /// In en, this message translates to:
  /// **'Dawnbreak'**
  String get characterHikariSignature;

  /// No description provided for @characterJinFullName.
  ///
  /// In en, this message translates to:
  /// **'Jin Kamishiro, the Thawed One'**
  String get characterJinFullName;

  /// No description provided for @characterJinPlainName.
  ///
  /// In en, this message translates to:
  /// **'Jin Kamishiro'**
  String get characterJinPlainName;

  /// No description provided for @characterJinShortName.
  ///
  /// In en, this message translates to:
  /// **'Jin'**
  String get characterJinShortName;

  /// No description provided for @characterJinRole.
  ///
  /// In en, this message translates to:
  /// **'Deep-freeze controller'**
  String get characterJinRole;

  /// No description provided for @characterJinBio.
  ///
  /// In en, this message translates to:
  /// **'Pulled from the ice and still half-frozen, Jin locks whole columns in place so the Hearth can breathe.'**
  String get characterJinBio;

  /// No description provided for @characterJinSignature.
  ///
  /// In en, this message translates to:
  /// **'Absolute Zero'**
  String get characterJinSignature;

  /// No description provided for @characterAkaneFullName.
  ///
  /// In en, this message translates to:
  /// **'Akane Hinomori'**
  String get characterAkaneFullName;

  /// No description provided for @characterAkanePlainName.
  ///
  /// In en, this message translates to:
  /// **'Akane Hinomori'**
  String get characterAkanePlainName;

  /// No description provided for @characterAkaneShortName.
  ///
  /// In en, this message translates to:
  /// **'Akane'**
  String get characterAkaneShortName;

  /// No description provided for @characterAkaneRole.
  ///
  /// In en, this message translates to:
  /// **'Siege rocket bombardier'**
  String get characterAkaneRole;

  /// No description provided for @characterAkaneBio.
  ///
  /// In en, this message translates to:
  /// **'Keeper of the Hearth\'s biggest guns, Akane answers every armored push with one overwhelming barrage.'**
  String get characterAkaneBio;

  /// No description provided for @characterAkaneSignature.
  ///
  /// In en, this message translates to:
  /// **'Hearthfire'**
  String get characterAkaneSignature;

  /// No description provided for @characterRenFullName.
  ///
  /// In en, this message translates to:
  /// **'Ren Kurosawa'**
  String get characterRenFullName;

  /// No description provided for @characterRenPlainName.
  ///
  /// In en, this message translates to:
  /// **'Ren Kurosawa'**
  String get characterRenPlainName;

  /// No description provided for @characterRenShortName.
  ///
  /// In en, this message translates to:
  /// **'Ren'**
  String get characterRenShortName;

  /// No description provided for @characterRenRole.
  ///
  /// In en, this message translates to:
  /// **'Gravity field anchor'**
  String get characterRenRole;

  /// No description provided for @characterRenBio.
  ///
  /// In en, this message translates to:
  /// **'A quiet tactician who bends the field itself, dragging attackers into singularities they cannot escape.'**
  String get characterRenBio;

  /// No description provided for @characterRenSignature.
  ///
  /// In en, this message translates to:
  /// **'Crushing Field'**
  String get characterRenSignature;

  /// No description provided for @characterElenaFullName.
  ///
  /// In en, this message translates to:
  /// **'Elena Volkova'**
  String get characterElenaFullName;

  /// No description provided for @characterElenaPlainName.
  ///
  /// In en, this message translates to:
  /// **'Elena Volkova'**
  String get characterElenaPlainName;

  /// No description provided for @characterElenaShortName.
  ///
  /// In en, this message translates to:
  /// **'Elena'**
  String get characterElenaShortName;

  /// No description provided for @characterElenaRole.
  ///
  /// In en, this message translates to:
  /// **'Anti-armor railgunner'**
  String get characterElenaRole;

  /// No description provided for @characterElenaBio.
  ///
  /// In en, this message translates to:
  /// **'A marksman who reads plating like scripture; her magnetized rounds find the seam in every hull.'**
  String get characterElenaBio;

  /// No description provided for @characterElenaSignature.
  ///
  /// In en, this message translates to:
  /// **'Heat Sight'**
  String get characterElenaSignature;

  /// No description provided for @characterShioriFullName.
  ///
  /// In en, this message translates to:
  /// **'Dr. Shiori Kusanagi'**
  String get characterShioriFullName;

  /// No description provided for @characterShioriPlainName.
  ///
  /// In en, this message translates to:
  /// **'Dr. Shiori Kusanagi'**
  String get characterShioriPlainName;

  /// No description provided for @characterShioriShortName.
  ///
  /// In en, this message translates to:
  /// **'Shiori'**
  String get characterShioriShortName;

  /// No description provided for @characterShioriRole.
  ///
  /// In en, this message translates to:
  /// **'Nanite corrosion specialist'**
  String get characterShioriRole;

  /// No description provided for @characterShioriBio.
  ///
  /// In en, this message translates to:
  /// **'The Hearth\'s resident chemist. Her dissolver swarms strip armor molecule by molecule.'**
  String get characterShioriBio;

  /// No description provided for @characterShioriSignature.
  ///
  /// In en, this message translates to:
  /// **'Dissolving Serum'**
  String get characterShioriSignature;

  /// No description provided for @characterRinFullName.
  ///
  /// In en, this message translates to:
  /// **'Rin Fuyutsuki'**
  String get characterRinFullName;

  /// No description provided for @characterRinPlainName.
  ///
  /// In en, this message translates to:
  /// **'Rin Fuyutsuki'**
  String get characterRinPlainName;

  /// No description provided for @characterRinShortName.
  ///
  /// In en, this message translates to:
  /// **'Rin'**
  String get characterRinShortName;

  /// No description provided for @characterRinRole.
  ///
  /// In en, this message translates to:
  /// **'Frostbite skirmisher'**
  String get characterRinRole;

  /// No description provided for @characterRinBio.
  ///
  /// In en, this message translates to:
  /// **'Quick, cold and relentless — Rin punishes anything already slowed by the winter line.'**
  String get characterRinBio;

  /// No description provided for @characterRinSignature.
  ///
  /// In en, this message translates to:
  /// **'Frostbite'**
  String get characterRinSignature;

  /// No description provided for @characterKaitoFullName.
  ///
  /// In en, this message translates to:
  /// **'Kaito Narumi'**
  String get characterKaitoFullName;

  /// No description provided for @characterKaitoPlainName.
  ///
  /// In en, this message translates to:
  /// **'Kaito Narumi'**
  String get characterKaitoPlainName;

  /// No description provided for @characterKaitoShortName.
  ///
  /// In en, this message translates to:
  /// **'Kaito'**
  String get characterKaitoShortName;

  /// No description provided for @characterKaitoRole.
  ///
  /// In en, this message translates to:
  /// **'Storm chain gunner'**
  String get characterKaitoRole;

  /// No description provided for @characterKaitoBio.
  ///
  /// In en, this message translates to:
  /// **'A self-taught engineer whose relay coils arc lightning across whole packs of attackers.'**
  String get characterKaitoBio;

  /// No description provided for @characterKaitoSignature.
  ///
  /// In en, this message translates to:
  /// **'Live Wire'**
  String get characterKaitoSignature;

  /// No description provided for @characterSayoFullName.
  ///
  /// In en, this message translates to:
  /// **'Sayo Kitami'**
  String get characterSayoFullName;

  /// No description provided for @characterSayoPlainName.
  ///
  /// In en, this message translates to:
  /// **'Sayo Kitami'**
  String get characterSayoPlainName;

  /// No description provided for @characterSayoShortName.
  ///
  /// In en, this message translates to:
  /// **'Sayo'**
  String get characterSayoShortName;

  /// No description provided for @characterSayoRole.
  ///
  /// In en, this message translates to:
  /// **'Piercing railgunner'**
  String get characterSayoRole;

  /// No description provided for @characterSayoBio.
  ///
  /// In en, this message translates to:
  /// **'Patient and precise, Sayo lines up shots that skewer an entire column in one discharge.'**
  String get characterSayoBio;

  /// No description provided for @characterSayoSignature.
  ///
  /// In en, this message translates to:
  /// **'Through Shot'**
  String get characterSayoSignature;

  /// No description provided for @characterTetsuoFullName.
  ///
  /// In en, this message translates to:
  /// **'Tetsuo Kanda'**
  String get characterTetsuoFullName;

  /// No description provided for @characterTetsuoPlainName.
  ///
  /// In en, this message translates to:
  /// **'Tetsuo Kanda'**
  String get characterTetsuoPlainName;

  /// No description provided for @characterTetsuoShortName.
  ///
  /// In en, this message translates to:
  /// **'Tetsuo'**
  String get characterTetsuoShortName;

  /// No description provided for @characterTetsuoRole.
  ///
  /// In en, this message translates to:
  /// **'Drone bay handler'**
  String get characterTetsuoRole;

  /// No description provided for @characterTetsuoBio.
  ///
  /// In en, this message translates to:
  /// **'A salvage-yard tinkerer whose patched-together interceptors swarm anything that slips the line.'**
  String get characterTetsuoBio;

  /// No description provided for @characterTetsuoSignature.
  ///
  /// In en, this message translates to:
  /// **'Scrap Swarm'**
  String get characterTetsuoSignature;

  /// No description provided for @characterHarutoFullName.
  ///
  /// In en, this message translates to:
  /// **'Haruto Sakaki'**
  String get characterHarutoFullName;

  /// No description provided for @characterHarutoPlainName.
  ///
  /// In en, this message translates to:
  /// **'Haruto Sakaki'**
  String get characterHarutoPlainName;

  /// No description provided for @characterHarutoShortName.
  ///
  /// In en, this message translates to:
  /// **'Haruto'**
  String get characterHarutoShortName;

  /// No description provided for @characterHarutoRole.
  ///
  /// In en, this message translates to:
  /// **'Pulse laser gunner'**
  String get characterHarutoRole;

  /// No description provided for @characterHarutoBio.
  ///
  /// In en, this message translates to:
  /// **'One of the Hearth\'s newest defenders. Nothing fancy — a steady volley that never misses twice.'**
  String get characterHarutoBio;

  /// No description provided for @characterHarutoSignature.
  ///
  /// In en, this message translates to:
  /// **'Steady Volley'**
  String get characterHarutoSignature;

  /// No description provided for @characterMioFullName.
  ///
  /// In en, this message translates to:
  /// **'Mio Tachibana'**
  String get characterMioFullName;

  /// No description provided for @characterMioPlainName.
  ///
  /// In en, this message translates to:
  /// **'Mio Tachibana'**
  String get characterMioPlainName;

  /// No description provided for @characterMioShortName.
  ///
  /// In en, this message translates to:
  /// **'Mio'**
  String get characterMioShortName;

  /// No description provided for @characterMioRole.
  ///
  /// In en, this message translates to:
  /// **'Cluster rocket rocketeer'**
  String get characterMioRole;

  /// No description provided for @characterMioBio.
  ///
  /// In en, this message translates to:
  /// **'The Hearth\'s cook turned rocketeer; her cluster shells burst over attackers like a kitchen flare.'**
  String get characterMioBio;

  /// No description provided for @characterMioSignature.
  ///
  /// In en, this message translates to:
  /// **'Kitchen Fire'**
  String get characterMioSignature;

  /// No description provided for @characterStatInterval.
  ///
  /// In en, this message translates to:
  /// **'Interval'**
  String get characterStatInterval;

  /// Screen-reader label for one character stat cell; {label} is the stat name and {value} its formatted value.
  ///
  /// In en, this message translates to:
  /// **'{label} {value}'**
  String characterStatCellSemantics(String label, String value);

  /// No description provided for @characterSignatureTier3.
  ///
  /// In en, this message translates to:
  /// **'TIER 3'**
  String get characterSignatureTier3;

  /// No description provided for @enemyTraitArmored.
  ///
  /// In en, this message translates to:
  /// **'Scrap-plated'**
  String get enemyTraitArmored;

  /// No description provided for @enemyTraitShielded.
  ///
  /// In en, this message translates to:
  /// **'Ice-shelled'**
  String get enemyTraitShielded;

  /// No description provided for @enemyTraitSwarm.
  ///
  /// In en, this message translates to:
  /// **'Crawlers'**
  String get enemyTraitSwarm;

  /// No description provided for @enemyTraitRegen.
  ///
  /// In en, this message translates to:
  /// **'Regrowing'**
  String get enemyTraitRegen;

  /// No description provided for @enemyTraitHeavy.
  ///
  /// In en, this message translates to:
  /// **'Brute'**
  String get enemyTraitHeavy;

  /// No description provided for @enemyArchetypeBasicDrone.
  ///
  /// In en, this message translates to:
  /// **'Walkers'**
  String get enemyArchetypeBasicDrone;

  /// No description provided for @enemyArchetypeBasicEliteDrone.
  ///
  /// In en, this message translates to:
  /// **'Elite Walkers'**
  String get enemyArchetypeBasicEliteDrone;

  /// No description provided for @enemyArchetypeArmoredDrone.
  ///
  /// In en, this message translates to:
  /// **'Scrap-plated Walkers'**
  String get enemyArchetypeArmoredDrone;

  /// No description provided for @enemyArchetypeShieldedDrone.
  ///
  /// In en, this message translates to:
  /// **'Ice-shelled Walkers'**
  String get enemyArchetypeShieldedDrone;

  /// No description provided for @enemyArchetypeSwarmDrone.
  ///
  /// In en, this message translates to:
  /// **'Crawlers'**
  String get enemyArchetypeSwarmDrone;

  /// No description provided for @enemyArchetypeRegenDrone.
  ///
  /// In en, this message translates to:
  /// **'Regrowing Walkers'**
  String get enemyArchetypeRegenDrone;

  /// No description provided for @enemyArchetypeHeavyDrone.
  ///
  /// In en, this message translates to:
  /// **'Brutes'**
  String get enemyArchetypeHeavyDrone;

  /// No description provided for @enemyArchetypeArmoredHeavyDrone.
  ///
  /// In en, this message translates to:
  /// **'Scrap-plated Brutes'**
  String get enemyArchetypeArmoredHeavyDrone;

  /// No description provided for @enemyArchetypeRegenHeavyDrone.
  ///
  /// In en, this message translates to:
  /// **'Regrowing Brutes'**
  String get enemyArchetypeRegenHeavyDrone;

  /// Label for a wave group that matches no catalog enemy (test fixtures and endless variants).
  ///
  /// In en, this message translates to:
  /// **'Frostbitten'**
  String get enemyFallbackLabel;

  /// No description provided for @bossGatebreaker.
  ///
  /// In en, this message translates to:
  /// **'Gatebreaker'**
  String get bossGatebreaker;

  /// No description provided for @bossRimeMatriarch.
  ///
  /// In en, this message translates to:
  /// **'Rime Matriarch'**
  String get bossRimeMatriarch;

  /// No description provided for @bossBroodMother.
  ///
  /// In en, this message translates to:
  /// **'Brood Mother'**
  String get bossBroodMother;

  /// No description provided for @bossScrapColossus.
  ///
  /// In en, this message translates to:
  /// **'Scrap Colossus'**
  String get bossScrapColossus;

  /// No description provided for @bossThawlessWarden.
  ///
  /// In en, this message translates to:
  /// **'Thawless Warden'**
  String get bossThawlessWarden;

  /// No description provided for @bossCorpseHauler.
  ///
  /// In en, this message translates to:
  /// **'Corpse Hauler'**
  String get bossCorpseHauler;

  /// No description provided for @bossFrostHeart.
  ///
  /// In en, this message translates to:
  /// **'The Frost Heart'**
  String get bossFrostHeart;

  /// No description provided for @targetingModeFirst.
  ///
  /// In en, this message translates to:
  /// **'First'**
  String get targetingModeFirst;

  /// No description provided for @targetingModeStrongest.
  ///
  /// In en, this message translates to:
  /// **'Strongest'**
  String get targetingModeStrongest;

  /// No description provided for @targetingModeWeakest.
  ///
  /// In en, this message translates to:
  /// **'Weakest'**
  String get targetingModeWeakest;

  /// No description provided for @targetingModeClosest.
  ///
  /// In en, this message translates to:
  /// **'Closest'**
  String get targetingModeClosest;

  /// No description provided for @targetingModeShielded.
  ///
  /// In en, this message translates to:
  /// **'Ice-shelled'**
  String get targetingModeShielded;

  /// No description provided for @targetingModeArmored.
  ///
  /// In en, this message translates to:
  /// **'Scrap-plated'**
  String get targetingModeArmored;

  /// No description provided for @moduleAffinityUniversal.
  ///
  /// In en, this message translates to:
  /// **'Universal'**
  String get moduleAffinityUniversal;

  /// No description provided for @moduleHeavyCaliberTitle.
  ///
  /// In en, this message translates to:
  /// **'Heavy Caliber'**
  String get moduleHeavyCaliberTitle;

  /// No description provided for @moduleOverclockRelayTitle.
  ///
  /// In en, this message translates to:
  /// **'Quickened Hands'**
  String get moduleOverclockRelayTitle;

  /// No description provided for @moduleLongSightTitle.
  ///
  /// In en, this message translates to:
  /// **'Long Sight'**
  String get moduleLongSightTitle;

  /// No description provided for @moduleEmergencySalvageTitle.
  ///
  /// In en, this message translates to:
  /// **'Emergency Supplies'**
  String get moduleEmergencySalvageTitle;

  /// No description provided for @moduleCryoReservoirTitle.
  ///
  /// In en, this message translates to:
  /// **'Deep Rime'**
  String get moduleCryoReservoirTitle;

  /// No description provided for @moduleRocketFusingTitle.
  ///
  /// In en, this message translates to:
  /// **'Wide Flame'**
  String get moduleRocketFusingTitle;

  /// No description provided for @moduleRelayCalibrationTitle.
  ///
  /// In en, this message translates to:
  /// **'Watch Training'**
  String get moduleRelayCalibrationTitle;

  /// No description provided for @moduleRelayArcTitle.
  ///
  /// In en, this message translates to:
  /// **'Forked Lightning'**
  String get moduleRelayArcTitle;

  /// No description provided for @moduleSalvagedDronesTitle.
  ///
  /// In en, this message translates to:
  /// **'Scrap Workshop'**
  String get moduleSalvagedDronesTitle;

  /// No description provided for @moduleFoundryNanitesTitle.
  ///
  /// In en, this message translates to:
  /// **'Corrosive Serum'**
  String get moduleFoundryNanitesTitle;

  /// No description provided for @moduleAuroraFocusTitle.
  ///
  /// In en, this message translates to:
  /// **'Steady Aim'**
  String get moduleAuroraFocusTitle;

  /// No description provided for @moduleSiegeRoundsTitle.
  ///
  /// In en, this message translates to:
  /// **'Piercing Rounds'**
  String get moduleSiegeRoundsTitle;

  /// No description provided for @moduleGravityEchoTitle.
  ///
  /// In en, this message translates to:
  /// **'Gravity Echo'**
  String get moduleGravityEchoTitle;

  /// No description provided for @moduleHeavyCaliberEffect.
  ///
  /// In en, this message translates to:
  /// **'All member damage rises {damage}; attack interval rises {interval}.'**
  String moduleHeavyCaliberEffect(String damage, String interval);

  /// No description provided for @moduleOverclockRelayEffect.
  ///
  /// In en, this message translates to:
  /// **'Attack interval drops {interval}; all member damage drops {damage}.'**
  String moduleOverclockRelayEffect(String interval, String damage);

  /// No description provided for @moduleLongSightEffect.
  ///
  /// In en, this message translates to:
  /// **'All members gain {range} range.'**
  String moduleLongSightEffect(String range);

  /// No description provided for @moduleEmergencySalvageEffect.
  ///
  /// In en, this message translates to:
  /// **'Gain {gold} gold immediately.'**
  String moduleEmergencySalvageEffect(int gold);

  /// No description provided for @moduleCryoReservoirEffect.
  ///
  /// In en, this message translates to:
  /// **'Frost slows last {seconds} seconds longer.'**
  String moduleCryoReservoirEffect(String seconds);

  /// No description provided for @moduleRocketFusingEffect.
  ///
  /// In en, this message translates to:
  /// **'Fire Blast splash grows {splash}; damage drops {damage}.'**
  String moduleRocketFusingEffect(String splash, String damage);

  /// No description provided for @moduleRelayCalibrationEffect.
  ///
  /// In en, this message translates to:
  /// **'All members gain {range} range; attack interval drops {interval}.'**
  String moduleRelayCalibrationEffect(String range, String interval);

  /// No description provided for @moduleRelayArcEffect.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Chain Lightning arcs to {count} more target.} other{Chain Lightning arcs to {count} more targets.}}'**
  String moduleRelayArcEffect(int count);

  /// No description provided for @moduleSalvagedDronesEffect.
  ///
  /// In en, this message translates to:
  /// **'Drone attacks deal {damage} more damage.'**
  String moduleSalvagedDronesEffect(String damage);

  /// No description provided for @moduleFoundryNanitesEffect.
  ///
  /// In en, this message translates to:
  /// **'Corrosion impact and corrosion damage rise {damage}.'**
  String moduleFoundryNanitesEffect(String damage);

  /// No description provided for @moduleAuroraFocusEffect.
  ///
  /// In en, this message translates to:
  /// **'Direct Fire attack interval drops {interval}.'**
  String moduleAuroraFocusEffect(String interval);

  /// No description provided for @moduleSiegeRoundsEffect.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Piercing Shot projectiles pierce {count} more target.} other{Piercing Shot projectiles pierce {count} more targets.}}'**
  String moduleSiegeRoundsEffect(int count);

  /// No description provided for @moduleGravityEchoEffect.
  ///
  /// In en, this message translates to:
  /// **'Gravity Field radius grows {radius}.'**
  String moduleGravityEchoEffect(String radius);

  /// No description provided for @stageEmberRoadName.
  ///
  /// In en, this message translates to:
  /// **'Ember Road'**
  String get stageEmberRoadName;

  /// No description provided for @stageEmberRoadMapLabel.
  ///
  /// In en, this message translates to:
  /// **'Ember'**
  String get stageEmberRoadMapLabel;

  /// No description provided for @stageEmberRoadDescription.
  ///
  /// In en, this message translates to:
  /// **'First patrol on the road to the Hearth.'**
  String get stageEmberRoadDescription;

  /// No description provided for @stageFrozenRailYardName.
  ///
  /// In en, this message translates to:
  /// **'Frozen Rail Yard'**
  String get stageFrozenRailYardName;

  /// No description provided for @stageFrozenRailYardMapLabel.
  ///
  /// In en, this message translates to:
  /// **'Rail Yard'**
  String get stageFrozenRailYardMapLabel;

  /// No description provided for @stageFrozenRailYardDescription.
  ///
  /// In en, this message translates to:
  /// **'Ice-shelled walkers advance through a curved rail approach.'**
  String get stageFrozenRailYardDescription;

  /// No description provided for @stageSunkenDepotName.
  ///
  /// In en, this message translates to:
  /// **'Sunken Depot'**
  String get stageSunkenDepotName;

  /// No description provided for @stageSunkenDepotMapLabel.
  ///
  /// In en, this message translates to:
  /// **'Depot'**
  String get stageSunkenDepotMapLabel;

  /// No description provided for @stageSunkenDepotDescription.
  ///
  /// In en, this message translates to:
  /// **'Optional supply patrol through fast crawlers.'**
  String get stageSunkenDepotDescription;

  /// No description provided for @stageDeadFoundryName.
  ///
  /// In en, this message translates to:
  /// **'Dead Foundry'**
  String get stageDeadFoundryName;

  /// No description provided for @stageDeadFoundryMapLabel.
  ///
  /// In en, this message translates to:
  /// **'Foundry'**
  String get stageDeadFoundryMapLabel;

  /// No description provided for @stageDeadFoundryDescription.
  ///
  /// In en, this message translates to:
  /// **'Scrap-plated enemies cross a long industrial road.'**
  String get stageDeadFoundryDescription;

  /// No description provided for @stageAuroraGateName.
  ///
  /// In en, this message translates to:
  /// **'Aurora Gate'**
  String get stageAuroraGateName;

  /// No description provided for @stageAuroraGateMapLabel.
  ///
  /// In en, this message translates to:
  /// **'Gate'**
  String get stageAuroraGateMapLabel;

  /// No description provided for @stageAuroraGateDescription.
  ///
  /// In en, this message translates to:
  /// **'Ice-shelled and regrowing Frostbitten test different defenses.'**
  String get stageAuroraGateDescription;

  /// No description provided for @stageWhiteBastionName.
  ///
  /// In en, this message translates to:
  /// **'White Bastion'**
  String get stageWhiteBastionName;

  /// No description provided for @stageWhiteBastionMapLabel.
  ///
  /// In en, this message translates to:
  /// **'Bastion'**
  String get stageWhiteBastionMapLabel;

  /// No description provided for @stageWhiteBastionDescription.
  ///
  /// In en, this message translates to:
  /// **'Optional fortress route crowded with brutes.'**
  String get stageWhiteBastionDescription;

  /// No description provided for @stageColdHeartName.
  ///
  /// In en, this message translates to:
  /// **'The Cold Heart'**
  String get stageColdHeartName;

  /// No description provided for @stageColdHeartMapLabel.
  ///
  /// In en, this message translates to:
  /// **'Cold Heart'**
  String get stageColdHeartMapLabel;

  /// No description provided for @stageColdHeartDescription.
  ///
  /// In en, this message translates to:
  /// **'Final patrol confronts every Frostbitten threat.'**
  String get stageColdHeartDescription;

  /// No description provided for @stageRewardBonusGold.
  ///
  /// In en, this message translates to:
  /// **'+{amount} Gold'**
  String stageRewardBonusGold(int amount);

  /// No description provided for @stageRewardBonusHealth.
  ///
  /// In en, this message translates to:
  /// **'+{amount} HP'**
  String stageRewardBonusHealth(int amount);

  /// Reward not yet earned; {reward} is the formatted reward such as +30 Gold.
  ///
  /// In en, this message translates to:
  /// **'Reward: {reward}'**
  String stageRewardPending(String reward);

  /// No description provided for @medalClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get medalClear;

  /// No description provided for @medalSilver.
  ///
  /// In en, this message translates to:
  /// **'Silver'**
  String get medalSilver;

  /// No description provided for @medalGold.
  ///
  /// In en, this message translates to:
  /// **'Gold'**
  String get medalGold;

  /// No description provided for @stageModifierStandardTitle.
  ///
  /// In en, this message translates to:
  /// **'Standard Conditions'**
  String get stageModifierStandardTitle;

  /// No description provided for @stageModifierStandardDescription.
  ///
  /// In en, this message translates to:
  /// **'No environmental modifiers'**
  String get stageModifierStandardDescription;

  /// No description provided for @stageModifierShieldRechargeTitle.
  ///
  /// In en, this message translates to:
  /// **'Refreezing Shells'**
  String get stageModifierShieldRechargeTitle;

  /// No description provided for @stageModifierShieldRechargeDescription.
  ///
  /// In en, this message translates to:
  /// **'Ice-shelled enemies recharge {rate} max shields per second after {delay} seconds without damage.'**
  String stageModifierShieldRechargeDescription(String rate, String delay);

  /// No description provided for @stageModifierSwarmBountyTitle.
  ///
  /// In en, this message translates to:
  /// **'Crawler Bounty'**
  String get stageModifierSwarmBountyTitle;

  /// No description provided for @stageModifierSwarmBountyDescription.
  ///
  /// In en, this message translates to:
  /// **'Crawlers grant {bonus} more kill gold, rounded to whole gold.'**
  String stageModifierSwarmBountyDescription(String bonus);

  /// No description provided for @stageModifierReinforcedArmorTitle.
  ///
  /// In en, this message translates to:
  /// **'Reinforced Plating'**
  String get stageModifierReinforcedArmorTitle;

  /// No description provided for @stageModifierReinforcedArmorDescription.
  ///
  /// In en, this message translates to:
  /// **'Scrap-plated enemies gain {points} percentage points of armor.'**
  String stageModifierReinforcedArmorDescription(int points);

  /// No description provided for @stageModifierRegenPressurePulsesTitle.
  ///
  /// In en, this message translates to:
  /// **'Regrowing Hordes'**
  String get stageModifierRegenPressurePulsesTitle;

  /// No description provided for @stageModifierRegenPressurePulsesDescription.
  ///
  /// In en, this message translates to:
  /// **'Regrowing enemies arrive in bursts of {count}.'**
  String stageModifierRegenPressurePulsesDescription(int count);

  /// No description provided for @stageModifierReducedStartingHealthTitle.
  ///
  /// In en, this message translates to:
  /// **'Fading Hearth'**
  String get stageModifierReducedStartingHealthTitle;

  /// No description provided for @stageModifierReducedStartingHealthDescription.
  ///
  /// In en, this message translates to:
  /// **'Begin with {amount} less Hearth health.'**
  String stageModifierReducedStartingHealthDescription(int amount);

  /// No description provided for @stageModifierEnhancedClearBonusTitle.
  ///
  /// In en, this message translates to:
  /// **'Supply Cache'**
  String get stageModifierEnhancedClearBonusTitle;

  /// No description provided for @stageModifierEnhancedClearBonusDescription.
  ///
  /// In en, this message translates to:
  /// **'Wave clear bonuses are increased by {bonus}.'**
  String stageModifierEnhancedClearBonusDescription(String bonus);

  /// No description provided for @stageModifierEnemySpeedSurgeTitle.
  ///
  /// In en, this message translates to:
  /// **'Blizzard Rush'**
  String get stageModifierEnemySpeedSurgeTitle;

  /// No description provided for @stageModifierEnemySpeedSurgeDescription.
  ///
  /// In en, this message translates to:
  /// **'Enemies move {bonus} faster.'**
  String stageModifierEnemySpeedSurgeDescription(String bonus);

  /// No description provided for @stageModifierAmplifiedGravityWellsTitle.
  ///
  /// In en, this message translates to:
  /// **'Gravity Surge'**
  String get stageModifierAmplifiedGravityWellsTitle;

  /// No description provided for @stageModifierAmplifiedGravityWellsDescription.
  ///
  /// In en, this message translates to:
  /// **'Gravity Field fields gain {radius} radius and {duration} duration.'**
  String stageModifierAmplifiedGravityWellsDescription(
    String radius,
    String duration,
  );

  /// No description provided for @tipBossWave.
  ///
  /// In en, this message translates to:
  /// **'Boss ahead. Check the scanner and prepare your defense.'**
  String get tipBossWave;

  /// No description provided for @tipSignature.
  ///
  /// In en, this message translates to:
  /// **'Signature ready. Upgrade this member to tier 3 to apply it.'**
  String get tipSignature;

  /// No description provided for @tipTargeting.
  ///
  /// In en, this message translates to:
  /// **'Targeting modes. Choose which enemies this member attacks first.'**
  String get tipTargeting;

  /// No description provided for @tipStageModifier.
  ///
  /// In en, this message translates to:
  /// **'Stage modifier. These conditions change how this mission plays.'**
  String get tipStageModifier;

  /// No description provided for @codexTraitArmoredEffect.
  ///
  /// In en, this message translates to:
  /// **'Reduces incoming damage by a flat percentage.'**
  String get codexTraitArmoredEffect;

  /// No description provided for @codexTraitShieldedEffect.
  ///
  /// In en, this message translates to:
  /// **'Carries a shield that absorbs damage before health. Shield recharge is not inherent — it only occurs on stages whose modifier profile grants it.'**
  String get codexTraitShieldedEffect;

  /// No description provided for @codexTraitSwarmEffect.
  ///
  /// In en, this message translates to:
  /// **'Fast and fragile; arrives in large numbers.'**
  String get codexTraitSwarmEffect;

  /// No description provided for @codexTraitRegenEffect.
  ///
  /// In en, this message translates to:
  /// **'Regenerates health continuously. Corrosion suppresses regeneration while it lasts.'**
  String get codexTraitRegenEffect;

  /// No description provided for @codexTraitHeavyEffect.
  ///
  /// In en, this message translates to:
  /// **'High health; slow but durable.'**
  String get codexTraitHeavyEffect;

  /// No description provided for @codexEnemyBasicDroneRole.
  ///
  /// In en, this message translates to:
  /// **'Standard fodder — modest health and no defenses.'**
  String get codexEnemyBasicDroneRole;

  /// No description provided for @codexEnemyBasicEliteDroneRole.
  ///
  /// In en, this message translates to:
  /// **'A tougher baseline walker with notably more health.'**
  String get codexEnemyBasicEliteDroneRole;

  /// No description provided for @codexEnemyArmoredDroneRole.
  ///
  /// In en, this message translates to:
  /// **'Reduces incoming damage by a flat percentage. Counter with armor shred or members that deal bonus damage versus Scrap-plated enemies.'**
  String get codexEnemyArmoredDroneRole;

  /// No description provided for @codexEnemyShieldedDroneRole.
  ///
  /// In en, this message translates to:
  /// **'Absorbs hits with a shield before health. Recharge only happens on stages that grant it.'**
  String get codexEnemyShieldedDroneRole;

  /// No description provided for @codexEnemySwarmDroneRole.
  ///
  /// In en, this message translates to:
  /// **'Fast, fragile, and numerous.'**
  String get codexEnemySwarmDroneRole;

  /// No description provided for @codexEnemyRegenDroneRole.
  ///
  /// In en, this message translates to:
  /// **'Heals itself over time; corrosion pauses the regeneration.'**
  String get codexEnemyRegenDroneRole;

  /// No description provided for @codexEnemyHeavyDroneRole.
  ///
  /// In en, this message translates to:
  /// **'A slow, high-health bruiser.'**
  String get codexEnemyHeavyDroneRole;

  /// No description provided for @codexEnemyArmoredHeavyDroneRole.
  ///
  /// In en, this message translates to:
  /// **'A heavy frame with armor — extremely durable.'**
  String get codexEnemyArmoredHeavyDroneRole;

  /// No description provided for @codexEnemyRegenHeavyDroneRole.
  ///
  /// In en, this message translates to:
  /// **'A heavy frame that regenerates health.'**
  String get codexEnemyRegenHeavyDroneRole;

  /// No description provided for @codexEffectSlowTitle.
  ///
  /// In en, this message translates to:
  /// **'Slow'**
  String get codexEffectSlowTitle;

  /// No description provided for @codexEffectSlowDescription.
  ///
  /// In en, this message translates to:
  /// **'Reduces enemy move speed. The strongest slow in play takes effect — slows do not stack additively.'**
  String get codexEffectSlowDescription;

  /// No description provided for @codexEffectCorrosionTitle.
  ///
  /// In en, this message translates to:
  /// **'Corrosion'**
  String get codexEffectCorrosionTitle;

  /// No description provided for @codexEffectCorrosionDescription.
  ///
  /// In en, this message translates to:
  /// **'Applies damage over time on hit and shreds armor for the duration.'**
  String get codexEffectCorrosionDescription;

  /// No description provided for @codexEffectArmorShredTitle.
  ///
  /// In en, this message translates to:
  /// **'Armor Shred'**
  String get codexEffectArmorShredTitle;

  /// No description provided for @codexEffectArmorShredDescription.
  ///
  /// In en, this message translates to:
  /// **'Temporarily reduces a Scrap-plated enemy\'s damage reduction while corrosion is active. A stronger application overrides a weaker one rather than stacking, and the reduction resets when corrosion expires.'**
  String get codexEffectArmorShredDescription;

  /// No description provided for @codexEffectShieldDamageTitle.
  ///
  /// In en, this message translates to:
  /// **'Shield Damage'**
  String get codexEffectShieldDamageTitle;

  /// No description provided for @codexEffectShieldDamageDescription.
  ///
  /// In en, this message translates to:
  /// **'A damage multiplier applied only against Ice-shelled enemies\' shields.'**
  String get codexEffectShieldDamageDescription;

  /// No description provided for @codexEffectPierceTitle.
  ///
  /// In en, this message translates to:
  /// **'Pierce'**
  String get codexEffectPierceTitle;

  /// No description provided for @codexEffectPierceDescription.
  ///
  /// In en, this message translates to:
  /// **'A projectile passes through multiple enemies in a line.'**
  String get codexEffectPierceDescription;

  /// No description provided for @codexEffectChainTitle.
  ///
  /// In en, this message translates to:
  /// **'Chain Lightning'**
  String get codexEffectChainTitle;

  /// No description provided for @codexEffectChainDescription.
  ///
  /// In en, this message translates to:
  /// **'Lightning jumps from the primary target to nearby enemies, with falloff on each jump.'**
  String get codexEffectChainDescription;

  /// No description provided for @codexEffectSplashTitle.
  ///
  /// In en, this message translates to:
  /// **'Splash'**
  String get codexEffectSplashTitle;

  /// No description provided for @codexEffectSplashDescription.
  ///
  /// In en, this message translates to:
  /// **'Area damage around the impact point hits every enemy in radius.'**
  String get codexEffectSplashDescription;

  /// No description provided for @codexEffectDronesTitle.
  ///
  /// In en, this message translates to:
  /// **'Scrap Drones'**
  String get codexEffectDronesTitle;

  /// No description provided for @codexEffectDronesDescription.
  ///
  /// In en, this message translates to:
  /// **'The member launches autonomous drones that engage targets until they expire (up to a per-bay active cap).'**
  String get codexEffectDronesDescription;

  /// No description provided for @codexEffectGravityFieldTitle.
  ///
  /// In en, this message translates to:
  /// **'Gravity Field'**
  String get codexEffectGravityFieldTitle;

  /// No description provided for @codexEffectGravityFieldDescription.
  ///
  /// In en, this message translates to:
  /// **'A persistent field ticks damage on enemies inside for its duration and may also slow them.'**
  String get codexEffectGravityFieldDescription;

  /// No description provided for @toastSelectOpenCell.
  ///
  /// In en, this message translates to:
  /// **'Select an open cell first.'**
  String get toastSelectOpenCell;

  /// No description provided for @toastSelectMember.
  ///
  /// In en, this message translates to:
  /// **'Select a member first.'**
  String get toastSelectMember;

  /// No description provided for @toastHoldToRecall.
  ///
  /// In en, this message translates to:
  /// **'Hold to recall.'**
  String get toastHoldToRecall;

  /// No description provided for @toastRecallBetweenWaves.
  ///
  /// In en, this message translates to:
  /// **'Recall members between waves.'**
  String get toastRecallBetweenWaves;

  /// No description provided for @toastRecalled.
  ///
  /// In en, this message translates to:
  /// **'Recalled for {amount} gold.'**
  String toastRecalled(int amount);

  /// No description provided for @toastTargetingBuildOnly.
  ///
  /// In en, this message translates to:
  /// **'Targeting can only change during build phase.'**
  String get toastTargetingBuildOnly;

  /// No description provided for @toastWaveCannotStart.
  ///
  /// In en, this message translates to:
  /// **'Wave cannot start right now.'**
  String get toastWaveCannotStart;

  /// No description provided for @toastFinishWaveBeforeReturning.
  ///
  /// In en, this message translates to:
  /// **'Finish the active wave before returning.'**
  String get toastFinishWaveBeforeReturning;

  /// No description provided for @toastDeployBetweenWaves.
  ///
  /// In en, this message translates to:
  /// **'Deploy members between waves.'**
  String get toastDeployBetweenWaves;

  /// No description provided for @toastChooseFieldModule.
  ///
  /// In en, this message translates to:
  /// **'Choose a Field Module first.'**
  String get toastChooseFieldModule;

  /// No description provided for @toastSelectBoardCell.
  ///
  /// In en, this message translates to:
  /// **'Select a cell on the board.'**
  String get toastSelectBoardCell;

  /// No description provided for @toastCannotDeployOnPath.
  ///
  /// In en, this message translates to:
  /// **'Cannot deploy on the enemy path.'**
  String get toastCannotDeployOnPath;

  /// No description provided for @toastCellOccupied.
  ///
  /// In en, this message translates to:
  /// **'That cell already has a member.'**
  String get toastCellOccupied;

  /// No description provided for @toastNotEnoughGoldToDeploy.
  ///
  /// In en, this message translates to:
  /// **'Not enough gold for that member.'**
  String get toastNotEnoughGoldToDeploy;

  /// No description provided for @toastNotInSquad.
  ///
  /// In en, this message translates to:
  /// **'That member is not in this squad.'**
  String get toastNotInSquad;

  /// No description provided for @toastAlreadyDeployed.
  ///
  /// In en, this message translates to:
  /// **'That member is already deployed.'**
  String get toastAlreadyDeployed;

  /// No description provided for @toastCannotPlace.
  ///
  /// In en, this message translates to:
  /// **'Cannot place a member there.'**
  String get toastCannotPlace;

  /// No description provided for @toastUpgradeBetweenWaves.
  ///
  /// In en, this message translates to:
  /// **'Upgrade members between waves.'**
  String get toastUpgradeBetweenWaves;

  /// No description provided for @toastSignatureReached.
  ///
  /// In en, this message translates to:
  /// **'That member already carries their signature.'**
  String get toastSignatureReached;

  /// No description provided for @toastNotEnoughGoldToUpgrade.
  ///
  /// In en, this message translates to:
  /// **'Not enough gold to upgrade that member.'**
  String get toastNotEnoughGoldToUpgrade;

  /// No description provided for @commonPatrolMap.
  ///
  /// In en, this message translates to:
  /// **'Patrol Map'**
  String get commonPatrolMap;

  /// No description provided for @missionBoardFit.
  ///
  /// In en, this message translates to:
  /// **'Fit'**
  String get missionBoardFit;

  /// No description provided for @chromeInspectMember.
  ///
  /// In en, this message translates to:
  /// **'Inspect member'**
  String get chromeInspectMember;

  /// No description provided for @chromeTargetingTooltip.
  ///
  /// In en, this message translates to:
  /// **'Targeting: {mode}. Change targeting'**
  String chromeTargetingTooltip(String mode);

  /// No description provided for @chromeMaxLevel.
  ///
  /// In en, this message translates to:
  /// **'Max level'**
  String get chromeMaxLevel;

  /// No description provided for @chromeUpgrade.
  ///
  /// In en, this message translates to:
  /// **'Upgrade'**
  String get chromeUpgrade;

  /// No description provided for @chromeUpgradeCost.
  ///
  /// In en, this message translates to:
  /// **'Upgrade {cost}'**
  String chromeUpgradeCost(int cost);

  /// No description provided for @chromeLevelUp.
  ///
  /// In en, this message translates to:
  /// **'LV+'**
  String get chromeLevelUp;

  /// No description provided for @chromeLevelUpCost.
  ///
  /// In en, this message translates to:
  /// **'LV+ {cost}'**
  String chromeLevelUpCost(int cost);

  /// No description provided for @levelMaxSemantics.
  ///
  /// In en, this message translates to:
  /// **'{member} at max level'**
  String levelMaxSemantics(String member);

  /// No description provided for @inspectorLevelUp.
  ///
  /// In en, this message translates to:
  /// **'Level up'**
  String get inspectorLevelUp;

  /// No description provided for @inspectorLevelPermanent.
  ///
  /// In en, this message translates to:
  /// **'Permanent: this level stays on your roster and applies before the next wave.'**
  String get inspectorLevelPermanent;

  /// No description provided for @inspectorLevelStepHeading.
  ///
  /// In en, this message translates to:
  /// **'LEVEL UP - LV {level}'**
  String inspectorLevelStepHeading(int level);

  /// {rows} is the spoken list of stat changes.
  ///
  /// In en, this message translates to:
  /// **'Level preview. {rows}'**
  String inspectorLevelPreview(String rows);

  /// No description provided for @toastMemberLeveledUp.
  ///
  /// In en, this message translates to:
  /// **'{member} LV {level} · saved to your roster'**
  String toastMemberLeveledUp(String member, int level);

  /// No description provided for @hudPhasePaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get hudPhasePaused;

  /// No description provided for @hudPhaseBuild.
  ///
  /// In en, this message translates to:
  /// **'Build'**
  String get hudPhaseBuild;

  /// No description provided for @hudPhaseWaveActive.
  ///
  /// In en, this message translates to:
  /// **'Wave Active'**
  String get hudPhaseWaveActive;

  /// No description provided for @hudPhaseWon.
  ///
  /// In en, this message translates to:
  /// **'Won'**
  String get hudPhaseWon;

  /// No description provided for @hudPhaseLost.
  ///
  /// In en, this message translates to:
  /// **'Lost'**
  String get hudPhaseLost;

  /// No description provided for @hudWaveEndless.
  ///
  /// In en, this message translates to:
  /// **'Endless. Wave {wave}'**
  String hudWaveEndless(int wave);

  /// No description provided for @hudWaveOf.
  ///
  /// In en, this message translates to:
  /// **'Wave {wave} of {total}'**
  String hudWaveOf(int wave, int total);

  /// No description provided for @hudHearthSemantics.
  ///
  /// In en, this message translates to:
  /// **'Hearth {health} of {max}'**
  String hudHearthSemantics(int health, int max);

  /// Screen-reader summary of the stage, wave and phase in the top status band.
  ///
  /// In en, this message translates to:
  /// **'{stage}. {wave}, {phase}'**
  String hudStatusSemantics(String stage, String wave, String phase);

  /// No description provided for @hudGoldSemantics.
  ///
  /// In en, this message translates to:
  /// **'Gold {amount}'**
  String hudGoldSemantics(int amount);

  /// No description provided for @hudAutoStartWaves.
  ///
  /// In en, this message translates to:
  /// **'Auto-start waves'**
  String get hudAutoStartWaves;

  /// No description provided for @hudAutoStartCountdown.
  ///
  /// In en, this message translates to:
  /// **'Auto-start waves, {seconds} seconds'**
  String hudAutoStartCountdown(int seconds);

  /// No description provided for @hudResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get hudResume;

  /// No description provided for @hudPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get hudPause;

  /// No description provided for @hudAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get hudAuto;

  /// Compact auto-start countdown shown on the pacing chip.
  ///
  /// In en, this message translates to:
  /// **'{seconds}s'**
  String hudAutoCountdownShort(int seconds);

  /// No description provided for @hudGameSpeed.
  ///
  /// In en, this message translates to:
  /// **'Game speed'**
  String get hudGameSpeed;

  /// The speeds are multipliers such as 2x.
  ///
  /// In en, this message translates to:
  /// **'Game speed {speed}, tap for {next}'**
  String hudGameSpeedSemantics(String speed, String next);

  /// No description provided for @hudSpeedSemantics.
  ///
  /// In en, this message translates to:
  /// **'Speed {speed}'**
  String hudSpeedSemantics(String speed);

  /// No description provided for @dockStartNow.
  ///
  /// In en, this message translates to:
  /// **'Start Now'**
  String get dockStartNow;

  /// No description provided for @dockStartWave.
  ///
  /// In en, this message translates to:
  /// **'Start Wave'**
  String get dockStartWave;

  /// Short label on the wave start button.
  ///
  /// In en, this message translates to:
  /// **'START'**
  String get dockStartShort;

  /// No description provided for @previewGroupSemantics.
  ///
  /// In en, this message translates to:
  /// **'{count} {label}'**
  String previewGroupSemantics(int count, String label);

  /// No description provided for @previewGroupBossSemantics.
  ///
  /// In en, this message translates to:
  /// **'{count} {label}, boss'**
  String previewGroupBossSemantics(int count, String label);

  /// No description provided for @dockIncoming.
  ///
  /// In en, this message translates to:
  /// **'INCOMING'**
  String get dockIncoming;

  /// No description provided for @dockIncomingSemantics.
  ///
  /// In en, this message translates to:
  /// **'Incoming'**
  String get dockIncomingSemantics;

  /// No description provided for @dockIncomingEnemies.
  ///
  /// In en, this message translates to:
  /// **'Incoming enemies'**
  String get dockIncomingEnemies;

  /// No description provided for @dockBoss.
  ///
  /// In en, this message translates to:
  /// **'BOSS'**
  String get dockBoss;

  /// No description provided for @dockFoes.
  ///
  /// In en, this message translates to:
  /// **'FOES'**
  String get dockFoes;

  /// No description provided for @dockWaveShort.
  ///
  /// In en, this message translates to:
  /// **'Wave {wave}'**
  String dockWaveShort(int wave);

  /// No description provided for @dockHostilesLeft.
  ///
  /// In en, this message translates to:
  /// **'{count} hostiles left'**
  String dockHostilesLeft(int count);

  /// No description provided for @previewClearBonusSemantics.
  ///
  /// In en, this message translates to:
  /// **'Clear bonus {bonus} gold'**
  String previewClearBonusSemantics(int bonus);

  /// No description provided for @dockClearBonus.
  ///
  /// In en, this message translates to:
  /// **'+{bonus} clear'**
  String dockClearBonus(int bonus);

  /// No description provided for @dockHostilesResolved.
  ///
  /// In en, this message translates to:
  /// **'{resolved} of {total} hostiles resolved'**
  String dockHostilesResolved(int resolved, int total);

  /// No description provided for @dockDropToDeploy.
  ///
  /// In en, this message translates to:
  /// **'DROP TO DEPLOY'**
  String get dockDropToDeploy;

  /// No description provided for @dockOnField.
  ///
  /// In en, this message translates to:
  /// **'ON FIELD'**
  String get dockOnField;

  /// Shown on a dragged member card the squad cannot afford yet.
  ///
  /// In en, this message translates to:
  /// **'need {amount} more'**
  String dockNeedMore(int amount);

  /// No description provided for @dockLifted.
  ///
  /// In en, this message translates to:
  /// **'LIFTED'**
  String get dockLifted;

  /// Screen-reader label of a squad card in the build rail.
  ///
  /// In en, this message translates to:
  /// **'{name}, rank {rank}, level {level}, {state, select, onField{already on field} other{ready}}, cost {cost}, {affordability, select, affordable{affordable} other{unaffordable}}, place on selected cell'**
  String dockCardSemantics(
    String name,
    String rank,
    int level,
    String state,
    int cost,
    String affordability,
  );

  /// No description provided for @targetingModeFirstTooltip.
  ///
  /// In en, this message translates to:
  /// **'Target the enemy furthest along the path'**
  String get targetingModeFirstTooltip;

  /// No description provided for @targetingModeStrongestTooltip.
  ///
  /// In en, this message translates to:
  /// **'Target the enemy with the highest health'**
  String get targetingModeStrongestTooltip;

  /// No description provided for @targetingModeWeakestTooltip.
  ///
  /// In en, this message translates to:
  /// **'Target the enemy with the lowest health'**
  String get targetingModeWeakestTooltip;

  /// No description provided for @targetingModeClosestTooltip.
  ///
  /// In en, this message translates to:
  /// **'Target the enemy closest to this member'**
  String get targetingModeClosestTooltip;

  /// No description provided for @targetingModeShieldedTooltip.
  ///
  /// In en, this message translates to:
  /// **'Target Ice-shelled enemies first'**
  String get targetingModeShieldedTooltip;

  /// No description provided for @targetingModeArmoredTooltip.
  ///
  /// In en, this message translates to:
  /// **'Target Scrap-plated enemies first'**
  String get targetingModeArmoredTooltip;

  /// Tower inspector subtitle for a member that has no signature yet; {style} is the combat style name.
  ///
  /// In en, this message translates to:
  /// **'Lv.{level} • Tier {tier} ({style})'**
  String inspectorSubtitleStyle(int level, int tier, String style);

  /// No description provided for @inspectorSubtitleSignature.
  ///
  /// In en, this message translates to:
  /// **'Lv.{level} • Tier {tier} • {signature}'**
  String inspectorSubtitleSignature(int level, int tier, String signature);

  /// No description provided for @inspectorClose.
  ///
  /// In en, this message translates to:
  /// **'Close inspector'**
  String get inspectorClose;

  /// No description provided for @inspectorMax.
  ///
  /// In en, this message translates to:
  /// **'Max'**
  String get inspectorMax;

  /// No description provided for @inspectorTargeting.
  ///
  /// In en, this message translates to:
  /// **'Targeting'**
  String get inspectorTargeting;

  /// No description provided for @inspectorSignatureHeading.
  ///
  /// In en, this message translates to:
  /// **'SIGNATURE'**
  String get inspectorSignatureHeading;

  /// No description provided for @inspectorSignatureStepHeading.
  ///
  /// In en, this message translates to:
  /// **'SIGNATURE - TIER 3'**
  String get inspectorSignatureStepHeading;

  /// No description provided for @inspectorUpgradeStepHeading.
  ///
  /// In en, this message translates to:
  /// **'UPGRADE - TIER {tier}'**
  String inspectorUpgradeStepHeading(int tier);

  /// {rows} is the spoken list of stat changes.
  ///
  /// In en, this message translates to:
  /// **'Signature preview. {rows}'**
  String inspectorSignaturePreview(String rows);

  /// No description provided for @inspectorUpgradePreview.
  ///
  /// In en, this message translates to:
  /// **'Upgrade preview. {rows}'**
  String inspectorUpgradePreview(String rows);

  /// No description provided for @inspectorSignatureSemantics.
  ///
  /// In en, this message translates to:
  /// **'{name}\'s signature: {signature} — {body}'**
  String inspectorSignatureSemantics(
    String name,
    String signature,
    String body,
  );

  /// No description provided for @inspectorSpokenRow.
  ///
  /// In en, this message translates to:
  /// **'{label} {from} to {to}'**
  String inspectorSpokenRow(String label, String from, String to);

  /// Joins the spoken stat-change rows of an upgrade or signature preview.
  ///
  /// In en, this message translates to:
  /// **'. '**
  String get inspectorSpokenRowSeparator;

  /// A duration in seconds shown in a stat row.
  ///
  /// In en, this message translates to:
  /// **'{value}s'**
  String inspectorValueSeconds(String value);

  /// No description provided for @inspectorSpokenSeconds.
  ///
  /// In en, this message translates to:
  /// **'{value} seconds'**
  String inspectorSpokenSeconds(String value);

  /// No description provided for @inspectorValuePerSecond.
  ///
  /// In en, this message translates to:
  /// **'{value}/s'**
  String inspectorValuePerSecond(String value);

  /// No description provided for @inspectorSpokenPerSecond.
  ///
  /// In en, this message translates to:
  /// **'{value} per second'**
  String inspectorSpokenPerSecond(String value);

  /// No description provided for @inspectorStatDamage.
  ///
  /// In en, this message translates to:
  /// **'Damage'**
  String get inspectorStatDamage;

  /// No description provided for @inspectorStatFire.
  ///
  /// In en, this message translates to:
  /// **'Fire'**
  String get inspectorStatFire;

  /// No description provided for @inspectorStatRange.
  ///
  /// In en, this message translates to:
  /// **'Range'**
  String get inspectorStatRange;

  /// No description provided for @inspectorStatChain.
  ///
  /// In en, this message translates to:
  /// **'Chain'**
  String get inspectorStatChain;

  /// No description provided for @inspectorStatPierce.
  ///
  /// In en, this message translates to:
  /// **'Pierce'**
  String get inspectorStatPierce;

  /// No description provided for @inspectorStatSlow.
  ///
  /// In en, this message translates to:
  /// **'Slow'**
  String get inspectorStatSlow;

  /// No description provided for @inspectorStatSplash.
  ///
  /// In en, this message translates to:
  /// **'Splash'**
  String get inspectorStatSplash;

  /// No description provided for @inspectorStatCorrosion.
  ///
  /// In en, this message translates to:
  /// **'Corrosion'**
  String get inspectorStatCorrosion;

  /// No description provided for @inspectorStatShotSpeed.
  ///
  /// In en, this message translates to:
  /// **'Shot speed'**
  String get inspectorStatShotSpeed;

  /// No description provided for @inspectorStatSlowPower.
  ///
  /// In en, this message translates to:
  /// **'Slow power'**
  String get inspectorStatSlowPower;

  /// No description provided for @inspectorStatPierceWidth.
  ///
  /// In en, this message translates to:
  /// **'Pierce width'**
  String get inspectorStatPierceWidth;

  /// No description provided for @inspectorStatChainRange.
  ///
  /// In en, this message translates to:
  /// **'Chain range'**
  String get inspectorStatChainRange;

  /// No description provided for @inspectorStatChainDamage.
  ///
  /// In en, this message translates to:
  /// **'Chain dmg'**
  String get inspectorStatChainDamage;

  /// No description provided for @inspectorStatCorrodeTime.
  ///
  /// In en, this message translates to:
  /// **'Corrode time'**
  String get inspectorStatCorrodeTime;

  /// No description provided for @inspectorStatShred.
  ///
  /// In en, this message translates to:
  /// **'Shred'**
  String get inspectorStatShred;

  /// No description provided for @inspectorStatField.
  ///
  /// In en, this message translates to:
  /// **'Field'**
  String get inspectorStatField;

  /// No description provided for @inspectorStatFieldTime.
  ///
  /// In en, this message translates to:
  /// **'Field time'**
  String get inspectorStatFieldTime;

  /// No description provided for @inspectorStatFieldPulse.
  ///
  /// In en, this message translates to:
  /// **'Field pulse'**
  String get inspectorStatFieldPulse;

  /// No description provided for @inspectorStatDrones.
  ///
  /// In en, this message translates to:
  /// **'Drones'**
  String get inspectorStatDrones;

  /// No description provided for @inspectorStatMaxDrones.
  ///
  /// In en, this message translates to:
  /// **'Max drones'**
  String get inspectorStatMaxDrones;

  /// No description provided for @inspectorStatDroneDamage.
  ///
  /// In en, this message translates to:
  /// **'Drone dmg'**
  String get inspectorStatDroneDamage;

  /// No description provided for @inspectorStatDroneLife.
  ///
  /// In en, this message translates to:
  /// **'Drone life'**
  String get inspectorStatDroneLife;

  /// No description provided for @inspectorStatDroneFire.
  ///
  /// In en, this message translates to:
  /// **'Drone fire'**
  String get inspectorStatDroneFire;

  /// Joins the items of a spoken or inline list.
  ///
  /// In en, this message translates to:
  /// **', '**
  String get commonListSeparator;

  /// No description provided for @scannerNextWave.
  ///
  /// In en, this message translates to:
  /// **'Next wave {wave}'**
  String scannerNextWave(int wave);

  /// No description provided for @scannerNextWaveOf.
  ///
  /// In en, this message translates to:
  /// **'Next wave {wave} of {total}'**
  String scannerNextWaveOf(int wave, int total);

  /// No description provided for @scannerNextWaveSlash.
  ///
  /// In en, this message translates to:
  /// **'Next wave {wave}/{total}'**
  String scannerNextWaveSlash(int wave, int total);

  /// {wave} is the already-formed next-wave phrase.
  ///
  /// In en, this message translates to:
  /// **'{wave}. {count} enemies.'**
  String scannerCollapsedSemantics(String wave, int count);

  /// No description provided for @scannerCollapsedUnreadSemantics.
  ///
  /// In en, this message translates to:
  /// **'New wave preview available. {wave}. {count} enemies.'**
  String scannerCollapsedUnreadSemantics(String wave, int count);

  /// No description provided for @scannerExpand.
  ///
  /// In en, this message translates to:
  /// **'Expand next-wave scanner'**
  String get scannerExpand;

  /// No description provided for @scannerCollapse.
  ///
  /// In en, this message translates to:
  /// **'Collapse next-wave scanner'**
  String get scannerCollapse;

  /// No description provided for @scannerInbound.
  ///
  /// In en, this message translates to:
  /// **'INBOUND'**
  String get scannerInbound;

  /// No description provided for @scannerClear.
  ///
  /// In en, this message translates to:
  /// **'CLEAR +{bonus}'**
  String scannerClear(int bonus);

  /// {bonus} is a formatted percentage such as 25%.
  ///
  /// In en, this message translates to:
  /// **'Enemies +{bonus} health'**
  String scannerEnemyHealthSemantics(String bonus);

  /// No description provided for @scannerEnemyHealth.
  ///
  /// In en, this message translates to:
  /// **'ENEMIES +{bonus} HEALTH'**
  String scannerEnemyHealth(String bonus);

  /// No description provided for @scannerBossHeading.
  ///
  /// In en, this message translates to:
  /// **'WAVE {wave} · BOSS'**
  String scannerBossHeading(int wave);

  /// No description provided for @scannerRecommendedCounters.
  ///
  /// In en, this message translates to:
  /// **'RECOMMENDED COUNTERS'**
  String get scannerRecommendedCounters;

  /// No description provided for @scannerRecommendedSemantics.
  ///
  /// In en, this message translates to:
  /// **'Recommended members: {members}'**
  String scannerRecommendedSemantics(String members);

  /// No description provided for @scannerModifiersSemantics.
  ///
  /// In en, this message translates to:
  /// **'Modifiers: {modifiers}'**
  String scannerModifiersSemantics(String modifiers);

  /// No description provided for @scannerStartWave.
  ///
  /// In en, this message translates to:
  /// **'START WAVE'**
  String get scannerStartWave;

  /// No description provided for @scannerTraitSemantics.
  ///
  /// In en, this message translates to:
  /// **'{trait} trait'**
  String scannerTraitSemantics(String trait);

  /// No description provided for @commonCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get commonCancel;

  /// Screen-reader label of the dimmed area behind a modal bottom sheet (the stage briefing, which also hosts the squad editor and the stage-modifier tip, and the settings sheet). English keeps Flutter's own word; it is passed explicitly because Flutter's Traditional Chinese bundle leaves it untranslated.
  ///
  /// In en, this message translates to:
  /// **'Scrim'**
  String get sheetScrimLabel;

  /// No description provided for @salvageDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Recall member?'**
  String get salvageDialogTitle;

  /// No description provided for @salvageDialogBody.
  ///
  /// In en, this message translates to:
  /// **'Recover {amount} gold.'**
  String salvageDialogBody(int amount);

  /// No description provided for @salvageRecall.
  ///
  /// In en, this message translates to:
  /// **'Recall'**
  String get salvageRecall;

  /// No description provided for @salvageSemantics.
  ///
  /// In en, this message translates to:
  /// **'Recall for {amount}'**
  String salvageSemantics(int amount);

  /// No description provided for @salvageHint.
  ///
  /// In en, this message translates to:
  /// **'Hold to recall, or activate to confirm'**
  String get salvageHint;

  /// No description provided for @salvageTooltip.
  ///
  /// In en, this message translates to:
  /// **'Hold to recall +{amount}'**
  String salvageTooltip(int amount);

  /// No description provided for @salvageHoldToRecall.
  ///
  /// In en, this message translates to:
  /// **'HOLD TO RECALL'**
  String get salvageHoldToRecall;

  /// No description provided for @acquiredModulesSemantics.
  ///
  /// In en, this message translates to:
  /// **'Field Modules acquired: {count}'**
  String acquiredModulesSemantics(int count);

  /// No description provided for @acquiredModulesChip.
  ///
  /// In en, this message translates to:
  /// **'Modules {count}'**
  String acquiredModulesChip(int count);

  /// No description provided for @acquiredModulesCollapse.
  ///
  /// In en, this message translates to:
  /// **'Collapse acquired Field Modules'**
  String get acquiredModulesCollapse;

  /// No description provided for @moduleDraftTitle.
  ///
  /// In en, this message translates to:
  /// **'Field Module {number} of {total}'**
  String moduleDraftTitle(int number, int total);

  /// No description provided for @moduleDraftAffectsAll.
  ///
  /// In en, this message translates to:
  /// **'Affects every member you deploy'**
  String get moduleDraftAffectsAll;

  /// No description provided for @moduleDraftAffectsDeployed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Affects your {count} deployed member} other{Affects your {count} deployed members}}'**
  String moduleDraftAffectsDeployed(int count);

  /// No description provided for @moduleDraftBenefitsLater.
  ///
  /// In en, this message translates to:
  /// **'Benefits {type} members you deploy later'**
  String moduleDraftBenefitsLater(String type);

  /// No description provided for @moduleDraftAffectsDeployedType.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Affects your {count} deployed {type} member} other{Affects your {count} deployed {type} members}}'**
  String moduleDraftAffectsDeployedType(int count, String type);

  /// No description provided for @moduleDraftCardSemantics.
  ///
  /// In en, this message translates to:
  /// **'{title}. {effect} Affinity: {affinity}'**
  String moduleDraftCardSemantics(String title, String effect, String affinity);

  /// No description provided for @moduleDraftCardContextSemantics.
  ///
  /// In en, this message translates to:
  /// **'{title}. {effect} Affinity: {affinity}. {context}'**
  String moduleDraftCardContextSemantics(
    String title,
    String effect,
    String affinity,
    String context,
  );

  /// No description provided for @moduleAcquiredLabel.
  ///
  /// In en, this message translates to:
  /// **'{title} — {effect}'**
  String moduleAcquiredLabel(String title, String effect);

  /// No description provided for @commonGotIt.
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get commonGotIt;

  /// No description provided for @guideBuildCell.
  ///
  /// In en, this message translates to:
  /// **'Tap an empty cell to deploy here.'**
  String get guideBuildCell;

  /// No description provided for @guideTowerCard.
  ///
  /// In en, this message translates to:
  /// **'Pick a squad member.'**
  String get guideTowerCard;

  /// No description provided for @guideStartWave.
  ///
  /// In en, this message translates to:
  /// **'Start the wave when you\'re ready. Your squad fires on their own.'**
  String get guideStartWave;

  /// No description provided for @guideUpgrade.
  ///
  /// In en, this message translates to:
  /// **'Tap a deployed member, then Upgrade between waves.'**
  String get guideUpgrade;

  /// No description provided for @guideSalvageModule.
  ///
  /// In en, this message translates to:
  /// **'Field Modules last only for this mission.'**
  String get guideSalvageModule;

  /// No description provided for @guideScanner.
  ///
  /// In en, this message translates to:
  /// **'Check the scanner before the next wave.'**
  String get guideScanner;

  /// No description provided for @guideSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip tutorial'**
  String get guideSkip;

  /// No description provided for @reportFirstClear.
  ///
  /// In en, this message translates to:
  /// **'New first-clear result'**
  String get reportFirstClear;

  /// No description provided for @reportMedalImproved.
  ///
  /// In en, this message translates to:
  /// **'Medal improved: {from} → {to}'**
  String reportMedalImproved(String from, String to);

  /// No description provided for @reportHearthImproved.
  ///
  /// In en, this message translates to:
  /// **'Hearth health improved: {from} → {to}'**
  String reportHearthImproved(int from, int to);

  /// No description provided for @reportBestRetained.
  ///
  /// In en, this message translates to:
  /// **'Saved best retained: {medal} • {health} hearth health'**
  String reportBestRetained(String medal, int health);

  /// No description provided for @reportVictoryOutcome.
  ///
  /// In en, this message translates to:
  /// **'{medal} medal • Hearth {health}/{max}'**
  String reportVictoryOutcome(String medal, int health, int max);

  /// No description provided for @reportNoModules.
  ///
  /// In en, this message translates to:
  /// **'No Field Modules acquired'**
  String get reportNoModules;

  /// No description provided for @reportSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving result…'**
  String get reportSaving;

  /// No description provided for @reportSavedRetained.
  ///
  /// In en, this message translates to:
  /// **'Result saved. Best medal unchanged.'**
  String get reportSavedRetained;

  /// No description provided for @reportSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved.'**
  String get reportSaved;

  /// No description provided for @reportSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Save failed — progress unchanged.'**
  String get reportSaveFailed;

  /// No description provided for @reportNextSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving must finish before you replay or leave.'**
  String get reportNextSaving;

  /// No description provided for @reportNextSaved.
  ///
  /// In en, this message translates to:
  /// **'Replay for a better result or continue on the Patrol Map.'**
  String get reportNextSaved;

  /// No description provided for @reportNextFailed.
  ///
  /// In en, this message translates to:
  /// **'Retry saving, or return without keeping this result.'**
  String get reportNextFailed;

  /// No description provided for @reportNextLoss.
  ///
  /// In en, this message translates to:
  /// **'Adjust your build and retry when ready.'**
  String get reportNextLoss;

  /// No description provided for @reportEndlessSurvived.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Survived {count} wave} other{Survived {count} waves}}'**
  String reportEndlessSurvived(int count);

  /// No description provided for @reportNewBest.
  ///
  /// In en, this message translates to:
  /// **'New best!'**
  String get reportNewBest;

  /// No description provided for @reportNoEndlessBest.
  ///
  /// In en, this message translates to:
  /// **'No endless best yet'**
  String get reportNoEndlessBest;

  /// No description provided for @reportNewBestPrevious.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{New best! Previous: {count} wave} other{New best! Previous: {count} waves}}'**
  String reportNewBestPrevious(int count);

  /// No description provided for @reportBest.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Best: {count} wave} other{Best: {count} waves}}'**
  String reportBest(int count);

  /// No description provided for @reportNoResultToSave.
  ///
  /// In en, this message translates to:
  /// **'No result to save.'**
  String get reportNoResultToSave;

  /// No description provided for @reportBestAlreadySaved.
  ///
  /// In en, this message translates to:
  /// **'Best result already saved.'**
  String get reportBestAlreadySaved;

  /// No description provided for @reportSaveFailedBestKept.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Save failed — best {count} wave kept.} other{Save failed — best {count} waves kept.}}'**
  String reportSaveFailedBestKept(int count);

  /// No description provided for @reportLossOutcome.
  ///
  /// In en, this message translates to:
  /// **'Reached Wave {wave}/{total}'**
  String reportLossOutcome(int wave, int total);

  /// No description provided for @reportRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get reportRetry;

  /// No description provided for @reportReplayEndless.
  ///
  /// In en, this message translates to:
  /// **'Replay Endless'**
  String get reportReplayEndless;

  /// No description provided for @reportReplayMission.
  ///
  /// In en, this message translates to:
  /// **'Replay Mission'**
  String get reportReplayMission;

  /// No description provided for @reportRetrySave.
  ///
  /// In en, this message translates to:
  /// **'Retry Save'**
  String get reportRetrySave;

  /// No description provided for @reportPatrolMapUnsaved.
  ///
  /// In en, this message translates to:
  /// **'Patrol Map (Unsaved)'**
  String get reportPatrolMapUnsaved;

  /// No description provided for @reportEndlessOverSemantics.
  ///
  /// In en, this message translates to:
  /// **'Endless run over'**
  String get reportEndlessOverSemantics;

  /// No description provided for @reportMissionFailedSemantics.
  ///
  /// In en, this message translates to:
  /// **'Mission failed'**
  String get reportMissionFailedSemantics;

  /// No description provided for @reportVictory.
  ///
  /// In en, this message translates to:
  /// **'Victory'**
  String get reportVictory;

  /// No description provided for @reportEndlessRunOver.
  ///
  /// In en, this message translates to:
  /// **'Endless Run Over'**
  String get reportEndlessRunOver;

  /// No description provided for @reportMissionFailed.
  ///
  /// In en, this message translates to:
  /// **'Mission Failed'**
  String get reportMissionFailed;

  /// No description provided for @reportRouteSecured.
  ///
  /// In en, this message translates to:
  /// **'ROUTE SECURED'**
  String get reportRouteSecured;

  /// No description provided for @reportMedalSemantics.
  ///
  /// In en, this message translates to:
  /// **'{medal} medal'**
  String reportMedalSemantics(String medal);

  /// No description provided for @reportStatHearth.
  ///
  /// In en, this message translates to:
  /// **'HEARTH'**
  String get reportStatHearth;

  /// No description provided for @reportStatWaves.
  ///
  /// In en, this message translates to:
  /// **'WAVES'**
  String get reportStatWaves;

  /// No description provided for @reportStatGold.
  ///
  /// In en, this message translates to:
  /// **'GOLD'**
  String get reportStatGold;

  /// No description provided for @reportDetails.
  ///
  /// In en, this message translates to:
  /// **'MISSION DETAILS'**
  String get reportDetails;

  /// No description provided for @reportCriterionCleared.
  ///
  /// In en, this message translates to:
  /// **'CLEARED'**
  String get reportCriterionCleared;

  /// No description provided for @reportCriterionHearth.
  ///
  /// In en, this message translates to:
  /// **'{threshold}+ HEARTH'**
  String reportCriterionHearth(int threshold);

  /// No description provided for @reportCriterionNoLeaks.
  ///
  /// In en, this message translates to:
  /// **'NO LEAKS'**
  String get reportCriterionNoLeaks;

  /// No description provided for @reportRewards.
  ///
  /// In en, this message translates to:
  /// **'REWARDS'**
  String get reportRewards;

  /// No description provided for @reportSaveStatus.
  ///
  /// In en, this message translates to:
  /// **'Save status'**
  String get reportSaveStatus;

  /// No description provided for @toastSavingEndlessBest.
  ///
  /// In en, this message translates to:
  /// **'Saving Endless best… Finish saving before returning.'**
  String get toastSavingEndlessBest;

  /// No description provided for @campaignLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load campaign progress.'**
  String get campaignLoadFailed;

  /// No description provided for @campaignSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save campaign progress.'**
  String get campaignSaveFailed;

  /// No description provided for @campaignFeedbackSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save feedback settings.'**
  String get campaignFeedbackSaveFailed;

  /// No description provided for @campaignRecovered.
  ///
  /// In en, this message translates to:
  /// **'Campaign progress recovered — review squad before launching.'**
  String get campaignRecovered;

  /// No description provided for @campaignResetting.
  ///
  /// In en, this message translates to:
  /// **'Resetting campaign…'**
  String get campaignResetting;

  /// No description provided for @campaignSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving campaign progress…'**
  String get campaignSaving;

  /// No description provided for @campaignStageLocked.
  ///
  /// In en, this message translates to:
  /// **'{stage} is locked.'**
  String campaignStageLocked(String stage);

  /// No description provided for @campaignResetFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not reset campaign progress.'**
  String get campaignResetFailed;

  /// No description provided for @campaignResetDone.
  ///
  /// In en, this message translates to:
  /// **'Campaign reset.'**
  String get campaignResetDone;

  /// No description provided for @campaignLevelUpFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not complete level up.'**
  String get campaignLevelUpFailed;

  /// No description provided for @campaignMaxLevel.
  ///
  /// In en, this message translates to:
  /// **'Already at max level.'**
  String get campaignMaxLevel;

  /// No description provided for @campaignNotEnoughScrip.
  ///
  /// In en, this message translates to:
  /// **'Not enough Scrip.'**
  String get campaignNotEnoughScrip;

  /// No description provided for @campaignFlareFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not fire flare.'**
  String get campaignFlareFailed;

  /// No description provided for @campaignUnavailableTitle.
  ///
  /// In en, this message translates to:
  /// **'CAMPAIGN PROGRESS UNAVAILABLE'**
  String get campaignUnavailableTitle;

  /// No description provided for @campaignUnavailableBody.
  ///
  /// In en, this message translates to:
  /// **'Purchases stay off until the profile loads.'**
  String get campaignUnavailableBody;

  /// No description provided for @campaignRetry.
  ///
  /// In en, this message translates to:
  /// **'RETRY'**
  String get campaignRetry;

  /// No description provided for @campaignRetryFailed.
  ///
  /// In en, this message translates to:
  /// **'Retry failed — could not load campaign progress.'**
  String get campaignRetryFailed;

  /// No description provided for @campaignEndlessSaveFailedBestKept.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Endless save failed — best {count} wave kept.} other{Endless save failed — best {count} waves kept.}}'**
  String campaignEndlessSaveFailedBestKept(int count);

  /// No description provided for @campaignEndlessNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Endless best was not saved.'**
  String get campaignEndlessNotSaved;

  /// {scrip} is a thousands-grouped number.
  ///
  /// In en, this message translates to:
  /// **'Mission result and {scrip} Scrip were not saved.'**
  String campaignMissionScripNotSaved(String scrip);

  /// No description provided for @campaignMissionNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Mission result was not saved.'**
  String get campaignMissionNotSaved;

  /// No description provided for @resetCampaignConfirm.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get resetCampaignConfirm;

  /// No description provided for @rewardBestMedalKept.
  ///
  /// In en, this message translates to:
  /// **'Best medal kept: {medal}'**
  String rewardBestMedalKept(String medal);

  /// No description provided for @rewardBestMedalKeptDetail.
  ///
  /// In en, this message translates to:
  /// **'{health} hearth health already on record — this run did not replace it.'**
  String rewardBestMedalKeptDetail(int health);

  /// No description provided for @rewardBestMedalPending.
  ///
  /// In en, this message translates to:
  /// **'Best medal pending: {medal}'**
  String rewardBestMedalPending(String medal);

  /// No description provided for @rewardBestMedalPendingDetail.
  ///
  /// In en, this message translates to:
  /// **'{health} hearth health — commits with this save.'**
  String rewardBestMedalPendingDetail(int health);

  /// No description provided for @rewardBestMedalSaved.
  ///
  /// In en, this message translates to:
  /// **'Best medal saved: {medal}'**
  String rewardBestMedalSaved(String medal);

  /// No description provided for @rewardBestMedalSavedDetail.
  ///
  /// In en, this message translates to:
  /// **'{health} hearth health on record.'**
  String rewardBestMedalSavedDetail(int health);

  /// No description provided for @rewardBestMedalNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Best medal not saved'**
  String get rewardBestMedalNotSaved;

  /// No description provided for @rewardBestMedalNotSavedDetail.
  ///
  /// In en, this message translates to:
  /// **'Retry Save to keep this run on record.'**
  String get rewardBestMedalNotSavedDetail;

  /// No description provided for @rewardBlueprintPending.
  ///
  /// In en, this message translates to:
  /// **'Blueprint recovery pending'**
  String get rewardBlueprintPending;

  /// No description provided for @rewardBlueprintPendingDetail.
  ///
  /// In en, this message translates to:
  /// **'{module} unlocks after this result is saved.'**
  String rewardBlueprintPendingDetail(String module);

  /// No description provided for @rewardBlueprintRecovered.
  ///
  /// In en, this message translates to:
  /// **'Blueprint recovered: {module}'**
  String rewardBlueprintRecovered(String module);

  /// No description provided for @rewardBlueprintRecoveredDetail.
  ///
  /// In en, this message translates to:
  /// **'Available in Field Module drafts on future runs.'**
  String get rewardBlueprintRecoveredDetail;

  /// No description provided for @rewardBlueprintNotRecovered.
  ///
  /// In en, this message translates to:
  /// **'Blueprint not recovered'**
  String get rewardBlueprintNotRecovered;

  /// No description provided for @rewardBlueprintNotRecoveredDetail.
  ///
  /// In en, this message translates to:
  /// **'Retry Save to keep this first-clear reward.'**
  String get rewardBlueprintNotRecoveredDetail;

  /// No description provided for @rewardScripPending.
  ///
  /// In en, this message translates to:
  /// **'Scrip pending'**
  String get rewardScripPending;

  /// {amount} is a thousands-grouped number.
  ///
  /// In en, this message translates to:
  /// **'{amount} Scrip after this result is saved.'**
  String rewardScripPendingDetail(String amount);

  /// No description provided for @rewardScripCredited.
  ///
  /// In en, this message translates to:
  /// **'Scrip credited: {amount}'**
  String rewardScripCredited(String amount);

  /// No description provided for @rewardScripCreditedDetail.
  ///
  /// In en, this message translates to:
  /// **'Added to your Scrip wallet.'**
  String get rewardScripCreditedDetail;

  /// No description provided for @rewardScripNotCredited.
  ///
  /// In en, this message translates to:
  /// **'Scrip not credited'**
  String get rewardScripNotCredited;

  /// No description provided for @rewardScripNotCreditedDetail.
  ///
  /// In en, this message translates to:
  /// **'Retry Save to keep this {amount} Scrip award.'**
  String rewardScripNotCreditedDetail(String amount);

  /// {amount} is a thousands-grouped number, including 0.
  ///
  /// In en, this message translates to:
  /// **'Leftover gold: +{amount} Scrip'**
  String rewardLeftoverGold(String amount);

  /// {gold} and {cap} are thousands-grouped numbers; {percent} is the leftover-gold Scrip rate.
  ///
  /// In en, this message translates to:
  /// **'{percent}% of {gold} unspent gold, up to {cap}.'**
  String rewardLeftoverGoldDetail(int percent, String gold, String cap);

  /// No description provided for @commonRoutes.
  ///
  /// In en, this message translates to:
  /// **'Routes'**
  String get commonRoutes;

  /// No description provided for @commonCamp.
  ///
  /// In en, this message translates to:
  /// **'Camp'**
  String get commonCamp;

  /// No description provided for @commonCodex.
  ///
  /// In en, this message translates to:
  /// **'Codex'**
  String get commonCodex;

  /// No description provided for @commonSignalFlare.
  ///
  /// In en, this message translates to:
  /// **'Signal Flare'**
  String get commonSignalFlare;

  /// No description provided for @commonCampaignComplete.
  ///
  /// In en, this message translates to:
  /// **'CAMPAIGN COMPLETE'**
  String get commonCampaignComplete;

  /// Screen-reader label of the campaign medal counter chip.
  ///
  /// In en, this message translates to:
  /// **'{earned} of {total} campaign medals'**
  String commonMedalsSemantics(int earned, int total);

  /// {amount} is a thousands-grouped number.
  ///
  /// In en, this message translates to:
  /// **'{amount} Scrip'**
  String commonScripSemantics(String amount);

  /// No description provided for @titleContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get titleContinue;

  /// No description provided for @titleEyebrow.
  ///
  /// In en, this message translates to:
  /// **'CAMP ORION // THE WATCH'**
  String get titleEyebrow;

  /// No description provided for @titleTagline.
  ///
  /// In en, this message translates to:
  /// **'KEEP THE HEARTH LIT'**
  String get titleTagline;

  /// No description provided for @titleCommandDeck.
  ///
  /// In en, this message translates to:
  /// **'ORION // COMMAND DECK'**
  String get titleCommandDeck;

  /// No description provided for @titleNoMissions.
  ///
  /// In en, this message translates to:
  /// **'No missions'**
  String get titleNoMissions;

  /// No description provided for @titleAllRoutesCleared.
  ///
  /// In en, this message translates to:
  /// **'All routes cleared'**
  String get titleAllRoutesCleared;

  /// No description provided for @titleCampaignNextMission.
  ///
  /// In en, this message translates to:
  /// **'CAMPAIGN / NEXT MISSION'**
  String get titleCampaignNextMission;

  /// No description provided for @menuKickerPatrolMap.
  ///
  /// In en, this message translates to:
  /// **'CAMP ORION'**
  String get menuKickerPatrolMap;

  /// No description provided for @menuKickerCamp.
  ///
  /// In en, this message translates to:
  /// **'CHARACTER ROSTER'**
  String get menuKickerCamp;

  /// No description provided for @menuKickerFlare.
  ///
  /// In en, this message translates to:
  /// **'RECRUIT SURVIVORS'**
  String get menuKickerFlare;

  /// No description provided for @menuKickerCodex.
  ///
  /// In en, this message translates to:
  /// **'FIELD MANUAL'**
  String get menuKickerCodex;

  /// Compact bottom-tab label for the Patrol Map; the spoken and tooltip text is the full name.
  ///
  /// In en, this message translates to:
  /// **'Map'**
  String get menuTabMap;

  /// No description provided for @menuTabFlare.
  ///
  /// In en, this message translates to:
  /// **'Flare'**
  String get menuTabFlare;

  /// Spoken description of a boss sprite.
  ///
  /// In en, this message translates to:
  /// **'{name} boss'**
  String artBoss(String name);

  /// No description provided for @artPortrait.
  ///
  /// In en, this message translates to:
  /// **'{name} portrait'**
  String artPortrait(String name);

  /// No description provided for @artChibi.
  ///
  /// In en, this message translates to:
  /// **'{name} chibi'**
  String artChibi(String name);

  /// No description provided for @artFace.
  ///
  /// In en, this message translates to:
  /// **'{name} face'**
  String artFace(String name);

  /// Spoken description of an enemy sprite; {label} is the archetype name.
  ///
  /// In en, this message translates to:
  /// **'Threat: {label}'**
  String artThreat(String label);

  /// No description provided for @artTrait.
  ///
  /// In en, this message translates to:
  /// **'{label} trait'**
  String artTrait(String label);

  /// No description provided for @artPatrolMapBackdrop.
  ///
  /// In en, this message translates to:
  /// **'Patrol map backdrop'**
  String get artPatrolMapBackdrop;

  /// No description provided for @artCampBackdrop.
  ///
  /// In en, this message translates to:
  /// **'Camp backdrop'**
  String get artCampBackdrop;

  /// No description provided for @artDebriefBackdrop.
  ///
  /// In en, this message translates to:
  /// **'Mission debrief backdrop'**
  String get artDebriefBackdrop;

  /// No description provided for @artCommandCenterBackdrop.
  ///
  /// In en, this message translates to:
  /// **'Command center backdrop'**
  String get artCommandCenterBackdrop;

  /// No description provided for @artWinterClearingBackdrop.
  ///
  /// In en, this message translates to:
  /// **'Winter clearing backdrop'**
  String get artWinterClearingBackdrop;

  /// No description provided for @artStageCrest.
  ///
  /// In en, this message translates to:
  /// **'{stage} crest'**
  String artStageCrest(String stage);

  /// No description provided for @artStageKeyArt.
  ///
  /// In en, this message translates to:
  /// **'{stage} route key art'**
  String artStageKeyArt(String stage);

  /// No description provided for @artVictoryBanner.
  ///
  /// In en, this message translates to:
  /// **'Victory banner art'**
  String get artVictoryBanner;

  /// No description provided for @artDefeatBanner.
  ///
  /// In en, this message translates to:
  /// **'Defeat banner art'**
  String get artDefeatBanner;

  /// No description provided for @artSpecializationEffect.
  ///
  /// In en, this message translates to:
  /// **'{label} effect'**
  String artSpecializationEffect(String label);

  /// Spoken description of a combat style's sprite; {type} is the combat style name.
  ///
  /// In en, this message translates to:
  /// **'{type} tower'**
  String artTower(String type);

  /// Screen-reader label for the character preview sprite; {name} is the member's display name.
  ///
  /// In en, this message translates to:
  /// **'Replay {name} attack'**
  String characterPreviewReplay(String name);

  /// No description provided for @characterPreviewPause.
  ///
  /// In en, this message translates to:
  /// **'Pause animation'**
  String get characterPreviewPause;

  /// No description provided for @characterPreviewPlay.
  ///
  /// In en, this message translates to:
  /// **'Play animation'**
  String get characterPreviewPlay;

  /// No description provided for @characterPreviewPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous character'**
  String get characterPreviewPrevious;

  /// No description provided for @characterPreviewNext.
  ///
  /// In en, this message translates to:
  /// **'Next character'**
  String get characterPreviewNext;

  /// No description provided for @mapNoStages.
  ///
  /// In en, this message translates to:
  /// **'No stages available'**
  String get mapNoStages;

  /// Screen-reader summary of the Patrol Map header while the main route is unfinished.
  ///
  /// In en, this message translates to:
  /// **'Main {cleared} of {total} stages cleared'**
  String mapSummaryInProgress(int cleared, int total);

  /// No description provided for @mapSummaryComplete.
  ///
  /// In en, this message translates to:
  /// **'Campaign complete. Main {cleared} of {total} stages.'**
  String mapSummaryComplete(int cleared, int total);

  /// No description provided for @mapSummaryCompleteOptional.
  ///
  /// In en, this message translates to:
  /// **'Campaign complete. Main {cleared} of {total} stages, optional {optionalCleared} of {optionalTotal} stages.'**
  String mapSummaryCompleteOptional(
    int cleared,
    int total,
    int optionalCleared,
    int optionalTotal,
  );

  /// No description provided for @mapBadgeMain.
  ///
  /// In en, this message translates to:
  /// **'MAIN {cleared}/{total}'**
  String mapBadgeMain(int cleared, int total);

  /// No description provided for @mapBadgeOptional.
  ///
  /// In en, this message translates to:
  /// **'OPTIONAL {cleared}/{total}'**
  String mapBadgeOptional(int cleared, int total);

  /// No description provided for @mapChallengeBadgeEarned.
  ///
  /// In en, this message translates to:
  /// **'Challenge Badge Earned - All side stages cleared'**
  String get mapChallengeBadgeEarned;

  /// No description provided for @mapAllRoutesSecured.
  ///
  /// In en, this message translates to:
  /// **'ALL ROUTES SECURED'**
  String get mapAllRoutesSecured;

  /// No description provided for @mapSwipeUp.
  ///
  /// In en, this message translates to:
  /// **'SWIPE UP FOR MISSION'**
  String get mapSwipeUp;

  /// No description provided for @mapNextFlag.
  ///
  /// In en, this message translates to:
  /// **'NEXT'**
  String get mapNextFlag;

  /// No description provided for @mapNodeMainMission.
  ///
  /// In en, this message translates to:
  /// **'Main mission'**
  String get mapNodeMainMission;

  /// No description provided for @mapNodeOptionalMission.
  ///
  /// In en, this message translates to:
  /// **'Optional mission'**
  String get mapNodeOptionalMission;

  /// No description provided for @mapNodeMedal.
  ///
  /// In en, this message translates to:
  /// **'Medal • {medal}'**
  String mapNodeMedal(String medal);

  /// No description provided for @mapNodeBlueprintRecovered.
  ///
  /// In en, this message translates to:
  /// **'Blueprint • Recovered'**
  String get mapNodeBlueprintRecovered;

  /// No description provided for @mapNodeBlueprintLocked.
  ///
  /// In en, this message translates to:
  /// **'Blueprint • Locked'**
  String get mapNodeBlueprintLocked;

  /// No description provided for @commonStatusCleared.
  ///
  /// In en, this message translates to:
  /// **'Cleared'**
  String get commonStatusCleared;

  /// No description provided for @mapStatusOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get mapStatusOpen;

  /// No description provided for @commonStatusLocked.
  ///
  /// In en, this message translates to:
  /// **'Locked'**
  String get commonStatusLocked;

  /// No description provided for @mapQualifierNextMain.
  ///
  /// In en, this message translates to:
  /// **'NEXT MAIN'**
  String get mapQualifierNextMain;

  /// No description provided for @mapQualifierOptional.
  ///
  /// In en, this message translates to:
  /// **'OPTIONAL'**
  String get mapQualifierOptional;

  /// No description provided for @mapQualifierReplay.
  ///
  /// In en, this message translates to:
  /// **'REPLAY'**
  String get mapQualifierReplay;

  /// {number} is a zero-padded route number such as 03; {qualifier} is NEXT MAIN, OPTIONAL or REPLAY.
  ///
  /// In en, this message translates to:
  /// **'ROUTE {number} / {qualifier}'**
  String mapRouteQualifier(String number, String qualifier);

  /// No description provided for @mapDestinationSemantics.
  ///
  /// In en, this message translates to:
  /// **'Briefing for {stage}'**
  String mapDestinationSemantics(String stage);

  /// No description provided for @mapDestinationHint.
  ///
  /// In en, this message translates to:
  /// **'{qualifier}. {waves} waves. {health} Hearth health.'**
  String mapDestinationHint(String qualifier, int waves, int health);

  /// {modifiers} is the stage's modifier titles joined with the list separator.
  ///
  /// In en, this message translates to:
  /// **'{qualifier}. {waves} waves. {health} Hearth health. Modifiers: {modifiers}.'**
  String mapDestinationHintModifiers(
    String qualifier,
    int waves,
    int health,
    String modifiers,
  );

  /// No description provided for @mapDeploy.
  ///
  /// In en, this message translates to:
  /// **'Deploy'**
  String get mapDeploy;

  /// No description provided for @briefingFactWaves.
  ///
  /// In en, this message translates to:
  /// **'WAVES'**
  String get briefingFactWaves;

  /// No description provided for @briefingFactHearth.
  ///
  /// In en, this message translates to:
  /// **'HEARTH'**
  String get briefingFactHearth;

  /// Label under the starting gold figure on the stage briefing.
  ///
  /// In en, this message translates to:
  /// **'START'**
  String get briefingFactStart;

  /// No description provided for @briefingGoldCriterion.
  ///
  /// In en, this message translates to:
  /// **'GOLD · NO LEAKS'**
  String get briefingGoldCriterion;

  /// No description provided for @briefingSilverCriterionTitle.
  ///
  /// In en, this message translates to:
  /// **'{health}+ HEARTH'**
  String briefingSilverCriterionTitle(int health);

  /// No description provided for @briefingSilverCriterion.
  ///
  /// In en, this message translates to:
  /// **'SILVER'**
  String get briefingSilverCriterion;

  /// No description provided for @briefingBadgeOptional.
  ///
  /// In en, this message translates to:
  /// **'OPTIONAL'**
  String get briefingBadgeOptional;

  /// No description provided for @briefingBadgePrimary.
  ///
  /// In en, this message translates to:
  /// **'PRIMARY'**
  String get briefingBadgePrimary;

  /// {number} is a zero-padded route number such as 03.
  ///
  /// In en, this message translates to:
  /// **'ROUTE {number}'**
  String briefingRoute(String number);

  /// No description provided for @briefingConditions.
  ///
  /// In en, this message translates to:
  /// **'CONDITIONS'**
  String get briefingConditions;

  /// No description provided for @briefingSalvage.
  ///
  /// In en, this message translates to:
  /// **'SALVAGE'**
  String get briefingSalvage;

  /// No description provided for @briefingBestResult.
  ///
  /// In en, this message translates to:
  /// **'BEST RESULT'**
  String get briefingBestResult;

  /// No description provided for @briefingBestDetail.
  ///
  /// In en, this message translates to:
  /// **'Best: {medal} • {health} hearth health'**
  String briefingBestDetail(String medal, int health);

  /// No description provided for @briefingEndless.
  ///
  /// In en, this message translates to:
  /// **'ENDLESS'**
  String get briefingEndless;

  /// No description provided for @briefingNoEndlessRun.
  ///
  /// In en, this message translates to:
  /// **'No endless run yet'**
  String get briefingNoEndlessRun;

  /// No description provided for @briefingEndlessBest.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Endless best: {count} wave} other{Endless best: {count} waves}}'**
  String briefingEndlessBest(int count);

  /// No description provided for @briefingBlueprint.
  ///
  /// In en, this message translates to:
  /// **'BLUEPRINT'**
  String get briefingBlueprint;

  /// No description provided for @briefingBlueprintRecovered.
  ///
  /// In en, this message translates to:
  /// **'Blueprint recovered: {module} • {effect}'**
  String briefingBlueprintRecovered(String module, String effect);

  /// No description provided for @briefingBlueprintLocked.
  ///
  /// In en, this message translates to:
  /// **'Blueprint locked: {module} • {effect}'**
  String briefingBlueprintLocked(String module, String effect);

  /// {reward} is the reward itself, such as +30 Gold.
  ///
  /// In en, this message translates to:
  /// **'Reward earned: {reward}'**
  String briefingRewardEarned(String reward);

  /// No description provided for @briefingRewardPending.
  ///
  /// In en, this message translates to:
  /// **'Completion reward: {reward}'**
  String briefingRewardPending(String reward);

  /// No description provided for @briefingChallengeBadge.
  ///
  /// In en, this message translates to:
  /// **'Challenge Badge'**
  String get briefingChallengeBadge;

  /// No description provided for @briefingSavingSquad.
  ///
  /// In en, this message translates to:
  /// **'Saving squad…'**
  String get briefingSavingSquad;

  /// No description provided for @briefingSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save squad changes — tap a launch action to retry.'**
  String get briefingSaveFailed;

  /// No description provided for @briefingStartMission.
  ///
  /// In en, this message translates to:
  /// **'Start Mission'**
  String get briefingStartMission;

  /// No description provided for @briefingDeployKicker.
  ///
  /// In en, this message translates to:
  /// **'DEPLOY'**
  String get briefingDeployKicker;

  /// No description provided for @briefingReplayMission.
  ///
  /// In en, this message translates to:
  /// **'Replay Mission'**
  String get briefingReplayMission;

  /// No description provided for @briefingReplayKicker.
  ///
  /// In en, this message translates to:
  /// **'REPLAY'**
  String get briefingReplayKicker;

  /// No description provided for @briefingEndlessAction.
  ///
  /// In en, this message translates to:
  /// **'Endless'**
  String get briefingEndlessAction;

  /// No description provided for @briefingDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get briefingDismiss;

  /// No description provided for @briefingHostiles.
  ///
  /// In en, this message translates to:
  /// **'HOSTILES'**
  String get briefingHostiles;

  /// No description provided for @briefingThreatProfile.
  ///
  /// In en, this message translates to:
  /// **'THREAT PROFILE'**
  String get briefingThreatProfile;

  /// No description provided for @briefingModifier.
  ///
  /// In en, this message translates to:
  /// **'MODIFIER'**
  String get briefingModifier;

  /// No description provided for @briefingScripReward.
  ///
  /// In en, this message translates to:
  /// **'SCRIP REWARD'**
  String get briefingScripReward;

  /// No description provided for @briefingScripFirstClear.
  ///
  /// In en, this message translates to:
  /// **'FIRST CLEAR'**
  String get briefingScripFirstClear;

  /// No description provided for @briefingScripReplayClear.
  ///
  /// In en, this message translates to:
  /// **'REPLAY CLEAR'**
  String get briefingScripReplayClear;

  /// No description provided for @briefingScripGoldMedal.
  ///
  /// In en, this message translates to:
  /// **'GOLD MEDAL'**
  String get briefingScripGoldMedal;

  /// No description provided for @briefingScripClaimed.
  ///
  /// In en, this message translates to:
  /// **'CLAIMED'**
  String get briefingScripClaimed;

  /// No description provided for @briefingScripNote.
  ///
  /// In en, this message translates to:
  /// **'The run’s medal lifts the variable award — Silver +{silver}%, Gold +{gold}%.'**
  String briefingScripNote(int silver, int gold);

  /// No description provided for @briefingScripNoteClaimed.
  ///
  /// In en, this message translates to:
  /// **'Mission replays only — Endless runs pay no Scrip. The run’s medal lifts the variable award — Silver +{silver}%, Gold +{gold}%.'**
  String briefingScripNoteClaimed(int silver, int gold);

  /// No description provided for @briefingScripFlareGuarantee.
  ///
  /// In en, this message translates to:
  /// **'First clear pays for at least {count} Signal Flares.'**
  String briefingScripFlareGuarantee(int count);

  /// No description provided for @briefingYourSquad.
  ///
  /// In en, this message translates to:
  /// **'YOUR SQUAD'**
  String get briefingYourSquad;

  /// No description provided for @briefingSquadEdit.
  ///
  /// In en, this message translates to:
  /// **'EDIT'**
  String get briefingSquadEdit;

  /// No description provided for @briefingSquadDone.
  ///
  /// In en, this message translates to:
  /// **'DONE'**
  String get briefingSquadDone;

  /// No description provided for @briefingSquadFull.
  ///
  /// In en, this message translates to:
  /// **'Squad is full — remove a member first.'**
  String get briefingSquadFull;

  /// No description provided for @briefingSquadEmpty.
  ///
  /// In en, this message translates to:
  /// **'Select at least one squad member to deploy.'**
  String get briefingSquadEmpty;

  /// No description provided for @briefingSquadTokenSemantics.
  ///
  /// In en, this message translates to:
  /// **'Squad member {position}: {name}, level {level}. Activate to remove.'**
  String briefingSquadTokenSemantics(int position, String name, int level);

  /// No description provided for @briefingSquadPickSemantics.
  ///
  /// In en, this message translates to:
  /// **'{name}, level {level}'**
  String briefingSquadPickSemantics(String name, int level);

  /// No description provided for @briefingSquadPickInSquadSemantics.
  ///
  /// In en, this message translates to:
  /// **'{name}, level {level}, in squad'**
  String briefingSquadPickInSquadSemantics(String name, int level);

  /// No description provided for @commonBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get commonBack;

  /// No description provided for @campRecruitedChipSemantics.
  ///
  /// In en, this message translates to:
  /// **'{count} of {total} characters recruited'**
  String campRecruitedChipSemantics(int count, int total);

  /// No description provided for @campRecruitedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} / {total} recruited'**
  String campRecruitedCount(int count, int total);

  /// No description provided for @campSquadCount.
  ///
  /// In en, this message translates to:
  /// **'Squad {count}/{max}'**
  String campSquadCount(int count, int max);

  /// No description provided for @campSquadFilterLabel.
  ///
  /// In en, this message translates to:
  /// **'Show only squad members'**
  String get campSquadFilterLabel;

  /// No description provided for @campNotRecruited.
  ///
  /// In en, this message translates to:
  /// **'NOT RECRUITED'**
  String get campNotRecruited;

  /// No description provided for @campLockedBody.
  ///
  /// In en, this message translates to:
  /// **'Use a signal flare to recruit more characters.'**
  String get campLockedBody;

  /// No description provided for @campCardSemantics.
  ///
  /// In en, this message translates to:
  /// **'{name}, rank {rank}, level {level}'**
  String campCardSemantics(String name, String rank, int level);

  /// No description provided for @campCardSquadSemantics.
  ///
  /// In en, this message translates to:
  /// **'{name}, rank {rank}, level {level}, squad member'**
  String campCardSquadSemantics(String name, String rank, int level);

  /// No description provided for @campCardLockedSemantics.
  ///
  /// In en, this message translates to:
  /// **'Locked character, rank {rank}, not recruited'**
  String campCardLockedSemantics(String rank);

  /// No description provided for @campProfileButton.
  ///
  /// In en, this message translates to:
  /// **'Character profile'**
  String get campProfileButton;

  /// No description provided for @campMaxLevelReached.
  ///
  /// In en, this message translates to:
  /// **'MAX LEVEL REACHED'**
  String get campMaxLevelReached;

  /// {price} is a thousands-grouped number.
  ///
  /// In en, this message translates to:
  /// **'NEEDS {price} SCRIP'**
  String commonNeedsScrip(String price);

  /// No description provided for @commonSaving.
  ///
  /// In en, this message translates to:
  /// **'SAVING…'**
  String get commonSaving;

  /// No description provided for @campLevelUp.
  ///
  /// In en, this message translates to:
  /// **'LEVEL UP'**
  String get campLevelUp;

  /// {cost} is a thousands-grouped Scrip price.
  ///
  /// In en, this message translates to:
  /// **'LEVEL UP · {cost}'**
  String campLevelUpCost(String cost);

  /// Screen-reader label of the level gain row.
  ///
  /// In en, this message translates to:
  /// **'Level {level} to {next}, {stat} {current} to {nextValue}'**
  String campLevelGainSemantics(
    String level,
    String next,
    String stat,
    String current,
    String nextValue,
  );

  /// No description provided for @flareBannerCopy.
  ///
  /// In en, this message translates to:
  /// **'Fire a flare over the snow. Whoever sees it walks in to join the camp.'**
  String get flareBannerCopy;

  /// No description provided for @flareDuplicateNote.
  ///
  /// In en, this message translates to:
  /// **'Already in camp? Their spare dog tag is traded for Scrip automatically.'**
  String get flareDuplicateNote;

  /// {rates} lists each rank with its drop rate, such as S 0.1%, joined with the list separator.
  ///
  /// In en, this message translates to:
  /// **'Drop rates: {rates}'**
  String flareRatesSemantics(String rates);

  /// {min} and {max} are thousands-grouped numbers, the bounds of GameBalance.flareDuplicateScripRefund.
  ///
  /// In en, this message translates to:
  /// **'Duplicates refund {min}–{max} Scrip by rank'**
  String flareRefundRange(String min, String max);

  /// No description provided for @flareWhoAnswers.
  ///
  /// In en, this message translates to:
  /// **'WHO ANSWERS'**
  String get flareWhoAnswers;

  /// {cost} is a thousands-grouped Scrip price.
  ///
  /// In en, this message translates to:
  /// **'FIRE FLARE · {cost}'**
  String flareFireOne(String cost);

  /// Name of the single-flare pack, without its price.
  ///
  /// In en, this message translates to:
  /// **'FIRE FLARE'**
  String get flareFireOneName;

  /// Button for a multi-flare pack; {cost} is a thousands-grouped Scrip price.
  ///
  /// In en, this message translates to:
  /// **'FIRE {count} · {cost}'**
  String flareFirePack(int count, String cost);

  /// Name of the ten-flare pack, without its price.
  ///
  /// In en, this message translates to:
  /// **'FIRE 10'**
  String get flareFirePackName;

  /// Spoken label for a pack button: {name} is a pack name and {reason} its state, such as NEEDS 1,000 SCRIP.
  ///
  /// In en, this message translates to:
  /// **'{name}, {reason}'**
  String flarePackStateSemantics(String name, String reason);

  /// Gold pill on the Fire 10 button: the profile's first committed ten-pull includes at least one new recruit while any remain unowned.
  ///
  /// In en, this message translates to:
  /// **'1 NEW GUARANTEED'**
  String get flareGuaranteeBadge;

  /// Line under the packs while the profile's first committed ten-pull includes at least one new recruit.
  ///
  /// In en, this message translates to:
  /// **'1 new recruit guaranteed with Fire 10'**
  String get flareGuaranteeLine;

  /// No description provided for @flareBeaconSemantics.
  ///
  /// In en, this message translates to:
  /// **'Signal flare climbing into the night sky'**
  String get flareBeaconSemantics;

  /// No description provided for @flareFiredCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{{count} FLARE FIRED} other{{count} FLARES FIRED}}'**
  String flareFiredCount(int count);

  /// No description provided for @flareNewRecruitsTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No new recruits} one{New recruit} other{{count} new recruits}}'**
  String flareNewRecruitsTitle(int count);

  /// No description provided for @flareFireAgain.
  ///
  /// In en, this message translates to:
  /// **'FIRE AGAIN'**
  String get flareFireAgain;

  /// No description provided for @flareToRoster.
  ///
  /// In en, this message translates to:
  /// **'TO ROSTER'**
  String get flareToRoster;

  /// No description provided for @flareDogTagsTraded.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{{count} SPARE DOG TAG TRADED} other{{count} SPARE DOG TAGS TRADED}}'**
  String flareDogTagsTraded(int count);

  /// {amount} is a thousands-grouped number.
  ///
  /// In en, this message translates to:
  /// **'+{amount} Scrip'**
  String flareRefundTotal(String amount);

  /// No description provided for @flareBalance.
  ///
  /// In en, this message translates to:
  /// **'BALANCE'**
  String get flareBalance;

  /// No description provided for @flareDrawNewSemantics.
  ///
  /// In en, this message translates to:
  /// **'{name}, rank {rank}, new recruit'**
  String flareDrawNewSemantics(String name, String rank);

  /// {refund} is a thousands-grouped number.
  ///
  /// In en, this message translates to:
  /// **'{name}, rank {rank}, duplicate, +{refund} Scrip refund'**
  String flareDrawDuplicateSemantics(String name, String rank, String refund);

  /// No description provided for @flareDrawNew.
  ///
  /// In en, this message translates to:
  /// **'NEW'**
  String get flareDrawNew;

  /// {amount} is a thousands-grouped number.
  ///
  /// In en, this message translates to:
  /// **'+{amount} SCRIP'**
  String flareDrawRefund(String amount);

  /// No description provided for @flareNewRecruit.
  ///
  /// In en, this message translates to:
  /// **'NEW RECRUIT'**
  String get flareNewRecruit;

  /// No description provided for @flareMarqueeSemantics.
  ///
  /// In en, this message translates to:
  /// **'{name}, rank {rank}, could answer the flare'**
  String flareMarqueeSemantics(String name, String rank);

  /// No description provided for @commonClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get commonClear;

  /// No description provided for @codexTabCharacters.
  ///
  /// In en, this message translates to:
  /// **'Characters'**
  String get codexTabCharacters;

  /// No description provided for @codexTabEnemies.
  ///
  /// In en, this message translates to:
  /// **'Enemies'**
  String get codexTabEnemies;

  /// No description provided for @codexTabEffects.
  ///
  /// In en, this message translates to:
  /// **'Effects'**
  String get codexTabEffects;

  /// No description provided for @codexTabStages.
  ///
  /// In en, this message translates to:
  /// **'Stages'**
  String get codexTabStages;

  /// No description provided for @codexSearchCharacters.
  ///
  /// In en, this message translates to:
  /// **'Search characters'**
  String get codexSearchCharacters;

  /// No description provided for @codexSearchEnemies.
  ///
  /// In en, this message translates to:
  /// **'Search enemies'**
  String get codexSearchEnemies;

  /// No description provided for @codexSearchEffects.
  ///
  /// In en, this message translates to:
  /// **'Search effects'**
  String get codexSearchEffects;

  /// No description provided for @codexSearchStages.
  ///
  /// In en, this message translates to:
  /// **'Search stages'**
  String get codexSearchStages;

  /// {section} is the tab name, such as Characters.
  ///
  /// In en, this message translates to:
  /// **'No matches in {section}'**
  String codexNoMatches(String section);

  /// {members} lists the members, joined with the list separator.
  ///
  /// In en, this message translates to:
  /// **'Used by: {members}'**
  String codexUsedBy(String members);

  /// A member with the signature skill that uses this effect.
  ///
  /// In en, this message translates to:
  /// **'{name} ({signature})'**
  String codexUsedByMember(String name, String signature);

  /// A gold amount with its short unit.
  ///
  /// In en, this message translates to:
  /// **'{amount}g'**
  String codexGold(int amount);

  /// No description provided for @codexMultiplier.
  ///
  /// In en, this message translates to:
  /// **'x{value}'**
  String codexMultiplier(String value);

  /// An effect strength that lasts a while, such as 45% for 2s.
  ///
  /// In en, this message translates to:
  /// **'{amount} for {duration}'**
  String codexForDuration(String amount, String duration);

  /// No description provided for @codexStatSplashRadius.
  ///
  /// In en, this message translates to:
  /// **'Splash radius'**
  String get codexStatSplashRadius;

  /// No description provided for @codexStatArmorShred.
  ///
  /// In en, this message translates to:
  /// **'Armor shred'**
  String get codexStatArmorShred;

  /// No description provided for @codexStatVsShield.
  ///
  /// In en, this message translates to:
  /// **'vs Shield'**
  String get codexStatVsShield;

  /// No description provided for @codexStatVsScrapPlated.
  ///
  /// In en, this message translates to:
  /// **'vs Scrap-plated'**
  String get codexStatVsScrapPlated;

  /// No description provided for @codexStatVsSlowed.
  ///
  /// In en, this message translates to:
  /// **'vs Slowed'**
  String get codexStatVsSlowed;

  /// No description provided for @codexStatPrismSplit.
  ///
  /// In en, this message translates to:
  /// **'Prism split'**
  String get codexStatPrismSplit;

  /// No description provided for @codexStatClusterBurst.
  ///
  /// In en, this message translates to:
  /// **'Cluster burst'**
  String get codexStatClusterBurst;

  /// No description provided for @codexStatHealth.
  ///
  /// In en, this message translates to:
  /// **'Health'**
  String get codexStatHealth;

  /// No description provided for @codexStatSpeed.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get codexStatSpeed;

  /// No description provided for @codexStatBaseDamage.
  ///
  /// In en, this message translates to:
  /// **'Base damage'**
  String get codexStatBaseDamage;

  /// No description provided for @codexStatReward.
  ///
  /// In en, this message translates to:
  /// **'Reward'**
  String get codexStatReward;

  /// No description provided for @codexStatShield.
  ///
  /// In en, this message translates to:
  /// **'Shield'**
  String get codexStatShield;

  /// No description provided for @codexStatArmor.
  ///
  /// In en, this message translates to:
  /// **'Armor'**
  String get codexStatArmor;

  /// No description provided for @codexStatRegen.
  ///
  /// In en, this message translates to:
  /// **'Regen'**
  String get codexStatRegen;

  /// No description provided for @codexChainValue.
  ///
  /// In en, this message translates to:
  /// **'{count} (range {range})'**
  String codexChainValue(int count, String range);

  /// Gravity field radius, duration and damage tick in seconds.
  ///
  /// In en, this message translates to:
  /// **'r {radius}, {duration}s, tick {tick}s'**
  String codexFieldValue(String radius, String duration, String tick);

  /// No description provided for @codexDronesValue.
  ///
  /// In en, this message translates to:
  /// **'{count} (cap {cap}), {damage} dmg / {interval}s, {life}s life'**
  String codexDronesValue(
    int count,
    int cap,
    String damage,
    String interval,
    String life,
  );

  /// No description provided for @codexPrismSplitValue.
  ///
  /// In en, this message translates to:
  /// **'{percent} dmg'**
  String codexPrismSplitValue(String percent);

  /// Stage name with its short map label.
  ///
  /// In en, this message translates to:
  /// **'{name} ({label})'**
  String codexStageTitle(String name, String label);

  /// No description provided for @codexStageMain.
  ///
  /// In en, this message translates to:
  /// **'Main • {count} waves'**
  String codexStageMain(int count);

  /// No description provided for @codexStageSide.
  ///
  /// In en, this message translates to:
  /// **'Side • {count} waves'**
  String codexStageSide(int count);

  /// No description provided for @codexStatusUnlocked.
  ///
  /// In en, this message translates to:
  /// **'Unlocked'**
  String get codexStatusUnlocked;

  /// No description provided for @codexStatFireInterval.
  ///
  /// In en, this message translates to:
  /// **'Fire interval'**
  String get codexStatFireInterval;

  /// Gallery tile announced to screen readers.
  ///
  /// In en, this message translates to:
  /// **'{name}, rank {rank}'**
  String codexTileSemantics(String name, String rank);

  /// The level chip on the Codex detail header.
  ///
  /// In en, this message translates to:
  /// **'Level {level} values'**
  String codexLevelSemantics(int level);

  /// No description provided for @codexProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get codexProfile;

  /// No description provided for @codexViewPortrait.
  ///
  /// In en, this message translates to:
  /// **'View portrait'**
  String get codexViewPortrait;

  /// Battle-gold cost of deploying a member.
  ///
  /// In en, this message translates to:
  /// **'Deploy'**
  String get codexCostDeploy;

  /// Battle-gold cost of upgrading a member to this tier.
  ///
  /// In en, this message translates to:
  /// **'Tier {tier}'**
  String codexCostTier(int tier);

  /// One cost cell announced to screen readers.
  ///
  /// In en, this message translates to:
  /// **'{label}: {amount} gold'**
  String codexCostSemantics(String label, int amount);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ja', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when language+script codes are specified.
  switch (locale.languageCode) {
    case 'zh':
      {
        switch (locale.scriptCode) {
          case 'Hant':
            return AppLocalizationsZhHant();
        }
        break;
      }
  }

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ja':
      return AppLocalizationsJa();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

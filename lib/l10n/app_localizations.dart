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
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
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

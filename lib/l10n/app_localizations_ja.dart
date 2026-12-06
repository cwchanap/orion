// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get settingsTitle => '設定';

  @override
  String get settingsLanguage => '言語';

  @override
  String get settingsSoundEffects => '効果音';

  @override
  String get settingsMusic => '音楽';

  @override
  String get settingsHaptics => '振動';

  @override
  String get settingsReducedMotion => '動きを減らす';

  @override
  String get settingsReducedMotionFollowsOn => '端末の設定に従う • オン';

  @override
  String get settingsReducedMotionFollowsOff => '端末の設定に従う • オフ';

  @override
  String get settingsReducedMotionSemanticsOn => '動きを減らす：オン';

  @override
  String get settingsReducedMotionSemanticsOff => '動きを減らす：オフ';

  @override
  String get settingsReplayTutorial => 'チュートリアルをもう一度';

  @override
  String get settingsReplayTutorialConfirmed =>
      '次に残り火の道へ出撃するとき、チュートリアルがもう一度始まります。';

  @override
  String get settingsResetCampaign => 'キャンペーンをリセット';

  @override
  String get settingsDone => '完了';

  @override
  String get resetCampaignWarning =>
      'リセットすると保存データがすべて消えます：仲間、仲間のレベル、編成、ルートの成績（メダルと設計図）、エンドレスの記録、スクリップ。元に戻せません。';
}

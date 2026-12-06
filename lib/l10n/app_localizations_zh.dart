// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get settingsTitle => '設定';

  @override
  String get settingsLanguage => '語言';

  @override
  String get settingsSoundEffects => '音效';

  @override
  String get settingsMusic => '音樂';

  @override
  String get settingsHaptics => '震動';

  @override
  String get settingsReducedMotion => '減少動態效果';

  @override
  String get settingsReducedMotionFollowsOn => '跟隨系統 • 開啟';

  @override
  String get settingsReducedMotionFollowsOff => '跟隨系統 • 關閉';

  @override
  String get settingsReducedMotionSemanticsOn => '減少動態效果：開啟';

  @override
  String get settingsReducedMotionSemanticsOff => '減少動態效果：關閉';

  @override
  String get settingsReplayTutorial => '重玩教學';

  @override
  String get settingsReplayTutorialConfirmed => '下次挑戰餘燼之路時，教學將會重新播放。';

  @override
  String get settingsResetCampaign => '重置戰役';

  @override
  String get settingsDone => '完成';

  @override
  String get resetCampaignWarning =>
      '重置會清除全部存檔：已招募的成員、成員等級、小隊、路線成績（獎章與藍圖）、無盡模式紀錄和營券。此操作無法復原。';
}

/// The translations for Chinese, using the Han script (`zh_Hant`).
class AppLocalizationsZhHant extends AppLocalizationsZh {
  AppLocalizationsZhHant() : super('zh_Hant');
}

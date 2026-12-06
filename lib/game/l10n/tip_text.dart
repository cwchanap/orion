import '../onboarding/contextual_tips.dart';
import '../onboarding/first_mission_guide.dart';
import 'l10n.dart';

extension ContextualTipText on ContextualTip {
  /// The tip's bubble copy.
  String copy(AppLocalizations l10n) => switch (this) {
    ContextualTip.bossWave => l10n.tipBossWave,
    ContextualTip.signature => l10n.tipSignature,
    ContextualTip.targeting => l10n.tipTargeting,
    ContextualTip.stageModifier => l10n.tipStageModifier,
  };
}

extension FirstMissionGuideStepText on FirstMissionGuideStep {
  /// The callout copy for this tutorial step.
  String copy(AppLocalizations l10n) => switch (this) {
    FirstMissionGuideStep.buildCell => l10n.guideBuildCell,
    FirstMissionGuideStep.towerCard => l10n.guideTowerCard,
    FirstMissionGuideStep.startWave => l10n.guideStartWave,
    FirstMissionGuideStep.upgrade => l10n.guideUpgrade,
    FirstMissionGuideStep.salvageModule => l10n.guideSalvageModule,
    FirstMissionGuideStep.scanner => l10n.guideScanner,
  };
}

import '../onboarding/contextual_tips.dart';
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

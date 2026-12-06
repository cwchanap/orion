import '../campaign/campaign_progress.dart';
import '../l10n/l10n.dart';
import '../l10n/stage_text.dart';
import '../models/game_models.dart';

enum MissionSaveState { saving, saved, failed }

enum MissionResultComparison {
  firstClear,
  medalImproved,
  baseHealthImproved,
  retained,
}

final class MissionRewardFact {
  const MissionRewardFact({required this.title, required this.detail});

  final String title;
  final String detail;
}

final class MissionReportContent {
  MissionReportContent({
    required this.snapshot,
    required this.stageId,
    required this.stageName,
    required this.didWin,
    required this.outcomeText,
    this.result,
    this.comparison,
    this.comparisonText,
    required List<RunModuleId> moduleIds,
    this.emptyModulesText,
    this.saveState,
    this.saveText,
    this.saveIsNotice = false,
    required List<MissionRewardFact> rewards,
    required this.nextOpportunityText,
  }) : moduleIds = List.unmodifiable(moduleIds),
       rewards = List.unmodifiable(rewards);

  final GameSnapshot snapshot;
  final String stageId;
  final String stageName;
  final bool didWin;
  final String outcomeText;
  final StageResult? result;
  final MissionResultComparison? comparison;
  final String? comparisonText;
  final List<RunModuleId> moduleIds;
  final String? emptyModulesText;
  final MissionSaveState? saveState;
  final String? saveText;

  /// Whether [saveText] only informs (nothing was there to save) instead of
  /// reporting a save result, so the panel draws an info icon, not a check.
  final bool saveIsNotice;
  final List<MissionRewardFact> rewards;
  final String nextOpportunityText;
}

MissionResultComparison compareMissionResult(
  StageResult result,
  StageResult? prior,
) {
  if (prior == null) {
    return MissionResultComparison.firstClear;
  }
  if (!result.isBetterThan(prior)) {
    return MissionResultComparison.retained;
  }
  if (result.medal.rank > prior.medal.rank) {
    return MissionResultComparison.medalImproved;
  }
  return MissionResultComparison.baseHealthImproved;
}

MissionReportContent projectVictoryReport({
  required AppLocalizations l10n,
  required GameSnapshot snapshot,
  required StageResult result,
  required StageResult? priorSavedResult,
  required MissionSaveState saveState,
  List<MissionRewardFact> rewards = const [],
}) {
  final comparison = compareMissionResult(result, priorSavedResult);
  final comparisonText = switch (comparison) {
    MissionResultComparison.firstClear => l10n.reportFirstClear,
    MissionResultComparison.medalImproved => l10n.reportMedalImproved(
      priorSavedResult!.medal.label(l10n),
      result.medal.label(l10n),
    ),
    MissionResultComparison.baseHealthImproved => l10n.reportHearthImproved(
      priorSavedResult!.bestBaseHealth,
      result.bestBaseHealth,
    ),
    MissionResultComparison.retained => l10n.reportBestRetained(
      priorSavedResult!.medal.label(l10n),
      priorSavedResult.bestBaseHealth,
    ),
  };

  return MissionReportContent(
    snapshot: snapshot,
    stageId: snapshot.stageId,
    stageName: snapshot.stageName(l10n),
    didWin: true,
    outcomeText: l10n.reportVictoryOutcome(
      result.medal.label(l10n),
      result.bestBaseHealth,
      snapshot.startingBaseHealth,
    ),
    result: result,
    comparison: comparison,
    comparisonText: comparisonText,
    moduleIds: snapshot.acquiredRunModules,
    emptyModulesText: snapshot.acquiredRunModules.isEmpty
        ? l10n.reportNoModules
        : null,
    saveState: saveState,
    saveText: switch (saveState) {
      MissionSaveState.saving => l10n.reportSaving,
      MissionSaveState.saved =>
        comparison == MissionResultComparison.retained
            // HPA-923: a retained best still credited this run's Scrip
            // award — the copy must not imply nothing was earned.
            ? l10n.reportSavedRetained
            : l10n.reportSaved,
      MissionSaveState.failed => l10n.reportSaveFailed,
    },
    rewards: rewards,
    nextOpportunityText: _nextOpportunityText(l10n, saveState),
  );
}

String _nextOpportunityText(
  AppLocalizations l10n,
  MissionSaveState saveState,
) => switch (saveState) {
  MissionSaveState.saving => l10n.reportNextSaving,
  MissionSaveState.saved => l10n.reportNextSaved,
  MissionSaveState.failed => l10n.reportNextFailed,
};

MissionReportContent projectEndlessReport({
  required AppLocalizations l10n,
  required GameSnapshot snapshot,
  required int? priorBest,
  required int? savedBest,
  required MissionSaveState saveState,
}) {
  final wavesCleared = snapshot.wavesCleared;
  final improved = wavesCleared > (priorBest ?? 0);
  return MissionReportContent(
    snapshot: snapshot,
    stageId: snapshot.stageId,
    stageName: snapshot.stageName(l10n),
    didWin: false,
    outcomeText: l10n.reportEndlessSurvived(wavesCleared),
    comparisonText: priorBest == null
        ? improved
              ? l10n.reportNewBest
              : l10n.reportNoEndlessBest
        : improved
        ? l10n.reportNewBestPrevious(priorBest)
        : l10n.reportBest(priorBest),
    moduleIds: snapshot.acquiredRunModules,
    emptyModulesText: snapshot.acquiredRunModules.isEmpty
        ? l10n.reportNoModules
        : null,
    saveState: saveState,
    saveText: switch (saveState) {
      MissionSaveState.saving => l10n.reportSaving,
      MissionSaveState.saved =>
        improved
            ? l10n.reportSaved
            : priorBest == null
            ? l10n.reportNoResultToSave
            : l10n.reportBestAlreadySaved,
      MissionSaveState.failed =>
        savedBest == null
            ? l10n.reportSaveFailed
            : l10n.reportSaveFailedBestKept(savedBest),
    },
    saveIsNotice:
        saveState == MissionSaveState.saved && !improved && priorBest == null,
    rewards: const [],
    nextOpportunityText: _nextOpportunityText(l10n, saveState),
  );
}

MissionReportContent projectLossReport({
  required AppLocalizations l10n,
  required GameSnapshot snapshot,
}) {
  return MissionReportContent(
    snapshot: snapshot,
    stageId: snapshot.stageId,
    stageName: snapshot.stageName(l10n),
    didWin: false,
    outcomeText: l10n.reportLossOutcome(
      snapshot.waveNumber,
      snapshot.missionWaveTotal ?? snapshot.waveNumber,
    ),
    moduleIds: snapshot.acquiredRunModules,
    emptyModulesText: snapshot.acquiredRunModules.isEmpty
        ? l10n.reportNoModules
        : null,
    rewards: const [],
    nextOpportunityText: l10n.reportNextLoss,
  );
}

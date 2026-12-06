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
    MissionResultComparison.firstClear => 'New first-clear result',
    MissionResultComparison.medalImproved =>
      'Medal improved: ${priorSavedResult!.medal.label(l10n)} → ${result.medal.label(l10n)}',
    MissionResultComparison.baseHealthImproved =>
      'Hearth health improved: ${priorSavedResult!.bestBaseHealth} → ${result.bestBaseHealth}',
    MissionResultComparison.retained =>
      'Saved best retained: ${priorSavedResult!.medal.label(l10n)} • ${priorSavedResult.bestBaseHealth} hearth health',
  };

  return MissionReportContent(
    snapshot: snapshot,
    stageId: snapshot.stageId,
    stageName: snapshot.stageName(l10n),
    didWin: true,
    outcomeText:
        '${result.medal.label(l10n)} medal • Hearth ${result.bestBaseHealth}/${snapshot.startingBaseHealth}',
    result: result,
    comparison: comparison,
    comparisonText: comparisonText,
    moduleIds: snapshot.acquiredRunModules,
    emptyModulesText: snapshot.acquiredRunModules.isEmpty
        ? 'No Field Modules acquired'
        : null,
    saveState: saveState,
    saveText: switch (saveState) {
      MissionSaveState.saving => 'Saving result…',
      MissionSaveState.saved =>
        comparison == MissionResultComparison.retained
            // HPA-923: a retained best still credited this run's Scrip
            // award — the copy must not imply nothing was earned.
            ? 'Result saved. Best medal unchanged.'
            : 'Saved.',
      MissionSaveState.failed => 'Save failed — progress unchanged.',
    },
    rewards: rewards,
    nextOpportunityText: switch (saveState) {
      MissionSaveState.saving =>
        'Saving must finish before you replay or leave.',
      MissionSaveState.saved =>
        'Replay for a better result or continue on the Patrol Map.',
      MissionSaveState.failed =>
        'Retry saving, or return without keeping this result.',
    },
  );
}

MissionReportContent projectEndlessReport({
  required AppLocalizations l10n,
  required GameSnapshot snapshot,
  required int? priorBest,
  required int? savedBest,
  required MissionSaveState saveState,
}) {
  final wavesCleared = snapshot.wavesCleared;
  final improved = wavesCleared > (priorBest ?? 0);
  final outcomeWaveUnit = wavesCleared == 1 ? 'wave' : 'waves';
  return MissionReportContent(
    snapshot: snapshot,
    stageId: snapshot.stageId,
    stageName: snapshot.stageName(l10n),
    didWin: false,
    outcomeText: 'Survived $wavesCleared $outcomeWaveUnit',
    comparisonText: priorBest == null
        ? improved
              ? 'New best!'
              : 'No endless best yet'
        : improved
        ? 'New best! Previous: $priorBest ${priorBest == 1 ? 'wave' : 'waves'}'
        : 'Best: $priorBest ${priorBest == 1 ? 'wave' : 'waves'}',
    moduleIds: snapshot.acquiredRunModules,
    emptyModulesText: snapshot.acquiredRunModules.isEmpty
        ? 'No Field Modules acquired'
        : null,
    saveState: saveState,
    saveText: switch (saveState) {
      MissionSaveState.saving => 'Saving result…',
      MissionSaveState.saved =>
        improved
            ? 'Saved.'
            : priorBest == null
            ? 'No result to save.'
            : 'Best result already saved.',
      MissionSaveState.failed =>
        savedBest == null
            ? 'Save failed — progress unchanged.'
            : 'Save failed — best $savedBest ${savedBest == 1 ? 'wave' : 'waves'} kept.',
    },
    rewards: const [],
    nextOpportunityText: switch (saveState) {
      MissionSaveState.saving =>
        'Saving must finish before you replay or leave.',
      MissionSaveState.saved =>
        'Replay for a better result or continue on the Patrol Map.',
      MissionSaveState.failed =>
        'Retry saving, or return without keeping this result.',
    },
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
    outcomeText:
        'Reached Wave ${snapshot.waveNumber}/${snapshot.missionWaveTotal}',
    moduleIds: snapshot.acquiredRunModules,
    emptyModulesText: snapshot.acquiredRunModules.isEmpty
        ? 'No Field Modules acquired'
        : null,
    rewards: const [],
    nextOpportunityText: 'Adjust your build and retry when ready.',
  );
}

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../l10n/module_text.dart';
import '../models/game_models.dart';
import 'orion_surface.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';

class RunModuleDraftPanel extends StatelessWidget {
  const RunModuleDraftPanel({
    super.key,
    required this.offer,
    required this.onSelected,
    this.beneficiaries = const {},
    this.guideAnchorKey,
  });

  final RunModuleOffer offer;
  final ValueChanged<RunModuleId> onSelected;

  /// Placed towers each offered module would affect right now.
  final Map<RunModuleId, int> beneficiaries;

  /// Optional first-mission guide anchor wrapped around the draft frame;
  /// anchor keys wrap — `run-module-draft-frame` stays put.
  final Key? guideAnchorKey;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final frame = OrionSurface(
      key: const ValueKey('run-module-draft-frame'),
      role: OrionSurfaceRole.sheet,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OrionTitle(
            context.l10n.moduleDraftTitle(offer.draftNumber, offer.draftTotal),
            textAlign: TextAlign.center,
            color: uiTheme.textPrimary,
          ),
          const SizedBox(height: 12),
          for (final id in offer.moduleIds) ...[
            _RunModuleCard(
              definition: runModuleDefinition(id),
              beneficiaryCount: beneficiaries[id] ?? 0,
              onPressed: () => onSelected(id),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
    return Material(
      color: uiTheme.voidBlack.withValues(alpha: 0.92),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          // First-mission guide anchor wraps the frame; the ValueKey stays
          // the regression handle (anchors wrap, never replace).
          child: guideAnchorKey == null
              ? frame
              : KeyedSubtree(key: guideAnchorKey, child: frame),
        ),
      ),
    );
  }
}

/// One line of current-run context for a draft card. Economy modules return
/// null because their effect text already states the payoff directly.
String? _beneficiaryContext(
  AppLocalizations l10n,
  RunModuleDefinition definition,
  int count,
) {
  if (!definition.affectsTowerStats) return null;
  if (definition.tower == null) {
    return count == 0
        ? l10n.moduleDraftAffectsAll
        : l10n.moduleDraftAffectsDeployed(count);
  }
  final type = definition.affinityLabel(l10n);
  return count == 0
      ? l10n.moduleDraftBenefitsLater(type)
      : l10n.moduleDraftAffectsDeployedType(count, type);
}

class _RunModuleCard extends StatelessWidget {
  const _RunModuleCard({
    required this.definition,
    required this.beneficiaryCount,
    required this.onPressed,
  });

  final RunModuleDefinition definition;
  final int beneficiaryCount;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;
    final runContext = _beneficiaryContext(l10n, definition, beneficiaryCount);
    return Semantics(
      button: true,
      enabled: true,
      label: runContext == null
          ? l10n.moduleDraftCardSemantics(
              definition.title(l10n),
              definition.effectText(l10n),
              definition.affinityLabel(l10n),
            )
          : l10n.moduleDraftCardContextSemantics(
              definition.title(l10n),
              definition.effectText(l10n),
              definition.affinityLabel(l10n),
              runContext,
            ),
      onTap: onPressed,
      excludeSemantics: true,
      child: OrionSurface(
        role: OrionSurfaceRole.card,
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onPressed,
              splashColor: uiTheme.systemCyan.withValues(alpha: 0.18),
              highlightColor: uiTheme.systemCyan.withValues(alpha: 0.10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      definition.title(l10n),
                      style: OrionTypography.microLabel(
                        size: 11,
                        color: uiTheme.textMuted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      definition.effectText(l10n),
                      style: OrionTypography.prose(
                        context,
                        size: 10,
                        color: uiTheme.textMuted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      definition.affinityLabel(l10n),
                      style: OrionTypography.microLabel(
                        color: uiTheme.systemCyan,
                      ),
                    ),
                    if (runContext != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        runContext,
                        style: OrionTypography.prose(
                          context,
                          size: 10,
                          color: uiTheme.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AcquiredRunModuleStrip extends StatelessWidget {
  const AcquiredRunModuleStrip({super.key, required this.moduleIds});

  final List<RunModuleId> moduleIds;

  @override
  Widget build(BuildContext context) {
    if (moduleIds.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final id in moduleIds)
          _AcquiredModuleLabel(definition: runModuleDefinition(id)),
      ],
    );
  }
}

class _AcquiredModuleLabel extends StatelessWidget {
  const _AcquiredModuleLabel({required this.definition});

  final RunModuleDefinition definition;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;
    return OrionSurface(
      role: OrionSurfaceRole.card,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: Text(
        l10n.moduleAcquiredLabel(
          definition.title(l10n),
          definition.effectText(l10n),
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: OrionTypography.prose(
          context,
          size: 10,
          color: uiTheme.textMuted,
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../l10n/module_text.dart';
import '../models/game_models.dart';
import 'mission_collapsible.dart';
import 'orion_surface.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';

/// Mission-only acquired-module details: a compact "Field Modules n"
/// trigger that expands in place to the full title/effect/affinity rows.
/// Shares the mission collapse invariant (external collapse request, list-change reset,
/// in-tree toggle) through [MissionCollapsible] — never an overlay popup.
/// The Mission Report keeps using the read-only [AcquiredRunModuleStrip].
class AcquiredRunModuleControl extends StatelessWidget {
  const AcquiredRunModuleControl({
    super.key,
    required this.moduleIds,
    required this.collapseRequested,
    this.onExpandedChanged,
  });

  final List<RunModuleId> moduleIds;
  final bool collapseRequested;

  /// Reports in-place expansion changes so the composing band can yield
  /// width to the expanded details.
  final ValueChanged<bool>? onExpandedChanged;

  @override
  Widget build(BuildContext context) {
    if (moduleIds.isEmpty) return const SizedBox.shrink();
    return MissionCollapsible(
      collapseRequested: collapseRequested,
      resetToken: Object.hashAll(moduleIds),
      onExpandedChanged: onExpandedChanged,
      collapsedBuilder: _buildCollapsed,
      expandedBuilder: _buildExpanded,
    );
  }

  Widget _buildCollapsed(BuildContext context, VoidCallback toggle) {
    final uiTheme = OrionUiTheme.of(context);
    // Labels are muted-only under the system sheet; the active (tappable)
    // state reads via the system-cyan accent instead of the forbidden
    // near-white.
    final foreground = collapseRequested
        ? uiTheme.textMuted
        : uiTheme.systemCyan;
    return Semantics(
      key: const ValueKey('acquired-modules-collapsed'),
      container: true,
      button: true,
      enabled: !collapseRequested,
      label: context.l10n.acquiredModulesSemantics(moduleIds.length),
      onTap: collapseRequested ? null : toggle,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: collapseRequested ? null : toggle,
        child: OrionSurface(
          role: OrionSurfaceRole.floating,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          radius: 12,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            // widthFactor: a bare Center expands to the incoming maxWidth,
            // which stretched this chip across the whole band under the HUD.
            child: Center(
              widthFactor: 1,
              child: Text(
                context.l10n.acquiredModulesChip(moduleIds.length),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OrionTypography.microLabel(color: foreground),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExpanded(BuildContext context, VoidCallback toggle) {
    return Tooltip(
      message: context.l10n.acquiredModulesCollapse,
      excludeFromSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: toggle,
        child: Semantics(
          button: true,
          label: context.l10n.acquiredModulesCollapse,
          onTap: toggle,
          child: ConstrainedBox(
            key: const ValueKey('acquired-modules-expanded'),
            constraints: BoxConstraints(
              maxWidth: 212,
              maxHeight: (MediaQuery.sizeOf(context).height - 24).clamp(
                0,
                double.infinity,
              ),
            ),
            child: OrionSurface(
              role: OrionSurfaceRole.floating,
              padding: const EdgeInsets.all(8),
              radius: 12,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var index = 0; index < moduleIds.length; index++) ...[
                      _AcquiredModuleRow(
                        definition: runModuleDefinition(moduleIds[index]),
                      ),
                      if (index < moduleIds.length - 1)
                        const SizedBox(height: 8),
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

class _AcquiredModuleRow extends StatelessWidget {
  const _AcquiredModuleRow({required this.definition});

  final RunModuleDefinition definition;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          definition.title(context.l10n),
          style: OrionTypography.microLabel(size: 11, color: uiTheme.textMuted),
        ),
        const SizedBox(height: 2),
        Text(
          definition.effectText(context.l10n),
          style: OrionTypography.prose(
            context,
            size: 10,
            color: uiTheme.textMuted,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          definition.affinityLabel(context.l10n),
          style: OrionTypography.microLabel(color: uiTheme.systemCyan),
        ),
      ],
    );
  }
}

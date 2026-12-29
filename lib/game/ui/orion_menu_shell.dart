import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../util/format.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';

enum OrionMenuDestination { sectors, camp, flare, codex }

class OrionMenuShell extends StatelessWidget {
  const OrionMenuShell({
    super.key,
    required this.destination,
    required this.medalEarned,
    required this.medalTotal,
    required this.scrip,
    required this.onDestinationSelected,
    required this.onOpenSettings,
    required this.child,
    this.navigationEnabled = true,
    this.settingsEnabled = true,
    this.showTopBar = true,
    this.feedback,
  });

  final OrionMenuDestination destination;

  final int medalEarned;

  final int medalTotal;

  /// The committed Scrip wallet — every destination carries it in the top
  /// bar so the player's balance stays visible across Map/Camp/Flare/Codex.
  final int scrip;

  final ValueChanged<OrionMenuDestination> onDestinationSelected;

  final VoidCallback? onOpenSettings;

  final Widget child;

  final bool navigationEnabled;

  final bool settingsEnabled;

  /// False hides the top bar for a child that draws its own header while
  /// keeping the top safe-area inset reserved above it.
  final bool showTopBar;

  final String? feedback;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    // While the keyboard is open, or while a detail child with its own
    // header asks the shell to hide its bar, the shell sheds its top chrome
    // so the child and the navigation stay reachable in the shrunken area.
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final topBarVisible = showTopBar && !keyboardOpen;
    return Scaffold(
      backgroundColor: uiTheme.voidBlack,
      body: LayoutBuilder(
        builder: (context, constraints) {
          return Column(
            children: [
              if (topBarVisible)
                _TopBar(
                  destination: destination,
                  medalEarned: medalEarned,
                  medalTotal: medalTotal,
                  scrip: scrip,
                  onOpenSettings: settingsEnabled ? onOpenSettings : null,
                )
              else
                const SafeArea(
                  left: false,
                  right: false,
                  bottom: false,
                  child: SizedBox.shrink(),
                ),
              if (feedback != null) _FeedbackLine(message: feedback!),
              Expanded(
                // Clip at the slot edge: a child that overflows its bounds
                // (e.g. the Codex chrome under an open keyboard) must not
                // paint — or hit-test — over the tab bar below.
                child: ClipRect(
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    removeBottom: true,
                    child: child,
                  ),
                ),
              ),
              // The tab bar sits at the bottom of the body — which the
              // Scaffold shrinks above the keyboard — so it stays reachable
              // while typing. Its slot is capped and scrollable so a
              // degenerate viewport cannot overflow the column.
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: constraints.maxHeight),
                child: SingleChildScrollView(
                  child: _TabBar(
                    destination: destination,
                    onDestinationSelected: onDestinationSelected,
                    enabled: navigationEnabled,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.destination,
    required this.medalEarned,
    required this.medalTotal,
    required this.scrip,
    required this.onOpenSettings,
  });

  final OrionMenuDestination destination;
  final int medalEarned;
  final int medalTotal;
  final int scrip;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;
    final (kicker, title, titleSemantics) = switch (destination) {
      OrionMenuDestination.sectors => (
        l10n.menuKickerPatrolMap,
        l10n.menuTabMap,
        l10n.commonPatrolMap,
      ),
      OrionMenuDestination.camp => (l10n.menuKickerCamp, l10n.commonCamp, null),
      OrionMenuDestination.flare => (
        l10n.menuKickerFlare,
        l10n.commonSignalFlare,
        null,
      ),
      OrionMenuDestination.codex => (
        l10n.menuKickerCodex,
        l10n.commonCodex,
        null,
      ),
    };
    final accent = switch (destination) {
      OrionMenuDestination.camp => uiTheme.systemViolet,
      OrionMenuDestination.flare => uiTheme.warningOrange,
      _ => uiTheme.textMuted,
    };
    final textScaler = MediaQuery.textScalerOf(
      context,
    ).clamp(maxScaleFactor: 1.15);
    return SafeArea(
      bottom: false,
      child: Container(
        decoration: const BoxDecoration(
          gradient: orionChromePlate,
          border: Border(bottom: BorderSide(color: orionPanelEdge)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final chipsMaxWidth = math.max(
              0.0,
              constraints.maxWidth - 48 - 16 - 80,
            );
            return Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        kicker,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textScaler: textScaler,
                        style: OrionTypography.microLabel(
                          size: 10,
                          color: accent,
                        ).copyWith(letterSpacing: 0.8),
                      ),
                      OrionTitle(
                        title,
                        size: 15,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textScaler: textScaler,
                        color: uiTheme.textPrimary,
                        semanticsLabel: titleSemantics,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: chipsMaxWidth),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        OrionResourceChip(
                          icon: Icons.emoji_events,
                          iconColor: uiTheme.creditGold,
                          count: '$medalEarned/$medalTotal',
                          semanticsLabel: l10n.commonMedalsSemantics(
                            medalEarned,
                            medalTotal,
                          ),
                        ),
                        const SizedBox(width: 8),
                        OrionResourceChip(
                          icon: Icons.payments_rounded,
                          iconColor: uiTheme.creditGold,
                          count: grouped(scrip),
                          semanticsLabel: l10n.commonScripSemantics(
                            grouped(scrip),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _GhostIconButton(
                  tooltip: l10n.settingsTitle,
                  icon: Icons.settings_rounded,
                  onPressed: onOpenSettings,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class OrionResourceChip extends StatelessWidget {
  const OrionResourceChip({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.count,
    required this.semanticsLabel,
  });

  final IconData icon;
  final Color iconColor;
  final String count;
  final String semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticsLabel,
      child: ExcludeSemantics(
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: orionChipFill,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: orionPanelEdge, width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: iconColor),
              const SizedBox(width: 6),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    count,
                    maxLines: 1,
                    textScaler: MediaQuery.textScalerOf(
                      context,
                    ).clamp(maxScaleFactor: 1.3),
                    style: OrionTypography.readout(size: 14, color: iconColor),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GhostIconButton extends StatelessWidget {
  const _GhostIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final enabled = onPressed != null;
    return Tooltip(
      message: tooltip,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 48,
              height: 48,
              child: Center(
                child: Ink(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: orionGhostFill,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: orionGhostEdge),
                  ),
                  child: Icon(icon, size: 20, color: uiTheme.textMuted),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({
    required this.destination,
    required this.onDestinationSelected,
    required this.enabled,
  });

  final OrionMenuDestination destination;
  final ValueChanged<OrionMenuDestination> onDestinationSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        decoration: const BoxDecoration(
          gradient: orionChromePlate,
          border: Border(top: BorderSide(color: orionPanelEdge)),
        ),
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
        child: Row(
          children: [
            _Tab(
              destination: OrionMenuDestination.sectors,
              icon: Icons.public_rounded,
              label: context.l10n.menuTabMap,
              // The compact tab reads 'Map'; spoken and tooltip copy carry
              // the full destination name, matching every return action.
              tooltip: context.l10n.commonPatrolMap,
              selected: destination == OrionMenuDestination.sectors,
              enabled: enabled,
              onTap: onDestinationSelected,
            ),
            _Tab(
              destination: OrionMenuDestination.camp,
              icon: Icons.groups_rounded,
              label: context.l10n.commonCamp,
              selected: destination == OrionMenuDestination.camp,
              enabled: enabled,
              onTap: onDestinationSelected,
            ),
            _Tab(
              destination: OrionMenuDestination.flare,
              icon: Icons.local_fire_department_rounded,
              label: context.l10n.menuTabFlare,
              selected: destination == OrionMenuDestination.flare,
              enabled: enabled,
              onTap: onDestinationSelected,
            ),
            _Tab(
              destination: OrionMenuDestination.codex,
              icon: Icons.menu_book_rounded,
              label: context.l10n.commonCodex,
              selected: destination == OrionMenuDestination.codex,
              enabled: enabled,
              onTap: onDestinationSelected,
            ),
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.destination,
    required this.icon,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
    this.tooltip,
  });

  final OrionMenuDestination destination;
  final IconData icon;
  final String label;

  /// Spoken/tooltip copy when it differs from the compact visible label.
  final String? tooltip;

  final bool selected;
  final bool enabled;
  final ValueChanged<OrionMenuDestination> onTap;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final active = enabled;
    final accent = switch (destination) {
      OrionMenuDestination.camp => uiTheme.systemViolet,
      OrionMenuDestination.flare => uiTheme.warningOrange,
      _ => uiTheme.systemCyan,
    };
    final spokenLabel = tooltip ?? label;
    return Expanded(
      child: Semantics(
        button: true,
        enabled: active,
        selected: selected,
        label: spokenLabel,
        child: Tooltip(
          message: spokenLabel,
          child: Opacity(
            opacity: active ? 1 : 0.5,
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: active ? () => onTap(destination) : null,
                borderRadius: BorderRadius.circular(14),
                child: ExcludeSemantics(
                  child: Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      if (selected)
                        Container(
                          width: 52,
                          height: 3,
                          decoration: BoxDecoration(
                            color: accent,
                            borderRadius: BorderRadius.circular(2),
                            boxShadow: [
                              BoxShadow(
                                color: accent.withValues(alpha: 0.65),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(6, 14, 6, 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              icon,
                              size: 22,
                              color: selected ? accent : uiTheme.textMuted,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              label,
                              textScaler: MediaQuery.textScalerOf(
                                context,
                              ).clamp(maxScaleFactor: 1.3),
                              style: OrionTypography.microLabel(
                                size: 10.5,
                                color: selected ? accent : uiTheme.textMuted,
                              ).copyWith(letterSpacing: 1.05),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FeedbackLine extends StatelessWidget {
  const _FeedbackLine({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    return Container(
      width: double.infinity,
      color: uiTheme.hullBlack.withValues(alpha: 0.72),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      child: Text(
        message,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: OrionTypography.prose(
          context,
          size: 11,
          color: uiTheme.textMuted,
        ),
      ),
    );
  }
}

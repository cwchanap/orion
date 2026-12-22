import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../l10n/character_text.dart';
import '../l10n/l10n.dart';
import '../l10n/tower_text.dart';
import '../models/game_models.dart';
import '../util/format.dart';
import 'orion_surface.dart';
import 'hold_to_salvage.dart';
import 'orion_atlas_sprite.dart';
import 'orion_primary_button.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';
import 'tower_stat_scale.dart';

class TowerInspector extends StatelessWidget {
  const TowerInspector({
    super.key,
    required this.snapshot,
    required this.onUpgrade,
    required this.onTargetingChanged,
    required this.onSell,
    required this.sellRefund,
    this.onLevelUp,
    this.onClose,
  });

  final GameSnapshot snapshot;
  final VoidCallback onUpgrade;
  final VoidCallback? onLevelUp;
  final ValueChanged<TowerTargetingMode> onTargetingChanged;
  final VoidCallback onSell;
  final int sellRefund;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final tower = snapshot.selectedTower;
    if (tower == null) return const SizedBox.shrink();

    final size = MediaQuery.sizeOf(context);
    final base = math.min(480.0, size.height * .78);
    // The fixed band keeps the board visible at 1x text; at larger scales
    // the header/footer chrome grows, so the band grows with the requested
    // text instead of clipping it (capped below full-screen).
    final maxHeight = math.min(
      math.max(base, base * MediaQuery.textScalerOf(context).scale(1)),
      size.height * .9,
    );
    final uiTheme = OrionUiTheme.of(context);
    final canMutate = snapshot.phase == GamePhase.build;
    // Past 1.5x text the progression footer stacks full-width (see
    // _ProgressionFooter) and its permanence prose, step heading and stat
    // preview grow the pinned footer enough to squeeze the scrolling body
    // to a sliver (or overflow) inside the screen-capped band. There —
    // aligned with the stacked-footer threshold — the chrome joins the
    // body scroll so every action stays reachable; normal scales keep it
    // pinned. Compact sheets (content under 320dp, e.g. 320x568) scroll
    // chrome at any scale so the stacked progression buttons and the modal
    // toast never squeeze the usable body below 96dp.
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final chromeScrolls = textScale > 1.5 || size.width - 32 < 320;
    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          key: const ValueKey('tower-inspector-hero'),
          width: 70,
          height: 70,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: uiTheme.panelRaised,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: uiTheme.systemCyanStrong.withValues(alpha: 0.45),
              width: 1.5,
            ),
          ),
          child: OrionAtlasSprite(
            art: OrionArt.characterFace(tower.character),
            size: const Size(56, 56),
            cacheWidth: 112,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              OrionTitle(
                tower.character.displayName(context.l10n),
                size: 22,
                color: uiTheme.textPrimary,
              ),
              const SizedBox(height: 2),
              OrionText.micro(
                tower.specialization == null
                    ? context.l10n.inspectorSubtitleStyle(
                        tower.characterLevel,
                        tower.level,
                        tower.type.label(context.l10n),
                      )
                    : context.l10n.inspectorSubtitleSignature(
                        tower.characterLevel,
                        tower.level,
                        // Canonical member signature name — the legacy
                        // specialization label stays off player surfaces.
                        tower.character.signatureName(context.l10n),
                      ),
                color: uiTheme.textMuted,
                size: 10,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        HoldToSalvage(
          key: ValueKey('salvage-${tower.id}'),
          compact: true,
          refund: sellRefund,
          onSell: canMutate ? onSell : null,
        ),
        const SizedBox(width: 4),
        IconButton(
          autofocus: true,
          tooltip: context.l10n.inspectorClose,
          onPressed: onClose,
          icon: const Icon(Icons.close, size: 18),
        ),
      ],
    );
    final body = _InspectorBody(
      snapshot: snapshot,
      tower: tower,
      onTargetingChanged: onTargetingChanged,
    );
    final footer = _ProgressionFooter(
      snapshot: snapshot,
      tower: tower,
      canMutate: canMutate,
      onUpgrade: onUpgrade,
      onLevelUp: onLevelUp,
    );
    return FocusScope(
      autofocus: true,
      child: Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1,
        child: OrionSurface(
          role: OrionSurfaceRole.sheet,
          radius: 26,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: SizedBox(
            key: const ValueKey('tower-inspector'),
            width: double.infinity,
            height: maxHeight,
            child: Material(
              color: Colors.transparent,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          color: uiTheme.frameSteel,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                  if (chromeScrolls)
                    Expanded(
                      child: _InspectorBodyViewport(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            header,
                            const SizedBox(height: 10),
                            body,
                            footer,
                          ],
                        ),
                      ),
                    )
                  else ...[
                    header,
                    const SizedBox(height: 10),
                    Expanded(child: _InspectorBodyViewport(child: body)),
                    footer,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InspectorBodyViewport extends StatefulWidget {
  const _InspectorBodyViewport({required this.child});

  final Widget child;

  @override
  State<_InspectorBodyViewport> createState() => _InspectorBodyViewportState();
}

class _InspectorBodyViewportState extends State<_InspectorBodyViewport> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: _controller,
    thumbVisibility: true,
    child: SingleChildScrollView(
      key: const ValueKey('tower-inspector-scroll'),
      controller: _controller,
      padding: const EdgeInsets.only(right: 8),
      child: widget.child,
    ),
  );
}

class _InspectorBody extends StatelessWidget {
  const _InspectorBody({
    required this.snapshot,
    required this.tower,
    required this.onTargetingChanged,
  });

  final GameSnapshot snapshot;
  final PlacedTower tower;
  final ValueChanged<TowerTargetingMode> onTargetingChanged;

  @override
  Widget build(BuildContext context) {
    final stats = snapshot.selectedTowerStats;
    final scale = TowerStatScale.forType(tower.type);
    final canMutate = snapshot.phase == GamePhase.build;
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _TargetingActions(
          tower: tower,
          canMutate: canMutate,
          onTargetingChanged: onTargetingChanged,
        ),
        if (stats != null) ...[
          const SizedBox(height: 14),
          // Drone members deal no direct damage; the drone-damage row below
          // carries their power.
          if (stats.damage > 0)
            _StatRow(
              key: const ValueKey('tower-stat-damage'),
              label: l10n.inspectorStatDamage,
              value: number(stats.damage),
              fill: scale.damageFill(stats),
              accent: uiTheme.dangerRed,
            ),
          _StatRow(
            key: const ValueKey('tower-stat-fire'),
            label: l10n.inspectorStatFire,
            value: _seconds(l10n, cadence(stats.fireInterval)).text,
            fill: scale.fireFill(stats),
            accent: uiTheme.creditGold,
          ),
          _StatRow(
            key: const ValueKey('tower-stat-range'),
            label: l10n.inspectorStatRange,
            value: number(stats.range),
            fill: scale.rangeFill(stats),
            accent: uiTheme.systemCyan,
          ),
          if (scale.secondaryMetric case final metric?)
            _StatRow(
              key: const ValueKey('tower-stat-secondary'),
              label: _secondaryMetricLabel(l10n, metric),
              value: _secondaryMetricValue(l10n, metric, stats).text,
              fill: scale.secondaryFill(stats) ?? 0,
              accent: uiTheme.systemViolet,
            ),
        ],
        const SizedBox(height: 20),
        _ProgressionActions(
          snapshot: snapshot,
          tower: tower,
          stats: stats,
          canMutate: canMutate,
        ),
      ],
    );
  }
}

String _secondaryMetricLabel(
  AppLocalizations l10n,
  TowerSecondaryMetric metric,
) => switch (metric) {
  TowerSecondaryMetric.chainCount => l10n.inspectorStatChain,
  TowerSecondaryMetric.pierceCount => l10n.inspectorStatPierce,
  TowerSecondaryMetric.slowDuration => l10n.inspectorStatSlow,
  TowerSecondaryMetric.splashRadius => l10n.inspectorStatSplash,
  TowerSecondaryMetric.corrosionDamagePerSecond => l10n.inspectorStatCorrosion,
  TowerSecondaryMetric.droneDamage => l10n.inspectorStatDroneDamage,
};

/// A formatted stat value and the wording a screen reader speaks for it;
/// they only differ for the unit suffixes ("1.5s" is spoken "1.5 seconds").
typedef _StatValue = ({String text, String spoken});

_StatValue _plain(String text) => (text: text, spoken: text);

_StatValue _seconds(AppLocalizations l10n, String value) => (
  text: l10n.inspectorValueSeconds(value),
  spoken: l10n.inspectorSpokenSeconds(value),
);

_StatValue _perSecond(AppLocalizations l10n, String value) => (
  text: l10n.inspectorValuePerSecond(value),
  spoken: l10n.inspectorSpokenPerSecond(value),
);

_StatValue _secondaryMetricValue(
  AppLocalizations l10n,
  TowerSecondaryMetric metric,
  TowerStats stats,
) {
  final value = number(metric.valueOf(stats));
  return switch (metric) {
    TowerSecondaryMetric.slowDuration => _seconds(l10n, value),
    TowerSecondaryMetric.chainCount ||
    TowerSecondaryMetric.pierceCount ||
    TowerSecondaryMetric.splashRadius => _plain(value),
    TowerSecondaryMetric.corrosionDamagePerSecond => _perSecond(l10n, value),
    TowerSecondaryMetric.droneDamage => _plain(value),
  };
}

typedef _PreviewRow = ({String label, _StatValue from, _StatValue to});

/// One tower-specific mechanic row of the upgrade preview. [secondary] names
/// the [TowerSecondaryMetric] whose own inspector row already shows this value,
/// so the preview does not list it twice.
class _Mechanic {
  const _Mechanic(this.label, this.format, {this.secondary});

  final String label;
  final _StatValue Function(TowerStats stats) format;
  final TowerSecondaryMetric? secondary;
}

/// Tower-specific mechanics that an upgrade can change but that the four
/// inspector metrics don't show. Shot speed is included because a slower shot
/// can miss a target that dies or leaves first. The specialization-only damage
/// multipliers are left out: each specialization's role sentence explains them.
List<_Mechanic> _mechanicMetrics(AppLocalizations l10n) => [
  _Mechanic(
    l10n.inspectorStatShotSpeed,
    (s) => _plain(number(s.projectileSpeed)),
  ),
  _Mechanic(
    l10n.inspectorStatSplash,
    (s) => _plain(number(s.splashRadius)),
    secondary: TowerSecondaryMetric.splashRadius,
  ),
  _Mechanic(
    l10n.inspectorStatSlow,
    (s) => _seconds(l10n, number(s.slowDuration)),
    secondary: TowerSecondaryMetric.slowDuration,
  ),
  _Mechanic(
    l10n.inspectorStatSlowPower,
    (s) => _plain(percent(1 - s.slowMultiplier)),
  ),
  _Mechanic(
    l10n.inspectorStatPierce,
    (s) => _plain('${s.pierceCount}'),
    secondary: TowerSecondaryMetric.pierceCount,
  ),
  _Mechanic(
    l10n.inspectorStatPierceWidth,
    (s) => _plain(number(s.pierceWidth)),
  ),
  _Mechanic(
    l10n.inspectorStatChain,
    (s) => _plain('${s.chainCount}'),
    secondary: TowerSecondaryMetric.chainCount,
  ),
  _Mechanic(l10n.inspectorStatChainRange, (s) => _plain(number(s.chainRange))),
  _Mechanic(
    l10n.inspectorStatChainDamage,
    (s) => _plain(percent(s.chainFalloff)),
  ),
  _Mechanic(
    l10n.inspectorStatCorrosion,
    (s) => _perSecond(l10n, number(s.corrosionDamagePerSecond)),
    secondary: TowerSecondaryMetric.corrosionDamagePerSecond,
  ),
  _Mechanic(
    l10n.inspectorStatCorrodeTime,
    (s) => _seconds(l10n, number(s.corrosionDuration)),
  ),
  _Mechanic(l10n.inspectorStatShred, (s) => _plain(percent(s.armorShred))),
  _Mechanic(l10n.inspectorStatField, (s) => _plain(number(s.fieldRadius))),
  _Mechanic(
    l10n.inspectorStatFieldTime,
    (s) => _seconds(l10n, number(s.fieldDuration)),
  ),
  _Mechanic(
    l10n.inspectorStatFieldPulse,
    (s) => _seconds(l10n, cadence(s.fieldTickInterval)),
  ),
  _Mechanic(l10n.inspectorStatDrones, (s) => _plain('${s.droneCount}')),
  _Mechanic(l10n.inspectorStatMaxDrones, (s) => _plain('${s.maxActiveDrones}')),
  _Mechanic(
    l10n.inspectorStatDroneDamage,
    (s) => _plain(number(s.droneDamage)),
    secondary: TowerSecondaryMetric.droneDamage,
  ),
  _Mechanic(
    l10n.inspectorStatDroneLife,
    (s) => _seconds(l10n, number(s.droneLifetime)),
  ),
  _Mechanic(
    l10n.inspectorStatDroneFire,
    (s) => _seconds(l10n, cadence(s.droneAttackInterval)),
  ),
];

/// Formats the inspector metrics that differ between two already-resolved
/// stat blocks. Rows whose formatted values match are dropped so rounding
/// never shows a no-op change. With [includeMechanics], tower-specific
/// mechanics follow the four inspector metrics; the upgrade preview needs
/// them because, unlike a specialization card, it has no role sentence.
List<_PreviewRow> _previewRows(
  AppLocalizations l10n,
  TowerStats current,
  TowerStats candidate, {
  bool includeMechanics = false,
}) {
  final metric = TowerStatScale.forType(current.type).secondaryMetric;
  final rows = <_PreviewRow>[
    (
      label: l10n.inspectorStatDamage,
      from: _plain(number(current.damage)),
      to: _plain(number(candidate.damage)),
    ),
    (
      label: l10n.inspectorStatFire,
      from: _seconds(l10n, cadence(current.fireInterval)),
      to: _seconds(l10n, cadence(candidate.fireInterval)),
    ),
    (
      label: l10n.inspectorStatRange,
      from: _plain(number(current.range)),
      to: _plain(number(candidate.range)),
    ),
    if (metric != null)
      (
        label: _secondaryMetricLabel(l10n, metric),
        from: _secondaryMetricValue(l10n, metric, current),
        to: _secondaryMetricValue(l10n, metric, candidate),
      ),
    if (includeMechanics)
      for (final mechanic in _mechanicMetrics(l10n))
        if (mechanic.secondary == null || mechanic.secondary != metric)
          (
            label: mechanic.label,
            from: mechanic.format(current),
            to: mechanic.format(candidate),
          ),
  ];
  return [
    for (final row in rows)
      if (row.from.text != row.to.text) row,
  ];
}

String _spokenRows(AppLocalizations l10n, List<_PreviewRow> rows) => rows
    .map(
      (row) =>
          l10n.inspectorSpokenRow(row.label, row.from.spoken, row.to.spoken),
    )
    .join(l10n.inspectorSpokenRowSeparator);

class _StatPreview extends StatelessWidget {
  const _StatPreview({super.key, required this.rows});

  final List<_PreviewRow> rows;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${row.label.toUpperCase()} ',
                    style: OrionTypography.microLabel(
                      size: 10,
                      color: uiTheme.textMuted,
                    ),
                  ),
                  TextSpan(
                    text: '${row.from.text} → ${row.to.text}',
                    style: OrionTypography.readout(
                      size: 13,
                      color: uiTheme.textPrimary,
                    ),
                  ),
                ],
              ),
              textAlign: TextAlign.start,
            ),
          ),
      ],
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({
    super.key,
    required this.label,
    required this.value,
    required this.fill,
    required this.accent,
  });

  final String label;
  final String value;
  final double fill;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    return Semantics(
      label: '$label $value',
      readOnly: true,
      container: true,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2.5),
        child: Row(
          children: [
            SizedBox(
              width: 84,
              child: Text(
                label.toUpperCase(),
                style: OrionTypography.microLabel(
                  size: 10,
                  color: uiTheme.textMuted,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: LinearProgressIndicator(
                  value: fill.clamp(0.0, 1.0),
                  minHeight: 10,
                  backgroundColor: uiTheme.frameSteel.withValues(alpha: .5),
                  color: accent,
                ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 52,
              child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: OrionTypography.readout(
                      size: 15,
                      color: uiTheme.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressionFooter extends StatelessWidget {
  const _ProgressionFooter({
    required this.snapshot,
    required this.tower,
    required this.canMutate,
    required this.onUpgrade,
    this.onLevelUp,
  });

  final GameSnapshot snapshot;
  final PlacedTower tower;
  final bool canMutate;
  final VoidCallback onUpgrade;
  final VoidCallback? onLevelUp;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;
    final stats = snapshot.selectedTowerStats;
    final Widget? tierAction;
    if (tower.isMaxLevel) {
      tierAction = OrionPrimaryButton(
        onPressed: null,
        icon: Icons.check,
        label: context.l10n.inspectorMax,
        height: 48,
      );
    } else if (tower.canUpgrade) {
      final cost = stats?.nextUpgradeCost;
      final enabled = canMutate && cost != null && snapshot.gold >= cost;
      final label = cost == null
          ? context.l10n.chromeUpgrade
          : context.l10n.chromeUpgradeCost(cost);
      tierAction = Semantics(
        key: const ValueKey('tower-upgrade'),
        button: true,
        enabled: enabled,
        label: label,
        onTap: enabled ? onUpgrade : null,
        excludeSemantics: true,
        child: OrionPrimaryButton(
          onPressed: enabled ? onUpgrade : null,
          icon: Icons.upgrade,
          label: label,
          height: 48,
        ),
      );
    } else {
      tierAction = null;
    }
    final Widget? levelAction = _levelAction(context, uiTheme);
    if (tierAction == null && levelAction == null) {
      return const SizedBox.shrink();
    }
    // Next-level profile preview and permanence copy ride immediately above
    // the two buttons; unchanged damage rows are omitted by construction.
    // They render only while the level control carries its own data or
    // action — legacy fixtures without either keep the old compact fold.
    final current = snapshot.selectedTowerStats;
    final next = snapshot.selectedTowerLevelStats;
    final showLevelInfo =
        tower.canLevelUp &&
        (onLevelUp != null || snapshot.selectedTowerLevelUpCost != null);
    final rows = !showLevelInfo || current == null || next == null
        ? const <_PreviewRow>[]
        : _previewRows(l10n, current, next, includeMechanics: true);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: uiTheme.frameSteel.withValues(alpha: .6)),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked =
              constraints.maxWidth < 320 ||
              MediaQuery.textScalerOf(context).scale(1) > 1.5;
          final buttons = <Widget>[?tierAction, ?levelAction];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showLevelInfo) ...[
                OrionText.prose(
                  l10n.inspectorLevelPermanent,
                  color: uiTheme.textMuted,
                  size: 11,
                ),
                const SizedBox(height: 6),
                OrionText.micro(
                  l10n.inspectorLevelStepHeading(tower.characterLevel + 1),
                  color: uiTheme.textMuted,
                  size: 11,
                ),
                if (rows.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Semantics(
                    label: l10n.inspectorLevelPreview(_spokenRows(l10n, rows)),
                    readOnly: true,
                    container: true,
                    excludeSemantics: true,
                    child: _StatPreview(
                      key: const ValueKey('tower-level-preview'),
                      rows: rows,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
              ],
              if (stacked)
                ...buttons
                    .expand(
                      (button) => [
                        const SizedBox(height: 8),
                        SizedBox(width: double.infinity, child: button),
                      ],
                    )
                    .skip(1)
              else
                Row(
                  children: [
                    ...buttons
                        .expand(
                          (button) => [
                            const SizedBox(width: 8),
                            Expanded(child: button),
                          ],
                        )
                        .skip(1),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }

  /// The permanent-level control beside tier Upgrade. Tier MAX and profile
  /// MAX are independent: the profile cap shows the localized MAX in this
  /// clearly identified control, while below the cap a missing price or
  /// callback disables the ordinary label and never implies MAX.
  Widget? _levelAction(BuildContext context, OrionUiTheme uiTheme) {
    final l10n = context.l10n;
    final member = tower.character.displayName(l10n);
    if (tower.isMaxCharacterLevel) {
      return Semantics(
        key: const ValueKey('tower-level-up'),
        button: true,
        enabled: false,
        label: l10n.levelMaxSemantics(member),
        excludeSemantics: true,
        child: OrionPrimaryButton(
          onPressed: null,
          icon: Icons.check,
          label: l10n.inspectorMax,
          height: 48,
        ),
      );
    }
    final cost = snapshot.selectedTowerLevelUpCost;
    final enabled =
        canMutate &&
        tower.canLevelUp &&
        cost != null &&
        snapshot.gold >= cost &&
        onLevelUp != null;
    final label = cost == null
        ? l10n.inspectorLevelUp
        : l10n.chromeLevelUpCost(cost);
    return Semantics(
      key: const ValueKey('tower-level-up'),
      button: true,
      enabled: enabled,
      label: label,
      onTap: enabled ? onLevelUp : null,
      excludeSemantics: true,
      child: OrionPrimaryButton(
        onPressed: enabled ? onLevelUp : null,
        icon: Icons.arrow_upward,
        label: label,
        height: 48,
      ),
    );
  }
}

class _ProgressionActions extends StatelessWidget {
  const _ProgressionActions({
    required this.snapshot,
    required this.tower,
    required this.stats,
    required this.canMutate,
  });

  final GameSnapshot snapshot;
  final PlacedTower tower;
  final TowerStats? stats;
  final bool canMutate;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final character = tower.character;

    // Tier 3 reached: the fixed signature is already on the tower — show it
    // read-only. There is no specialization choice.
    if (tower.isMaxLevel) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          OrionText.micro(
            context.l10n.inspectorSignatureHeading,
            color: uiTheme.textMuted,
            size: 11,
          ),
          const SizedBox(height: 6),
          _SignaturePanel(
            character: character,
            // The heading already carries the canonical member signature
            // name; the body is the shared role sentence alone.
            body: character.signature.role(context.l10n),
          ),
        ],
      );
    }

    final resolvedStats = stats;
    // Tier 2 → 3 applies the member's fixed signature automatically, so
    // the shared upgrade preview IS the signature preview.
    final isSignatureStep = tower.level == 2;
    final candidate = snapshot.selectedTowerUpgradeStats;
    final rows = resolvedStats == null || candidate == null
        ? const <_PreviewRow>[]
        : _previewRows(
            context.l10n,
            resolvedStats,
            candidate,
            includeMechanics: true,
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        OrionText.micro(
          isSignatureStep
              ? context.l10n.inspectorSignatureStepHeading
              : context.l10n.inspectorUpgradeStepHeading(tower.level + 1),
          color: uiTheme.textMuted,
          size: 11,
        ),
        if (isSignatureStep) ...[
          const SizedBox(height: 6),
          _SignaturePanel(
            character: character,
            body: character.signature.role(context.l10n),
          ),
        ],
        if (rows.isNotEmpty) ...[
          const SizedBox(height: 4),
          Semantics(
            label: isSignatureStep
                ? context.l10n.inspectorSignaturePreview(
                    _spokenRows(context.l10n, rows),
                  )
                : context.l10n.inspectorUpgradePreview(
                    _spokenRows(context.l10n, rows),
                  ),
            readOnly: true,
            container: true,
            excludeSemantics: true,
            child: _StatPreview(
              key: const ValueKey('tower-upgrade-preview'),
              rows: rows,
            ),
          ),
        ],
      ],
    );
  }
}

/// Read-only panel describing a member's fixed tier-3 signature — shown both
/// as the tier-2→3 preview and as the applied state on a maxed tower.
class _SignaturePanel extends StatelessWidget {
  const _SignaturePanel({required this.character, required this.body});

  final Character character;
  final String body;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    return Semantics(
      key: ValueKey('tower-signature-${character.signature.name}'),
      readOnly: true,
      container: true,
      excludeSemantics: true,
      label: context.l10n.inspectorSignatureSemantics(
        character.displayName(context.l10n),
        character.signatureName(context.l10n),
        body,
      ),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: uiTheme.panelRaised.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: uiTheme.systemViolet.withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          children: [
            OrionAtlasSprite(
              art: OrionArt.specialization(character.signature),
              size: const Size(48, 48),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    character.signatureName(context.l10n).toUpperCase(),
                    style: OrionTypography.microLabel(
                      size: 11,
                      color: uiTheme.systemViolet,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    body,
                    style: OrionTypography.prose(
                      context,
                      size: 10,
                      color: uiTheme.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TargetingActions extends StatelessWidget {
  const _TargetingActions({
    required this.tower,
    required this.canMutate,
    required this.onTargetingChanged,
  });

  final PlacedTower tower;
  final bool canMutate;
  final ValueChanged<TowerTargetingMode> onTargetingChanged;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final modes = TowerTargetingMode.values;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        OrionText.micro(
          context.l10n.inspectorTargeting,
          color: uiTheme.textMuted,
          size: 11,
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final style = OrionTypography.microLabel(
              size: 11,
              color: uiTheme.textMuted,
            );
            final scaler = MediaQuery.textScalerOf(context);
            var widest = 0.0;
            for (final mode in modes) {
              final painter = TextPainter(
                text: TextSpan(text: mode.label(context.l10n), style: style),
                textDirection: TextDirection.ltr,
                textScaler: scaler,
              )..layout();
              widest = math.max(widest, painter.width);
              painter.dispose();
            }
            const cellPadding = 12.0;
            const cellBorder = 3.0;
            final needed = widest + cellPadding + cellBorder;
            var columns = 3;
            while (columns > 1 &&
                (constraints.maxWidth - (columns - 1) * 8.0) / columns <
                    needed) {
              columns--;
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var row = 0; row * columns < modes.length; row++) ...[
                  if (row > 0) const SizedBox(height: 8),
                  Row(
                    children: [
                      for (var col = 0; col < columns; col++) ...[
                        if (col > 0) const SizedBox(width: 8),
                        if (row * columns + col < modes.length)
                          Expanded(
                            child: _TargetingCell(
                              mode: modes[row * columns + col],
                              selected:
                                  tower.targetingMode ==
                                  modes[row * columns + col],
                              enabled: canMutate,
                              onTap: () => onTargetingChanged(
                                modes[row * columns + col],
                              ),
                            ),
                          )
                        else
                          const Spacer(),
                      ],
                    ],
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _TargetingCell extends StatelessWidget {
  const _TargetingCell({
    required this.mode,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final TowerTargetingMode mode;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final radius = BorderRadius.circular(10);
    return Semantics(
      key: ValueKey('tower-target-${mode.name}'),
      button: true,
      enabled: enabled,
      selected: selected,
      label: mode.label(context.l10n),
      onTap: enabled ? onTap : null,
      excludeSemantics: true,
      child: Tooltip(
        message: mode.tooltip(context.l10n),
        child: Material(
          color: selected
              ? uiTheme.systemCyan.withValues(alpha: 0.10)
              : uiTheme.hullBlack.withValues(alpha: 0.55),
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: enabled ? onTap : null,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color: selected
                      ? uiTheme.systemCyan
                      : uiTheme.frameSteel.withValues(alpha: 0.7),
                  width: 1.5,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: uiTheme.systemCyan.withValues(alpha: 0.25),
                          blurRadius: 8,
                        ),
                      ]
                    : null,
              ),
              // The selection check occupies its own layout space above the
              // label instead of overlaying it, so it can never obscure any
              // part of the label; the label keeps its requested size and
              // wraps to the cell width at large text scales.
              padding: selected
                  ? const EdgeInsets.fromLTRB(6, 3, 6, 2)
                  : const EdgeInsets.symmetric(horizontal: 6),
              child: selected
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Align(
                          alignment: Alignment.centerRight,
                          child: Icon(
                            Icons.check,
                            size: 12,
                            color: uiTheme.systemCyan,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          mode.label(context.l10n),
                          textAlign: TextAlign.center,
                          style: OrionTypography.microLabel(
                            size: 11,
                            color: enabled
                                ? uiTheme.systemCyan
                                : uiTheme.textDim,
                          ),
                        ),
                      ],
                    )
                  : Text(
                      mode.label(context.l10n),
                      style: OrionTypography.microLabel(
                        size: 11,
                        color: !enabled ? uiTheme.textDim : uiTheme.textMuted,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

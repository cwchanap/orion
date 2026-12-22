import 'package:material_ui/material_ui.dart';

import '../l10n/character_text.dart';
import '../l10n/l10n.dart';
import '../l10n/tower_text.dart';
import '../models/game_models.dart';
import '../util/format.dart';
import 'orion_atlas_sprite.dart';
import 'orion_surface.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';
import 'tower_stat_scale.dart';

// Shared Camp/Codex character detail pieces (HPA-999). Every widget reads
// only the props passed in and leaves game state with the caller.

/// The stat channel a member's primary readout names: direct damage when the
/// style deals any, otherwise the drone-damage channel (drone bays deal 0
/// direct damage).
(TowerSecondaryMetric?, double) characterPrimaryStat(TowerStats stats) =>
    stats.damage > 0
    ? (null, stats.damage)
    : (TowerSecondaryMetric.droneDamage, stats.droneDamage);

/// The localized label of the primary channel named by [characterPrimaryStat].
String characterPrimaryStatLabel(
  AppLocalizations l10n,
  TowerSecondaryMetric? metric,
) => metric == null ? l10n.inspectorStatDamage : _secondaryLabel(l10n, metric);

/// Formats a primary-channel value with the same units as the stat strip.
String characterPrimaryStatValue(
  AppLocalizations l10n,
  TowerSecondaryMetric? metric,
  double value,
) => metric == null ? number(value) : _formatMetricValue(l10n, metric, value);

/// Horizontal face-crop focus (0 = left edge, 1 = right edge) from the Camp
/// mockup's `--focus` percentages, in [Character.values] order.
double characterFaceFocusX(Character character) => switch (character) {
  Character.hikari => 0.69,
  Character.jin => 0.48,
  Character.akane => 0.40,
  Character.ren => 0.49,
  Character.elena => 0.57,
  Character.shiori => 0.78,
  Character.rin => 0.80,
  Character.kaito => 0.49,
  Character.sayo => 0.78,
  Character.tetsuo => 0.61,
  Character.haruto => 0.50,
  Character.mio => 0.43,
};

/// The mockup's container breakpoint: a viewport under 740 logical pixels is
/// compact.
bool _isCompact(BuildContext context) =>
    MediaQuery.sizeOf(context).height < 740;

/// Rank badge, full name through [OrionTitle] and the role in cyan.
class CharacterIdentityHeader extends StatelessWidget {
  const CharacterIdentityHeader({super.key, required this.character});

  final Character character;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;
    final compact = _isCompact(context);
    final rankColor = character.rank.orionColor(uiTheme);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          key: const ValueKey('character-rank-badge'),
          constraints: BoxConstraints(
            minWidth: compact ? 44 : 53,
            minHeight: compact ? 43 : 51,
          ),
          decoration: ShapeDecoration(
            color: rankColor.withValues(alpha: .18),
            shape: BeveledRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: BorderSide(
                color: rankColor.withValues(alpha: .7),
                width: 1.4,
              ),
            ),
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              character.rank.label,
              style: OrionTypography.readout(
                size: compact ? 18 : 22,
                color: rankColor,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              OrionTitle(
                character.fullName(l10n),
                size: 17,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                color: uiTheme.textPrimary,
              ),
              Text(
                character.role(l10n),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: OrionTypography.prose(
                  context,
                  size: 10,
                  color: uiTheme.systemCyan,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

const _statCellHorizontalPadding = 6.0;

class _StatCell {
  const _StatCell({
    required this.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  /// Stable metric id; value Texts carry `character-stat-<key>`.
  final String key;
  final IconData icon;
  final String label;
  final String value;

  TextStyle labelStyle(BuildContext context) => OrionTypography.microLabel(
    size: _isCompact(context) ? 10 : 11,
    color: OrionUiTheme.of(context).textMuted,
  );

  TextStyle valueStyle(BuildContext context, Color color) =>
      OrionTypography.readout(
        size: _isCompact(context) ? 17 : 20,
        color: color,
      );
}

/// A bordered row of 3–4 equal cells: the primary stat (Damage, or Drone dmg
/// when direct damage is 0), Interval, Range and the style's secondary
/// metric when it has one. When the measured cell contents cannot fit the
/// row, the cells reflow into a single column so labels and values stay at
/// the requested size instead of being scaled down to fit. Value keys are
/// `character-stat-damage`,
/// `character-stat-interval`, `character-stat-range`, and
/// `character-stat-<TowerSecondaryMetric.name>` for the secondary or primary
/// drone-damage cell.
class CharacterStatStrip extends StatelessWidget {
  const CharacterStatStrip({
    super.key,
    required this.character,
    required this.stats,
    required this.valueColor,
  });

  final Character character;
  final TowerStats stats;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scale = TowerStatScale.forType(character.style);
    final (primaryMetric, primaryValue) = characterPrimaryStat(stats);
    final secondaryMetric = primaryMetric == null
        ? scale.secondaryMetric
        : null;
    final cells = <_StatCell>[
      if (primaryMetric == null)
        _StatCell(
          key: 'damage',
          icon: Icons.whatshot_rounded,
          label: l10n.inspectorStatDamage,
          value: number(primaryValue),
        )
      else
        _StatCell(
          key: primaryMetric.name,
          icon: _secondaryIcon(primaryMetric),
          label: _secondaryLabel(l10n, primaryMetric),
          value: _secondaryValue(l10n, primaryMetric, stats),
        ),
      _StatCell(
        key: 'interval',
        icon: Icons.timer_outlined,
        label: l10n.characterStatInterval,
        value: l10n.inspectorValueSeconds(cadence(stats.fireInterval)),
      ),
      _StatCell(
        key: 'range',
        icon: Icons.gps_fixed_rounded,
        label: l10n.inspectorStatRange,
        value: number(stats.range),
      ),
      if (secondaryMetric != null)
        _StatCell(
          key: secondaryMetric.name,
          icon: _secondaryIcon(secondaryMetric),
          label: _secondaryLabel(l10n, secondaryMetric),
          value: _secondaryValue(l10n, secondaryMetric, stats),
        ),
    ];
    Widget cellsView(bool reflow) => reflow
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, cell) in cells.indexed) ...[
                if (index > 0)
                  const Divider(height: 1, thickness: 1, color: orionCardEdge),
                _StatCellView(cell: cell, valueColor: valueColor),
              ],
            ],
          )
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, cell) in cells.indexed) ...[
                  if (index > 0)
                    const VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: orionCardEdge,
                    ),
                  Expanded(
                    child: _StatCellView(cell: cell, valueColor: valueColor),
                  ),
                ],
              ],
            ),
          );
    return OrionSurface(
      key: const ValueKey('character-stat-strip'),
      role: OrionSurfaceRole.card,
      radius: 12,
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scaler = MediaQuery.textScalerOf(context);
          final defaultStyle = DefaultTextStyle.of(context).style;
          final textDirection = Directionality.of(context);
          final painter = TextPainter(
            textDirection: textDirection,
            textScaler: scaler,
            maxLines: 1,
          );
          var widest = 0.0;
          try {
            for (final cell in cells) {
              for (final (text, style) in [
                (cell.label.toUpperCase(), cell.labelStyle(context)),
                (cell.value, cell.valueStyle(context, valueColor)),
              ]) {
                painter.text = TextSpan(
                  text: text,
                  style: defaultStyle.merge(style),
                );
                painter.layout();
                if (painter.width > widest) widest = painter.width;
              }
            }
          } finally {
            painter.dispose();
          }

          final cellWidth = constraints.maxWidth.isFinite
              ? (constraints.maxWidth - (cells.length - 1)) / cells.length
              : double.infinity;
          final reflow = widest > cellWidth - _statCellHorizontalPadding * 2;
          return cellsView(reflow);
        },
      ),
    );
  }
}

class _StatCellView extends StatelessWidget {
  const _StatCellView({required this.cell, required this.valueColor});

  final _StatCell cell;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final compact = _isCompact(context);
    return Semantics(
      key: ValueKey('character-stat-cell-${cell.key}'),
      container: true,
      excludeSemantics: true,
      label: context.l10n.characterStatCellSemantics(cell.label, cell.value),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: _statCellHorizontalPadding,
          vertical: 10,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(cell.icon, size: compact ? 19 : 24, color: uiTheme.creditGold),
            const SizedBox(height: 4),
            Text(
              cell.label.toUpperCase(),
              textAlign: TextAlign.center,
              style: cell.labelStyle(context),
            ),
            const SizedBox(height: 2),
            Text(
              cell.value,
              key: ValueKey('character-stat-${cell.key}'),
              textAlign: TextAlign.center,
              style: cell.valueStyle(context, valueColor),
            ),
          ],
        ),
      ),
    );
  }
}

String _secondaryLabel(AppLocalizations l10n, TowerSecondaryMetric metric) =>
    switch (metric) {
      TowerSecondaryMetric.chainCount => l10n.inspectorStatChain,
      TowerSecondaryMetric.pierceCount => l10n.inspectorStatPierce,
      TowerSecondaryMetric.slowDuration => l10n.inspectorStatSlow,
      TowerSecondaryMetric.splashRadius => l10n.inspectorStatSplash,
      TowerSecondaryMetric.corrosionDamagePerSecond =>
        l10n.inspectorStatCorrosion,
      TowerSecondaryMetric.droneDamage => l10n.inspectorStatDroneDamage,
    };

String _secondaryValue(
  AppLocalizations l10n,
  TowerSecondaryMetric metric,
  TowerStats stats,
) => _formatMetricValue(l10n, metric, metric.valueOf(stats));

String _formatMetricValue(
  AppLocalizations l10n,
  TowerSecondaryMetric metric,
  double rawValue,
) {
  final value = number(rawValue);
  return switch (metric) {
    TowerSecondaryMetric.slowDuration => l10n.inspectorValueSeconds(value),
    TowerSecondaryMetric.chainCount ||
    TowerSecondaryMetric.pierceCount ||
    TowerSecondaryMetric.splashRadius => value,
    TowerSecondaryMetric.corrosionDamagePerSecond =>
      l10n.inspectorValuePerSecond(value),
    TowerSecondaryMetric.droneDamage => value,
  };
}

IconData _secondaryIcon(TowerSecondaryMetric metric) => switch (metric) {
  TowerSecondaryMetric.slowDuration => Icons.ac_unit_rounded,
  TowerSecondaryMetric.splashRadius => Icons.flare_rounded,
  TowerSecondaryMetric.pierceCount => Icons.north_east_rounded,
  TowerSecondaryMetric.corrosionDamagePerSecond => Icons.science_outlined,
  TowerSecondaryMetric.chainCount => Icons.bolt_rounded,
  TowerSecondaryMetric.droneDamage => Icons.rss_feed_rounded,
};

/// Collapsible tier-three signature panel: illustrated icon, name, TIER 3
/// tag, chevron and the signature effect body.
class CharacterSignatureTile extends StatelessWidget {
  const CharacterSignatureTile({super.key, required this.character});

  final Character character;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;
    final compact = _isCompact(context);
    final name = Text(
      character.signatureName(l10n),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: OrionTypography.readout(size: 14, color: uiTheme.textPrimary),
    );
    final tier = DecoratedBox(
      key: const ValueKey('character-signature-tier'),
      decoration: BoxDecoration(
        color: uiTheme.creditGold.withValues(alpha: .18),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: uiTheme.creditGold.withValues(alpha: .7)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Text(
          l10n.characterSignatureTier3,
          maxLines: 1,
          style: OrionTypography.microLabel(
            size: 11,
            color: uiTheme.creditGold,
          ),
        ),
      ),
    );
    // Large text stacks the badge so it cannot squeeze the name.
    final title = MediaQuery.textScalerOf(context).scale(1) > 1.5
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [name, const SizedBox(height: 4), tier],
          )
        : Row(
            children: [
              Expanded(child: name),
              const SizedBox(width: 8),
              tier,
            ],
          );
    return OrionSurface(
      key: const ValueKey('character-signature-tile'),
      role: OrionSurfaceRole.card,
      radius: 12,
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        childrenPadding: EdgeInsets.zero,
        shape: const Border(),
        collapsedShape: const Border(),
        backgroundColor: Colors.transparent,
        collapsedBackgroundColor: Colors.transparent,
        iconColor: uiTheme.textMuted,
        collapsedIconColor: uiTheme.textMuted,
        leading: ExcludeSemantics(
          child: OrionAtlasSprite(
            art: OrionArt.characterSignature(character),
            size: Size.square(compact ? 34 : 40),
          ),
        ),
        title: title,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                character.signature.role(l10n),
                style: OrionTypography.prose(
                  context,
                  size: 10,
                  color: uiTheme.textMuted,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

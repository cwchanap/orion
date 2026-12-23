import 'dart:math' as math;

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
bool isCompactViewport(BuildContext context) =>
    MediaQuery.sizeOf(context).height < 740;

/// The rank plate over character art: the rank letter in its colour on the
/// tile rank plate, at least [size] wide and tall. Face tiles draw it at 22;
/// the flare draw tiles at 16. Between the two the letter and padding step
/// from 11px/4 at 22 down to 10px/3 at 16 (the values held today), clamped
/// outside that range.
class CharacterRankChip extends StatelessWidget {
  const CharacterRankChip({super.key, required this.rank, required this.size});

  final CharacterRank rank;

  /// The plate's square side: 22 on face tiles, 16 on compact draw tiles.
  final double size;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final color = rank.orionColor(uiTheme);
    final step = ((size - 16) / 6).clamp(0.0, 1.0).toDouble();
    return Container(
      constraints: BoxConstraints(minWidth: size, minHeight: size),
      padding: EdgeInsets.symmetric(horizontal: 3 + step),
      decoration: ShapeDecoration(
        color: uiTheme.orionTileRankPlate,
        shape: BeveledRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Text(
          rank.label,
          style: OrionTypography.microLabel(size: 10 + step, color: color),
        ),
      ),
    );
  }
}

/// The roster card shared by Camp and the Codex gallery: a bevelled face-art
/// tile with a rank chip and rank-colour edge, announced as one button.
///
/// The face fills the tile, or the space above [footer] when there is one.
/// [overlays] are drawn over the whole tile, and keyboard focus draws a
/// border on top of everything because the art hides the ink highlight.
class CharacterFaceTile extends StatefulWidget {
  const CharacterFaceTile({
    super.key,
    required this.character,
    required this.semanticsLabel,
    required this.onTap,
    this.dimmed = false,
    this.faceAlignmentY = -0.2,
    this.footer,
    this.overlays = const [],
    this.focusNode,
  });

  final Character character;
  final String semanticsLabel;
  final VoidCallback onTap;

  /// Draws the face as a muted silhouette (a member not yet recruited).
  final bool dimmed;

  /// Vertical face crop as an [Alignment] y: -0.2 is the Camp mockup's 40%.
  final double faceAlignmentY;

  final Widget? footer;
  final List<Widget> overlays;

  /// Lets the owner hand focus to this tile; the tile makes its own otherwise.
  final FocusNode? focusNode;

  @override
  State<CharacterFaceTile> createState() => _CharacterFaceTileState();
}

class _CharacterFaceTileState extends State<CharacterFaceTile> {
  FocusNode? _ownFocusNode;
  bool _focused = false;

  FocusNode get _focusNode =>
      widget.focusNode ?? (_ownFocusNode ??= FocusNode());

  @override
  void dispose() {
    _ownFocusNode?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final character = widget.character;
    final rankColor = character.rank.orionColor(uiTheme);
    final bevel = BeveledRectangleBorder(
      borderRadius: BorderRadius.circular(8),
    );
    Widget edge(Color color, double width, {Key? key}) => Positioned.fill(
      key: key,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: bevel.copyWith(
              side: BorderSide(color: color, width: width),
            ),
          ),
        ),
      ),
    );
    return Semantics(
      label: widget.semanticsLabel,
      button: true,
      // The InkWell's own focus semantics are excluded below.
      focusable: true,
      focused: _focused,
      onFocus: _focusNode.requestFocus,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: ShapeDecoration(color: uiTheme.sheetBlack, shape: bevel),
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: bevel),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              focusNode: _focusNode,
              onTap: widget.onTap,
              onFocusChange: (focused) => setState(() => _focused = focused),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Decode from the longer side so a tall tile stays sharp.
                  final cacheWidth = math.max(
                    1,
                    (constraints.biggest.longestSide *
                            MediaQuery.devicePixelRatioOf(context))
                        .round(),
                  );
                  Widget face = OrionAtlasSprite(
                    art: OrionArt.characterFace(character),
                    cacheWidth: cacheWidth,
                    fit: BoxFit.cover,
                    alignment: Alignment(
                      2 * characterFaceFocusX(character) - 1,
                      widget.faceAlignmentY,
                    ),
                  );
                  if (widget.dimmed) {
                    face = Opacity(
                      opacity: 0.55,
                      child: ColorFiltered(
                        colorFilter: orionLockedPortraitFilter,
                        child: face,
                      ),
                    );
                  }
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: face),
                          if (widget.footer != null) widget.footer!,
                        ],
                      ),
                      Positioned(
                        top: 6,
                        left: 6,
                        child: CharacterRankChip(
                          rank: character.rank,
                          size: 22,
                        ),
                      ),
                      ...widget.overlays,
                      edge(rankColor, 1.3),
                      if (_focused)
                        edge(
                          uiTheme.textPrimary,
                          2.5,
                          key: const ValueKey('character-face-tile-focus'),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Detail header in the shell chrome plate style: Back, a title and any
/// [actions] the screen adds.
class CharacterDetailHeader extends StatelessWidget {
  const CharacterDetailHeader({
    super.key,
    required this.title,
    required this.onBack,
    this.actions = const [],
  });

  final String title;
  final VoidCallback onBack;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    return Container(
      decoration: const BoxDecoration(
        gradient: orionChromePlate,
        border: Border(bottom: BorderSide(color: orionPanelEdge)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(
        children: [
          IconButton(
            tooltip: context.l10n.commonBack,
            onPressed: onBack,
            icon: Icon(Icons.arrow_back_rounded, color: uiTheme.textPrimary),
          ),
          Expanded(
            child: OrionTitle(
              title,
              size: 15,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textScaler: MediaQuery.textScalerOf(
                context,
              ).clamp(maxScaleFactor: 1.15),
              color: uiTheme.textPrimary,
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

/// OrionTitle shrinks a single word onto one line. An unspaced Chinese or
/// Japanese name is one word, so this lets a full-name title wrap instead.
TextOverflow? _nameOverflow(BuildContext context) =>
    OrionTypography.isCjk(context) ? TextOverflow.visible : null;

/// The member's full portrait and biography, opened from the Camp and Codex
/// detail screens.
Future<void> showCharacterPortraitDialog(
  BuildContext context,
  Character character,
) => showDialog<void>(
  context: context,
  builder: (context) {
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;
    final media = MediaQuery.of(context);
    final portraitHeight = media.size.height * 0.46;
    final availableWidth = math.max(0.0, media.size.width - 80 - 48);
    final portraitWidth = math.min(
      portraitHeight * 1024 / 1536,
      availableWidth,
    );
    final cacheWidth = math.max(
      1,
      (portraitWidth * media.devicePixelRatio).round(),
    );
    return AlertDialog(
      key: const ValueKey('character-portrait-dialog'),
      scrollable: true,
      title: OrionTitle(
        character.fullName(l10n),
        size: 18,
        color: uiTheme.textPrimary,
        overflow: _nameOverflow(context),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          OrionAtlasSprite(
            key: const ValueKey('character-portrait-image'),
            art: OrionArt.characterPortrait(character),
            size: Size(portraitWidth, portraitWidth * 1536 / 1024),
            cacheWidth: cacheWidth,
          ),
          const SizedBox(height: 12),
          Text(
            character.bio(l10n),
            style: OrionTypography.prose(
              context,
              size: 11,
              color: uiTheme.textMuted,
            ),
          ),
        ],
      ),
      actions: const [CloseButton()],
    );
  },
);

/// Rank badge, full name through [OrionTitle] and the role in cyan.
class CharacterIdentityHeader extends StatelessWidget {
  const CharacterIdentityHeader({super.key, required this.character});

  final Character character;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;
    final compact = isCompactViewport(context);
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
                color: uiTheme.textPrimary,
                overflow: _nameOverflow(context),
              ),
              Text(
                character.role(l10n),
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

/// Horizontal padding inside one [CharacterCellRow] cell.
const characterCellPadding = 6.0;

/// A line a [CharacterCellRow] cell must hold without wrapping: the text, its
/// style and any width beside it (an icon and its gap).
typedef CharacterCellLine = (String text, TextStyle style, double beside);

/// Whether the widest of [lines] fits one [cellWidth]-wide cell with
/// [padding] on each side: each line is measured as a single uncapped line
/// at the live text scale over the ambient [DefaultTextStyle], plus its
/// `beside` width. [CharacterCellRow] uses it to choose row or column; the
/// flare packs, result actions and face grid follow the same rule.
bool characterCellLinesFit(
  BuildContext context,
  List<CharacterCellLine> lines, {
  required double cellWidth,
  double padding = characterCellPadding,
}) {
  final painter = TextPainter(
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  );
  final defaultStyle = DefaultTextStyle.of(context).style;
  var widest = 0.0;
  try {
    for (final (text, style, beside) in lines) {
      painter.text = TextSpan(text: text, style: defaultStyle.merge(style));
      painter.layout();
      widest = math.max(widest, painter.width + beside);
    }
  } finally {
    painter.dispose();
  }
  return widest <= cellWidth - padding * 2;
}

/// A bordered row of equal cells. When the widest [lines] entry cannot fit
/// its cell, the cells stack into one column, so labels and values stay at the
/// requested size instead of being scaled down to fit.
class CharacterCellRow extends StatelessWidget {
  const CharacterCellRow({super.key, required this.lines, required this.cells});

  final List<CharacterCellLine> lines;
  final List<Widget> cells;

  @override
  Widget build(BuildContext context) {
    return OrionSurface(
      role: OrionSurfaceRole.card,
      radius: 12,
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cellWidth = constraints.maxWidth.isFinite
              ? (constraints.maxWidth - (cells.length - 1)) / cells.length
              : double.infinity;
          if (!characterCellLinesFit(context, lines, cellWidth: cellWidth)) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, cell) in cells.indexed) ...[
                  if (index > 0)
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: orionCardEdge,
                    ),
                  cell,
                ],
              ],
            );
          }
          return IntrinsicHeight(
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
                  Expanded(child: cell),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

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
    size: isCompactViewport(context) ? 10 : 11,
    color: OrionUiTheme.of(context).textMuted,
  );

  TextStyle valueStyle(BuildContext context) => OrionTypography.readout(
    size: isCompactViewport(context) ? 17 : 20,
    color: OrionUiTheme.of(context).textPrimary,
  );
}

/// A bordered row of 3–4 equal cells: the primary stat (Damage, or Drone dmg
/// when direct damage is 0), Interval, Range and the style's secondary
/// metric when it has one, stacked by [CharacterCellRow] when they cannot fit.
/// Icons take [accent]; values stay primary. Value keys are
/// `character-stat-damage`, `character-stat-interval`,
/// `character-stat-range`, and `character-stat-<TowerSecondaryMetric.name>`
/// for the secondary or primary drone-damage cell.
class CharacterStatStrip extends StatelessWidget {
  const CharacterStatStrip({
    super.key,
    required this.character,
    required this.stats,
    required this.accent,
  });

  final Character character;
  final TowerStats stats;
  final Color accent;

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
    return CharacterCellRow(
      key: const ValueKey('character-stat-strip'),
      lines: [
        for (final cell in cells) ...[
          (cell.label.toUpperCase(), cell.labelStyle(context), 0),
          (cell.value, cell.valueStyle(context), 0),
        ],
      ],
      cells: [
        for (final cell in cells) _StatCellView(cell: cell, accent: accent),
      ],
    );
  }
}

class _StatCellView extends StatelessWidget {
  const _StatCellView({required this.cell, required this.accent});

  final _StatCell cell;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final compact = isCompactViewport(context);
    return Semantics(
      key: ValueKey('character-stat-cell-${cell.key}'),
      container: true,
      excludeSemantics: true,
      label: context.l10n.characterStatCellSemantics(cell.label, cell.value),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: characterCellPadding,
          vertical: 10,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(cell.icon, size: compact ? 19 : 24, color: accent),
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
              style: cell.valueStyle(context),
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

/// A collapsible card panel: a square icon, the full [title], an optional
/// accent [tag] and a chevron.
///
/// The title is never cut. The tag moves under it when the title's longest
/// word does not fit beside the tag, and when that word does not fit beside
/// the icon and chevron either, the title takes a full-width row.
class CharacterExpandableTile extends StatefulWidget {
  const CharacterExpandableTile({
    super.key,
    required this.iconBuilder,
    required this.title,
    required this.children,
    this.tag,
    this.tagKey,
    this.accent,
  });

  /// Builds the decorative square icon at the given side length.
  final Widget Function(double size) iconBuilder;
  final String title;
  final List<Widget> children;
  final String? tag;
  final Key? tagKey;

  /// Tints [tag]; required with it.
  final Color? accent;

  @override
  State<CharacterExpandableTile> createState() =>
      _CharacterExpandableTileState();
}

class _CharacterExpandableTileState extends State<CharacterExpandableTile> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final compact = isCompactViewport(context);
    final iconSize = compact ? 34.0 : 40.0;
    final icon = ExcludeSemantics(child: widget.iconBuilder(iconSize));
    return OrionSurface(
      role: OrionSurfaceRole.card,
      radius: 12,
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // The spacing is explicit so that what is measured is what is drawn:
          // ListTile would otherwise add its own 0.5 to the title only.
          final titleStyle = OrionTypography.readout(
            size: 14,
            color: uiTheme.textPrimary,
          ).copyWith(letterSpacing: 0.5);
          final tagStyle = OrionTypography.microLabel(
            size: 11,
            color: widget.accent ?? uiTheme.textMuted,
          );
          final painter = TextPainter(
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          );
          final defaultStyle = DefaultTextStyle.of(context).style;
          double measure(String text, TextStyle style) {
            painter.text = TextSpan(
              text: text,
              style: defaultStyle.merge(style),
            );
            painter.layout();
            return painter.width;
          }

          var longestWord = 0.0;
          var tagWidth = 0.0;
          try {
            for (final word in widget.title.split(' ')) {
              longestWord = math.max(longestWord, measure(word, titleStyle));
            }
            if (widget.tag case final tag?) {
              tagWidth = measure(tag, tagStyle) + 14;
            }
          } finally {
            painter.dispose();
          }

          // The title slot ListTile leaves between the icon and the chevron:
          // 12px tile padding a side, then its title gap on both sides of it.
          final gap = 16 + Theme.of(context).visualDensity.horizontal * 2;
          final rowWidth = math.max(0.0, constraints.maxWidth - 24);
          final slotWidth =
              rowWidth - math.max(24, iconSize) - gap - math.max(24 + gap, 32);
          final fullRow = longestWord > slotWidth;
          final tagBeside = !fullRow && longestWord + 8 + tagWidth <= slotWidth;

          // A word wider than the whole row shrinks rather than breaks. Its
          // spacing shrinks too, so the word's width follows the size.
          final shrink = fullRow && longestWord > rowWidth
              ? rowWidth / longestWord * .97
              : 1.0;
          final title = Text(
            widget.title,
            style: titleStyle.copyWith(
              fontSize: 14 * shrink,
              letterSpacing: .5 * shrink,
            ),
          );
          final tag = widget.tag == null
              ? null
              : DecoratedBox(
                  key: widget.tagKey,
                  decoration: BoxDecoration(
                    color: tagStyle.color!.withValues(alpha: .18),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: tagStyle.color!.withValues(alpha: .7),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    child: Text(widget.tag!, maxLines: 1, style: tagStyle),
                  ),
                );
          final Widget header;
          if (fullRow) {
            header = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    icon,
                    const Spacer(),
                    Icon(
                      _expanded ? Icons.expand_less : Icons.expand_more,
                      color: uiTheme.textMuted,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                title,
                if (tag != null) ...[const SizedBox(height: 4), tag],
              ],
            );
          } else if (tag == null) {
            header = title;
          } else if (tagBeside) {
            header = Row(
              children: [
                Expanded(child: title),
                const SizedBox(width: 8),
                tag,
              ],
            );
          } else {
            header = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [title, const SizedBox(height: 4), tag],
            );
          }
          return ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 2,
            ),
            childrenPadding: EdgeInsets.zero,
            shape: const Border(),
            collapsedShape: const Border(),
            backgroundColor: Colors.transparent,
            collapsedBackgroundColor: Colors.transparent,
            iconColor: uiTheme.textMuted,
            collapsedIconColor: uiTheme.textMuted,
            leading: fullRow ? null : icon,
            showTrailingIcon: !fullRow,
            onExpansionChanged: (expanded) =>
                setState(() => _expanded = expanded),
            title: header,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: widget.children,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Collapsible tier-three signature panel: illustrated icon, name, TIER 3
/// tag in [accent], the signature effect and any extra [details].
class CharacterSignatureTile extends StatelessWidget {
  const CharacterSignatureTile({
    super.key,
    required this.character,
    required this.accent,
    this.details = const [],
  });

  final Character character;
  final Color accent;
  final List<Widget> details;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;
    return CharacterExpandableTile(
      key: const ValueKey('character-signature-tile'),
      iconBuilder: (size) => OrionAtlasSprite(
        art: OrionArt.characterSignature(character),
        size: Size.square(size),
      ),
      title: character.signatureName(l10n),
      tag: l10n.characterSignatureTier3,
      tagKey: const ValueKey('character-signature-tier'),
      accent: accent,
      children: [
        Text(
          character.signature.role(l10n),
          style: OrionTypography.prose(
            context,
            size: 10,
            color: uiTheme.textMuted,
          ),
        ),
        ...details,
      ],
    );
  }
}

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

import '../campaign/campaign_progress.dart';
import '../codex/codex_data.dart';
import '../l10n/character_text.dart';
import '../l10n/codex_text.dart';
import '../l10n/enemy_text.dart';
import '../l10n/l10n.dart';
import '../l10n/stage_modifier_text.dart';
import '../l10n/stage_text.dart';
import '../l10n/tower_text.dart';
import '../models/game_models.dart';
import '../util/format.dart';
import 'character_preview.dart';
import 'orion_atlas_sprite.dart';
import 'orion_surface.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';
import 'tower_stat_scale.dart';

class CodexView extends StatefulWidget {
  const CodexView({
    super.key,
    required this.progress,
    this.onBack,
    this.embeddedInMenuShell = false,
  });

  final CampaignProgress progress;

  final VoidCallback? onBack;
  final bool embeddedInMenuShell;

  @override
  State<CodexView> createState() => _CodexViewState();
}

/// The Codex tabs, in display order; the active one is tracked by index.
enum _CodexSection {
  characters,
  enemies,
  effects,
  stages;

  String tabLabel(AppLocalizations l10n) => switch (this) {
    characters => l10n.codexTabCharacters,
    enemies => l10n.codexTabEnemies,
    effects => l10n.codexTabEffects,
    stages => l10n.codexTabStages,
  };

  String searchLabel(AppLocalizations l10n) => switch (this) {
    characters => l10n.codexSearchCharacters,
    enemies => l10n.codexSearchEnemies,
    effects => l10n.codexSearchEffects,
    stages => l10n.codexSearchStages,
  };
}

class _CodexViewState extends State<CodexView> {
  int _section = 0;
  static const _sections = _CodexSection.values;
  Character? _selectedCharacter;
  EnemyArchetype? _selectedEnemy;
  bool? _previewPaused;
  final _characterGridKey = GlobalKey();
  final _enemyGridKey = GlobalKey();
  final _enemyDetailKey = GlobalKey();

  // One ScrollController per section so each section's scroll offset is
  // preserved independently when the player switches chips.
  late final List<ScrollController> _scrollControllers;
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();

  // The shell hosts the Codex by in-place view swap (no route of its own), so
  // the section lists must not store offsets in the app-long root route
  // bucket: a bucket scoped to this State keeps offsets across chip switches
  // within a visit but resets them when the Codex is reopened.
  final PageStorageBucket _pageStorageBucket = PageStorageBucket();

  @override
  void initState() {
    super.initState();
    _scrollControllers = [
      for (var i = 0; i < _sections.length; i++) ScrollController(),
    ];
  }

  @override
  void dispose() {
    for (final controller in _scrollControllers) {
      controller.dispose();
    }
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  // Only a different section clears the search: re-tapping the selected
  // chip keeps the query (and focus) so accidental taps lose nothing.
  // When leaving a searched section, reset its scroll offset so returning
  // to it starts at the top of the full list; unfiltered sections preserve
  // their scroll positions.
  void _selectSection(int index) {
    if (_section == index) return;
    FocusScope.of(context).unfocus();
    if (_searchController.text.isNotEmpty) {
      final controller = _scrollControllers[_section];
      if (controller.hasClients) controller.jumpTo(0);
    }
    setState(() {
      _section = index;
      _previewPaused = null;
      _searchController.clear();
    });
  }

  // One path for typed input and programmatic Clear (clear() never calls
  // onChanged): re-filter and reset the active section's scroll, guarding
  // against jumpTo while the controller has no clients.
  void _applySearchUpdate() {
    setState(() {});
    final controller = _scrollControllers[_section];
    if (controller.hasClients) controller.jumpTo(0);
  }

  void _selectCharacter(Character character) {
    if (_searchFocusNode.hasFocus) {
      _searchFocusNode.unfocus();
    }
    setState(() => _selectedCharacter = character);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _section != 0 || _selectedCharacter != character) {
        return;
      }
      final controller = _scrollControllers[0];
      final grid = _characterGridKey.currentContext?.findRenderObject();
      if (!controller.hasClients || grid is! RenderBox || !grid.hasSize) return;
      final viewport = RenderAbstractViewport.maybeOf(grid);
      if (viewport == null) return;
      final position = controller.position;
      final detailTop =
          viewport.getOffsetToReveal(grid, 0).offset + grid.size.height + 12;
      // The stage, its gap and the heading must all be visible, not just the
      // heading that used to lead the detail card.
      final bandHeight =
          14 +
          CharacterPreview.stageHeight(context) +
          12 +
          MediaQuery.textScalerOf(context).scale(20) +
          28;
      if (detailTop >= position.pixels &&
          detailTop + bandHeight <=
              position.pixels + position.viewportDimension) {
        return;
      }
      final target = detailTop.clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      final duration = orionMotionDuration(
        context,
        const Duration(milliseconds: 220),
      );
      if (duration == Duration.zero) {
        controller.jumpTo(target);
      } else {
        controller.animateTo(target, duration: duration, curve: Curves.easeOut);
      }
    });
  }

  void _selectEnemy(EnemyArchetype enemy) {
    setState(() => _selectedEnemy = enemy);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _revealEnemyDetail(enemy),
    );
  }

  void _revealEnemyDetail(EnemyArchetype enemy, {bool maySeek = true}) {
    if (!mounted || _section != 1 || _selectedEnemy != enemy) return;
    final controller = _scrollControllers[1];
    if (!controller.hasClients) return;
    final detail = _enemyDetailKey.currentContext?.findRenderObject();
    if (detail is! RenderBox || !detail.hasSize) {
      // The list may have discarded a detail far above the selected tile.
      final grid = _enemyGridKey.currentContext?.findRenderObject();
      if (!maySeek || grid is! RenderBox || !grid.hasSize) return;
      final viewport = RenderAbstractViewport.maybeOf(grid);
      if (viewport == null) return;
      final position = controller.position;
      final gridTop = viewport.getOffsetToReveal(grid, 0).offset;
      controller.jumpTo(
        (gridTop - 100).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
      );
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _revealEnemyDetail(enemy, maySeek: false),
      );
      return;
    }
    final viewport = RenderAbstractViewport.maybeOf(detail);
    if (viewport == null) return;
    final position = controller.position;
    final detailTop = viewport.getOffsetToReveal(detail, 0).offset;
    final headingHeight = MediaQuery.textScalerOf(context).scale(20) + 28;
    if (detailTop >= position.pixels &&
        detailTop + headingHeight <=
            position.pixels + position.viewportDimension) {
      return;
    }
    final target = detailTop.clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    final duration = orionMotionDuration(
      context,
      const Duration(milliseconds: 220),
    );
    if (duration == Duration.zero) {
      controller.jumpTo(target);
    } else {
      controller.animateTo(target, duration: duration, curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    return Material(
      color: uiTheme.voidBlack,
      child: Stack(
        children: [
          const Positioned.fill(child: _CodexBackdrop()),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, layoutConstraints) {
                // A Material drag handle is a ~48px root-overlay target
                // anchored ~40px below the caret. In full chrome the field
                // sits below the section chips, so the handle needs ~148px
                // of slot height to stay inside the shell child area; under
                // a keyboard-reduced viewport it would otherwise hang over
                // the tab bar and steal its taps. Collapsed chrome drops
                // the chip row and densifies the field so the caret sits
                // near the slot's top — the handles stay fully inside the
                // child area, visible and draggable.
                final collapsedChrome =
                    widget.embeddedInMenuShell &&
                    layoutConstraints.maxHeight < 148;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Compact chrome follows the app convention of clamping
                    // text scale; result cards below keep scaling fully. At
                    // keyboard-reduced heights the chrome cannot fit whole, so
                    // it scrolls inside its own slot rather than overflowing
                    // the column; at normal heights it takes exactly its
                    // natural height.
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: math.max(0, layoutConstraints.maxHeight - 8),
                      ),
                      child: SingleChildScrollView(
                        child: MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.15,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (!widget.embeddedInMenuShell)
                                Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Row(
                                    children: [
                                      if (widget.onBack != null)
                                        IconButton(
                                          tooltip: context.l10n.commonBack,
                                          onPressed: widget.onBack,
                                          icon: const Icon(Icons.arrow_back),
                                        ),
                                      const SizedBox(width: 8),
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            context.l10n.menuKickerCodex,
                                            style: OrionTypography.microLabel(
                                              size: 10,
                                              color: uiTheme.textMuted,
                                            ),
                                          ),
                                          OrionTitle(
                                            context.l10n.commonCodex,
                                            size: 19,
                                            color: uiTheme.textPrimary,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              // The chips join the field's tap region: mouse/stylus (and
                              // web touch) taps outside a TextField unfocus it on
                              // pointer-down, which would run before _selectSection's
                              // re-tap guard and steal focus from a no-op chip re-tap.
                              // Collapsed chrome omits the row entirely rather
                              // than stacking it below the field: field-only
                              // content cannot scroll, so the caret stays at
                              // the slot's top where its handles clear the
                              // tab bar.
                              if (!collapsedChrome)
                                TextFieldTapRegion(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: orionChipFill,
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: orionShelfEdge,
                                          width: 1.5,
                                        ),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(4),
                                        child: Row(
                                          children: [
                                            for (
                                              var i = 0;
                                              i < _sections.length;
                                              i++
                                            )
                                              Expanded(
                                                child: _CodexTab(
                                                  label: _sections[i].tabLabel(
                                                    context.l10n,
                                                  ),
                                                  selected: _section == i,
                                                  onTap: () =>
                                                      _selectSection(i),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              Padding(
                                padding: EdgeInsets.fromLTRB(
                                  8,
                                  collapsedChrome ? 0 : 8,
                                  8,
                                  0,
                                ),
                                child: TextField(
                                  controller: _searchController,
                                  focusNode: _searchFocusNode,
                                  onChanged: (_) => _applySearchUpdate(),
                                  decoration: InputDecoration(
                                    isDense: collapsedChrome,
                                    prefixIcon: const Icon(Icons.search),
                                    labelText: _sections[_section].searchLabel(
                                      context.l10n,
                                    ),
                                    suffixIcon: _searchController.text.isEmpty
                                        ? null
                                        : IconButton(
                                            tooltip: context.l10n.commonClear,
                                            onPressed: () {
                                              _searchController.clear();
                                              _applySearchUpdate();
                                            },
                                            icon: const Icon(Icons.clear),
                                          ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      // A user drag (dragDetails != null) unfocuses the search field
                      // immediately — on a clamping list with zero scroll extent the
                      // built-in onDrag dismissal never sees a scroll update.
                      child: PageStorage(
                        bucket: _pageStorageBucket,
                        child: NotificationListener<ScrollStartNotification>(
                          onNotification: (notification) {
                            if (notification.dragDetails != null) {
                              FocusScope.of(context).unfocus();
                            }
                            return false;
                          },
                          child: _body(),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _body() {
    final controller = _scrollControllers[_section];
    final query = _searchController.text;
    final l10n = context.l10n;
    List<Widget> children;
    switch (_section) {
      case 0:
        final characters = CodexData.characters
            .where((c) => codexMatches(query, c.searchTerms(l10n)))
            .toList();
        if (characters.isEmpty) {
          children = const [];
          break;
        }
        final detail = characters.firstWhere(
          (c) => c.character == _selectedCharacter,
          orElse: () => characters.first,
        );
        children = [
          _characterGrid(characters, detail.character),
          const SizedBox(height: 12),
          _characterDetail(detail, characters),
          ..._signatureIndex(characters, detail),
        ];
      case 1:
        final traits = CodexData.traits
            .where((tr) => codexMatches(query, tr.codexSearchTerms(l10n)))
            .toList();
        final enemies = CodexData.enemies
            .where((e) => codexMatches(query, e.searchTerms(l10n)))
            .toList();
        final enemyDetail = enemies.isEmpty
            ? null
            : enemies.firstWhere(
                (e) => e.archetype == _selectedEnemy,
                orElse: () => enemies.first,
              );
        children = [
          if (traits.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: OrionSurface(
                key: const ValueKey('codex-trait-glossary'),
                role: OrionSurfaceRole.card,
                radius: 14,
                child: Column(
                  children: [
                    for (final tr in traits)
                      _line(tr.label(l10n), tr.effect(l10n)),
                  ],
                ),
              ),
            ),
          // The divider only makes sense between the two groups.
          if (traits.isNotEmpty && enemies.isNotEmpty) const Divider(),
          if (enemyDetail != null) ...[
            _enemyDetail(enemyDetail),
            const SizedBox(height: 12),
            _enemyGrid(enemies, enemyDetail.archetype),
          ],
        ];
      case 2:
        final uiTheme = OrionUiTheme.of(context);
        children = [
          for (final ef in CodexData.effects.where(
            (ef) => codexMatches(query, ef.searchTerms(l10n)),
          ))
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: OrionSurface(
                role: OrionSurfaceRole.card,
                radius: 14,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ef.title(l10n),
                      style: OrionTypography.microLabel(
                        size: 11,
                        color: uiTheme.textMuted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ef.description(l10n),
                      style: OrionTypography.prose(
                        context,
                        size: 10,
                        color: uiTheme.textMuted,
                      ),
                    ),
                    if (ef.relatedCharacters.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        l10n.codexUsedBy(
                          ef.relatedCharacters
                              .map(
                                (member) => l10n.codexUsedByMember(
                                  member.displayName(l10n),
                                  member.signatureName(l10n),
                                ),
                              )
                              .join(l10n.commonListSeparator),
                        ),
                        style: OrionTypography.microLabel(
                          color: uiTheme.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ];
      default:
        children = [
          for (final s in CodexData.stagesFor(
            widget.progress,
          ).where((s) => codexMatches(query, s.searchTerms(l10n))))
            _stageCard(s),
        ];
    }
    // Zero results stay inside the same ListView (same key, controller and
    // always-scrollable drag behavior) rather than swapping in a Center.
    if (children.isEmpty) children = [_noMatches()];
    return Scrollbar(
      controller: controller,
      thumbVisibility: true,
      child: ListView(
        key: PageStorageKey<int>(_section),
        controller: controller,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        children: children,
      ),
    );
  }

  Widget _noMatches() {
    final uiTheme = OrionUiTheme.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      // Padded centered child, per spec: the message is not a list row.
      child: Center(
        child: Text(
          context.l10n.codexNoMatches(
            _sections[_section].tabLabel(context.l10n),
          ),
          style: OrionTypography.microLabel(color: uiTheme.textMuted),
        ),
      ),
    );
  }

  Widget _characterGrid(
    List<CodexCharacterEntry> characters,
    Character detailCharacter,
  ) {
    return Padding(
      key: _characterGridKey,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = _tileColumns(constraints.maxWidth, [
            for (final c in characters) c.label(context.l10n),
          ]);
          return Column(
            children: [
              for (var row = 0; row < characters.length; row += columns) ...[
                if (row > 0) const SizedBox(height: 8),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var col = 0; col < columns; col++) ...[
                        if (col > 0) const SizedBox(width: 8),
                        Expanded(
                          child: row + col < characters.length
                              ? _CodexTile(
                                  entry: characters[row + col],
                                  selected:
                                      characters[row + col].character ==
                                      detailCharacter,
                                  onSelect: () => _selectCharacter(
                                    characters[row + col].character,
                                  ),
                                )
                              : const SizedBox(height: 92),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _enemyGrid(List<CodexEnemyEntry> enemies, EnemyArchetype detailType) {
    return Padding(
      key: _enemyGridKey,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = _tileColumns(constraints.maxWidth, [
            for (final e in enemies) e.label(context.l10n),
          ]);
          return Column(
            children: [
              for (var row = 0; row < enemies.length; row += columns) ...[
                if (row > 0) const SizedBox(height: 8),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var col = 0; col < columns; col++) ...[
                        if (col > 0) const SizedBox(width: 8),
                        Expanded(
                          child: row + col < enemies.length
                              ? _EnemyTile(
                                  entry: enemies[row + col],
                                  selected:
                                      enemies[row + col].archetype ==
                                      detailType,
                                  onSelect: () => _selectEnemy(
                                    enemies[row + col].archetype,
                                  ),
                                )
                              : const SizedBox(height: 92),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  int _tileColumns(double maxWidth, List<String> labels) {
    final scaler = MediaQuery.textScalerOf(context);
    if (scaler.scale(10) <= 15) return 4;
    var widest = 0.0;
    final style = OrionTypography.microLabel(size: 10);
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    );
    try {
      for (final label in labels) {
        for (final word in label.split(' ')) {
          painter
            ..text = TextSpan(text: word, style: style)
            ..layout();
          if (painter.width > widest) widest = painter.width;
        }
      }
    } finally {
      painter.dispose();
    }
    const gap = 8;
    final tile = widest + 14;
    return ((maxWidth + gap) / (tile + gap)).floor().clamp(1, 4);
  }

  Widget _characterDetail(
    CodexCharacterEntry t,
    List<CodexCharacterEntry> characters,
  ) {
    final uiTheme = OrionUiTheme.of(context);
    final stats = t.baseStats;
    final scale = TowerStatScale.forType(t.character.style);
    final secondaryFill = scale.secondaryFill(stats);
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.5;
    final rankColor = t.character.rank.orionColor(uiTheme);
    final index = characters.indexWhere((c) => c.character == t.character);
    final previous = characters.length > 1
        ? characters[(index - 1) % characters.length]
        : null;
    final next = characters.length > 1
        ? characters[(index + 1) % characters.length]
        : null;
    final heading = Text(
      t.label(context.l10n).toUpperCase(),
      style: OrionTypography.readout(size: 20, color: uiTheme.textPrimary),
    );
    final rankLine = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: rankColor.withValues(alpha: .18),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: rankColor.withValues(alpha: .7)),
          ),
          child: Text(
            context.l10n.codexRank(t.character.rank.label),
            style: OrionTypography.microLabel(size: 10, color: rankColor),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            t.character.role(context.l10n),
            overflow: TextOverflow.ellipsis,
            maxLines: 2,
            style: OrionTypography.prose(
              context,
              size: 10,
              color: uiTheme.textMuted,
            ),
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: OrionSurface(
        role: OrionSurfaceRole.sheet,
        key: const ValueKey('codex-detail'),
        radius: 18,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            CharacterPreview(
              character: t.character,
              accent: uiTheme.systemCyan,
              initialPaused: _previewPaused,
              onPausedChanged: (paused) =>
                  setState(() => _previewPaused = paused),
              onPrevious: previous == null
                  ? null
                  : () => _selectCharacter(previous.character),
              onNext: next == null
                  ? null
                  : () => _selectCharacter(next.character),
            ),
            const SizedBox(height: 12),
            if (largeText) ...[
              heading,
              const SizedBox(height: 4),
              rankLine,
              const SizedBox(height: 8),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!largeText) ...[
                        heading,
                        const SizedBox(height: 4),
                        rankLine,
                      ],
                      const SizedBox(height: 4),
                      Text(
                        t.character.fullName(context.l10n),
                        style: OrionTypography.microLabel(
                          size: 10,
                          color: uiTheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  context.l10n.codexGold(stats.cost),
                  style: OrionTypography.readout(
                    size: 14,
                    color: uiTheme.creditGold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              t.character.bio(context.l10n),
              style: OrionTypography.prose(
                context,
                size: 10,
                color: uiTheme.textMuted,
              ),
            ),
            const SizedBox(height: 12),
            // Damage / Fire interval only when meaningful (drone bay has damage 0).
            if (stats.damage > 0)
              _statBar(
                context.l10n.inspectorStatDamage,
                number(stats.damage),
                scale.damageFill(stats),
                orionBarDamage,
              ),
            _statBar(
              context.l10n.codexStatFireRate,
              context.l10n.inspectorValueSeconds(cadence(stats.fireInterval)),
              scale.fireFill(stats),
              orionBarFire,
            ),
            _statBar(
              context.l10n.inspectorStatRange,
              number(stats.range),
              scale.rangeFill(stats),
              orionBarRange,
            ),
            if (secondaryFill != null)
              _statBar(
                _secondaryLabel(context.l10n, scale.secondaryMetric!),
                _secondaryValue(context.l10n, scale.secondaryMetric!, stats),
                secondaryFill,
                orionBarSecondary,
              ),
            const SizedBox(height: 8),
            _line(context.l10n.codexStatUpgradeCost, '${t.upgradeCost}'),
            for (final (k, v) in _specialtyLines(stats)) _line(k, v),
            const SizedBox(height: 12),
            Text(
              context.l10n.codexSignature,
              style: OrionTypography.microLabel(
                size: 10,
                color: uiTheme.textMuted,
              ),
            ),
            _signatureCard(
              t,
              t.signature,
              includeCoreLines: true,
              showOwner: false,
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _signatureIndex(
    List<CodexCharacterEntry> characters,
    CodexCharacterEntry detail,
  ) {
    final uiTheme = OrionUiTheme.of(context);
    final others = [
      for (final c in characters)
        if (c.character != detail.character) c,
    ];
    if (others.isEmpty) return const [];
    return [
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Text(
          context.l10n.codexAllSignatures,
          style: OrionTypography.microLabel(size: 10, color: uiTheme.textMuted),
        ),
      ),
      for (final c in others)
        _signatureCard(c, c.signature, includeCoreLines: false),
    ];
  }

  Widget _signatureCard(
    CodexCharacterEntry t,
    CodexSignatureEntry signature, {
    required bool includeCoreLines,
    bool showOwner = true,
  }) {
    final uiTheme = OrionUiTheme.of(context);
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.5;
    final art = OrionAtlasSprite(
      art: OrionArt.characterFace(t.character),
      size: const Size.square(34),
      cacheWidth: 112,
    );
    final cost = Text(
      context.l10n.codexGold(t.signatureCost),
      style: OrionTypography.readout(size: 14, color: uiTheme.creditGold),
    );
    final title = Text(
      showOwner
          ? context.l10n.codexSignatureOwner(
              t.character.signatureName(context.l10n),
              t.label(context.l10n),
            )
          : t.character.signatureName(context.l10n),
      style: OrionTypography.readout(size: 14, color: uiTheme.textPrimary),
    );
    final description = Text(
      signature.specialization.role(context.l10n),
      style: OrionTypography.prose(context, size: 10, color: uiTheme.textMuted),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: OrionSurface(
        role: OrionSurfaceRole.card,
        radius: 12,
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (largeText) ...[
              Row(children: [art, const Spacer(), cost]),
              const SizedBox(height: 8),
              title,
              description,
            ] else
              Row(
                children: [
                  art,
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [title, description],
                    ),
                  ),
                  const SizedBox(width: 8),
                  cost,
                ],
              ),
            if (includeCoreLines)
              for (final (k, v) in _specializationCoreLines(
                signature.specializedStats,
              ))
                _line(k, v),
            for (final (k, v) in _specialtyLines(signature.specializedStats))
              _line(k, v),
          ],
        ),
      ),
    );
  }

  Widget _statBar(String label, String value, double fill, Gradient barFill) {
    final uiTheme = OrionUiTheme.of(context);
    final labelWidget = Text(
      label,
      style: OrionTypography.microLabel(size: 10, color: uiTheme.textMuted),
    );
    final valueWidget = Text(
      value,
      textAlign: TextAlign.end,
      style: OrionTypography.readout(size: 12, color: uiTheme.textPrimary),
    );
    final bar = SizedBox(
      height: 8,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: orionPipEmpty,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: fill,
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: barFill,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
      ),
    );
    if (MediaQuery.textScalerOf(context).scale(1) > 1.5) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: labelWidget),
                const SizedBox(width: 8),
                valueWidget,
              ],
            ),
            const SizedBox(height: 4),
            bar,
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(width: 78, child: labelWidget),
          Expanded(child: bar),
          const SizedBox(width: 10),
          SizedBox(width: 44, child: valueWidget),
        ],
      ),
    );
  }

  static String _secondaryLabel(
    AppLocalizations l10n,
    TowerSecondaryMetric metric,
  ) => switch (metric) {
    TowerSecondaryMetric.chainCount => l10n.inspectorStatChain,
    TowerSecondaryMetric.pierceCount => l10n.inspectorStatPierce,
    TowerSecondaryMetric.slowDuration => l10n.inspectorStatSlow,
    TowerSecondaryMetric.splashRadius => l10n.inspectorStatSplash,
    TowerSecondaryMetric.corrosionDamagePerSecond =>
      l10n.inspectorStatCorrosion,
    TowerSecondaryMetric.droneDamage => l10n.inspectorStatDroneDamage,
  };

  static String _secondaryValue(
    AppLocalizations l10n,
    TowerSecondaryMetric metric,
    TowerStats s,
  ) => switch (metric) {
    TowerSecondaryMetric.chainCount => '${s.chainCount}',
    TowerSecondaryMetric.pierceCount => '${s.pierceCount}',
    TowerSecondaryMetric.slowDuration => l10n.inspectorValueSeconds(
      number(s.slowDuration),
    ),
    TowerSecondaryMetric.splashRadius => number(s.splashRadius),
    TowerSecondaryMetric.corrosionDamagePerSecond =>
      l10n.inspectorValuePerSecond(number(s.corrosionDamagePerSecond)),
    TowerSecondaryMetric.droneDamage => number(s.droneDamage),
  };

  // Core stats for a specialization card. Range always renders; Damage and
  // Fire interval render when meaningful (drone bay has damage 0). These are
  // the values a specialization's defining benefit often lives in (e.g. Pulse
  // Laser's 0.24s fire interval), which _specialtyLines omits.
  List<(String, String)> _specializationCoreLines(TowerStats s) {
    final l10n = context.l10n;
    final out = <(String, String)>[
      (l10n.inspectorStatRange, number(s.range)),
      if (s.damage > 0) ...[
        (l10n.inspectorStatDamage, number(s.damage)),
        (
          l10n.codexStatFireInterval,
          l10n.inspectorValueSeconds(cadence(s.fireInterval)),
        ),
      ],
    ];
    return out;
  }

  // Specialty rows render only when non-default (spec §8.1).
  List<(String, String)> _specialtyLines(TowerStats s) {
    final l10n = context.l10n;
    final out = <(String, String)>[];
    if (s.splashRadius > 0) {
      out.add((l10n.codexStatSplashRadius, number(s.splashRadius)));
    }
    if (s.slowMultiplier < 1) {
      out.add((
        l10n.inspectorStatSlow,
        l10n.codexForDuration(
          percent(1 - s.slowMultiplier),
          l10n.inspectorValueSeconds(number(s.slowDuration)),
        ),
      ));
    }
    if (s.pierceCount > 0) {
      out.add((l10n.inspectorStatPierce, '${s.pierceCount}'));
    }
    if (s.chainCount > 0) {
      out.add((
        l10n.inspectorStatChain,
        l10n.codexChainValue(s.chainCount, number(s.chainRange)),
      ));
    }
    if (s.corrosionDamagePerSecond > 0) {
      out.add((
        l10n.inspectorStatCorrosion,
        l10n.codexForDuration(
          l10n.inspectorValuePerSecond(number(s.corrosionDamagePerSecond)),
          l10n.inspectorValueSeconds(number(s.corrosionDuration)),
        ),
      ));
    }
    if (s.armorShred > 0) {
      out.add((l10n.codexStatArmorShred, percent(s.armorShred)));
    }
    if (s.fieldRadius > 0) {
      out.add((
        l10n.inspectorStatField,
        l10n.codexFieldValue(
          number(s.fieldRadius),
          number(s.fieldDuration),
          cadence(s.fieldTickInterval),
        ),
      ));
    }
    if (s.droneCount > 0) {
      out.add((
        l10n.inspectorStatDrones,
        l10n.codexDronesValue(
          s.droneCount,
          s.maxActiveDrones,
          number(s.droneDamage),
          cadence(s.droneAttackInterval),
          number(s.droneLifetime),
        ),
      ));
    }
    if (s.shieldDamageMultiplier != 1) {
      out.add((
        l10n.codexStatVsShield,
        l10n.codexMultiplier(decimal(s.shieldDamageMultiplier)),
      ));
    }
    if (s.armorDamageMultiplier != 1) {
      out.add((
        l10n.codexStatVsScrapPlated,
        l10n.codexMultiplier(decimal(s.armorDamageMultiplier)),
      ));
    }
    if (s.slowedDamageMultiplier != 1) {
      out.add((
        l10n.codexStatVsSlowed,
        l10n.codexMultiplier(number(s.slowedDamageMultiplier)),
      ));
    }
    // Spec-only amplifiers (prism split, cluster burst) — surfaced on the
    // relevant specialization cards (spec §8.1).
    if (s.prismSplitDamageMultiplier > 0) {
      out.add((
        l10n.codexStatPrismSplit,
        l10n.codexPrismSplitValue(percent(s.prismSplitDamageMultiplier)),
      ));
    }
    if (s.clusterBurstCount > 0) {
      out.add((l10n.codexStatClusterBurst, '${s.clusterBurstCount}'));
    }
    return out;
  }

  Widget _enemyDetail(CodexEnemyEntry e) {
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;
    final lines = <(String, String)>[
      (l10n.codexStatHealth, number(e.stats.health)),
      (l10n.codexStatSpeed, number(e.stats.speed)),
      (l10n.codexStatBaseDamage, '${e.stats.baseDamage}'),
      (l10n.codexStatReward, l10n.codexGold(e.stats.goldReward)),
      if (e.stats.shieldHealth > 0)
        (l10n.codexStatShield, number(e.stats.shieldHealth)),
      if (e.stats.armorReduction > 0)
        (l10n.codexStatArmor, percent(e.stats.armorReduction)),
      if (e.stats.regenPerSecond > 0)
        (
          l10n.codexStatRegen,
          l10n.inspectorValuePerSecond(number(e.stats.regenPerSecond)),
        ),
    ];
    return Padding(
      key: _enemyDetailKey,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: OrionSurface(
        role: OrionSurfaceRole.sheet,
        key: const ValueKey('codex-enemy-detail'),
        radius: 18,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              e.label(context.l10n).toUpperCase(),
              style: OrionTypography.readout(
                size: 20,
                color: uiTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                OrionAtlasSprite(
                  art: OrionArt.previewGroup(
                    WavePreviewGroup(
                      enemyCount: 1,
                      archetype: e.archetype,
                      traits: e.traits.toSet(),
                    ),
                  ),
                  size: const Size.square(56),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    e.roleDescription(context.l10n),
                    style: OrionTypography.prose(
                      context,
                      size: 10,
                      color: uiTheme.textMuted,
                    ),
                  ),
                ),
              ],
            ),
            if (e.traits.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 6,
                  children: [
                    for (final tr in e.traits) _badge(tr.label(context.l10n)),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            for (final (k, v) in lines) _line(k, v),
          ],
        ),
      ),
    );
  }

  Widget _stageCard(CodexStageEntry s) {
    final uiTheme = OrionUiTheme.of(context);
    final rewardLabel = s.stage.rewardLabel(
      context.l10n,
      isCleared: s.isCleared,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: OrionSurface(
        role: OrionSurfaceRole.card,
        radius: 14,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    context.l10n.codexStageTitle(
                      s.stage.name(context.l10n),
                      s.stage.mapLabel(context.l10n),
                    ),
                    style: OrionTypography.prose(
                      context,
                      size: 11,
                      color: uiTheme.textMuted,
                    ),
                  ),
                ),
                const Spacer(),
                _badge(_statusLabel(context.l10n, s.status)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              s.stage.isMainPath
                  ? context.l10n.codexStageMain(s.waveCount)
                  : context.l10n.codexStageSide(s.waveCount),
              style: OrionTypography.microLabel(color: uiTheme.textMuted),
            ),
            const SizedBox(height: 4),
            Text(
              s.stage.description(context.l10n),
              style: OrionTypography.prose(
                context,
                size: 10,
                color: uiTheme.textMuted,
              ),
            ),
            const SizedBox(height: 6),
            for (final row in modifierRows(context.l10n, s.modifiers))
              _line(row.title, row.description),
            // rewardLabel already prefixes uncleared rewards with
            // "Reward: " (and returns the bare amount when cleared), so render
            // it as a standalone label rather than a keyed row to avoid a
            // duplicated "Reward Reward: ..." string.
            if (rewardLabel != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 1),
                child: Text(
                  rewardLabel,
                  style: OrionTypography.microLabel(
                    size: 10,
                    color: uiTheme.textMuted,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _statusLabel(AppLocalizations l10n, StageProgressStatus s) =>
      switch (s) {
        StageProgressStatus.cleared => l10n.commonStatusCleared,
        StageProgressStatus.unlocked => l10n.codexStatusUnlocked,
        StageProgressStatus.locked => l10n.commonStatusLocked,
      };

  Widget _line(String key, String value) {
    final uiTheme = OrionUiTheme.of(context);
    final label = Text(
      key,
      style: OrionTypography.microLabel(size: 10, color: uiTheme.textMuted),
    );
    final detail = Text(
      value,
      style: OrionTypography.prose(context, size: 10, color: uiTheme.textMuted),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: MediaQuery.textScalerOf(context).scale(1) > 1.5
          ? Wrap(spacing: 8, children: [label, detail])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 120, child: label),
                Expanded(child: detail),
              ],
            ),
    );
  }

  Widget _badge(String text) {
    final uiTheme = OrionUiTheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        // panelRaised fills, frameSteel outlines: the pairing every other
        // filled chip in the UI uses (see next_wave_scanner.dart). frameSteel
        // is a border accent everywhere else, never a fill.
        color: uiTheme.panelRaised,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: uiTheme.frameSteel),
      ),
      child: Text(
        text,
        style: OrionTypography.microLabel(color: uiTheme.textMuted),
      ),
    );
  }
}

class _CodexBackdrop extends StatelessWidget {
  const _CodexBackdrop();

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: uiTheme.voidBlack),
        Opacity(
          opacity: 0.35,
          child: Image.asset(
            'assets/images/reactor_rim_ui/backdrops/map-room.png',
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            excludeFromSemantics: true,
            errorBuilder: (context, error, stackTrace) =>
                const SizedBox.shrink(),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(gradient: orionCodexScrim),
        ),
      ],
    );
  }
}

class _CodexTab extends StatefulWidget {
  const _CodexTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_CodexTab> createState() => _CodexTabState();
}

class _CodexTabState extends State<_CodexTab> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    return InkWell(
      onFocusChange: (focused) => setState(() => _focused = focused),
      onTap: widget.onTap,
      borderRadius: BorderRadius.circular(10),
      child: Semantics(
        button: true,
        selected: widget.selected,
        inMutuallyExclusiveGroup: true,
        label: widget.label,
        child: ExcludeSemantics(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: widget.selected ? orionSecondaryFill : null,
              borderRadius: BorderRadius.circular(10),
              border: _focused
                  ? Border.all(color: uiTheme.systemCyan, width: 1.5)
                  : null,
              boxShadow: widget.selected
                  ? const [
                      BoxShadow(color: orionSecondaryLip, offset: Offset(0, 3)),
                    ]
                  : null,
            ),
            child: SizedBox(
              height: 48,
              child: Center(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OrionTypography.microLabel(
                    size: 10,
                    color: widget.selected
                        ? orionSecondaryInk
                        : uiTheme.textMuted,
                  ).copyWith(shadows: widget.selected ? const [] : null),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CodexCardTile extends StatefulWidget {
  const _CodexCardTile({
    required this.tileKey,
    required this.label,
    required this.selected,
    required this.onSelect,
    required this.padding,
    required this.child,
  });

  final Key tileKey;
  final String label;
  final bool selected;
  final VoidCallback onSelect;
  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  State<_CodexCardTile> createState() => _CodexCardTileState();
}

class _CodexCardTileState extends State<_CodexCardTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    return InkWell(
      onFocusChange: (focused) => setState(() => _focused = focused),
      onTap: widget.onSelect,
      borderRadius: BorderRadius.circular(12),
      child: Semantics(
        button: true,
        selected: widget.selected,
        label: widget.label,
        child: ExcludeSemantics(
          child: ConstrainedBox(
            key: widget.tileKey,
            constraints: const BoxConstraints(minHeight: 92),
            child: Stack(
              children: [
                const Positioned.fill(
                  child: OrionSurface(
                    role: OrionSurfaceRole.card,
                    radius: 12,
                    padding: EdgeInsets.zero,
                    child: SizedBox.expand(),
                  ),
                ),
                if (widget.selected)
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: uiTheme.systemCyan,
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: uiTheme.systemCyan.withValues(alpha: .35),
                            blurRadius: 16,
                          ),
                        ],
                      ),
                    ),
                  ),
                if (_focused)
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: uiTheme.systemViolet,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                Padding(padding: widget.padding, child: widget.child),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CodexTile extends StatelessWidget {
  const _CodexTile({
    required this.entry,
    required this.selected,
    required this.onSelect,
  });

  final CodexCharacterEntry entry;
  final bool selected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final rankColor = entry.character.rank.orionColor(uiTheme);
    return _CodexCardTile(
      tileKey: ValueKey('codex-tile-${entry.character.name}'),
      label: entry.label(context.l10n),
      selected: selected,
      onSelect: onSelect,
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              entry.character.rank.label,
              style: OrionTypography.microLabel(size: 10, color: rankColor),
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: OrionAtlasSprite(
              art: OrionArt.characterFace(entry.character),
              size: const Size.square(46),
              cacheWidth: 112,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            entry.label(context.l10n),
            textAlign: TextAlign.center,
            style: OrionTypography.microLabel(
              size: 10,
              color: selected ? uiTheme.systemCyan : uiTheme.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _EnemyTile extends StatelessWidget {
  const _EnemyTile({
    required this.entry,
    required this.selected,
    required this.onSelect,
  });

  final CodexEnemyEntry entry;
  final bool selected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final traitArts = [
      for (final tr in entry.traits) OrionArt.trait(tr),
    ].nonNulls.toList();
    return _CodexCardTile(
      tileKey: ValueKey('codex-enemy-tile-${entry.archetype.name}'),
      label: entry.label(context.l10n),
      selected: selected,
      onSelect: onSelect,
      // A tile is about 70 logical pixels wide inside its padding: seven
      // full-width characters ("精鋭ウォーカー") need the extra few pixels.
      padding: EdgeInsets.symmetric(
        horizontal: OrionTypography.isCjk(context) ? 4 : 8,
        vertical: 8,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: OrionAtlasSprite(
              art: OrionArt.previewGroup(
                WavePreviewGroup(
                  enemyCount: 1,
                  archetype: entry.archetype,
                  traits: entry.traits.toSet(),
                ),
              ),
              size: const Size.square(46),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            entry.label(context.l10n),
            textAlign: TextAlign.center,
            style: OrionTypography.prose(
              context,
              size: 10,
              color: selected ? uiTheme.systemCyan : uiTheme.textMuted,
            ),
          ),
          if (traitArts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 4,
                children: [
                  for (final art in traitArts)
                    OrionAtlasSprite(art: art, size: const Size.square(14)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

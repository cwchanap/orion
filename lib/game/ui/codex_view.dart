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
import '../models/game_models.dart';
import '../util/format.dart';
import 'character_detail_parts.dart';
import 'character_preview.dart';
import 'orion_atlas_sprite.dart';
import 'orion_scroll_view.dart';
import 'orion_surface.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';

class CodexView extends StatefulWidget {
  const CodexView({
    super.key,
    required this.progress,
    this.onBack,
    this.embeddedInMenuShell = false,
    this.onDetailChanged,
  });

  final CampaignProgress progress;

  final VoidCallback? onBack;
  final bool embeddedInMenuShell;

  /// Reports the member whose detail is open, or null on the gallery. Called
  /// from the handlers that change it, never from build or dispose.
  final ValueChanged<Character?>? onDetailChanged;

  @override
  State<CodexView> createState() => _CodexViewState();
}

/// Side padding of a gallery tile's name band.
const _tileBandPadding = 4.0;

/// Stops gallery tiles from growing into cropped faces on wide windows.
const _tileMaxHeight = 240.0;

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

  IconData get icon => switch (this) {
    characters => Icons.people_outline_rounded,
    // Material has no skull.
    enemies => Icons.pest_control_rounded,
    effects => Icons.auto_awesome_outlined,
    stages => Icons.map_outlined,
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

  /// The member whose detail is open — null shows the gallery.
  Character? _openMember;

  /// The tile that opened the detail, which takes focus again on the way back.
  Character? _originMember;
  final _originFocusNode = FocusNode();
  EnemyArchetype? _selectedEnemy;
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
    _originFocusNode.dispose();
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

  void _setOpenMember(Character? member) {
    if (_searchFocusNode.hasFocus) {
      _searchFocusNode.unfocus();
    }
    // The detail's arrows move between members but keep the same way back.
    if (_openMember == null) _originMember = member;
    setState(() => _openMember = member);
    widget.onDetailChanged?.call(member);
    if (member == null) {
      // Once the gallery is back, so a keyboard user keeps their place.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _originFocusNode.requestFocus();
      });
    }
  }

  /// The members matching the query, in roster order: the gallery's tiles and
  /// the set the detail's arrows cycle.
  List<CodexCharacterEntry> _visibleCharacters() => [
    for (final entry in CodexData.characters)
      if (codexMatches(_searchController.text, entry.searchTerms(context.l10n)))
        entry,
  ];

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
    final open = _openMember;
    return PopScope(
      canPop: open == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && mounted) _setOpenMember(null);
      },
      child: Material(
        color: uiTheme.voidBlack,
        child: Stack(
          children: [
            const Positioned.fill(child: _CodexBackdrop()),
            SafeArea(child: open == null ? _gallery() : _detail(open)),
          ],
        ),
      ),
    );
  }

  Widget _gallery() {
    final uiTheme = OrionUiTheme.of(context);
    return LayoutBuilder(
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
            widget.embeddedInMenuShell && layoutConstraints.maxHeight < 148;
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
                                crossAxisAlignment: CrossAxisAlignment.start,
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
                            // Keeps the cards clear of the shell's top bar.
                            padding: EdgeInsets.fromLTRB(
                              8,
                              widget.embeddedInMenuShell ? 8 : 0,
                              8,
                              0,
                            ),
                            child: Row(
                              spacing: 6,
                              children: [
                                for (var i = 0; i < _sections.length; i++)
                                  Expanded(
                                    child: _CodexTab(
                                      icon: _sections[i].icon,
                                      label: _sections[i].tabLabel(
                                        context.l10n,
                                      ),
                                      selected: _section == i,
                                      onTap: () => _selectSection(i),
                                    ),
                                  ),
                              ],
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
    );
  }

  Widget _body() {
    final controller = _scrollControllers[_section];
    final query = _searchController.text;
    final l10n = context.l10n;
    List<Widget> children;
    switch (_section) {
      case 0:
        final characters = _visibleCharacters();
        children = [if (characters.isNotEmpty) _characterGrid(characters)];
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

  Widget _characterGrid(List<CodexCharacterEntry> characters) {
    const gap = 8.0;
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;
    final compact = isCompactViewport(context);
    final nameStyle = OrionTypography.readout(
      size: 13,
      color: uiTheme.textPrimary,
    );
    // Every member's name, so the columns do not change while searching.
    final widestName = _widestWord([
      for (final member in Character.values) member.displayName(l10n),
    ], nameStyle);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Four across whenever every name fits its band whole; otherwise
          // fewer, wider tiles in Camp's shape.
          final columns =
              ((constraints.maxWidth + gap) /
                      (widestName + _tileBandPadding * 2 + gap))
                  .floor()
                  .clamp(1, 4);
          final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
          final ratio = columns < 4
              ? 0.79
              : compact
              ? 0.58
              : 0.46;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var row = 0; row < characters.length; row += columns) ...[
                if (row > 0) const SizedBox(height: gap),
                Row(
                  spacing: gap,
                  children: [
                    for (final entry in characters.skip(row).take(columns))
                      SizedBox(
                        width: width,
                        height: math.min(width / ratio, _tileMaxHeight),
                        child: _characterTile(entry.character, nameStyle),
                      ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _characterTile(Character character, TextStyle nameStyle) {
    final l10n = context.l10n;
    final name = character.displayName(l10n);
    return CharacterFaceTile(
      key: ValueKey('codex-tile-${character.name}'),
      character: character,
      focusNode: character == _originMember ? _originFocusNode : null,
      semanticsLabel: l10n.codexTileSemantics(name, character.rank.label),
      onTap: () => _setOpenMember(character),
      // The mockup crops a little higher than Camp: 35% against 40%.
      faceAlignmentY: -0.3,
      footer: Container(
        key: const ValueKey('codex-tile-band'),
        constraints: const BoxConstraints(minHeight: 30),
        padding: const EdgeInsets.symmetric(
          horizontal: _tileBandPadding,
          vertical: 4,
        ),
        alignment: Alignment.center,
        child: Text(name, textAlign: TextAlign.center, style: nameStyle),
      ),
    );
  }

  /// The width of the widest space-separated word in [labels] as it is drawn
  /// here: [style] merged with the ambient text style, at the ambient scale.
  double _widestWord(List<String> labels, TextStyle style) {
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );
    final merged = DefaultTextStyle.of(context).style.merge(style);
    var widest = 0.0;
    try {
      for (final label in labels) {
        for (final word in label.split(' ')) {
          painter
            ..text = TextSpan(text: word, style: merged)
            ..layout();
          widest = math.max(widest, painter.width);
        }
      }
    } finally {
      painter.dispose();
    }
    return widest;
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

  Widget _detail(Character member) {
    final uiTheme = OrionUiTheme.of(context);
    final entry = CodexData.characterFor(member);
    final visible = _visibleCharacters();
    final index = visible.indexWhere((c) => c.character == member);
    final canCycle = visible.length > 1 && index >= 0;
    final previous = canCycle ? visible[(index - 1) % visible.length] : null;
    final next = canCycle ? visible[(index + 1) % visible.length] : null;
    final signatureStats = entry.signature.specializedStats;
    final gap = isCompactViewport(context) ? 8.0 : 12.0;
    return Column(
      key: const ValueKey('codex-detail'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CharacterDetailHeader(
          title: context.l10n.commonCodex,
          onBack: () => _setOpenMember(null),
          actions: [_levelChip()],
        ),
        Expanded(
          child: DecoratedBox(
            decoration: const BoxDecoration(gradient: orionCampInfoFill),
            child: OrionScrollView(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CharacterPreview(
                    character: member,
                    accent: uiTheme.systemCyan,
                    onPrevious: previous == null
                        ? null
                        : () => _setOpenMember(previous.character),
                    onNext: next == null
                        ? null
                        : () => _setOpenMember(next.character),
                  ),
                  SizedBox(height: gap),
                  CharacterIdentityHeader(character: member),
                  SizedBox(height: gap),
                  CharacterStatStrip(
                    character: member,
                    stats: entry.baseStats,
                    accent: uiTheme.systemCyan,
                  ),
                  SizedBox(height: gap),
                  CharacterSignatureTile(
                    character: member,
                    accent: uiTheme.systemCyan,
                    details: [
                      const SizedBox(height: 8),
                      for (final (key, value) in [
                        ..._specializationCoreLines(signatureStats),
                        ..._specialtyLines(signatureStats),
                      ])
                        _line(key, value),
                    ],
                  ),
                  SizedBox(height: gap),
                  _profileTile(entry),
                  SizedBox(height: gap),
                  _costRow(entry),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// The detail always shows level-one values, never the owned level.
  Widget _levelChip() {
    final uiTheme = OrionUiTheme.of(context);
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: context.l10n.codexLevelSemantics(1),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: Container(
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: orionChipFill,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: orionPanelEdge, width: 1.5),
          ),
          child: Text(
            'Lv 1',
            style: OrionTypography.readout(
              size: 14,
              color: uiTheme.textPrimary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _profileTile(CodexCharacterEntry entry) {
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;
    final member = entry.character;
    return CharacterExpandableTile(
      key: const ValueKey('codex-profile-tile'),
      iconBuilder: (size) => OrionAtlasSprite(
        art: OrionArt.characterFace(member),
        size: Size.square(size),
        cacheWidth: 112,
      ),
      title: l10n.codexProfile,
      children: [
        Text(
          member.bio(l10n),
          style: OrionTypography.prose(
            context,
            size: 10,
            color: uiTheme.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        for (final (key, value) in _specialtyLines(entry.baseStats))
          _line(key, value),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => showCharacterPortraitDialog(context, member),
            icon: const Icon(Icons.person_outline_rounded),
            label: Text(l10n.codexViewPortrait),
          ),
        ),
      ],
    );
  }

  /// Battle-gold prices. The hexagon is the battle HUD's gold icon, so they
  /// cannot be read as Scrip.
  Widget _costRow(CodexCharacterEntry entry) {
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;
    final compact = isCompactViewport(context);
    final labelStyle = OrionTypography.microLabel(
      size: compact ? 10 : 11,
      color: uiTheme.textMuted,
    );
    final amountStyle = OrionTypography.readout(
      size: compact ? 17 : 20,
      color: uiTheme.creditGold,
    );
    const iconSize = 16.0;
    const iconGap = 4.0;
    final costs = [
      ('deploy', l10n.codexCostDeploy, entry.deployCost),
      ('tier2', l10n.codexCostTier(2), entry.upgradeCost),
      ('tier3', l10n.codexCostTier(3), entry.signatureCost),
    ];
    return CharacterCellRow(
      key: const ValueKey('codex-cost-row'),
      lines: [
        for (final (_, label, amount) in costs) ...[
          (label.toUpperCase(), labelStyle, 0),
          ('$amount', amountStyle, iconSize + iconGap),
        ],
      ],
      cells: [
        for (final (key, label, amount) in costs)
          Semantics(
            key: ValueKey('codex-cost-$key'),
            container: true,
            excludeSemantics: true,
            label: l10n.codexCostSemantics(label, amount),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: characterCellPadding,
                vertical: 10,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label.toUpperCase(),
                    textAlign: TextAlign.center,
                    style: labelStyle,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: iconGap,
                    children: [
                      Icon(
                        Icons.hexagon,
                        size: iconSize,
                        color: uiTheme.creditGold,
                      ),
                      Text('$amount', style: amountStyle),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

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
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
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
    final compact = isCompactViewport(context);
    final foreground = widget.selected ? orionSecondaryInk : uiTheme.textMuted;
    return InkWell(
      onFocusChange: (focused) => setState(() => _focused = focused),
      onTap: widget.onTap,
      borderRadius: BorderRadius.circular(12),
      child: Semantics(
        button: true,
        selected: widget.selected,
        inMutuallyExclusiveGroup: true,
        label: widget.label,
        child: ExcludeSemantics(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: widget.selected ? null : orionChipFill,
              gradient: widget.selected ? orionSecondaryFill : null,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _focused ? uiTheme.textPrimary : orionShelfEdge,
                width: 1.5,
              ),
              boxShadow: widget.selected
                  ? const [
                      BoxShadow(color: orionSecondaryLip, offset: Offset(0, 3)),
                    ]
                  : null,
            ),
            child: SizedBox(
              height: compact ? 48 : 56,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(widget.icon, size: 18, color: foreground),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        style: OrionTypography.microLabel(
                          size: 10,
                          color: foreground,
                        ).copyWith(shadows: widget.selected ? const [] : null),
                      ),
                    ),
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

class _EnemyTile extends StatefulWidget {
  const _EnemyTile({
    required this.entry,
    required this.selected,
    required this.onSelect,
  });

  final CodexEnemyEntry entry;
  final bool selected;
  final VoidCallback onSelect;

  @override
  State<_EnemyTile> createState() => _EnemyTileState();
}

class _EnemyTileState extends State<_EnemyTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final selected = widget.selected;
    final uiTheme = OrionUiTheme.of(context);
    final traitArts = [
      for (final tr in entry.traits) OrionArt.trait(tr),
    ].nonNulls.toList();
    // A tile is about 70 logical pixels wide inside its padding: seven
    // full-width characters ("精鋭ウォーカー") need the extra few pixels.
    final padding = EdgeInsets.symmetric(
      horizontal: OrionTypography.isCjk(context) ? 4 : 8,
      vertical: 8,
    );
    final content = Column(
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
    );
    return InkWell(
      onFocusChange: (focused) => setState(() => _focused = focused),
      onTap: widget.onSelect,
      borderRadius: BorderRadius.circular(12),
      child: Semantics(
        button: true,
        selected: selected,
        label: entry.label(context.l10n),
        child: ExcludeSemantics(
          child: ConstrainedBox(
            key: ValueKey('codex-enemy-tile-${entry.archetype.name}'),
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
                if (selected)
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
                Padding(padding: padding, child: content),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

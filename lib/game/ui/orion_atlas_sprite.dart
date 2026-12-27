import 'dart:async';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame/sprite.dart' show SpriteSheet;
import 'package:flame/flame.dart';
import 'package:flame/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../assets/game_boss_sheet.dart';
import '../assets/game_sprite_sheet.dart';
import '../assets/game_tower_variety_sheet.dart';
import '../campaign/campaign_progress.dart';
import '../campaign/orion_campaign.dart';
import '../campaign/stage_definition.dart';
import '../l10n/character_text.dart';
import '../l10n/enemy_text.dart';
import '../l10n/l10n.dart';
import '../l10n/stage_text.dart';
import '../l10n/tower_text.dart';
import '../models/game_models.dart';

/// Spoken description of a piece of art, resolved per build so it follows the
/// active language (descriptors are process-lifetime singletons).
typedef OrionArtLabel = String Function(AppLocalizations l10n);

typedef OrionSourceRectResolver =
    ui.Rect Function({required double imageWidth, required double imageHeight});

enum OrionStageArtCrop { briefingWide, mapSquare }

enum OrionSceneArt {
  worldMap,
  camp,
  missionReport,
  commandCenter,
  winterClearing,
}

@immutable
final class OrionArtDescriptor {
  const OrionArtDescriptor({
    required this.fileName,
    required this.sourceRectFor,
    required this.semanticLabel,
    required this.fallbackIcon,
    this.filterQuality = FilterQuality.none,
  });

  final String fileName;
  final OrionSourceRectResolver sourceRectFor;
  final OrionArtLabel semanticLabel;
  final IconData fallbackIcon;
  final FilterQuality filterQuality;

  /// Memoised so repeated builds share one decode — with a bounded retry.
  ///
  /// A plain `late final` cached a *failed* load for the process lifetime, so
  /// one transient decode failure left that art permanently replaced by its
  /// fallback icon with no retry. It also made rendering order-dependent: the
  /// first widget to touch a descriptor with a cold cache poisoned it for
  /// everything after, which is how scene fixtures came to capture empty
  /// panels while still passing (1f's capture wrote 481KB run alone and 38KB
  /// run inside its own file).
  ///
  /// Failures therefore drop the memo so the next build retries — but only
  /// up to [_maxAttempts]. Once exhausted, the failed future stays cached:
  /// a permanently missing asset renders its fallback icon instead of paying
  /// another `Flame.images.load` on every `OrionAtlasSprite` build.
  ///
  /// The memo is static because this class is `@immutable`; descriptors are
  /// process-lifetime singletons held in [OrionArt]'s maps, so keying on the
  /// instance is equivalent to an instance field.
  static final Map<OrionArtDescriptor, Future<Sprite>> _pending =
      <OrionArtDescriptor, Future<Sprite>>{};

  /// Consecutive load failures per descriptor; drives the retry cap.
  static final Map<OrionArtDescriptor, int> _failures =
      <OrionArtDescriptor, int>{};

  /// How many failed load attempts a descriptor retries before its failed
  /// future is kept. Bounds `Flame.images.load` calls for missing assets
  /// while still recovering from a transient decode failure.
  static const int _maxAttempts = 3;

  /// Forgets every memoised load.
  ///
  /// Needed by tests, not by the app. Under the test binding a decode started
  /// with a cold cache can never complete — `FakeAsync` does not run the real
  /// engine work — and that permanently-pending future is what gets memoised.
  /// Any later test in the same process then inherits it and renders the empty
  /// branch no matter how carefully it warms the cache first. That is how the
  /// scene fixtures came to capture blank panels while passing: 1f's capture
  /// wrote 481KB run alone and 38KB run inside its own file.
  @visibleForTesting
  static void resetSpriteCache() {
    _pending.clear();
    _failures.clear();
  }

  Future<Sprite> get sprite {
    final pending = _pending[this];
    if (pending != null) {
      return pending;
    }
    final future = _loadSprite();
    _pending[this] = future;
    // Below the cap, drop the memo on failure so the next build retries a
    // transient load rather than inheriting the error forever; at the cap,
    // keep it so builds reuse the failure instead of reloading every frame.
    // Completions that arrive after the memo moved on — a load still in
    // flight across resetSpriteCache(), or across a retry that replaced it —
    // belong to a prior cache generation: they must not touch this
    // generation's failure count, so both callbacks bail unless the memo
    // still names this future.
    // The listener handles the error and returns normally: rethrowing here
    // would leave *its* derived future unhandled, which the test binding
    // reports as an uncaught error. The error still reaches the
    // FutureBuilder through `future` itself.
    unawaited(
      future.then<void>(
        (_) {
          if (_pending[this] != future) {
            return;
          }
          _failures.remove(this);
        },
        onError: (Object _, StackTrace _) {
          if (_pending[this] != future) {
            return;
          }
          final failures = (_failures[this] ?? 0) + 1;
          _failures[this] = failures;
          if (failures < _maxAttempts) {
            _pending.remove(this);
          }
        },
      ),
    );
    return future;
  }

  Future<Sprite> _loadSprite() async {
    final image = await Flame.images.load(fileName);
    final source = sourceRectFor(
      imageWidth: image.width.toDouble(),
      imageHeight: image.height.toDouble(),
    );
    return Sprite(
      image,
      srcPosition: Vector2(source.left, source.top),
      srcSize: Vector2(source.width, source.height),
    );
  }
}

abstract final class OrionArt {
  static final Map<TowerType, OrionArtDescriptor> _towers = Map.unmodifiable({
    for (final type in TowerType.values) type: _towerDescriptor(type),
  });

  static final Map<BossSprite, OrionArtDescriptor> _bosses = Map.unmodifiable({
    for (final boss in GameBalance.bosses)
      boss.sprite: OrionArtDescriptor(
        fileName: GameBossSheet.fileName,
        sourceRectFor: ({required imageWidth, required imageHeight}) =>
            GameBossSheet.sourceRectFor(
              boss.sprite,
              imageWidth: imageWidth,
              imageHeight: imageHeight,
            ),
        semanticLabel: (l10n) => l10n.artBoss(boss.name(l10n)),
        fallbackIcon: Icons.warning_amber_rounded,
      ),
  });

  /// Per-member HPA-924 art: full-size 1024x1536 portraits and transparent
  /// 512x512 full-body chibis under `characters/{character.name}/`. Both are
  /// whole-frame descriptors — the approved frames ship no extra margin to
  /// crop away.
  static final Map<Character, OrionArtDescriptor> _characterPortraits =
      Map.unmodifiable({
        for (final character in Character.values)
          character: OrionArtDescriptor(
            fileName: 'characters/${character.name}/portrait.png',
            sourceRectFor: _fullRectFor,
            semanticLabel: (l10n) =>
                l10n.artPortrait(character.displayName(l10n)),
            fallbackIcon: Icons.person,
            filterQuality: FilterQuality.medium,
          ),
      });

  static final Map<Character, OrionArtDescriptor> _characterChibis =
      Map.unmodifiable({
        for (final character in Character.values)
          character: OrionArtDescriptor(
            fileName: 'characters/${character.name}/chibi.png',
            sourceRectFor: _fullRectFor,
            semanticLabel: (l10n) => l10n.artChibi(character.displayName(l10n)),
            fallbackIcon: Icons.person_outline,
            filterQuality: FilterQuality.medium,
          ),
      });

  /// Per-member HPA-1172 attack grids: canonical whole-image 1024x1024
  /// descriptors under `characters/{character.name}/attack.png`. The
  /// descriptor reuses the chibi's label and fallback because each grid cell
  /// is the chibi's own canvas at half scale, and the frames are consumed by
  /// board components through [OrionArt.sliceAttackFrames] — never through
  /// [OrionAtlasSprite].
  static final Map<Character, OrionArtDescriptor> _characterAttacks =
      Map.unmodifiable({
        for (final character in Character.values)
          character: OrionArtDescriptor(
            fileName: 'characters/${character.name}/attack.png',
            sourceRectFor: _fullRectFor,
            semanticLabel: (l10n) => l10n.artChibi(character.displayName(l10n)),
            fallbackIcon: Icons.person_outline,
            filterQuality: FilterQuality.medium,
          ),
      });

  /// Attack grid geometry (HPA-1172 design §2): 4x4 cells of 256 px on a
  /// 1024 px image, read row-major.
  static const int _attackGridSide = 1024;
  static const int _attackGridColumns = 4;
  static const int _attackGridRows = 4;

  /// 512x512 opaque square face thumbnails under
  /// `characters/{character.name}/face.png` — the square-identity art for
  /// dock cards, squad tokens, inspector avatar, scanner and Codex tiles.
  static final Map<Character, OrionArtDescriptor> _characterFaces =
      Map.unmodifiable({
        for (final character in Character.values)
          character: OrionArtDescriptor(
            fileName: 'characters/${character.name}/face.png',
            sourceRectFor: _fullRectFor,
            semanticLabel: (l10n) => l10n.artFace(character.displayName(l10n)),
            fallbackIcon: Icons.face_outlined,
            filterQuality: FilterQuality.medium,
          ),
      });

  /// Shared HPA-999 signature sheet: a 4x3 grid of edge-to-edge cells in
  /// [Character.values] (Codex) order, so cell index == `character.index`.
  static final Map<Character, OrionArtDescriptor> _characterSignatures =
      Map.unmodifiable({
        for (final character in Character.values)
          character: OrionArtDescriptor(
            fileName: 'reactor_rim_ui/signatures/signature-sheet.png',
            sourceRectFor: ({required imageWidth, required imageHeight}) {
              final cellWidth = imageWidth / 4;
              final cellHeight = imageHeight / 3;
              final index = character.index;
              return ui.Rect.fromLTWH(
                (index % 4) * cellWidth,
                (index ~/ 4) * cellHeight,
                cellWidth,
                cellHeight,
              );
            },
            semanticLabel: (l10n) => character.signatureName(l10n),
            fallbackIcon: Icons.auto_awesome_rounded,
            filterQuality: FilterQuality.medium,
          ),
      });

  static final OrionArtDescriptor _basicDrone = OrionArtDescriptor(
    fileName: GameSpriteSheet.fileName,
    sourceRectFor: ({required imageWidth, required imageHeight}) =>
        GameSpriteSheet.sourceRectFor(
          GameSprite.basicDroneEnemy,
          imageWidth: imageWidth,
          imageHeight: imageHeight,
        ),
    semanticLabel: (l10n) =>
        l10n.artThreat(EnemyArchetype.basicDrone.label(l10n)),
    fallbackIcon: Icons.smart_toy_outlined,
  );

  static final OrionArtDescriptor _heavyDrone = OrionArtDescriptor(
    fileName: GameSpriteSheet.fileName,
    sourceRectFor: ({required imageWidth, required imageHeight}) =>
        GameSpriteSheet.sourceRectFor(
          GameSprite.heavyDroneEnemy,
          imageWidth: imageWidth,
          imageHeight: imageHeight,
        ),
    semanticLabel: (l10n) =>
        l10n.artThreat(EnemyArchetype.heavyDrone.label(l10n)),
    fallbackIcon: Icons.smart_toy,
  );

  static final OrionArtDescriptor _armorIndicator = _varietyDescriptor(
    GameTowerVarietySprite.armorIndicator,
    semanticLabel: (l10n) => l10n.artTrait(EnemyTrait.armored.label(l10n)),
    fallbackIcon: Icons.shield_outlined,
  );

  static final OrionArtDescriptor _shieldIndicator = _varietyDescriptor(
    GameTowerVarietySprite.shieldIndicator,
    semanticLabel: (l10n) => l10n.artTrait(EnemyTrait.shielded.label(l10n)),
    fallbackIcon: Icons.shield,
  );

  static final OrionArtDescriptor _regenIndicator = _varietyDescriptor(
    GameTowerVarietySprite.regenIndicator,
    semanticLabel: (l10n) => l10n.artTrait(EnemyTrait.regen.label(l10n)),
    fallbackIcon: Icons.autorenew,
  );

  /// Aspect of the briefingWide hero crop; drives both the sprite crop and
  /// the briefing sheet's full-bleed AspectRatio band.
  static const double briefingHeroAspect = 1.6;

  /// True pixel size of the 512x1110 camp/flare backdrop art. Feeding the
  /// square 640 box instead letterboxes [Flame]'s contain-scaled
  /// [SpriteWidget] inside the FittedBox.cover child and leaves side bands.
  static const Size campBackdropSize = Size(512, 1110);

  /// True pixel size of the square 1254x1254 winter clearing backdrop.
  static const Size winterClearingSize = Size(1254, 1254);

  static final Map<(String, OrionStageArtCrop), OrionArtDescriptor> _stageArt =
      Map.unmodifiable({
        for (final stage in OrionCampaign.stages)
          for (final crop in OrionStageArtCrop.values)
            (stage.id, crop): _stageKeyArtDescriptor(stage, crop),
      });

  static final Map<OrionSceneArt, OrionArtDescriptor> _scenes =
      Map.unmodifiable({
        OrionSceneArt.worldMap: OrionArtDescriptor(
          fileName: 'reactor_rim_ui/backdrops/world-map.png',
          sourceRectFor: _fullRectFor,
          semanticLabel: (l10n) => l10n.artPatrolMapBackdrop,
          fallbackIcon: Icons.public,
        ),
        OrionSceneArt.camp: OrionArtDescriptor(
          // The former R&D bay backdrop is intentionally reused as the Camp
          // backdrop until HPA-926 ships final Last Hearth art.
          fileName: 'reactor_rim_ui/backdrops/tech-tree-rnd-bay.png',
          sourceRectFor: _fullRectFor,
          semanticLabel: (l10n) => l10n.artCampBackdrop,
          fallbackIcon: Icons.groups_rounded,
        ),
        OrionSceneArt.missionReport: OrionArtDescriptor(
          fileName: 'reactor_rim_ui/backdrops/mission-report-debrief.png',
          sourceRectFor: _fullRectFor,
          semanticLabel: (l10n) => l10n.artDebriefBackdrop,
          fallbackIcon: Icons.description,
        ),
        OrionSceneArt.commandCenter: OrionArtDescriptor(
          fileName: 'reactor_rim_ui/backdrops/command-center.png',
          sourceRectFor: _fullRectFor,
          semanticLabel: (l10n) => l10n.artCommandCenterBackdrop,
          fallbackIcon: Icons.dashboard,
        ),
        OrionSceneArt.winterClearing: OrionArtDescriptor(
          fileName: 'reactor_rim_ui/backdrops/winter-clearing.png',
          sourceRectFor: _fullRectFor,
          semanticLabel: (l10n) => l10n.artWinterClearingBackdrop,
          fallbackIcon: Icons.landscape,
          filterQuality: FilterQuality.medium,
        ),
      });

  static final Map<String, OrionArtDescriptor> _crests = Map.unmodifiable({
    for (final stage in OrionCampaign.stages)
      stage.id: OrionArtDescriptor(
        fileName: 'reactor_rim_ui/crests/${stage.id}.png',
        sourceRectFor: _fullRectFor,
        semanticLabel: (l10n) => l10n.artStageCrest(stage.name(l10n)),
        fallbackIcon: Icons.shield_outlined,
      ),
  });

  static final OrionArtDescriptor _victoryArt = OrionArtDescriptor(
    fileName: 'reactor_rim_ui/results/victory.png',
    sourceRectFor: _fullRectFor,
    semanticLabel: (l10n) => l10n.artVictoryBanner,
    fallbackIcon: Icons.emoji_events,
  );

  static final OrionArtDescriptor _defeatArt = OrionArtDescriptor(
    fileName: 'reactor_rim_ui/results/defeat.png',
    sourceRectFor: _fullRectFor,
    semanticLabel: (l10n) => l10n.artDefeatBanner,
    fallbackIcon: Icons.flag,
  );

  static final _specializations = {
    for (final type in TowerType.values)
      for (final (index, specialization) in GameBalance.specializationsFor(
        type,
      ).indexed)
        specialization: _varietyDescriptor(
          index == 0
              ? GameTowerVarietySprite.clusterBurst
              : GameTowerVarietySprite.prismSplit,
          semanticLabel: (l10n) =>
              l10n.artSpecializationEffect(specialization.label(l10n)),
          fallbackIcon: Icons.auto_awesome,
        ),
  };
  static OrionArtDescriptor specialization(
    TowerSpecialization specialization,
  ) => _specializations[specialization]!;

  static OrionArtDescriptor tower(TowerType type) => _towers[type]!;

  static OrionArtDescriptor characterPortrait(Character character) =>
      _characterPortraits[character]!;

  static OrionArtDescriptor characterChibi(Character character) =>
      _characterChibis[character]!;

  static OrionArtDescriptor characterAttack(Character character) =>
      _characterAttacks[character]!;

  /// Slices a decoded attack grid into its 16 row-major frames of 256x256:
  /// one-based frame n occupies `(((n-1)%4)*256, ((n-1)~/4)*256)`, so the
  /// strike frame F7 is zero-based index 6 at (512, 256). Throws
  /// [StateError] for any other image size — the game preload catches that
  /// like a load failure and leaves the member on its static chibi.
  static List<Sprite> sliceAttackFrames(Sprite grid) {
    final image = grid.image;
    if (image.width != _attackGridSide || image.height != _attackGridSide) {
      throw StateError(
        'Attack grid must be $_attackGridSide x $_attackGridSide, got '
        '${image.width} x ${image.height}',
      );
    }
    return List.unmodifiable(
      List<Sprite>.generate(
        _attackGridColumns * _attackGridRows,
        SpriteSheet.fromColumnsAndRows(
          image: image,
          columns: _attackGridColumns,
          rows: _attackGridRows,
        ).getSpriteById,
      ),
    );
  }

  static OrionArtDescriptor characterFace(Character character) =>
      _characterFaces[character]!;

  static OrionArtDescriptor characterSignature(Character character) =>
      _characterSignatures[character]!;

  static OrionArtDescriptor boss(BossSprite sprite) => _bosses[sprite]!;

  static OrionArtDescriptor stage(
    StageDefinition stage, {
    OrionStageArtCrop? crop,
  }) {
    if (crop != null) {
      return _stageArt[(stage.id, crop)]!;
    }
    if (stage.waves.isEmpty || stage.waves.last.groups.isEmpty) {
      throw StateError('Stage ${stage.id} has no final enemy group');
    }
    final finalEnemy = stage.waves.last.groups.last.enemyStats;
    if (finalEnemy is! BossDefinition) {
      throw StateError('Stage ${stage.id} does not end with a boss');
    }
    return boss(finalEnemy.sprite);
  }

  static OrionArtDescriptor result(StageResult? result) {
    return result == null ? _defeatArt : _victoryArt;
  }

  static OrionArtDescriptor scene(OrionSceneArt scene) => _scenes[scene]!;

  static OrionArtDescriptor crestFor(StageDefinition stage) =>
      _crests[stage.id]!;

  static ui.Rect _stageRectFor(
    OrionStageArtCrop crop, {
    required double imageWidth,
    required double imageHeight,
  }) {
    return switch (crop) {
      OrionStageArtCrop.briefingWide => _briefingWideRectFor(
        imageWidth: imageWidth,
        imageHeight: imageHeight,
      ),
      OrionStageArtCrop.mapSquare => _mapSquareRectFor(
        imageWidth: imageWidth,
        imageHeight: imageHeight,
      ),
    };
  }

  static ui.Rect _briefingWideRectFor({
    required double imageWidth,
    required double imageHeight,
  }) {
    const aspect = briefingHeroAspect;
    var width = imageWidth;
    var height = width / aspect;
    if (height > imageHeight) {
      height = imageHeight;
      width = height * aspect;
    }
    return ui.Rect.fromLTWH(
      (imageWidth - width) / 2,
      (imageHeight - height) / 2,
      width,
      height,
    );
  }

  static ui.Rect _mapSquareRectFor({
    required double imageWidth,
    required double imageHeight,
  }) {
    final side = imageWidth < imageHeight ? imageWidth : imageHeight;
    return ui.Rect.fromLTWH(
      (imageWidth - side) / 2,
      (imageHeight - side) / 2,
      side,
      side,
    );
  }

  static ui.Rect _fullRectFor({
    required double imageWidth,
    required double imageHeight,
  }) {
    return ui.Rect.fromLTWH(0, 0, imageWidth, imageHeight);
  }

  static OrionArtDescriptor _stageKeyArtDescriptor(
    StageDefinition stage,
    OrionStageArtCrop crop,
  ) {
    return OrionArtDescriptor(
      fileName: 'reactor_rim_ui/stages/${stage.id}.png',
      sourceRectFor: ({required imageWidth, required imageHeight}) =>
          _stageRectFor(crop, imageWidth: imageWidth, imageHeight: imageHeight),
      semanticLabel: (l10n) => l10n.artStageKeyArt(stage.name(l10n)),
      fallbackIcon: Icons.landscape,
      filterQuality: FilterQuality.medium,
    );
  }

  static OrionArtDescriptor previewGroup(WavePreviewGroup group) {
    if (group.boss != null) return OrionArt.boss(group.boss!.sprite);
    return group.traits.contains(EnemyTrait.heavy) ? _heavyDrone : _basicDrone;
  }

  static OrionArtDescriptor? trait(EnemyTrait trait) {
    return switch (trait) {
      EnemyTrait.armored => _armorIndicator,
      EnemyTrait.shielded => _shieldIndicator,
      EnemyTrait.regen => _regenIndicator,
      EnemyTrait.swarm || EnemyTrait.heavy => null,
    };
  }

  static OrionArtDescriptor _towerDescriptor(TowerType type) {
    if (GameTowerVarietySheet.hasTowerSprite(type)) {
      return _varietyDescriptor(
        GameTowerVarietySheet.spriteForTower(type),
        semanticLabel: (l10n) => l10n.artTower(type.label(l10n)),
        fallbackIcon: Icons.cell_tower,
      );
    }

    final sprite = GameSpriteSheet.spriteForTower(type);
    return OrionArtDescriptor(
      fileName: GameSpriteSheet.fileName,
      sourceRectFor: ({required imageWidth, required imageHeight}) =>
          GameSpriteSheet.sourceRectFor(
            sprite,
            imageWidth: imageWidth,
            imageHeight: imageHeight,
          ),
      semanticLabel: (l10n) => l10n.artTower(type.label(l10n)),
      fallbackIcon: Icons.cell_tower,
    );
  }

  static OrionArtDescriptor _varietyDescriptor(
    GameTowerVarietySprite sprite, {
    required OrionArtLabel semanticLabel,
    required IconData fallbackIcon,
  }) {
    return OrionArtDescriptor(
      fileName: GameTowerVarietySheet.fileName,
      sourceRectFor: ({required imageWidth, required imageHeight}) =>
          GameTowerVarietySheet.sourceRectFor(
            sprite,
            imageWidth: imageWidth,
            imageHeight: imageHeight,
          ),
      semanticLabel: semanticLabel,
      fallbackIcon: fallbackIcon,
    );
  }
}

class OrionAtlasSprite extends StatelessWidget {
  const OrionAtlasSprite({
    super.key,
    required this.art,
    this.size,
    this.cacheWidth,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.center,
  }) : assert(
         (cacheWidth ?? 0) > 0 ||
             (fit == BoxFit.contain && alignment == Alignment.center),
         'fit and alignment require a positive cacheWidth',
       );

  final OrionArtDescriptor art;
  final Size? size;

  /// When set for a whole-frame asset (such as roster portraits), decodes at
  /// display size through Flutter's bounded [ImageCache] instead of retaining
  /// full-resolution bitmaps forever in `Flame.images`.
  final int? cacheWidth;

  /// Fit and crop alignment for the bounded [Image.asset] branch; only
  /// meaningful with [cacheWidth].
  final BoxFit fit;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    if (cacheWidth case final width? when width > 0) {
      return Semantics(
        image: true,
        label: art.semanticLabel(context.l10n),
        child: ExcludeSemantics(
          child: Image.asset(
            'assets/images/${art.fileName}',
            // Gapless holds the old frame over a re-decode at a new cacheWidth;
            // the key drops it when the art itself changes.
            key: ValueKey(art.fileName),
            width: size?.width,
            height: size?.height,
            fit: fit,
            alignment: alignment,
            filterQuality: art.filterQuality,
            cacheWidth: width,
            gaplessPlayback: true,
            errorBuilder: (context, error, stackTrace) =>
                Icon(art.fallbackIcon, size: size?.shortestSide),
          ),
        ),
      );
    }
    return Semantics(
      image: true,
      label: art.semanticLabel(context.l10n),
      child: ExcludeSemantics(
        child: FutureBuilder<Sprite>(
          future: art.sprite,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Icon(art.fallbackIcon, size: size?.shortestSide);
            }
            final sprite = snapshot.data;
            if (sprite == null) {
              return SizedBox.fromSize(size: size);
            }
            return SpriteWidget(
              sprite: sprite,
              size: size,
              paint: art.filterQuality == FilterQuality.none
                  ? null
                  : (Paint()..filterQuality = art.filterQuality),
            );
          },
        ),
      ),
    );
  }
}

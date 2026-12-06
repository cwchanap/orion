import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/l10n/app_language.dart';
import 'package:orion/l10n/app_localizations.dart' show lookupAppLocalizations;
import 'package:orion/game/campaign/campaign_progress.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/codex/codex_data.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/tower_stats_resolver.dart';

import 'package:orion/game/l10n/character_text.dart';
import 'package:orion/game/l10n/codex_text.dart';
import 'package:orion/game/l10n/enemy_text.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/stage_modifier_text.dart';
import 'package:orion/game/l10n/stage_text.dart';
import 'package:orion/game/l10n/tower_text.dart';

/// The four combat variants with no playable member: they may stay in the
/// internal enums but must never surface in the Codex.
const _unusedSignatures = {
  TowerSpecialization.hunterBay,
  TowerSpecialization.overloadRelay,
  TowerSpecialization.replicatorNanites,
  TowerSpecialization.crushWell,
};

void main() {
  group('characters', () {
    test('covers every roster member in Character.values order', () {
      expect(
        CodexData.characters.map((entry) => entry.character).toList(),
        Character.values,
      );
      for (final entry in CodexData.characters) {
        expect(
          entry.label(englishL10n),
          entry.character.displayName(englishL10n),
        );
      }
    });

    test('each entry exposes exactly its fixed signature', () {
      for (final entry in CodexData.characters) {
        expect(entry.signature.specialization, entry.character.signature);
        expect(
          entry.signature.specializedStats,
          TowerStatsResolver.resolve(
            PlacedTower(
              id: 0,
              character: entry.character,
              position: const GridPosition(0, 0),
              level: 3,
            ),
          ),
          reason:
              '${entry.character.name} signature stats must match the '
              'resolver pipeline Camp uses',
        );
      }
    });

    test('base stats match the character-resolved level-1 baseline', () {
      // Camp resolves member stats through TowerStatsResolver: style/tier
      // stats × rank+character-level damage-channel scaling (no stage or
      // run-module layers in the catalog). The Codex must show the same
      // level-1 baseline the battle deploys, not raw style stats — e.g.
      // S-rank Hikari reads damage 24, not the style's unscaled 12.
      for (final entry in CodexData.characters) {
        expect(
          entry.baseStats,
          TowerStatsResolver.resolve(
            PlacedTower(
              id: 0,
              character: entry.character,
              position: const GridPosition(0, 0),
            ),
          ),
          reason:
              '${entry.character.name} base stats must match the '
              'resolver pipeline Camp uses',
        );
      }
    });

    test('same-style members with distinct ranks scale by their own rank', () {
      // Haruto (rank E) and Hikari (rank S) share the Laser style: if the
      // catalog keyed scaling off the style instead of the character, both
      // entries would show identical damage.
      expect(Character.haruto.style, Character.hikari.style);
      expect(Character.haruto.rank, isNot(Character.hikari.rank));
      final haruto = CodexData.characters.firstWhere(
        (c) => c.character == Character.haruto,
      );
      final hikari = CodexData.characters.firstWhere(
        (c) => c.character == Character.hikari,
      );
      expect(
        hikari.baseStats.damage,
        greaterThan(haruto.baseStats.damage),
        reason: 'S-rank scaling must outdamage E-rank on a shared style',
      );
      expect(
        hikari.signature.specializedStats.damage,
        greaterThan(haruto.signature.specializedStats.damage),
      );
    });

    test('rank scaling reaches every damage channel, not only damage', () {
      // The resolver scales damage, corrosionDamagePerSecond and
      // droneDamage together — verify a corrosion member and a drone member
      // pick their channels up too.
      final shiori = CodexData.characters.firstWhere(
        (c) => c.character == Character.shiori,
      );
      final rawNanite = GameBalance.towerStats(
        Character.shiori.style,
        level: 1,
      );
      final shioriFactor = GameBalance.characterScalingFactor(
        Character.shiori.rank,
        1,
      );
      expect(
        shiori.baseStats.corrosionDamagePerSecond,
        rawNanite.corrosionDamagePerSecond * shioriFactor,
      );

      final tetsuo = CodexData.characters.firstWhere(
        (c) => c.character == Character.tetsuo,
      );
      final rawBay = GameBalance.towerStats(Character.tetsuo.style, level: 1);
      final tetsuoFactor = GameBalance.characterScalingFactor(
        Character.tetsuo.rank,
        1,
      );
      expect(tetsuo.baseStats.droneDamage, rawBay.droneDamage * tetsuoFactor);
    });

    test('style costs come from the level-1 style stats', () {
      for (final entry in CodexData.characters) {
        final base = GameBalance.towerStats(entry.character.style, level: 1);
        // Costs stay style-based — rank scales damage channels, never gold.
        expect(entry.deployCost, base.cost);
        expect(entry.upgradeCost, base.upgradeCost);
        expect(entry.signatureCost, base.specializationCost);
        expect(entry.baseStats.cost, base.cost);
        expect(
          entry.signature.specializedStats.specializationCost,
          base.specializationCost,
        );
      }
    });

    test('no unused combat variant appears anywhere in the roster data', () {
      final playable = Character.values
          .map((member) => member.signature)
          .toSet();
      expect(
        playable.toSet().intersection(_unusedSignatures),
        isEmpty,
        reason: 'fixture: unused variants must stay unsigned',
      );
      for (final entry in CodexData.characters) {
        expect(entry.signature.specialization, isIn(playable));
        for (final term in entry.searchTerms(englishL10n)) {
          for (final spec in _unusedSignatures) {
            expect(
              term,
              isNot(contains(spec.label(englishL10n))),
              reason: spec.name,
            );
          }
        }
      }
    });
  });

  group('enemies', () {
    test('covers every EnemyArchetype with matching stats and label', () {
      expect(CodexData.enemies.length, EnemyArchetype.values.length);
      for (final entry in CodexData.enemies) {
        expect(entry.label(englishL10n), entry.archetype.label(englishL10n));
        expect(entry.stats, GameBalance.enemyArchetype(entry.archetype));
        expect(entry.roleDescription(englishL10n), isNotEmpty);
        // Traits follow enum order, not the Set's insertion order.
        expect(
          entry.traits,
          EnemyTrait.values.where(entry.stats.traits.contains).toList(),
        );
      }
    });

    test('counter prose names the canonical trait labels', () {
      // The enemy classes are Scrap-plated / Ice-shelled; the mechanical
      // armor/shield stat words stay but the retired adjective names do
      // not. A swap back to 'armored'/'shielded' fails here.
      final armored = CodexData.enemies
          .firstWhere((e) => e.archetype == EnemyArchetype.armoredDrone)
          .roleDescription(englishL10n);
      expect(armored, contains('versus Scrap-plated enemies'));
      expect(armored, isNot(contains('armored enemies')));
      final shieldDamage = CodexData.effects
          .firstWhere((e) => e.effect == CodexEffect.shieldDamage)
          .description(englishL10n);
      expect(shieldDamage, contains("Ice-shelled enemies' shields"));
      expect(shieldDamage, isNot(contains('shielded enemies')));
      final armorShred = CodexData.effects
          .firstWhere((e) => e.effect == CodexEffect.armorShred)
          .description(englishL10n);
      expect(armorShred, contains("a Scrap-plated enemy's damage reduction"));
      expect(armorShred, isNot(contains('armored enemy')));
    });
  });

  group('traits', () {
    test('covers every EnemyTrait with non-empty effect text', () {
      expect(CodexData.traits, EnemyTrait.values);
      for (final entry in CodexData.traits) {
        expect(entry.label(englishL10n), isNotEmpty);
        expect(entry.effect(englishL10n), isNotEmpty);
      }
    });
  });

  group('effects', () {
    const expectedIds = [
      'slow',
      'corrosion',
      'armorShred',
      'shieldDamage',
      'pierce',
      'chain',
      'splash',
      'drones',
      'gravityField',
    ];

    test('has the nine glossary ids in fixed order', () {
      expect(CodexData.effects.map((e) => e.effect.name).toList(), expectedIds);
      for (final e in CodexData.effects) {
        expect(e.title(englishL10n), isNotEmpty);
        expect(e.description(englishL10n), isNotEmpty);
      }
    });

    test('relations enumerate playable members, deduped', () {
      for (final e in CodexData.effects) {
        // An effect may legitimately map to zero members today.
        expect(
          e.relatedCharacters,
          equals(e.relatedCharacters.toSet().toList()),
          reason: '${e.effect.name} repeats a member',
        );
        for (final member in e.relatedCharacters) {
          expect(member, isIn(Character.values));
        }
      }
    });

    test('derived member sets match the signature signal fields', () {
      bool hasSlow(Character member) =>
          GameBalance.towerStats(
            member.style,
            level: 3,
            specialization: member.signature,
          ).slowMultiplier <
          1;
      final slowMembers = Character.values.where(hasSlow).toSet();
      expect(
        CodexData.effects
            .firstWhere((e) => e.effect == CodexEffect.slow)
            .relatedCharacters
            .toSet(),
        slowMembers,
      );
      expect(slowMembers, isNotEmpty);
    });

    test('no unused specialization can appear as a Used-by relation', () {
      // The relations are built from Character.values + fixed signatures, so
      // Hunter Bay / Overload Relay / Replicator Nanites / Crush Well can
      // never leak in — verify against every effect AND its search terms.
      for (final e in CodexData.effects) {
        for (final spec in _unusedSignatures) {
          expect(
            e.relatedCharacters.map((member) => member.signature),
            isNot(contains(spec)),
            reason: '${e.effect.name} advertises ${spec.label(englishL10n)}',
          );
          expect(
            e.searchTerms(englishL10n).join(' '),
            isNot(contains(spec.label(englishL10n))),
            reason:
                '${e.effect.name} search terms mention ${spec.label(englishL10n)}',
          );
        }
      }
      // A spot check: drones resolve to Tetsuo's Interceptor Bay only —
      // never Hunter Bay.
      expect(
        CodexData.effects
            .firstWhere((e) => e.effect == CodexEffect.drones)
            .relatedCharacters,
        [Character.tetsuo],
      );
    });
  });

  group('stagesFor', () {
    test('status mirrors CampaignProgress.statusFor for each stage', () {
      final progress = CampaignProgress(); // empty
      final entries = CodexData.stagesFor(progress);
      expect(entries.length, OrionCampaign.stages.length);
      for (final entry in entries) {
        expect(entry.status, progress.statusFor(entry.stage));
        expect(entry.waveCount, entry.stage.waves.length);
      }
    });

    test('empty progress marks Outpost Alpha unlocked, others locked', () {
      final entries = CodexData.stagesFor(CampaignProgress());
      final byId = {for (final e in entries) e.stage.id: e};
      expect(
        byId[OrionCampaign.stageOneId]!.status,
        StageProgressStatus.unlocked,
      );
      final others = entries
          .where((e) => e.stage.id != OrionCampaign.stageOneId)
          .toList();
      expect(
        others.every((e) => e.status == StageProgressStatus.locked),
        isTrue,
      );
    });

    test('modifiers are the stage modifiers; none means standard', () {
      final entries = CodexData.stagesFor(CampaignProgress());
      for (final entry in entries) {
        expect(entry.modifiers, entry.stage.modifiers);
      }
      // A stage without modifiers still searches as Standard Conditions.
      final standard = entries.firstWhere((e) => e.modifiers.isEmpty);
      expect(
        codexMatches('Standard Conditions', standard.searchTerms(englishL10n)),
        isTrue,
      );
    });

    test('isCleared mirrors progress.isCleared', () {
      final progress = CampaignProgress().recordResult(
        OrionCampaign.stageOneId,
        StageResult.fromVictoryBaseHealth(20, startingBaseHealth: 20),
      );
      for (final entry in CodexData.stagesFor(progress)) {
        expect(entry.isCleared, progress.isCleared(entry.stage.id));
      }
    });
  });

  group('codexMatches', () {
    test('empty or whitespace query matches entries in every category', () {
      final samples = <Iterable<String>>[
        CodexData.characters.first.searchTerms(englishL10n),
        CodexData.enemies.first.searchTerms(englishL10n),
        CodexData.traits.first.codexSearchTerms(englishL10n),
        CodexData.effects.first.searchTerms(englishL10n),
        CodexData.stagesFor(CampaignProgress()).first.searchTerms(englishL10n),
      ];
      for (final terms in samples) {
        expect(codexMatches('', terms), isTrue);
        expect(codexMatches(' \t ', terms), isTrue);
      }
    });

    test('normalizes case and whitespace around the whole query string', () {
      final haruto = CodexData.characters
          .firstWhere((c) => c.character == Character.haruto)
          .searchTerms(englishL10n);
      expect(codexMatches('STEADY VOLLEY', haruto), isTrue);
      expect(codexMatches('  steady volley  ', haruto), isTrue);
      // A mid-term fragment matches: substring, not exact equality.
      expect(codexMatches('teady volle', haruto), isTrue);
      // The query must occur contiguously; token matching is not allowed.
      expect(codexMatches('volley steady', haruto), isFalse);
      // The whole query must occur inside a term; extra characters break it.
      expect(codexMatches('steady volleyz', haruto), isFalse);
      expect(codexMatches('intergalactic toaster', haruto), isFalse);
    });

    test('each signature name or role description finds its member', () {
      for (final entry in CodexData.characters) {
        expect(
          codexMatches(
            entry.character.signatureName(englishL10n),
            entry.searchTerms(englishL10n),
          ),
          isTrue,
          reason: entry.character.name,
        );
        expect(
          codexMatches(
            entry.signature.specialization.role(englishL10n),
            entry.searchTerms(englishL10n),
          ),
          isTrue,
          reason: entry.character.name,
        );
      }
    });

    test('each member is found by its style and fixed-signature labels', () {
      // Style and signature labels stay visible on inspector/module
      // surfaces, so the Codex must answer them — but only the member's own
      // playable labels, never the unused combat variants.
      for (final entry in CodexData.characters) {
        expect(
          codexMatches(
            entry.character.style.label(englishL10n),
            entry.searchTerms(englishL10n),
          ),
          isTrue,
          reason:
              '${entry.character.name} / ${entry.character.style.label(englishL10n)}',
        );
        expect(
          codexMatches(
            entry.signature.specialization.label(englishL10n),
            entry.searchTerms(englishL10n),
          ),
          isTrue,
          reason:
              '${entry.character.name} / '
              '${entry.signature.specialization.label(englishL10n)}',
        );
      }
    });

    test('playable alias queries resolve to the right members', () {
      Set<Character> hits(String query) => CodexData.characters
          .where((c) => codexMatches(query, c.searchTerms(englishL10n)))
          .map((c) => c.character)
          .toSet();

      // Style aliases shared by several members return all of them.
      expect(hits('Frost'), {Character.jin, Character.rin});
      expect(hits('Chain Lightning'), {Character.kaito});
      expect(hits('Gravity Field'), {Character.ren});
      // A playable specialization label finds the member it belongs to.
      expect(hits('Deep Freeze'), {Character.jin});
    });

    test('querying "Steady Volley" finds exactly Haruto', () {
      final hits = CodexData.characters
          .where(
            (c) => codexMatches('Steady Volley', c.searchTerms(englishL10n)),
          )
          .toList();
      expect(hits, hasLength(1));
      expect(hits.single.character, Character.haruto);
    });

    test('search follows the active language, not English', () {
      final haruto = CodexData.characters.firstWhere(
        (c) => c.character == Character.haruto,
      );
      final ember = CodexData.stagesFor(
        CampaignProgress(),
      ).firstWhere((e) => e.stage.id == OrionCampaign.stageOneId);
      // (language, Haruto's short name, his signature, Ember Road's name)
      final cases = [
        (AppLanguage.ja, '陽翔', '安定連射', '残り火の道'),
        (AppLanguage.zhHant, '陽翔', '穩定齊射', '餘燼之路'),
      ];
      for (final (language, name, signature, stageName) in cases) {
        final l10n = lookupAppLocalizations(language.locale);
        final terms = haruto.searchTerms(l10n);
        expect(codexMatches(name, terms), isTrue, reason: language.name);
        expect(codexMatches(signature, terms), isTrue);
        expect(codexMatches(stageName, ember.searchTerms(l10n)), isTrue);
        // The English names are not on the card, so they find nothing.
        expect(codexMatches('Haruto', terms), isFalse);
        expect(codexMatches('Steady Volley', terms), isFalse);
        expect(codexMatches('Ember Road', ember.searchTerms(l10n)), isFalse);
        // And the other way round: the same query misses the English card.
        expect(codexMatches(name, haruto.searchTerms(englishL10n)), isFalse);
        expect(
          codexMatches(stageName, ember.searchTerms(englishL10n)),
          isFalse,
        );
      }
    });

    test('an unused specialization name finds nothing', () {
      for (final spec in _unusedSignatures) {
        expect(
          CodexData.characters
              .where(
                (c) => codexMatches(
                  spec.label(englishL10n),
                  c.searchTerms(englishL10n),
                ),
              )
              .toList(),
          isEmpty,
          reason: spec.name,
        );
      }
    });

    test('label, authored role, or trait label finds each enemy', () {
      for (final enemy in CodexData.enemies) {
        expect(
          codexMatches(
            enemy.label(englishL10n),
            enemy.searchTerms(englishL10n),
          ),
          isTrue,
        );
        expect(
          codexMatches(
            enemy.roleDescription(englishL10n),
            enemy.searchTerms(englishL10n),
          ),
          isTrue,
        );
        for (final trait in enemy.traits) {
          expect(
            codexMatches(
              trait.label(englishL10n),
              enemy.searchTerms(englishL10n),
            ),
            isTrue,
          );
        }
      }
    });

    test('glossary trait entries match their label and effect description', () {
      for (final trait in CodexData.traits) {
        expect(
          codexMatches(
            trait.label(englishL10n),
            trait.codexSearchTerms(englishL10n),
          ),
          isTrue,
        );
        expect(
          codexMatches(
            trait.effect(englishL10n),
            trait.codexSearchTerms(englishL10n),
          ),
          isTrue,
        );
      }
    });

    test('effect titles, descriptions, and related member names match', () {
      for (final effect in CodexData.effects) {
        expect(
          codexMatches(
            effect.title(englishL10n),
            effect.searchTerms(englishL10n),
          ),
          isTrue,
        );
        expect(
          codexMatches(
            effect.description(englishL10n),
            effect.searchTerms(englishL10n),
          ),
          isTrue,
        );
        for (final member in effect.relatedCharacters) {
          expect(
            codexMatches(
              member.displayName(englishL10n),
              effect.searchTerms(englishL10n),
            ),
            isTrue,
            reason: '${effect.effect.name} / ${member.name}',
          );
          expect(
            codexMatches(
              member.signatureName(englishL10n),
              effect.searchTerms(englishL10n),
            ),
            isTrue,
            reason: '${effect.effect.name} / ${member.name}',
          );
        }
      }
    });

    test('stage name, map label, description, and modifier text match', () {
      for (final entry in CodexData.stagesFor(CampaignProgress())) {
        expect(
          codexMatches(
            entry.stage.name(englishL10n),
            entry.searchTerms(englishL10n),
          ),
          isTrue,
        );
        expect(
          codexMatches(
            entry.stage.mapLabel(englishL10n),
            entry.searchTerms(englishL10n),
          ),
          isTrue,
        );
        expect(
          codexMatches(
            entry.stage.description(englishL10n),
            entry.searchTerms(englishL10n),
          ),
          isTrue,
        );
        for (final modifier in entry.modifiers) {
          expect(
            codexMatches(
              modifier.title(englishL10n),
              entry.searchTerms(englishL10n),
            ),
            isTrue,
          );
          expect(
            codexMatches(
              modifier.description(englishL10n),
              entry.searchTerms(englishL10n),
            ),
            isTrue,
          );
        }
      }
    });

    test('"locked" does not match a dynamic stage status', () {
      final locked = CodexData.stagesFor(
        CampaignProgress(),
      ).where((e) => e.status == StageProgressStatus.locked);
      expect(locked, isNotEmpty);
      for (final entry in locked) {
        expect(codexMatches('locked', entry.searchTerms(englishL10n)), isFalse);
      }
    });

    test('numeric stats and rewards are not stage search terms', () {
      final entries = CodexData.stagesFor(CampaignProgress());
      final alpha = entries.firstWhere(
        (e) => e.stage.id == OrionCampaign.stageOneId,
      );
      // Alpha's authored prose and standard-conditions text contain no
      // digits, so any hit could only come from the wave count.
      expect(
        codexMatches('${alpha.waveCount}', alpha.searchTerms(englishL10n)),
        isFalse,
      );

      final rewarded = entries.firstWhere((e) => e.stage.reward != null);
      expect(
        codexMatches('reward:', rewarded.searchTerms(englishL10n)),
        isFalse,
      );
    });
  });
}

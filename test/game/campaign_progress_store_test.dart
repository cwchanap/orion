import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/campaign_progress.dart';
import 'package:orion/game/campaign/campaign_progress_store.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/flare_rules.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

void main() {
  CampaignSave save({
    CampaignProgress? progress,
    Map<Character, int>? ownedLevels,
    List<Character>? squad,
    int scrip = 0,
    bool firstTenFlareUsed = false,
  }) {
    return CampaignSave(
      progress: progress ?? CampaignProgress(),
      ownedLevels: ownedLevels ?? CampaignSave.starterOwnedLevels,
      squad: squad ?? CampaignSave.starterSquad,
      scrip: scrip,
      firstTenFlareUsed: firstTenFlareUsed,
    );
  }

  FlareDraw newDraw(Character character) =>
      FlareDraw(character: character, isNew: true, scripRefund: 0);

  FlareDraw duplicateDraw(Character character) => FlareDraw(
    character: character,
    isNew: false,
    scripRefund: GameBalance.flareDuplicateScripRefund[character.rank]!,
  );

  void expectFreshProfile(CampaignSave decoded) {
    expect(decoded.scrip, 0);
    expect(decoded.firstTenFlareUsed, isFalse);
    expect(decoded.progress.bestResultsByStageId, isEmpty);
    expect(decoded.progress.endlessBestByStageId, isEmpty);
    expect(decoded.ownedLevels, CampaignSave.starterOwnedLevels);
    expect(decoded.squad, CampaignSave.starterSquad);
  }

  group('CampaignProgressCodec', () {
    test('encodes and decodes stage results with the character profile', () {
      final source = save(
        progress: CampaignProgress(
          bestResultsByStageId: {
            'outpost-alpha': const StageResult(
              medal: StageMedal.gold,
              bestBaseHealth: 20,
            ),
            'nebula-relay': const StageResult(
              medal: StageMedal.silver,
              bestBaseHealth: 14,
            ),
          },
          endlessBestByStageId: const {'outpost-alpha': 11},
        ),
        ownedLevels: const {
          Character.haruto: 3,
          Character.mio: 2,
          Character.akane: 1,
        },
        squad: const [Character.akane, Character.haruto, Character.mio],
        scrip: 650,
      );

      final encoded = CampaignProgressCodec.encode(source);
      final decoded = CampaignProgressCodec.decode(
        encoded,
        knownStages: OrionCampaign.stages,
      );

      expect(decoded.scrip, 650);
      expect(
        decoded.progress.resultFor('outpost-alpha'),
        source.progress.resultFor('outpost-alpha'),
      );
      expect(
        decoded.progress.resultFor('nebula-relay'),
        source.progress.resultFor('nebula-relay'),
      );
      expect(decoded.progress.endlessBestByStageId, {'outpost-alpha': 11});
      expect(decoded.ownedLevels, source.ownedLevels);
      expect(decoded.squad, source.squad);
    });

    test('encodes sorted, character-named JSON at codec version four', () {
      final encoded = CampaignProgressCodec.encode(
        save(
          progress: CampaignProgress(
            bestResultsByStageId: {
              'nebula-relay': const StageResult(
                medal: StageMedal.silver,
                bestBaseHealth: 14,
              ),
              'outpost-alpha': const StageResult(
                medal: StageMedal.gold,
                bestBaseHealth: 20,
              ),
            },
            endlessBestByStageId: const {
              'outpost-alpha': 11,
              'nebula-relay': 4,
            },
          ),
          ownedLevels: const {
            Character.mio: 2,
            Character.akane: 1,
            Character.haruto: 3,
          },
          squad: const [Character.akane, Character.mio],
          scrip: 320,
        ),
      );

      final decoded = jsonDecode(encoded) as Map<String, Object?>;
      final stageResults = decoded['stageResults'] as Map<String, Object?>;
      final endlessBest = decoded['endlessBest'] as Map<String, Object?>;
      final ownedCharacters =
          decoded['ownedCharacters'] as Map<String, Object?>;

      expect(decoded['version'], 4);
      expect(decoded['scrip'], 320);
      expect(decoded.containsKey('techPurchases'), isFalse);
      expect(stageResults.keys, ['nebula-relay', 'outpost-alpha']);
      expect(endlessBest.keys, ['nebula-relay', 'outpost-alpha']);
      // `Character.name` is the save key; owned entries encode sorted so the
      // payload is deterministic.
      expect(ownedCharacters.keys, ['akane', 'haruto', 'mio']);
      expect(ownedCharacters['haruto'], 3);
      expect(decoded['squad'], ['akane', 'mio']);
    });

    test('ignores unknown stage ids and invalid result entries', () {
      final decoded = CampaignProgressCodec.decode('''
{
  "version": 4,
  "stageResults": {
    "outpost-alpha": {"medal": "gold", "bestBaseHealth": 20},
    "missing": {"medal": "gold", "bestBaseHealth": 20},
    "nebula-relay": {"medal": "diamond", "bestBaseHealth": 18},
    "salvage-rift": {"medal": "gold", "bestBaseHealth": 1},
    "asteroid-foundry": {"medal": "silver", "bestBaseHealth": -1},
    "aurora-gate": {"medal": "clear", "bestBaseHealth": 20}
  }
}
''', knownStages: OrionCampaign.stages);

      // `missing` is an unknown stage id; `nebula-relay` has an unknown medal;
      // `asteroid-foundry` has a negative `bestBaseHealth`. The remaining
      // entries are preserved as-is — `salvage-rift` and `aurora-gate` carry
      // medals that no longer match what `bestBaseHealth` would derive under
      // the current threshold, but stored medals are trusted across tuning
      // changes.
      expect(decoded.progress.bestResultsByStageId.keys, {
        'outpost-alpha',
        'salvage-rift',
        'aurora-gate',
      });
      expect(
        decoded.progress.resultFor('outpost-alpha'),
        const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
      );
      expect(
        decoded.progress.resultFor('salvage-rift'),
        const StageResult(medal: StageMedal.gold, bestBaseHealth: 1),
      );
      expect(
        decoded.progress.resultFor('aurora-gate'),
        const StageResult(medal: StageMedal.clear, bestBaseHealth: 20),
      );
    });

    test('drops invalid endlessBest entries on decode', () {
      const raw =
          '{"version":4,"stageResults":{},'
          '"endlessBest":{"outpost-alpha":9,"missing-stage":12,'
          '"nebula-relay":"high","salvage-rift":0,"void-bastion":-2,'
          '"aurora-gate":3.5}}';

      final decoded = CampaignProgressCodec.decode(
        raw,
        knownStages: OrionCampaign.stages,
      );

      expect(decoded.progress.endlessBestByStageId, {'outpost-alpha': 9});
    });

    test('non-map endlessBest decodes to an empty map', () {
      const raw = '{"version":4,"stageResults":{},"endlessBest":[1,2,3]}';

      final decoded = CampaignProgressCodec.decode(
        raw,
        knownStages: OrionCampaign.stages,
      );

      expect(decoded.progress.endlessBestByStageId, isEmpty);
    });

    test('malformed stageResults still decodes endlessBest', () {
      // A torn or hand-edited save must not lose committed endless records:
      // the next save writes the whole aggregate, so dropping them here would
      // permanently overwrite them.
      const raw =
          '{"version":4,"stageResults":[1,2,3],'
          '"endlessBest":{"outpost-alpha":9,"nebula-relay":4}}';

      final decoded = CampaignProgressCodec.decode(
        raw,
        knownStages: OrionCampaign.stages,
      );

      expect(decoded.progress.bestResultsByStageId, isEmpty);
      expect(decoded.progress.endlessBestByStageId, {
        'outpost-alpha': 9,
        'nebula-relay': 4,
      });
    });

    test('encode writes only positive endless bests', () {
      final encoded = CampaignProgressCodec.encode(
        save(
          progress: CampaignProgress(
            endlessBestByStageId: const {
              'outpost-alpha': 5,
              'nebula-relay': 0,
              'salvage-rift': -3,
            },
          ),
        ),
      );

      final raw = jsonDecode(encoded) as Map<String, Object?>;

      expect(raw['endlessBest'], {'outpost-alpha': 5});
    });

    test('malformed character fields never destroy valid stage and endless '
        'progress', () {
      const raw =
          '{"version":4,'
          '"stageResults":{"outpost-alpha":'
          '{"medal":"gold","bestBaseHealth":20}},'
          '"endlessBest":{"outpost-alpha":9},'
          '"ownedCharacters":[1,2,3],'
          '"squad":"haruto"}';

      final decoded = CampaignProgressCodec.decode(
        raw,
        knownStages: OrionCampaign.stages,
      );

      expect(
        decoded.progress.resultFor('outpost-alpha'),
        const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
      );
      expect(decoded.progress.endlessBestByStageId, {'outpost-alpha': 9});
      // The owned map decoded nothing valid, so the two starters return;
      // the squad field was malformed and decodes empty.
      expect(decoded.ownedLevels, CampaignSave.starterOwnedLevels);
      expect(decoded.squad, isEmpty);
    });

    test('a v4 record without scrip decodes to zero and keeps every other '
        'valid field', () {
      // Saves written before Scrip existed carry no wallet field: the codec
      // reads them as a 0-Scrip wallet rather than discarding the profile.
      const raw =
          '{"version":4,'
          '"stageResults":{"outpost-alpha":'
          '{"medal":"gold","bestBaseHealth":20}},'
          '"endlessBest":{"outpost-alpha":9},'
          '"ownedCharacters":{"haruto":4,"mio":2,"sayo":3},'
          '"squad":["sayo","haruto"]}';

      final decoded = CampaignProgressCodec.decode(
        raw,
        knownStages: OrionCampaign.stages,
      );

      expect(decoded.scrip, 0);
      expect(
        decoded.progress.resultFor('outpost-alpha'),
        const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
      );
      expect(decoded.progress.endlessBestByStageId, {'outpost-alpha': 9});
      expect(decoded.ownedLevels, {
        Character.haruto: 4,
        Character.mio: 2,
        Character.sayo: 3,
      });
      expect(decoded.squad, [Character.sayo, Character.haruto]);
    });

    test(
      'invalid scrip decodes to zero without losing valid roster fields',
      () {
        const scripValues = [
          '"scrip":-50,',
          '"scrip":"rich",',
          '"scrip":12.5,',
          '"scrip":true,',
          '"scrip":null,',
          '"scrip":[500],',
        ];

        for (final scripField in scripValues) {
          final raw =
              '{"version":4,$scripField'
              '"stageResults":{"outpost-alpha":'
              '{"medal":"silver","bestBaseHealth":14}},'
              '"ownedCharacters":{"haruto":4,"mio":2},'
              '"squad":["haruto","mio"]}';

          final decoded = CampaignProgressCodec.decode(
            raw,
            knownStages: OrionCampaign.stages,
          );

          expect(decoded.scrip, 0, reason: scripField);
          expect(
            decoded.progress.resultFor('outpost-alpha'),
            const StageResult(medal: StageMedal.silver, bestBaseHealth: 14),
            reason: scripField,
          );
          expect(decoded.ownedLevels, {
            Character.haruto: 4,
            Character.mio: 2,
          }, reason: scripField);
          expect(decoded.squad, [
            Character.haruto,
            Character.mio,
          ], reason: scripField);
        }
      },
    );

    test('round-trips firstTenFlareUsed in the v4 document', () {
      for (final used in [false, true]) {
        final source = save(
          progress: CampaignProgress(
            bestResultsByStageId: const {
              'outpost-alpha': StageResult(
                medal: StageMedal.gold,
                bestBaseHealth: 20,
              ),
            },
            endlessBestByStageId: const {'outpost-alpha': 9},
          ),
          ownedLevels: const {
            Character.haruto: 4,
            Character.mio: 2,
            Character.sayo: 1,
          },
          squad: const [Character.sayo, Character.haruto],
          scrip: 320,
          firstTenFlareUsed: used,
        );

        final encoded = CampaignProgressCodec.encode(source);
        final raw = jsonDecode(encoded) as Map<String, Object?>;
        expect(raw['version'], 4);
        expect(raw['firstTenFlareUsed'], used);

        final decoded = CampaignProgressCodec.decode(
          encoded,
          knownStages: OrionCampaign.stages,
        );
        expect(decoded.firstTenFlareUsed, used);
        expect(decoded.scrip, 320);
        expect(decoded.ownedLevels, source.ownedLevels);
        expect(decoded.squad, source.squad);
        expect(
          decoded.progress.resultFor('outpost-alpha'),
          source.progress.resultFor('outpost-alpha'),
        );
        expect(
          decoded.progress.endlessBestByStageId,
          source.progress.endlessBestByStageId,
        );
      }
    });

    test('a v4 record without firstTenFlareUsed decodes it as unused', () {
      // Profiles written before the guarantee carry no flag: they receive
      // one eligible ten-pull without their save being reconstructed.
      const raw =
          '{"version":4,"scrip":275,'
          '"stageResults":{"outpost-alpha":'
          '{"medal":"gold","bestBaseHealth":20}},'
          '"endlessBest":{"outpost-alpha":9},'
          '"ownedCharacters":{"haruto":4,"mio":2,"sayo":3},'
          '"squad":["sayo","haruto"]}';

      final decoded = CampaignProgressCodec.decode(
        raw,
        knownStages: OrionCampaign.stages,
      );

      expect(decoded.firstTenFlareUsed, isFalse);
      expect(decoded.scrip, 275);
      expect(
        decoded.progress.resultFor('outpost-alpha'),
        const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
      );
      expect(decoded.progress.endlessBestByStageId, {'outpost-alpha': 9});
      expect(decoded.ownedLevels, {
        Character.haruto: 4,
        Character.mio: 2,
        Character.sayo: 3,
      });
      expect(decoded.squad, [Character.sayo, Character.haruto]);
    });

    test('malformed firstTenFlareUsed decodes unused without losing the '
        'profile', () {
      const malformedValues = [
        '"firstTenFlareUsed":"true",',
        '"firstTenFlareUsed":1,',
        '"firstTenFlareUsed":0,',
        '"firstTenFlareUsed":null,',
        '"firstTenFlareUsed":{},',
        '"firstTenFlareUsed":[true],',
        '"firstTenFlareUsed":1.0,',
      ];

      for (final flagField in malformedValues) {
        final raw =
            '{"version":4,$flagField'
            '"scrip":275,'
            '"stageResults":{"outpost-alpha":'
            '{"medal":"silver","bestBaseHealth":14}},'
            '"endlessBest":{"outpost-alpha":6},'
            '"ownedCharacters":{"haruto":3,"mio":2},'
            '"squad":["haruto"]}';

        final decoded = CampaignProgressCodec.decode(
          raw,
          knownStages: OrionCampaign.stages,
        );

        expect(decoded.firstTenFlareUsed, isFalse, reason: flagField);
        expect(decoded.scrip, 275, reason: flagField);
        expect(
          decoded.progress.resultFor('outpost-alpha'),
          const StageResult(medal: StageMedal.silver, bestBaseHealth: 14),
          reason: flagField,
        );
        expect(decoded.progress.endlessBestByStageId, {
          'outpost-alpha': 6,
        }, reason: flagField);
        expect(decoded.ownedLevels, {
          Character.haruto: 3,
          Character.mio: 2,
        }, reason: flagField);
        expect(decoded.squad, [Character.haruto], reason: flagField);
      }
    });

    test('skips unknown character ids and invalid levels per entry', () {
      const raw =
          '{"version":4,"stageResults":{},'
          '"ownedCharacters":{"haruto":4,"mio":"high","akane":0,'
          '"ren":-2,"jin":99,"not-a-character":5,"kaito":2.5},'
          '"squad":["haruto"]}';

      final decoded = CampaignProgressCodec.decode(
        raw,
        knownStages: OrionCampaign.stages,
      );

      // Only `haruto` survives: `mio` is not an int, `akane`/`ren` fall below
      // 1, `jin` exceeds `GameBalance.characterMaxLevel`, `kaito` is not an
      // int and `not-a-character` is an unknown id.
      expect(decoded.ownedLevels, {Character.haruto: 4});
      expect(decoded.squad, [Character.haruto]);
    });

    test('restores both starters when the owned map decodes empty', () {
      const raw =
          '{"version":4,"stageResults":{},'
          '"ownedCharacters":{"not-a-character":5},'
          '"squad":["mio","not-a-character"]}';

      final decoded = CampaignProgressCodec.decode(
        raw,
        knownStages: OrionCampaign.stages,
      );

      expect(decoded.ownedLevels, CampaignSave.starterOwnedLevels);
      // `mio` is valid and owned once the starters are restored.
      expect(decoded.squad, [Character.mio]);
    });

    test('missing ownedCharacters restores the starters', () {
      const raw = '{"version":4,"stageResults":{}}';

      final decoded = CampaignProgressCodec.decode(
        raw,
        knownStages: OrionCampaign.stages,
      );

      expect(decoded.ownedLevels, CampaignSave.starterOwnedLevels);
      expect(decoded.squad, isEmpty);
    });

    test('skips duplicated, unknown, and unowned squad members', () {
      const raw =
          '{"version":4,"stageResults":{},'
          '"ownedCharacters":{"haruto":1,"mio":1,"akane":3},'
          '"squad":["haruto","mio","haruto","not-a-character","elena",'
          '"akane",7]}';

      final decoded = CampaignProgressCodec.decode(
        raw,
        knownStages: OrionCampaign.stages,
      );

      // Order is preserved; the second `haruto`, the unknown id, the unowned
      // `elena`, and the non-string `7` are each skipped individually.
      expect(decoded.squad, [Character.haruto, Character.mio, Character.akane]);
    });

    test('caps the squad at six members', () {
      const raw =
          '{"version":4,"stageResults":{},'
          '"ownedCharacters":{"hikari":1,"jin":1,"akane":1,"ren":1,'
          '"elena":1,"shiori":1,"rin":1,"kaito":1},'
          '"squad":["hikari","jin","akane","ren","elena","shiori",'
          '"rin","kaito"]}';

      final decoded = CampaignProgressCodec.decode(
        raw,
        knownStages: OrionCampaign.stages,
      );

      expect(decoded.squad, [
        Character.hikari,
        Character.jin,
        Character.akane,
        Character.ren,
        Character.elena,
        Character.shiori,
      ]);
    });

    test('non-v4 payloads are discarded as a fresh starter profile', () {
      // Versions 1–3 carried cleared-stage ids or tech purchases that predate
      // the character profile. They are never migrated: the whole payload —
      // progress included — resets to a fresh two-starter profile.
      const payloads = [
        '{"version":1,"clearedStageIds":["outpost-alpha"]}',
        '{"version":2,"stageResults":{"outpost-alpha":'
            '{"medal":"gold","bestBaseHealth":20}}}',
        '{"version":3,"stageResults":{"outpost-alpha":'
            '{"medal":"gold","bestBaseHealth":20}},'
            '"endlessBest":{"outpost-alpha":9},'
            '"techPurchases":["solar-capacitors"]}',
        '{"version":99,"stageResults":{"outpost-alpha":'
            '{"medal":"gold","bestBaseHealth":20}}}',
        '{"version":"4","stageResults":{}}',
        '{"stageResults":{"outpost-alpha":'
            '{"medal":"gold","bestBaseHealth":20}}}',
      ];

      for (final raw in payloads) {
        final decoded = CampaignProgressCodec.decode(
          raw,
          knownStages: OrionCampaign.stages,
        );
        expectFreshProfile(decoded);
      }
    });

    test('falls back to a fresh starter profile for corrupt data', () {
      for (final raw in [null, '', 'not-json', '[]', '42', '"a string"']) {
        final decoded = CampaignProgressCodec.decode(
          raw,
          knownStages: OrionCampaign.stages,
        );
        expectFreshProfile(decoded);
      }
    });

    test('in-memory store saves, loads, and resets the whole save', () async {
      final store = InMemoryCampaignProgressStore(
        knownStages: OrionCampaign.stages,
      );

      await store.save(
        save(
          progress: CampaignProgress(
            bestResultsByStageId: {
              'outpost-alpha': const StageResult(
                medal: StageMedal.clear,
                bestBaseHealth: 4,
              ),
            },
          ),
          ownedLevels: const {Character.haruto: 5, Character.mio: 1},
          squad: const [Character.mio],
          scrip: 410,
          firstTenFlareUsed: true,
        ),
      );
      final loaded = await store.load();
      expect(loaded.scrip, 410);
      expect(loaded.firstTenFlareUsed, isTrue);
      expect(
        loaded.progress.resultFor('outpost-alpha'),
        const StageResult(medal: StageMedal.clear, bestBaseHealth: 4),
      );
      expect(loaded.ownedLevels, {Character.haruto: 5, Character.mio: 1});
      expect(loaded.squad, [Character.mio]);

      await store.reset();
      expectFreshProfile(await store.load());
    });
  });

  group('CampaignSave transforms', () {
    test('the constructor rejects a negative Scrip wallet', () {
      // A negative wallet is never a valid profile: it must fail at
      // construction, not persist and then silently decode to zero on the
      // next load.
      expect(
        () => CampaignSave(
          progress: CampaignProgress(),
          ownedLevels: CampaignSave.starterOwnedLevels,
          squad: CampaignSave.starterSquad,
          scrip: -1,
        ),
        throwsArgumentError,
      );
    });

    test('copyWith rejects a negative Scrip wallet', () {
      // copyWith is the only write path — routing it through the validating
      // constructor means no transform can mint a negative save either.
      expect(() => save(scrip: 300).copyWith(scrip: -1), throwsArgumentError);
    });

    test('copyWith replaces only the given fields and keeps the wallet', () {
      final source = save(
        progress: CampaignProgress(
          bestResultsByStageId: const {
            'outpost-alpha': StageResult(
              medal: StageMedal.gold,
              bestBaseHealth: 20,
            ),
          },
        ),
        ownedLevels: const {Character.haruto: 4, Character.mio: 2},
        squad: const [Character.mio],
        scrip: 275,
      );

      final changed = source.copyWith(squad: const [Character.haruto]);

      expect(changed.scrip, 275);
      expect(changed.squad, [Character.haruto]);
      expect(changed.ownedLevels, {Character.haruto: 4, Character.mio: 2});
      expect(
        changed.progress.resultFor('outpost-alpha'),
        const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
      );
      // Transforms are pure — the source save is never mutated in place.
      expect(source.squad, [Character.mio]);
    });

    test('withSquad keeps Scrip and the rest of the profile', () {
      final changed = save(scrip: 180).withSquad(const [Character.mio]);

      expect(changed.scrip, 180);
      expect(changed.squad, [Character.mio]);
      expect(changed.ownedLevels, CampaignSave.starterOwnedLevels);
      expect(changed.progress.bestResultsByStageId, isEmpty);
    });

    group('firstTenFlareUsed', () {
      test('defaults to unused and derives eligibility from the roster', () {
        final fresh = save();

        expect(fresh.firstTenFlareUsed, isFalse);
        expect(fresh.firstTenFlareEligible, isTrue);
        expect(
          fresh.copyWith(firstTenFlareUsed: true).firstTenFlareEligible,
          isFalse,
        );
      });

      test('a full roster is never eligible', () {
        final full = save(
          ownedLevels: {for (final character in Character.values) character: 1},
          squad: const [],
        );

        expect(full.firstTenFlareUsed, isFalse);
        expect(full.firstTenFlareEligible, isFalse);
      });

      test('copyWith and every other transform preserve the flag', () {
        const result = StageResult(medal: StageMedal.clear, bestBaseHealth: 1);
        final used = save(scrip: 500, firstTenFlareUsed: true);

        // copyWith rides the flag along whenever it is not replaced — this is
        // the path the Endless save and every other whole-profile write uses.
        expect(
          used.copyWith(progress: used.progress).firstTenFlareUsed,
          isTrue,
        );
        expect(
          used.copyWith(squad: const [Character.mio]).firstTenFlareUsed,
          isTrue,
        );
        expect(used.withSquad(const [Character.mio]).firstTenFlareUsed, isTrue);
        expect(used.withLevelUp(Character.haruto).firstTenFlareUsed, isTrue);
        expect(
          used.withMissionWin('outpost-alpha', result, 100).firstTenFlareUsed,
          isTrue,
        );
      });
    });

    group('withLevelUp', () {
      test('spends the level cost and raises the owned level', () {
        final changed = save(
          ownedLevels: const {Character.haruto: 1, Character.mio: 2},
          squad: const [Character.haruto],
          scrip: 200,
        ).withLevelUp(Character.haruto);

        // GameBalance.levelUpCost(1) == 60.
        expect(changed.scrip, 200 - GameBalance.levelUpCost(1)!);
        expect(changed.ownedLevels, {Character.haruto: 2, Character.mio: 2});
        expect(changed.squad, [Character.haruto]);
      });

      test('charges the scaled cost for a mid-band level', () {
        final changed = save(
          ownedLevels: const {Character.haruto: 4, Character.mio: 1},
          scrip: 200,
        ).withLevelUp(Character.haruto);

        // GameBalance.levelUpCost(4) == 180.
        expect(changed.scrip, 200 - GameBalance.levelUpCost(4)!);
        expect(changed.ownedLevels[Character.haruto], 5);
      });

      test('rejects an unowned character without touching the save', () {
        final source = save(scrip: 500);

        expect(() => source.withLevelUp(Character.sayo), throwsStateError);
        expect(source.scrip, 500);
        expect(source.ownedLevels, CampaignSave.starterOwnedLevels);
      });

      test('rejects a purchase the wallet cannot cover', () {
        final source = save(scrip: GameBalance.levelUpCost(1)! - 1);

        expect(() => source.withLevelUp(Character.haruto), throwsStateError);
        expect(source.scrip, GameBalance.levelUpCost(1)! - 1);
        expect(source.ownedLevels[Character.haruto], 1);
      });

      test('rejects a character at the level cap', () {
        final source = save(
          ownedLevels: const {Character.haruto: GameBalance.characterMaxLevel},
          scrip: 9999,
        );

        expect(() => source.withLevelUp(Character.haruto), throwsStateError);
        expect(
          source.ownedLevels[Character.haruto],
          GameBalance.characterMaxLevel,
        );
        expect(source.scrip, 9999);
      });
    });

    group('withLevelsAtLeast', () {
      test('takes the maximum per member and leaves the rest untouched', () {
        final source = save(
          ownedLevels: const {Character.haruto: 2, Character.mio: 5},
          squad: const [Character.haruto, Character.mio],
          scrip: 123,
          firstTenFlareUsed: true,
        );
        final changed = source.withLevelsAtLeast(const {
          Character.haruto: 4,
          Character.mio: 3,
        });

        expect(changed.ownedLevels, {Character.haruto: 4, Character.mio: 5});
        expect(changed.squad, [Character.haruto, Character.mio]);
        expect(changed.scrip, 123);
        expect(changed.firstTenFlareUsed, isTrue);
      });

      test('equal and lower floors are idempotent', () {
        final source = save(
          ownedLevels: const {Character.haruto: 3, Character.mio: 1},
        );
        final changed = source.withLevelsAtLeast(const {
          Character.haruto: 3,
          Character.mio: 1,
        });
        expect(changed.ownedLevels, {Character.haruto: 3, Character.mio: 1});
      });

      test('rejects unowned or out-of-band floors without mutating', () {
        final source = save(
          ownedLevels: const {Character.haruto: 2, Character.mio: 2},
          scrip: 50,
        );
        expect(
          () => source.withLevelsAtLeast(const {Character.sayo: 2}),
          throwsStateError,
        );
        expect(
          () => source.withLevelsAtLeast(const {Character.haruto: 0}),
          throwsStateError,
        );
        expect(
          () => source.withLevelsAtLeast(const {
            Character.haruto: GameBalance.characterMaxLevel + 1,
          }),
          throwsStateError,
        );
        expect(source.ownedLevels, {Character.haruto: 2, Character.mio: 2});
        expect(source.scrip, 50);
      });

      test('round-trips the merged floors through the v4 codec', () {
        final merged = save(
          ownedLevels: const {Character.haruto: 2, Character.mio: 1},
        ).withLevelsAtLeast(const {Character.haruto: 5});
        final reloaded = CampaignProgressCodec.decode(
          CampaignProgressCodec.encode(merged),
          knownStages: OrionCampaign.stages,
        );
        expect(reloaded.ownedLevels[Character.haruto], 5);
        expect(reloaded.ownedLevels[Character.mio], 1);
      });
    });

    group('withFlareBatch', () {
      test('charges the pack and recruits a new character at level 1', () {
        final changed = save(
          scrip: 150,
        ).withFlareBatch(FlareBatch([newDraw(Character.sayo)]));

        expect(changed.scrip, 150 - GameBalance.flareCost);
        expect(changed.ownedLevels, {
          ...CampaignSave.starterOwnedLevels,
          Character.sayo: 1,
        });
      });

      test('refunds a duplicate draw at the configured rank rate', () {
        final changed = save(
          scrip: 100,
        ).withFlareBatch(FlareBatch([duplicateDraw(Character.haruto)]));

        // haruto is rank E → 10 Scrip back on the 100-cost single pull.
        expect(changed.scrip, 10);
        expect(changed.ownedLevels, CampaignSave.starterOwnedLevels);
      });

      test('replays a ten-pull: in-batch recruits count as owned', () {
        // The first sayo recruits; the second sayo is an in-batch duplicate
        // — the honest classification `FlareRules.roll` would have produced.
        final batch = FlareBatch([
          newDraw(Character.sayo),
          duplicateDraw(Character.sayo),
          duplicateDraw(Character.haruto),
          duplicateDraw(Character.mio),
          duplicateDraw(Character.haruto),
          duplicateDraw(Character.mio),
          duplicateDraw(Character.haruto),
          duplicateDraw(Character.mio),
          duplicateDraw(Character.haruto),
          duplicateDraw(Character.mio),
        ]);

        final changed = save(scrip: 1000).withFlareBatch(batch);

        expect(changed.scrip, 1000 - batch.cost + batch.totalScripRefund);
        expect(changed.ownedLevels, {
          ...CampaignSave.starterOwnedLevels,
          Character.sayo: 1,
        });
      });

      test('rejects pack counts outside the allowed sizes', () {
        for (final count in [0, 2, 5, 9, 11]) {
          final batch = FlareBatch([
            for (var index = 0; index < count; index += 1)
              duplicateDraw(Character.haruto),
          ]);
          expect(
            () => save(scrip: 100000).withFlareBatch(batch),
            throwsStateError,
            reason: 'count $count',
          );
        }
      });

      test('rejects a stale batch even when the wallet can afford it', () {
        // haruto is already owned — a NEW flag cannot be honest.
        expect(
          () => save(
            scrip: 100,
          ).withFlareBatch(FlareBatch([newDraw(Character.haruto)])),
          throwsStateError,
        );
        // sayo is unowned — a DUPLICATE flag has nothing to refund against.
        expect(
          () => save(
            scrip: 100,
          ).withFlareBatch(FlareBatch([duplicateDraw(Character.sayo)])),
          throwsStateError,
        );
      });

      test('rejects a misclassified in-batch duplicate', () {
        // The second sayo must read DUPLICATE; claiming NEW is stale.
        final batch = FlareBatch([
          newDraw(Character.sayo),
          newDraw(Character.sayo),
          duplicateDraw(Character.haruto),
          duplicateDraw(Character.mio),
          duplicateDraw(Character.haruto),
          duplicateDraw(Character.mio),
          duplicateDraw(Character.haruto),
          duplicateDraw(Character.mio),
          duplicateDraw(Character.haruto),
          duplicateDraw(Character.mio),
        ]);

        expect(() => save(scrip: 2000).withFlareBatch(batch), throwsStateError);
      });

      test('rejects a refund that does not match the configured rank rate', () {
        // Duplicate haruto (rank E) must refund 10 — not 999.
        expect(
          () => save(scrip: 100).withFlareBatch(
            FlareBatch([
              const FlareDraw(
                character: Character.haruto,
                isNew: false,
                scripRefund: 999,
              ),
            ]),
          ),
          throwsStateError,
        );
        // A new recruit declares no refund — a nonzero claim is invalid.
        expect(
          () => save(scrip: 100).withFlareBatch(
            FlareBatch([
              const FlareDraw(
                character: Character.sayo,
                isNew: true,
                scripRefund: 5,
              ),
            ]),
          ),
          throwsStateError,
        );
      });

      test('rejects a pack the wallet cannot cover', () {
        final source = save(scrip: GameBalance.flareCost - 1);

        expect(
          () => source.withFlareBatch(FlareBatch([newDraw(Character.sayo)])),
          throwsStateError,
        );
        expect(source.scrip, GameBalance.flareCost - 1);
        expect(source.ownedLevels, CampaignSave.starterOwnedLevels);
      });

      test('a duplicate refund cannot cover the upfront shortfall', () {
        // haruto is a starter — its duplicate would refund 10 Scrip, enough
        // to leave 5 after a 95-Scrip wallet paid 100. The fee is charged
        // upfront, so the speculative refund must not finance the pull.
        final source = save(scrip: GameBalance.flareCost - 5);

        expect(
          () => source.withFlareBatch(
            FlareBatch([duplicateDraw(Character.haruto)]),
          ),
          throwsStateError,
        );
        expect(source.scrip, GameBalance.flareCost - 5);
        expect(source.ownedLevels, CampaignSave.starterOwnedLevels);
      });

      FlareBatch duplicateTenBatch() => FlareBatch([
        for (var index = 0; index < 10; index += 1)
          duplicateDraw(index.isEven ? Character.haruto : Character.mio),
      ]);

      test('the first committed ten consumes the guarantee', () {
        final batch = FlareBatch([
          newDraw(Character.sayo),
          for (var index = 1; index < 10; index += 1)
            duplicateDraw(index.isEven ? Character.haruto : Character.mio),
        ]);

        final changed = save(scrip: 1000).withFlareBatch(batch);

        expect(changed.firstTenFlareUsed, isTrue);
        expect(changed.scrip, 1000 - batch.cost + batch.totalScripRefund);
        expect(changed.ownedLevels[Character.sayo], 1);
        expect(changed.squad, CampaignSave.starterSquad);
      });

      test('a full roster still consumes the first ten', () {
        // No new recruit is possible, so the ordinary ten duplicates are a
        // valid first ten — the explicit full-roster exception.
        final changed = save(
          ownedLevels: {for (final character in Character.values) character: 1},
          squad: const [],
          scrip: 1000,
        ).withFlareBatch(duplicateTenBatch());

        expect(changed.firstTenFlareUsed, isTrue);
        expect(changed.scrip, 1000 - 1000 + 100);
      });

      test('a single pull never consumes the guarantee', () {
        final changed = save(
          scrip: 200,
        ).withFlareBatch(FlareBatch([duplicateDraw(Character.haruto)]));

        expect(changed.firstTenFlareUsed, isFalse);
        expect(changed.firstTenFlareEligible, isTrue);
      });

      test('rejects an eligible all-duplicate first ten and leaves the save '
          'untouched', () {
        final source = save(scrip: 1000);

        expect(
          () => source.withFlareBatch(duplicateTenBatch()),
          throwsStateError,
        );
        expect(source.firstTenFlareUsed, isFalse);
        expect(source.scrip, 1000);
        expect(source.ownedLevels, CampaignSave.starterOwnedLevels);
      });

      test('a later all-duplicate ten is valid once the guarantee is used', () {
        final changed = save(
          scrip: 1000,
          firstTenFlareUsed: true,
        ).withFlareBatch(duplicateTenBatch());

        expect(changed.firstTenFlareUsed, isTrue);
        expect(changed.scrip, 1000 - 1000 + 100);
      });

      test('an unaffordable eligible ten leaves the guarantee unused', () {
        final source = save(scrip: 999);
        final batch = FlareBatch([
          newDraw(Character.sayo),
          for (var index = 1; index < 10; index += 1)
            duplicateDraw(Character.haruto),
        ]);

        expect(() => source.withFlareBatch(batch), throwsStateError);
        expect(source.firstTenFlareUsed, isFalse);
        expect(source.scrip, 999);
      });
    });

    group('withMissionWin', () {
      const result = StageResult(medal: StageMedal.gold, bestBaseHealth: 20);

      test('records the best result and credits the award', () {
        final changed = save(
          ownedLevels: const {Character.haruto: 3, Character.mio: 1},
          squad: const [Character.mio],
          scrip: 40,
        ).withMissionWin('outpost-alpha', result, 1050);

        expect(changed.scrip, 1090);
        expect(changed.progress.resultFor('outpost-alpha'), result);
        expect(changed.ownedLevels, {Character.haruto: 3, Character.mio: 1});
        expect(changed.squad, [Character.mio]);
      });

      test('a non-improving result still credits the captured award', () {
        const prior = StageResult(medal: StageMedal.gold, bestBaseHealth: 20);
        const worse = StageResult(medal: StageMedal.clear, bestBaseHealth: 3);
        final changed = save(
          progress: CampaignProgress(
            bestResultsByStageId: const {'outpost-alpha': prior},
          ),
          scrip: 40,
        ).withMissionWin('outpost-alpha', worse, 125);

        // Best stays gold/20; the wallet still gains the replay award.
        expect(changed.progress.resultFor('outpost-alpha'), prior);
        expect(changed.scrip, 165);
      });

      test('rejects a negative award without recording anything', () {
        final source = save(scrip: 40);

        expect(
          () => source.withMissionWin('outpost-alpha', result, -1),
          throwsStateError,
        );
        expect(source.scrip, 40);
        expect(source.progress.resultFor('outpost-alpha'), isNull);
      });

      test('a zero award records the result without touching the wallet', () {
        final changed = save(
          scrip: 40,
        ).withMissionWin('outpost-alpha', result, 0);

        expect(changed.scrip, 40);
        expect(changed.progress.resultFor('outpost-alpha'), result);
      });
    });
  });

  group('SharedPreferencesCampaignProgressStore', () {
    const key = 'test.campaign.progress';

    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    test('saves and loads the whole save through the configured key', () async {
      final preferences = await SharedPreferences.getInstance();
      final store = SharedPreferencesCampaignProgressStore(
        preferences: preferences,
        knownStages: OrionCampaign.stages,
        key: key,
      );

      await store.save(
        save(
          progress: CampaignProgress(
            bestResultsByStageId: {
              'outpost-alpha': const StageResult(
                medal: StageMedal.clear,
                bestBaseHealth: 4,
              ),
            },
          ),
          ownedLevels: const {Character.haruto: 2, Character.mio: 1},
          squad: const [Character.haruto, Character.mio],
          firstTenFlareUsed: true,
        ),
      );

      expect(preferences.getString(key), isNotNull);
      final loaded = await store.load();
      expect(
        loaded.progress.resultFor('outpost-alpha'),
        const StageResult(medal: StageMedal.clear, bestBaseHealth: 4),
      );
      expect(loaded.ownedLevels, {Character.haruto: 2, Character.mio: 1});
      expect(loaded.squad, [Character.haruto, Character.mio]);
      expect(loaded.firstTenFlareUsed, isTrue);
    });

    test('reset clears progress', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        key: CampaignProgressCodec.encode(
          save(
            progress: CampaignProgress(
              bestResultsByStageId: {
                'outpost-alpha': const StageResult(
                  medal: StageMedal.clear,
                  bestBaseHealth: 4,
                ),
              },
            ),
          ),
        ),
      });
      final preferences = await SharedPreferences.getInstance();
      final store = SharedPreferencesCampaignProgressStore(
        preferences: preferences,
        knownStages: OrionCampaign.stages,
        key: key,
      );

      await store.reset();

      expect(preferences.getString(key), isNull);
      expectFreshProfile(await store.load());
    });

    test('malformed stored state falls back to a fresh profile', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{key: 42});
      final preferences = await SharedPreferences.getInstance();
      final store = SharedPreferencesCampaignProgressStore(
        preferences: preferences,
        knownStages: OrionCampaign.stages,
        key: key,
      );

      expectFreshProfile(await store.load());
    });

    group('failed writes', () {
      const unrelatedKey = 'test.unrelated';

      // The committed profile durable storage holds before the failed write.
      CampaignSave committedSave() {
        return save(
          scrip: 750,
          ownedLevels: const {Character.haruto: 1, Character.mio: 6},
          squad: const [Character.mio],
          progress: CampaignProgress(
            endlessBestByStageId: const {'outpost-alpha': 4},
          ),
          firstTenFlareUsed: true,
        );
      }

      // A payload that is never committed — visibly different from the
      // committed profile so a divergent cache cannot pass unnoticed.
      CampaignSave attemptedSave() {
        return save(
          scrip: 90,
          ownedLevels: const {Character.haruto: 2},
          squad: const [Character.haruto],
          progress: CampaignProgress(
            endlessBestByStageId: const {'outpost-alpha': 9},
          ),
        );
      }

      void expectCommittedProfile(CampaignSave loaded) {
        expect(loaded.scrip, 750);
        expect(loaded.firstTenFlareUsed, isTrue);
        expect(loaded.progress.endlessBestFor('outpost-alpha'), 4);
        expect(loaded.ownedLevels, {Character.haruto: 1, Character.mio: 6});
        expect(loaded.squad, [Character.mio]);
      }

      /// Installs a durable fake platform holding [values] (unprefixed keys)
      /// and resets the SharedPreferences singleton to read from it — the
      /// platform-store seam the production code already talks through.
      _UnreliableSharedPreferencesStore installPlatform(
        Map<String, Object> values,
      ) {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final platform = _UnreliableSharedPreferencesStore.withData(
          <String, Object>{
            for (final entry in values.entries)
              'flutter.${entry.key}': entry.value,
          },
        );
        SharedPreferencesStorePlatform.instance = platform;
        addTearDown(() => SharedPreferences.setMockInitialValues({}));
        return platform;
      }

      SharedPreferencesCampaignProgressStore buildStore(
        SharedPreferences preferences,
      ) {
        return SharedPreferencesCampaignProgressStore(
          preferences: preferences,
          knownStages: OrionCampaign.stages,
          key: key,
        );
      }

      Future<Object?> durableValue(
        _UnreliableSharedPreferencesStore platform,
        String preferencesKey,
      ) async {
        // `getAll` returns what the platform actually persists — the
        // 'flutter.'-prefixed keys, unaffected by the wrapper's cache.
        return (await platform.getAll())['flutter.$preferencesKey'];
      }

      test('a rejected save reports failure and load() still serves the '
          'committed profile', () async {
        final platform = installPlatform(<String, Object>{
          key: CampaignProgressCodec.encode(committedSave()),
          unrelatedKey: 'keep-me',
        });
        final preferences = await SharedPreferences.getInstance();
        final store = buildStore(preferences);

        platform.setValueReturnsFalse = true;
        await expectLater(
          store.save(attemptedSave()),
          throwsA(isA<StateError>()),
        );

        // The platform never moved — the attempted payload is nowhere in
        // durable storage and the unrelated preference is intact.
        expect(
          await durableValue(platform, key),
          CampaignProgressCodec.encode(committedSave()),
        );
        expect(await durableValue(platform, unrelatedKey), 'keep-me');

        // The failed write must not leak into what the store serves — here
        // or through a second store built on the same SharedPreferences.
        expectCommittedProfile(await store.load());
        expectCommittedProfile(await buildStore(preferences).load());

        // A same-process reload against durable storage confirms the
        // committed payload survived — and leaves the unrelated preference.
        await preferences.reload();
        expect(
          preferences.getString(key),
          CampaignProgressCodec.encode(committedSave()),
        );
        expect(preferences.getString(unrelatedKey), 'keep-me');
      });

      test('a save whose platform write throws propagates it and leaves '
          'load() serving the committed profile', () async {
        final platform = installPlatform(<String, Object>{
          key: CampaignProgressCodec.encode(committedSave()),
        });
        final preferences = await SharedPreferences.getInstance();
        final store = buildStore(preferences);

        final writeError = Exception('platform rejected the write');
        platform.setValueError = writeError;
        await expectLater(
          store.save(attemptedSave()),
          throwsA(same(writeError)),
        );

        expect(
          await durableValue(platform, key),
          CampaignProgressCodec.encode(committedSave()),
        );
        expectCommittedProfile(await store.load());
      });

      test('a rejected reset reports failure and load() still serves the '
          'committed profile', () async {
        final platform = installPlatform(<String, Object>{
          key: CampaignProgressCodec.encode(committedSave()),
        });
        final preferences = await SharedPreferences.getInstance();
        final store = buildStore(preferences);

        platform.removeReturnsFalse = true;
        await expectLater(store.reset(), throwsA(isA<StateError>()));

        // The removal never reached durable storage.
        expect(
          await durableValue(platform, key),
          CampaignProgressCodec.encode(committedSave()),
        );
        expectCommittedProfile(await store.load());
      });

      test('a reset whose platform removal throws propagates it and leaves '
          'load() serving the committed profile', () async {
        final platform = installPlatform(<String, Object>{
          key: CampaignProgressCodec.encode(committedSave()),
        });
        final preferences = await SharedPreferences.getInstance();
        final store = buildStore(preferences);

        final removeError = Exception('platform rejected the removal');
        platform.removeError = removeError;
        await expectLater(store.reset(), throwsA(same(removeError)));

        expect(
          await durableValue(platform, key),
          CampaignProgressCodec.encode(committedSave()),
        );
        expectCommittedProfile(await store.load());
      });

      test('when the post-failure cache refresh also fails, load() surfaces '
          'the refresh error instead of the uncommitted value', () async {
        final platform = installPlatform(<String, Object>{
          key: CampaignProgressCodec.encode(committedSave()),
        });
        final preferences = await SharedPreferences.getInstance();
        final store = buildStore(preferences);

        platform.setValueReturnsFalse = true;
        final refreshError = Exception('platform store unreadable');
        platform.getAllError = refreshError;
        await expectLater(
          store.save(attemptedSave()),
          throwsA(isA<StateError>()),
        );

        // The wrapper cache still holds the attempted payload but it cannot
        // be trusted — load() must surface the refresh failure, not serve
        // the uncommitted value.
        await expectLater(store.load(), throwsA(same(refreshError)));

        // Once the platform recovers the next load resyncs and serves the
        // committed profile again.
        platform.setValueReturnsFalse = false;
        platform.getAllError = null;
        expectCommittedProfile(await store.load());
      });

      test('a retried save after a failure commits the new payload', () async {
        final platform = installPlatform(<String, Object>{
          key: CampaignProgressCodec.encode(committedSave()),
        });
        final preferences = await SharedPreferences.getInstance();
        final store = buildStore(preferences);
        final attempted = attemptedSave();

        platform.setValueReturnsFalse = true;
        await expectLater(store.save(attempted), throwsA(isA<StateError>()));

        platform.setValueReturnsFalse = false;
        await store.save(attempted);

        expect(
          await durableValue(platform, key),
          CampaignProgressCodec.encode(attempted),
        );
        final loaded = await store.load();
        expect(loaded.scrip, attempted.scrip);
        expect(loaded.progress.endlessBestFor('outpost-alpha'), 9);
        expect(loaded.ownedLevels, {Character.haruto: 2});
        expect(loaded.squad, [Character.haruto]);
      });

      test('every store sharing the instance refuses the contaminated cache '
          'while refresh is unavailable', () async {
        final platform = installPlatform(<String, Object>{
          key: CampaignProgressCodec.encode(committedSave()),
        });
        final preferences = await SharedPreferences.getInstance();
        final storeA = buildStore(preferences);
        // Constructed before the failure: the contaminated cache is shared
        // state, not part of A's per-store bookkeeping.
        final storeB = buildStore(preferences);

        platform.setValueReturnsFalse = true;
        final refreshError = Exception('platform store unreadable');
        platform.getAllError = refreshError;
        await expectLater(
          storeA.save(attemptedSave()),
          throwsA(isA<StateError>()),
        );

        // A stays quarantined — but B shares the same contaminated cache
        // without sharing A's bookkeeping, and so does a store constructed
        // after the failure. Both must surface the refresh error instead of
        // the attempted payload still sitting in the cache.
        await expectLater(storeA.load(), throwsA(same(refreshError)));
        await expectLater(storeB.load(), throwsA(same(refreshError)));
        await expectLater(
          buildStore(preferences).load(),
          throwsA(same(refreshError)),
        );

        // Recovery: once the platform reads again every store serves the
        // committed profile.
        platform.setValueReturnsFalse = false;
        platform.getAllError = null;
        expectCommittedProfile(await storeB.load());
        expectCommittedProfile(await storeA.load());
      });

      test('a pending write completing after a later failed write cannot '
          'certify the contaminated cache', () async {
        final platform = installPlatform(<String, Object>{
          key: CampaignProgressCodec.encode(committedSave()),
        });
        final preferences = await SharedPreferences.getInstance();
        final store = buildStore(preferences);

        // Write A is held in flight at the platform while every other write
        // and the refresh fail. Write B then replaces the cache entry and is
        // rejected — the cache holds B's uncommitted payload with durable
        // storage still at the committed profile.
        final delayed = Completer<bool>();
        platform.delayedSetValue = delayed;
        platform.setValueReturnsFalse = true;
        final refreshError = Exception('platform store unreadable');
        platform.getAllError = refreshError;

        final pendingA = store.save(committedSave().copyWith(scrip: 800));
        await expectLater(
          store.save(attemptedSave()),
          throwsA(isA<StateError>()),
        );

        // A completing successfully must not certify the cache B left
        // behind: the read still cannot be trusted while refresh fails.
        delayed.complete(true);
        await pendingA;
        await expectLater(store.load(), throwsA(same(refreshError)));

        // Recovery serves A — the write that actually committed — never B.
        platform.getAllError = null;
        platform.setValueReturnsFalse = false;
        final loaded = await store.load();
        expect(loaded.scrip, 800);
        expect(loaded.ownedLevels, {Character.haruto: 1, Character.mio: 6});
        expect(loaded.squad, [Character.mio]);
      });
    });
  });

  group('CampaignModifiers', () {
    test(
      'side-stage results persist and produce correct campaign modifiers',
      () async {
        final store = InMemoryCampaignProgressStore(
          knownStages: OrionCampaign.stages,
        );

        final progress = CampaignProgress(
          bestResultsByStageId: {
            'outpost-alpha': const StageResult(
              medal: StageMedal.clear,
              bestBaseHealth: 1,
            ),
            'nebula-relay': const StageResult(
              medal: StageMedal.clear,
              bestBaseHealth: 1,
            ),
            'salvage-rift': const StageResult(
              medal: StageMedal.clear,
              bestBaseHealth: 1,
            ),
            'void-bastion': const StageResult(
              medal: StageMedal.clear,
              bestBaseHealth: 1,
            ),
          },
        );

        await store.save(save(progress: progress));

        final loaded = await store.load();
        final modifiers = CampaignModifiers.fromProgress(
          loaded.progress,
          OrionCampaign.stages,
        );

        expect(modifiers.bonusGold, GameBalance.salvageRiftGoldBonus);
        expect(modifiers.bonusHealth, GameBalance.voidBastionHealthBonus);
        expect(modifiers.hasChallengeBadge, isTrue);
      },
    );
  });
}

/// A durable in-memory platform store whose `setValue`, `remove` and `getAll`
/// can each be switched to fail the way a real platform reports a rejected
/// write — `false` or a thrown error. `getAll` backs the refresh
/// SharedPreferences performs on `reload()`, so failing it models a
/// platform that cannot be re-read.
class _UnreliableSharedPreferencesStore extends InMemorySharedPreferencesStore {
  _UnreliableSharedPreferencesStore.withData(super.data) : super.withData();

  bool setValueReturnsFalse = false;
  Exception? setValueError;

  /// When non-null, the next `setValue` returns this completer's future —
  /// holding the write in flight at the platform until the test completes
  /// it — then clears itself so later writes take the normal paths.
  Completer<bool>? delayedSetValue;
  bool removeReturnsFalse = false;
  Exception? removeError;
  Exception? getAllError;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    final error = setValueError;
    if (error != null) {
      throw error;
    }
    final delayed = delayedSetValue;
    if (delayed != null) {
      delayedSetValue = null;
      // The write stays in flight at the platform until the completer
      // resolves; only an accepted result reaches durable storage.
      if (await delayed.future) {
        return super.setValue(valueType, key, value);
      }
      return false;
    }
    if (setValueReturnsFalse) {
      return false;
    }
    return super.setValue(valueType, key, value);
  }

  @override
  Future<bool> remove(String key) async {
    final error = removeError;
    if (error != null) {
      throw error;
    }
    if (removeReturnsFalse) {
      return false;
    }
    return super.remove(key);
  }

  @override
  Future<Map<String, Object>> getAll() async {
    final error = getAllError;
    if (error != null) {
      throw error;
    }
    return super.getAll();
  }
}

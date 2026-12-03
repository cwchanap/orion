import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/orion_defense_game.dart';
import 'package:orion/game/rules/board_layout.dart';
import 'package:orion/game/rules/module_offer_picker.dart';

/// Regression for the run-I investigation (fix rounds 4-5): after the REAL
/// module-draft flow — two real `game.update` waves, the real draft offer,
/// the real `selectRunModule` — a tap at Haruto's own anchor must still
/// select him and his radial upgrade must land with the exact gold debit,
/// with the module genuinely acquired in the session.
///
/// Unlike the round-4 widget fixture it replaces, nothing is injected at the
/// snapshot layer: the chip state comes from the session itself, so the
/// post-offer assertions cannot be invalidated by a republish.
///
/// Headless real-game harness, same convention as
/// `stage_one_starters_win_test.dart`: real spawns and combat through
/// `game.update(1/30)`, no force-completion. The widget layer is not mounted,
/// so this covers the headless selection/upgrade path only — the mounted
/// radial, painted ring, board-viewport drift and browser hit-testing are
/// E2E scope. The assertions target the snapshot state the radial renders
/// from (`selectedTower`) plus the upgrade/gold effects.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const tickSeconds = 1.0 / 30.0;

  /// Hard bound per wave (200 game-seconds): real waves finish in ~20-60s,
  /// so exceeding this means the loop is stuck.
  const maxWaveTicks = 6000;

  test('post-offer Haruto tap selects him and his upgrade lands with the '
      'exact gold debit', () {
    const harutoCell = GridPosition(5, 5);
    const mioCell = GridPosition(4, 8);
    final game = OrionDefenseGame(
      stage: OrionCampaign.stageOne,
      squad: const {Character.haruto: 1, Character.mio: 1},
      moduleOfferPicker: _FirstOfferedPicker(),
    );
    game.onGameResize(Vector2(360, 640));
    // Mounted roots enqueue component adds like production; unattached
    // roots mutate children during updateTree and throw
    // ConcurrentModificationError.
    // ignore: invalid_use_of_internal_member
    game.setMounted();
    game.processLifecycleEvents();

    expect(game.snapshot.phase, GamePhase.build);

    // Deploy both members through the real board-tap pipeline at the
    // app's own anchor points (no direct session mutation).
    for (final (character, cell) in const [
      (Character.haruto, harutoCell),
      (Character.mio, mioCell),
    ]) {
      expect(
        BoardLayout.isBuildableCell(cell),
        isTrue,
        reason: 'fixture cell $cell must be buildable',
      );
      game.handleBoardTap(game.boardCellCenter(cell));
      game.placeTower(character);
      expect(
        game.snapshot.placedTowers.where((t) => t.character == character),
        isNotEmpty,
        reason: '$character must deploy at $cell through the real pipeline',
      );
    }
    const harutoDeployCost = 50;
    const mioDeployCost = 80;
    final goldAfterDeploys = game.snapshot.gold;
    expect(
      goldAfterDeploys,
      GameBalance.startingGold - harutoDeployCost - mioDeployCost,
    );

    // Waves 1 and 2 as real combat. No upgrades bought: the tier-1 duo
    // survives wave 2 (leaks may happen) and the saved gold guarantees the
    // post-offer upgrade below is affordable.
    for (var wave = 1; wave <= 2; wave += 1) {
      game.startWave();
      expect(game.snapshot.phase, GamePhase.wave);
      var ticks = 0;
      while (game.snapshot.phase == GamePhase.wave) {
        game.update(tickSeconds);
        ticks += 1;
        expect(
          ticks,
          lessThanOrEqualTo(maxWaveTicks),
          reason: 'wave $wave exceeded $maxWaveTicks ticks',
        );
      }
      expect(game.snapshot.phase, GamePhase.build);
      expect(
        game.snapshot.baseHealth,
        greaterThan(0),
        reason: 'the tier-1 duo must survive wave $wave for this fixture',
      );
    }

    // The real draft offer is now pending (draft 1 opens at the wave-3
    // build); take it through the real API.
    final offer = game.snapshot.pendingRunModuleOffer;
    expect(offer, isNotNull, reason: 'draft 1 must open at the wave-3 build');
    final moduleId = offer!.moduleIds.first;
    game.selectRunModule(offer.offerId, moduleId);
    expect(game.snapshot.pendingRunModuleOffer, isNull);
    // The module is genuinely in the session — the state the round-4
    // fixture faked at the snapshot layer.
    expect(game.snapshot.acquiredRunModules, contains(moduleId));

    // Deselect, then tap Haruto's anchor again — the exact post-offer
    // interaction run I could not complete. The radial renders from
    // selectedTower, so the tap must select the tower, not a neighbouring
    // cell. Select Mio first so the off-board tap is a real deselection.
    game.handleBoardTap(game.boardCellCenter(mioCell));
    expect(game.snapshot.selectedTower?.character, Character.mio);
    const offBoardTap = Offset(-1, -1);
    expect(game.boardCellAt(offBoardTap), isNull);
    game.handleBoardTap(offBoardTap);
    expect(game.snapshot.selectedCell, isNull);
    expect(game.snapshot.selectedTower, isNull);
    game.handleBoardTap(game.boardCellCenter(harutoCell));
    final selected = game.snapshot.selectedTower;
    expect(selected, isNotNull);
    expect(selected!.character, Character.haruto);
    expect(game.snapshot.selectedCell, isNull);
    expect(game.snapshot.pendingRunModuleOffer, isNull);

    // The radial's upgrade action must land with the exact gold debit.
    const harutoTierTwoCost = 70;
    final goldBefore = game.snapshot.gold;
    expect(goldBefore, greaterThanOrEqualTo(harutoTierTwoCost));
    game.upgradeSelectedTower();
    expect(game.snapshot.selectedTower!.level, 2);
    expect(game.snapshot.selectedTower!.character, Character.haruto);
    expect(game.snapshot.gold, goldBefore - harutoTierTwoCost);
    // The acquired module survives the upgrade (persistence only —
    // `contains` does not speak to draft uniqueness, which the session's
    // own offer flow owns).
    expect(game.snapshot.acquiredRunModules, contains(moduleId));
    expect(game.snapshot.pendingRunModuleOffer, isNull);
  });
}

/// Deterministic offer picker: returns the first [count] session-provided
/// candidates in the order [GameSession] presents them.
final class _FirstOfferedPicker implements ModuleOfferPicker {
  @override
  List<RunModuleId> pick(List<RunModuleId> candidates, {required int count}) {
    return List<RunModuleId>.unmodifiable(candidates.take(count));
  }
}

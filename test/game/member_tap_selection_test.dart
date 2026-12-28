import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/components/tower_component.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/orion_defense_game.dart';
import 'package:orion/game/rules/board_layout.dart';

import 'game_test_fixtures.dart';

/// HPA-1282 item 2 and 7: how a board tap resolves against deployed members
/// and an open member menu.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // (4,5) is open ground; the cell above it, (4,4), is enemy path — the exact
  // spot the UAT's tap on Haruto's head landed.
  const feetCell = GridPosition(4, 5);
  const cellAbove = GridPosition(4, 4);

  final squad = testSquadOf([Character.haruto, Character.mio]);

  OrionDefenseGame newGame() {
    final game = OrionDefenseGame(squad: squad);
    addTearDown(game.stateNotifier.dispose);
    game.onGameResize(Vector2(360, 640));
    return game;
  }

  void deploy(OrionDefenseGame game, GridPosition cell, Character member) {
    game.handleBoardTap(game.boardCellCenter(cell));
    game.placeTower(member);
    game.update(0);
    game.processLifecycleEvents();
  }

  /// A canvas point [cells] tilted rows straight above [cell]'s center, plus
  /// [sideways] rows to the right.
  Offset above(
    OrionDefenseGame game,
    GridPosition cell,
    double cells, {
    double sideways = 0,
  }) {
    final center = game.boardCellCenter(cell);
    // The next cell can be lane, which is drawn lower, so take the row height
    // from two cells on open snow.
    final pitch =
        (game.boardCellCenter(const GridPosition(1, 9)) -
                game.boardCellCenter(const GridPosition(1, 8)))
            .dy;
    return center + Offset(sideways * pitch, -cells * pitch);
  }

  group('tap on a deployed member', () {
    test('its head over path ground selects the member', () {
      final game = newGame();
      deploy(game, feetCell, Character.haruto);
      game.handleBoardTap(const Offset(2, 2)); // deselect

      // The chibi stands ~1.75 rows tall, so 0.9 rows up is on its body — and
      // inside the cell above, which is enemy path.
      final head = above(game, feetCell, 0.9);
      expect(game.boardCellAt(head), cellAbove, reason: 'test precondition');
      expect(BoardLayout.isPathCell(cellAbove), isTrue);

      game.handleBoardTap(head);

      expect(game.snapshot.selectedTower?.character, Character.haruto);
      expect(game.snapshot.selectedCell, isNull);
    });

    test('the middle of an open cell above a member selects the cell', () {
      final game = newGame();
      // (1,7) is open ground directly above (1,8). The chibi's head covers
      // the lower part and middle of it, but players aim at the middle of the
      // cell they want to deploy on, so an open cell stays a deploy target.
      const feet = GridPosition(1, 8);
      const openAbove = GridPosition(1, 7);
      expect(BoardLayout.isBuildableCell(openAbove), isTrue);
      deploy(game, feet, Character.haruto);
      game.handleBoardTap(const Offset(2, 2));

      for (final cells in [0.6, 0.9, 1.0]) {
        final point = above(game, feet, cells);
        expect(game.boardCellAt(point), openAbove, reason: 'precondition');

        game.handleBoardTap(point);

        expect(
          game.snapshot.selectedCell,
          openAbove,
          reason: '$cells cells above the feet must select the open cell',
        );
        expect(game.snapshot.selectedTower, isNull);
      }

      // The member is still one tap away on their own cell.
      game.handleBoardTap(game.boardCellCenter(feet));
      expect(game.snapshot.selectedTower?.character, Character.haruto);
    });

    test('its feet cell still selects the member', () {
      final game = newGame();
      deploy(game, feetCell, Character.haruto);
      game.handleBoardTap(const Offset(2, 2));

      game.handleBoardTap(game.boardCellCenter(feetCell));

      expect(game.snapshot.selectedTower?.character, Character.haruto);
    });

    test('beside the head the path cell above stays selectable', () {
      final game = newGame();
      deploy(game, feetCell, Character.haruto);
      game.handleBoardTap(const Offset(2, 2));

      // 0.57 rows to the side is outside the body box (about 0.52 either
      // side of the feet) yet still inside the cell above.
      final beside = above(game, feetCell, 0.9, sideways: 0.57);
      expect(game.boardCellAt(beside), cellAbove, reason: 'test precondition');

      game.handleBoardTap(beside);

      expect(game.snapshot.selectedTower, isNull);
      expect(game.snapshot.selectedCell, cellAbove);
    });

    test('above the top of the art a path cell stays selectable', () {
      final game = newGame();
      // The tilted chibi is about 1.75 rows tall, so its head reaches the
      // lower part of the lane two rows up.
      const feet = GridPosition(1, 3);
      const lane = GridPosition(1, 1);
      deploy(game, feet, Character.haruto);
      game.handleBoardTap(const Offset(2, 2));

      final overhead = above(game, feet, 1.95);
      expect(game.boardCellAt(overhead), lane, reason: 'test precondition');

      game.handleBoardTap(overhead);

      expect(game.snapshot.selectedTower, isNull);
      expect(game.snapshot.selectedCell, lane);
    });

    test('art hit box runs from the feet up the drawn height', () {
      final game = newGame();
      deploy(game, feetCell, Character.haruto);
      final tower = game.children.whereType<TowerComponent>().single;

      final bounds = tower.artHitBounds;
      expect(bounds.bottom, 0);
      expect(bounds.height, closeTo(tower.radius * 4.2, 1e-9));
      expect(bounds.center.dx, 0);
      expect(bounds.width, lessThan(bounds.height));
    });

    test('a head over another member\'s cell leaves that member selected', () {
      final game = newGame();
      const upper = GridPosition(1, 8);
      const lower = GridPosition(1, 9);
      deploy(game, upper, Character.haruto);
      deploy(game, lower, Character.mio);
      game.handleBoardTap(const Offset(2, 2));

      // 1.1 cells above the lower feet is on the lower member's head, but it
      // sits inside the upper member's own cell, where the grid decides.
      final point = above(game, lower, 1.1);
      expect(game.boardCellAt(point), upper, reason: 'test precondition');

      game.handleBoardTap(point);

      expect(game.snapshot.selectedTower?.character, Character.haruto);
    });
  });

  group('tap on bare board while a member menu is open', () {
    test('only closes the menu and selects no cell', () {
      final game = newGame();
      deploy(game, feetCell, Character.haruto);
      game.handleBoardTap(game.boardCellCenter(feetCell));
      expect(game.snapshot.selectedTower, isNotNull);

      game.handleBoardTap(game.boardCellCenter(const GridPosition(1, 8)));

      expect(game.snapshot.selectedTower, isNull);
      expect(game.snapshot.selectedCell, isNull);
    });

    test('the next tap on bare board selects that cell again', () {
      final game = newGame();
      deploy(game, feetCell, Character.haruto);
      game.handleBoardTap(game.boardCellCenter(feetCell));
      game.handleBoardTap(game.boardCellCenter(const GridPosition(1, 8)));

      game.handleBoardTap(game.boardCellCenter(const GridPosition(1, 8)));

      expect(game.snapshot.selectedCell, const GridPosition(1, 8));
    });

    test('tapping another member switches the menu to them', () {
      final game = newGame();
      const other = GridPosition(1, 8);
      deploy(game, feetCell, Character.haruto);
      deploy(game, other, Character.mio);
      game.handleBoardTap(game.boardCellCenter(feetCell));

      game.handleBoardTap(game.boardCellCenter(other));

      expect(game.snapshot.selectedTower?.character, Character.mio);
    });

    test('tapping outside the board closes the menu', () {
      final game = newGame();
      deploy(game, feetCell, Character.haruto);
      game.handleBoardTap(game.boardCellCenter(feetCell));

      game.handleBoardTap(const Offset(1, 1));

      expect(game.snapshot.selectedTower, isNull);
      expect(game.snapshot.selectedCell, isNull);
    });
  });

  test('a short tap on Recall publishes the hold hint as feedback', () {
    final game = newGame();

    game.showRecallHint();

    expect(game.snapshot.feedback, 'Hold to recall.');
  });
}

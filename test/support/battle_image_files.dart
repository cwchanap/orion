/// Every image a battle's `OrionDefenseGame.onLoad` loads through Flame, for
/// widget tests that warm the image cache first: the loads cannot finish on a
/// test's fake clock. Each test adds its own squad's chibi and attack files.
const List<String> battleImageFiles = [
  'reactor_rim_ui/boards/nebula.png',
  'orion_path_tiles.png',
  'orion_sprite_sheet.png',
  'orion_tower_variety_sheet.png',
  'orion_boss_sheet.png',
  'enemies/brute.png',
  'enemies/crawler.png',
  'enemies/elite_walker.png',
  'enemies/ice_shelled_walker.png',
  'enemies/regrowing_brute.png',
  'enemies/regrowing_walker.png',
  'enemies/scrap_plated_brute.png',
  'enemies/scrap_plated_walker.png',
  'enemies/walker.png',
  'scenery/lantern_post.png',
  'scenery/palisade.png',
  'scenery/pine_medium.png',
  'scenery/pine_small.png',
  'scenery/pine_tall.png',
  'scenery/rock_cluster.png',
  'scenery/rock_large.png',
  'scenery/supply_crates.png',
];

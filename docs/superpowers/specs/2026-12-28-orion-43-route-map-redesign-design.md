# ORION-43 — Route map and mission entry redesign: design

**Plane:** [ORION-43 · Orion: Redesign the route map and mission entry (HPA-995)](https://app.plane.so/cwchanap/browse/ORION-43/). Nothing blocks it. It is the last open screen of the menu redesign tracker, ORION-50.

**Baseline:** main `0a3f971`. **References** (ticket attachments): `Map · 390 × 844`, `Map · 320 × 568` and `Last-Hearth.html` (Map screens). The supplementary mockup `orion-43-map-screens.html` and its captures `map-screens-390.jpg` and `map-screens-320.jpg` show the same design inside the game's real top and tab bars, with the states that the first package leaves out: a locked route, a fully cleared campaign, saving, and Japanese and Chinese.

## 1. Goal and scope

The map leads with pictures of the seven routes. Tapping one selects it. The panel below shows that route's wave count and Hearth health, and Deploy opens its briefing.

Today a tap opens the briefing at once and the panel only ever shows the recommended route. At 320 × 568 the panel and Deploy are below the fold, the plot also scrolls sideways, and a "Swipe up for mission" hint makes up for it.

**In scope**

- Route nodes with location art, one status badge each, and a highlight on the selected route.
- The mission panel and Deploy for the selected route, including a locked one.
- The whole map, panel and button on one screen, without a scroll, at 390 × 844 and 320 × 568.
- New and changed strings in English, Japanese and Traditional Chinese.

**Non-goals**

- The briefing, squad selection, launch path, unlock rules, medals, rewards and save format.
- The shell's bars, as in the Camp, Codex and Flare tickets. The one exception is the map's own title (section 4).
- The title screen. Continue still opens the recommended route's briefing directly.
- New artwork, audio or dependencies, map zoom or pan, and selection that survives leaving the tab.
- Compatibility shims for removed parameters, keys or strings.

## 2. Behavior

| Event | Result |
| --- | --- |
| Open the map | The recommended route is selected, using the existing `recommendedStage` rule. |
| Tap any route, locked or not | It becomes the selected route. Nothing else opens. |
| Deploy on an open or cleared route | The existing briefing opens for that route. Dismissing it returns to the map with the same route selected, and Deploy opens that route again. |
| Deploy right after another tap, before the screen redraws | Deploy reads the selection, the busy flag and the lock when it fires, not when it was drawn. It opens the newly selected route, or nothing if that route is locked. It never opens the earlier one. |
| A locked route is selected | The panel still shows its waves and Hearth health. The button is disabled and reads `LOCKED`, with `Clear Frozen Rail Yard to unlock` below. |
| A save or reset is in flight | Deploy is disabled and shows a spinner with `SAVING…` under its label. Routes can still be selected. A locked route keeps its `LOCKED` state. |
| The recommended route changes while the map is open, such as after a reset | The selection returns to the recommended route. |
| Leave the tab or finish a mission, then come back | The recommended route is selected again, so a first clear moves the player on to the next route. |

Hearth health keeps today's formula: the campaign bonus, then the route's own modifiers. White Bastion therefore shows 5 less than the others.

## 3. Layout

Sizes are logical pixels. **Compact** means a viewport height under 740, as in the sibling screens. The shell leaves 703 px at 844 and 427 px at 568.

**Plot.** It takes the height that the panel and button leave: about 537 px, or 292 when compact.

- Node centres sit at the mockup's positions. The frame keeps every node, glow and badge inside the plot.
- A playable node is 14% of the plot height, between 48 and 72. A locked one is 12.5%, between 44 and 64, and its art is dimmed. Every node has a tap area of at least 48 × 48, and none overlap.
- The selected node has the cyan ring and glow. It replaces today's pulse rings and `NEXT` flag.
- Each node has one badge at its bottom edge: a lock, a map pin when open, or the best medal when cleared. The medals keep today's three shapes (check, medal, trophy) and colours, and the node's border takes the medal colour.
- All connections are the same pale dashed line.
- The backdrop is today's map art with a lighter, even scrim, so the snow stays visible.
- The Challenge Badge stays as a small star in the empty top right corner once it is earned. The map is the only place that shows it.

**Panel.** An 80 × 64 picture, the route name, then the wave count and Hearth health with their icons. When compact, the picture is 54 × 46.

**Deploy.** The bevelled gold button that Flare uses. At default text it is 56 high at both sizes, which holds the two-line locked and saving states in all three languages. Selecting a route, or starting or ending a save, then moves no node as long as the shell message stays the same.

The 56 is a minimum. With larger text a wrapped reason makes the button taller, the panel can grow too, and the plot takes what is left. Nodes may then move when the selection changes. That is accepted, because reserving the tallest state would need measured text.

**When it does not fit.** The plot never gets shorter than 240 px. With larger text or in landscape, the plot, panel and button scroll together as one region. The map's own text wraps and is never cut.

**How it is sized.** One `CustomScrollView` holds a `SliverFillRemaining(hasScrollBody: false)` with a column: the plot in an `Expanded`, then the panel, then Deploy. The plot is a `CustomMultiChildLayout` whose delegate takes all the height it is given, or 240 when the height is unbounded, and places its children with `SectorMapLayout`. The sliver asks for the column's intrinsic height, which gives the 240 px floor. No text is measured by hand, unlike in Flare.

A throwaway widget test ran this structure in the real shell with the real title and button, at 390 × 844, 320 × 568 and 568 × 320, at 1×, 1.5×, 2× and 3× text, with and without a shell message. It threw no layout error, the plot never went below 240 px, and it scrolled only where the content did not fit.

**Screen readers.** Each node is a button with a selected state, and keeps today's label: name, main or optional, status or medal, reward and blueprint. The panel reads as one sentence with the name, waves and Hearth health. The button says `Deploy to Frozen Rail Yard`, or why it is unavailable.

## 4. Modules

- **`world_map_view.dart`** keeps the selection as local state and builds the plot, panel and button. Its parameters shrink to the stages, progress, campaign modifiers, one busy flag and `onDeploy`.
  - Deleted: the header with its counters, completion line and swipe hint, the name captions, medal pips, extra node glyphs, pulse rings, the `NEXT` flag, the empty-campaign state, the horizontal scroll and the standalone mode.
- **`sector_map_layout.dart`** stays pure and returns node positions and sizes for a plot size, plus the list of connections. The per-id anchor table and the grid fallback for unknown stages go. A stage with no map position, or one outside 0 to 1, throws an `ArgumentError`.
- **`stage_definition.dart`:** `mapColumn` and `mapRow` become one optional `({double x, double y})? mapPosition`, in fractions of the plot. It is a plain record, so `campaign/` stays free of `dart:ui`. A new route then declares its place next to its other data, and test fixtures that never show the map can omit it.
- **`orion_campaign.dart`:** `validateStages` reports a stage whose position is missing or outside 0 to 1, so a campaign mistake fails in the campaign tests and not when the map opens.
- **`orion_atlas_sprite.dart`:** nodes and the panel use the existing stage art through `cacheWidth`. Every use on the map passes the same width, 80 px (the panel picture, the largest use) times the device pixel ratio. Each route is then decoded once, and a node that changes size does not decode it again. The square stage crop stays, because the title screen uses it. The crest descriptors lose their only user and go, and `pubspec.yaml` stops bundling the crest folder. The crest files stay in DVC, so this PR changes no asset.
- **`orion_game_page.dart`:** the map's messages move from its header to the shell's message line. The page keeps its two message fields, each with one job:
  - `_mapFeedback` holds campaign notices: a failed load, a recovered profile, an unsaved mission or Endless result, a failed save, a finished reset. The title screen and the map show it. It outlives a tab switch and clears as today, when the problem is resolved or a mission starts.
  - `_shellFeedback` holds notices raised on Camp, Flare or Codex. Leaving the tab clears it.
  - The shell gets `_mapFeedback` on the map and `_shellFeedback` on the other tabs. No writer changes, so no notice is lost.
- The map's busy flag is `_isBusy`, as for Camp and Flare. The "is locked" message and its callback go, because selecting a locked route now explains itself. `_startStage` keeps its unlock guard and its busy messages.
- **`orion_menu_shell.dart`:** the map's visible title uses the existing short string `Map`, as in the mockup. `PATROL MAP` is cut to `PATROL…` at 320 px today. Its spoken name stays `Patrol Map`, as on the tab. `OrionTitle` always speaks its visible text, so it gains an optional `semanticsLabel`.
- **Strings.** New: the unlock reason, the panel sentence, and the spoken forms of the button. The locked label is the existing `commonStatusLocked` in capitals. `mapDeploy` becomes `DEPLOY`, like the other gold buttons. Every string that only the deleted parts used goes from all three ARB files. The short stage names stay, because the Codex uses them, and so does the reset message.

## 5. Trade-offs

- **One more tap to reach a briefing.** The mockup and the ticket both ask for select, then Deploy. For the recommended route, which is already selected, it is still one tap.
- **Names leave the map.** Only the selected route shows its name, as in the mockup. This is what lets seven routes fit at 320 px. Each node keeps its tooltip and spoken label.
- **Modifiers, route numbers, optional rewards and blueprints are no longer visible on the map.** The briefing already shows them, one tap away. The tracker asks for less text.
- **Medal icons instead of the mockup's plain check.** The map is where a player looks for a route that still lacks gold.
- **Shell messages push the map down.** A message takes 30 px at the top, or 46 when it wraps to its maximum of two lines. The plot still has 246 px at 320 × 568. At default text the nodes move only when a message appears or clears, not when a route is selected.

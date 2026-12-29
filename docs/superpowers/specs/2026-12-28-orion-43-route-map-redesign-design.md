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
| Deploy on an open or cleared route | The existing briefing opens for that route. Dismissing it returns to the map with the same route selected. |
| A locked route is selected | The panel still shows its waves and Hearth health. The button is disabled and reads `LOCKED`, with `Clear Frozen Rail Yard to unlock` below. |
| A save or reset is in flight | Deploy is disabled and shows a spinner with `SAVING…`. Routes can still be selected. |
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

**Deploy.** The bevelled gold button that Flare uses, 56 high at both sizes. That height holds the two-line locked and saving states in all three languages, so selecting a route never moves the map.

**When it does not fit.** The plot never gets shorter than 240 px. With larger text or in landscape, the plot, panel and button scroll together as one region. Text wraps and is never cut.

**Screen readers.** Each node is a button with a selected state, and keeps today's label: name, main or optional, status or medal, reward and blueprint. The panel reads as one sentence with the name, waves and Hearth health. The button says `Deploy to Frozen Rail Yard`, or why it is unavailable.

## 4. Modules

- **`world_map_view.dart`** keeps the selection as local state and builds the plot, panel and button. Its parameters shrink to the stages, progress, campaign modifiers, one busy flag and `onDeploy`.
  - Deleted: the header with its counters, completion line and swipe hint, the name captions, medal pips, extra node glyphs, pulse rings, the `NEXT` flag, the empty-campaign state, the horizontal scroll and the standalone mode.
- **`sector_map_layout.dart`** stays pure and returns node positions and sizes for a plot size, plus the list of connections. The per-id anchor table and the grid fallback for unknown stages go.
- **`stage_definition.dart`:** `mapColumn` and `mapRow` become one optional map position in fractions of the plot. A new route then declares its place next to its other data, and test fixtures that never show the map can omit it.
- **`orion_atlas_sprite.dart`:** nodes and the panel use the existing stage art, decoded once per route at display size. The crest descriptors lose their only user and go, and `pubspec.yaml` stops bundling the crest folder. The crest files stay in DVC, so this PR changes no asset.
- **`orion_game_page.dart`:** the map's messages go to the shell's message line, as on the other tabs. The "is locked" message and its callback go, because selecting a locked route now explains itself. `_startStage` keeps its unlock guard.
- **`orion_menu_shell.dart`:** the map's visible title uses the existing short string `Map`, as in the mockup. `PATROL MAP` is cut to `PATROL…` at 320 px today. Its spoken name stays `Patrol Map`.
- **Strings.** New: the locked label, the unlock reason, the panel sentence, and the spoken forms of the button. `mapDeploy` becomes `DEPLOY`, like the other gold buttons. Every string that only the deleted parts used goes from all three ARB files.

## 5. Trade-offs

- **One more tap to reach a briefing.** The mockup and the ticket both ask for select, then Deploy. For the recommended route, which is already selected, it is still one tap.
- **Names leave the map.** Only the selected route shows its name, as in the mockup. This is what lets seven routes fit at 320 px. Each node keeps its tooltip and spoken label.
- **Modifiers, route numbers, optional rewards and blueprints are no longer visible on the map.** The briefing already shows them, one tap away. The tracker asks for less text.
- **Medal icons instead of the mockup's plain check.** The map is where a player looks for a route that still lacks gold.
- **Shell messages push the map down.** A message takes 29 to 44 px at the top. The nodes move only when a message appears or clears, not when a route is selected.

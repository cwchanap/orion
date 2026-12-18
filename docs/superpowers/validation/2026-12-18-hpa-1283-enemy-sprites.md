# HPA-1283 Frostbitten enemy sprites

Status: art only, **not wired into the game yet** (the enemy loader still uses the two sprites in `orion_sprite_sheet.png`). Wiring gets its own ticket once the owner approves the art.

## What shipped

Nine transparent PNGs in the DVC target `assets/images/enemies/` (pointer `assets/images/enemies.dvc`). No image is committed to Git; review sheets are attached to the Linear ticket and the PR, not stored in the repo.

| File | Archetype | In-game name | Source | sha256 (prefix) |
| --- | --- | --- | --- | --- |
| `walker.png` | `EnemyArchetype.basicDrone` | Walkers | today's sheet cell (unchanged pixels, scaled 360/348) | `b0b587ab6af6` |
| `elite_walker.png` | `EnemyArchetype.basicEliteDrone` | Elite Walkers | Codex candidate c4 (round 2) | `96d59af1f80c` |
| `scrap_plated_walker.png` | `EnemyArchetype.armoredDrone` | Scrap-plated Walkers | Codex candidate c3 | `ccba1f9b7a47` |
| `ice_shelled_walker.png` | `EnemyArchetype.shieldedDrone` | Ice-shelled Walkers | Codex candidate c2 | `39eec5b11ce3` |
| `crawler.png` | `EnemyArchetype.swarmDrone` | Crawlers | Codex candidate c2 | `4ba74a0c766f` |
| `regrowing_walker.png` | `EnemyArchetype.regenDrone` | Regrowing Walkers | Codex candidate c4 (round 2) | `0a6b3d0dd0e2` |
| `brute.png` | `EnemyArchetype.heavyDrone` | Brutes | today's sheet cell (unchanged pixels, scaled 360/348) | `c5a1458218f1` |
| `scrap_plated_brute.png` | `EnemyArchetype.armoredHeavyDrone` | Scrap-plated Brutes | Codex candidate c3 | `7af09288961c` |
| `regrowing_brute.png` | `EnemyArchetype.regenHeavyDrone` | Regrowing Brutes | Codex candidate c5 (round 2) | `13a2b1f05253` |

## Canvas contract (for the wiring ticket)

- Every file is **512x512 RGBA**, one subject, horizontally centred on its solid body, with the bottom of the solid body (alpha >= 160, the feet or the crawler's hands and feet) on **y = 488**.
- Fit heights of the solid body: walker 360 px (today's walker scaled by 360/348, brute by the same factor), elite 430, scrap-plated walker 366, ice-shelled 372, crawler 190 (width 334, about 84% of the walker's footprint), regrowing walker 360, scrap-plated and regrowing brutes 346. Width is capped at 440.
- Today's sprites fill 348 of 362 px (96%) of their cell and are drawn in a box of `radius * 2 * 1.75` board units. The new walker fills 70% of its canvas, so to keep the walker the same on-board size the 512 box must be drawn about **1.37x** larger than today's box (one shared constant). The headroom is what allows the taller elite and the glows.
- The elite, regrowing walker and regrowing brute carry an intentional soft cyan or teal glow (alpha up to about 57). It can reach about 8 px below the feet line, so always anchor on the solid feet line, never on the alpha box. Invisible alpha specks (alpha < 10) were zeroed before fitting.

## Generation

- Generator: the **Codex built-in image generator** (model id not exposed), run per image as `codex exec --model gpt-6-luna -c model_reasoning_effort=xhigh ... -i <reference> ...`, one image per run, with today's walker (six walker types) or brute (two brute types) on a 1024 px transparent canvas as the reference. This is the same generator that drew the walker and brute in HPA-925.
- Why not the Image API: the first `gpt-image-2.6-sunburst` call failed with `insufficient_quota` (no credits), so nothing came from the API. The owner approved Codex as the fallback.
- 30 candidates in all: 3 per type, plus 3 more each for the elite, the regrowing walker and the regrowing brute (round 2, because the round 1 glow and teal were too faint at 40 px). All came back with real alpha, so no background removal was needed; fitting only crops, scales and places them.
- Candidates are not stored in the repository (images stay out of Git).

### Shared style prompt

Match the supplied chibi reference's proportions, clean crisp anime outlines and cel-shading. Three-quarter view, readable at 38 pixels, strong compact silhouette, cold winter blue and white with restrained warm accents. Transparent background, centered full subject with generous empty margin. Eerie and frozen, no gore, no text, no frame, no scenery or ground shadow. A new enemy variant for a 2D tower-defense game, drawn in exactly the same art style as the reference image: a chibi-proportioned Frostbitten zombie with crisp dark anime outlines of the same weight, flat cel shading with the same level of detail and the same palette family, three-quarter view facing the camera slightly toward the viewer's right, messy pale silver hair, glowing white-blue eyes, pale blue-grey skin, orange knit scarf, fur-trimmed tattered dark-blue coat, tied-on brown belts and pouches, brown boots with fur cuffs, icicles and frost crystals. Eerie but not gory. It must look like the same set as the reference: same face style, same hair style, same outline, same rendering. Full body, exactly one character, centred, with a large empty transparent margin on all sides (the figure fills only about 70% of the canvas height and width at most), nothing cropped. Fully transparent background: no ground, no cast shadow, no snow floor, no scenery, no text, no frame, no gridlines, no extra characters, no white outline halo around the figure. Use the walker in the reference image as the base character and proportions.

### Per-type variant paragraphs

**elite_walker**: ELITE WALKER. The same walker redrawn about 20% TALLER and leaner: longer legs and torso, narrower shoulders, slimmer limbs, same coat and orange scarf, same chibi-style head. Sharper, taller ice-crown spikes rising from the head and jagged ice spikes on both shoulders. A bright pale-cyan and white frost glow hugs the whole body like a soft aura, and the eyes blaze bright cyan-white. The glow is the identity of this enemy: soft, luminous pale-blue/white, close to the body (within about 40 px of it), fading fully to transparent well inside the canvas edges.

*Round 2 addition:* at 40 pixels tall the aura was too faint. Make the frost glow much stronger and unmistakable when the sprite is shrunk to 40 pixels: a thick, bright, saturated electric-cyan (about #26d8ff, not pale white) luminous aura band roughly 50 to 70 pixels wide all around the whole body and the ice crown, brightest next to the outline and fading smoothly outward, plus bright cyan rim light on the coat edges and blazing cyan eyes. The aura is semi-transparent glow only (no solid fill), and it must fade to fully transparent well before any canvas edge. Keep the tall, lean build and the sharp ice crown.

**scrap_plated_walker**: SCRAP-PLATED WALKER. The same walker with rusty orange-brown scrap-metal plates bolted and strapped on over the coat: a big chest plate, one very large oversized shoulder plate on the near shoulder, a plate strapped onto the forearm, and a dented rusty pot or bucket worn as a helmet piece on top of the head over the hair. Visible rivets, bolts and leather straps, scratched and dented dull rust-orange and steel-brown metal. The rusty orange-brown metal must be clearly the dominant colour of the body, contrasting strongly against the pale blue skin. Same face, scarf, boots.

**ice_shelled_walker**: ICE-SHELLED WALKER. The same walker encased in a thick translucent, strongly saturated mid-blue ice crust (vivid azure/cobalt blue, clearly MORE saturated than the pale blue of the plain walker) covering torso, shoulders and both arms like a shell of faceted ice plates with bright white highlight edges. Chunkier and rounder silhouette than the plain walker: wider rounded shoulders, thick round bulky arms, a heavy body; the zombie is still visible inside and under the ice, and the head, silver hair, glowing eyes, orange scarf and boots stay visible. Saturated blue is the dominant colour of the sprite.

**crawler**: CRAWLER. The same zombie, but LOW to the ground on all fours, scuttling forward like a spider: torso nearly horizontal, knees bent, long thin arms with clawed hands reaching forward to the ground, head thrust forward toward the viewer's right with a snarling mouth and glowing white-blue eyes, orange scarf trailing behind in the air. Same face, silver hair, coat, boots and colours. The whole figure is much smaller than the standing walker: only about 60% of the walker's height and clearly wider than it is tall (roughly 1.5 times as wide as tall), keeping the same large transparent margin around it.

**regrowing_walker**: REGROWING WALKER. The same walker with glowing teal-green frost veins branching through the skin and across the clothes, a glowing teal-green heart-shaped patch on the chest where the coat is torn, glowing teal-green eyes instead of white-blue ones, and a few teal-green crystalline sprouts growing from the shoulders. Teal-green is the identity colour of this enemy, a clear emerald/teal glow (around #2fe0b0) on the veins, chest patch, eyes and sprouts only. Keep the orange scarf and the rest of the design.

*Round 2 addition:* at 40 pixels tall the teal was too subtle. Make teal-green clearly the first colour you notice: thick, bright, glowing teal-green (about #2fe0b0) frost veins covering most of the coat, both arms and both legs and the face; the dark-blue coat itself shifted toward deep teal-green; a large bright glowing teal heart-shaped patch on the chest; big teal crystal sprouts, as large as the head's hair spikes, on both shoulders and the back; blazing teal-green eyes; and a soft teal glow aura hugging the figure, fading to fully transparent before any canvas edge. Keep the orange scarf and the rest of the design.

**scrap_plated_brute**: SCRAP-PLATED BRUTE. The same hulking brute with the same build, scarf and some ice crystals, but with rusty orange-brown scrap-metal plates bolted and strapped on: big riveted scrap-metal shoulder pauldrons, a heavy chest plate strapped over the coat, and both fists wrapped in scrap metal and chain. Visible rivets, bolts and leather straps, scratched and dented dull rust-orange and steel-brown metal. The rusty orange-brown metal must be clearly the dominant colour of the body, contrasting against the pale blue skin.

**regrowing_brute**: REGROWING BRUTE. The same hulking brute with glowing teal-green frost veins across the skin and the clothes, a glowing teal-green patch on the chest, glowing teal-green eyes instead of white-blue ones, and teal-green crystal sprouts replacing the blue ice crystals on the shoulders and back. Teal-green is the identity colour of this enemy, a clear emerald/teal glow (around #2fe0b0). Keep the orange scarf and the rest of the design.

*Round 2 addition:* at 40 pixels tall the teal was too subtle on the body. Make teal-green clearly the first colour you notice: thick, bright, glowing teal-green (about #2fe0b0) frost veins covering most of the coat, both huge arms, the hands, the legs and the face; the dark-blue coat itself shifted toward deep teal-green; a large bright glowing teal patch on the chest; big teal crystal sprouts on both shoulders and the back; blazing teal-green eyes; and a soft teal glow aura hugging the figure, fading to fully transparent before any canvas edge. Keep the hulking build, the orange scarf and the rest of the design.

## Review notes

- Checked at in-game size (about 37 px body height, 3x enlarged), as flat silhouettes, and on dark and white backgrounds for fringes. All nine are tellable apart by colour or silhouette without the trait icon.
- An independent review found no major problems. Notes kept for the owner: the elite's glow is a saturated cyan, not pale blue (round 1 had pale blue but vanished at 40 px); the regrowing walker is mostly teal crystal rather than veins on the navy coat (the round 1 veins version also vanished at 40 px); the ice-shelled walker is the most saturated colour in the set; the scrap-plated walker is the closest pair to the plain walker (shape is the same, rust brown versus navy).

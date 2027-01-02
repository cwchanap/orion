# ORION-62: active skills — design

**Plane:** [ORION-62 · Orion: Active skills the player casts during a wave](https://app.plane.so/cwchanap/browse/ORION-62/).

**Needs first:** ORION-63 (mixed waves, PR #87) merged, because both change the battle proofs. ORION-66 ([Sound]) before this PR can merge, because it supplies the two sound files. Everything except those two sounds can be built without it. **Blocks:** ORION-64 (boss moves).

## 1. Goal and scope

Today the player only watches once a wave starts. After this change, every deployed member has one active skill that charges during waves. The player casts it with one tap, and it aims itself. Good timing should help, but a player who never casts must still be able to win every route that is winnable today.

**In scope**

- Twelve skills, one per member, available from tier 1.
- A row of skill cards in the wave dock, a ready ring on the board and a short cast banner.
- The active skill on the Camp member page and in the Codex.
- Text in English, Japanese and Traditional Chinese, and the two sound cues.

**Non-goals**

- Auto-cast, manual aiming, skill levels, voice lines and new art.
- Making the sound files (ORION-66) and raising the difficulty (ORION-65).
- Boss wind-ups and BREAK cards (ORION-64). This design only leaves the place for them.
- Saving a battle in progress, landscape layouts, and keeping old saves or test helpers working.

## 2. Rules

**Charge**

- Each deployed member stores at most one charge. It fills in 20 s for ranks E and D, 25 s for C and B, 30 s for A and 35 s for S.
- It fills in game time, and only while at least one enemy is on the field. So it follows 1x, 2x and 3x, and stops on pause and between waves.
- It is kept between waves and through tier upgrades and level-ups. Recall, restart and a new battle set it back to zero.

**Cast**

- A tap casts only if the charge is full, the game is not paused and the skill has a target. Otherwise nothing happens and the charge is kept.
- Damage is a multiple of the member's own current damage, so levels, tiers, Field Modules and route rules already count.
- Armor and ice shells react as they do to that member's normal attack. Extras that only belong to a normal hit, such as Mio's tier 3 burst, do not apply.

| Member | Skill (English / 繁中 / 日本語) | Effect |
| --- | --- | --- |
| Haruto | Covering Fire / 掩護射擊 / 援護射撃 | 3.5x to the five front-most enemies in range |
| Mio | Flash Fry / 猛火快炒 / 強火炒め | A burst on each of the three front-most in range, 1.2x to everyone in its splash radius. Bursts can overlap |
| Sayo | White Arrow / 白羽箭 / 白羽の矢 | 2.5x to all on a line through the front-most in range, across the whole board, 1.5 times as wide as her shot |
| Tetsuo | All Hands Launch / 全機出動 / 全機発進 | Launches as many extra drones as his active limit, on top of that limit |
| Rin | Cold Snap / 寒流 / 寒波 | 3x to all in range, and slows them to 35% speed for 4 s |
| Kaito | Thunderclap / 驚雷 / 霹靂 | 2.5x chain from the front-most in range, up to 12 enemies, no fall-off, jumps 1.5 times as far |
| Elena | Bullseye / 正中紅心 / 必中の一射 | 6x to the enemy with the most health, anywhere |
| Shiori | Mass Dose / 全面投藥 / 一斉投与 | Corrodes every enemy for 5 s at 3 times her corrosion damage, with her armor shred |
| Akane | Crimson Rain / 紅蓮火雨 / 紅蓮の雨 | 3x to all in range |
| Ren | Event Horizon / 事件視界 / 事象の地平 | One burst on the front-most in range, 1.5 times his field radius, 6x, holds for 2.5 s |
| Hikari | Sunrise / 日出 / 日の出 | 3.5x to every enemy |
| Jin | Stillness / 萬籟俱寂 / 静寂 | 0.6x to every enemy, holds for 3 s |

"Hold" stops movement only. Regrowth, ice shells and boss summons go on. Bosses are held for half the time.

## 3. Architecture

| Part | Owner | What it does |
| --- | --- | --- |
| Skill table | `models/` | One entry per `Character`: charge time by rank, multiplier and other numbers. No text |
| Skill resolver | new file in `rules/`, no Flame | Takes the skill, the member's stats and position, and the enemies. Returns hits and effects, or "no target" |
| Charge | `GameSession` | Stores it per member, fills it, spends it, resets it |
| Hold | `EnemyLogic` | A timer beside slow that skips movement |
| Applying and drawing | `OrionDefenseGame` and its components | Applies the result through the normal damage and kill paths, and draws it with today's effects |
| Skill state | `GameSnapshot` | Per deployed member: seconds left, ready, or ready without a target |

Key decisions:

- **One resolver answers two questions.** The card asks "is there a target?" and the cast asks "who is hit?". Using the same code means a READY card never fails. ORION-64 later asks a third question, "would this hit the boss?", so the result must list the enemies hit.
- **The resolver reuses today's rules.** Range and order come from `TowerTargeting`, chain and line selection from `CombatEffects`. Skills always pick the front-most enemy, whatever targeting mode the member is set to, so the same tap always does the same thing.
- **The session owns the charge.** An upgrade replaces the placed member and the board component is only drawing, so neither is a safe home. Each member can be deployed once, so the member is the key.
- **The snapshot changes only when the card changes.** The game compares whole seconds and the state, and publishes when one differs. Otherwise every frame would rebuild the whole battle screen.
- **Hold is not a very strong slow.** Slow cannot go below 25% speed, and a hold must not overwrite a slow that is still running.
- **Extra drones still belong to Tetsuo** for Recall, restart and stat updates, but they never count toward his drone limit or free a place in it.
- **Two new cues in `GameFeedback`:** skill ready (once, when a charge fills) and skill cast.

## 4. Screens

The [mockup](https://drive.google.com/drive/folders/1ZL4Jp_tmoAIy_WdHVCs-z6nj97fKushM) is the reference. It is also attached to the ticket.

- **Skill row.** One card per deployed member, in squad order, between the wave status strip and the pause and speed buttons. Six cards share the width, each at least 44 pt wide on a 320 pt screen.
- **Card states.** Charging: shaded face with seconds left, name below. Ready: amber with READY. Ready without a target: full face, no glow, and NO FOE (無目標 / 敵なし) in place of READY. That wording is new here; the ticket only says that the card tells the player.
- **Ready ring.** Amber, on the board, under a member whose card says READY.
- **Banner.** Portrait and skill name at the bottom of the board for about 0.8 s. It sits above the message toast and never takes taps. A new cast replaces the old banner. With Reduced Motion it fades in place.
- **Tapping the board in a wave.** A tap on an empty cell no longer selects it, because that swapped the dock for the squad rail. It still closes an open member menu, and enemies and members stay tappable. The wave version of the squad rail can no longer be reached, so it is deleted.
- **Camp and Codex.** One shared card, always open, above the tier 3 signature: skill name, ACTIVE and the charge time, and one line of description. Codex search finds the skill name.

**The board must not move when a wave starts.** The screen reserves space for the tallest dock it has seen, so the wave dock may not be taller than the build dock. Measured room for the skill row, after its 8 pt gap, was the same or larger in Japanese and Chinese:

| Text size | 320 x 568 | 390 x 844 |
| --- | --- | --- |
| 100% | 121 pt | 65 pt |
| 130% | 133 pt | 89 pt |
| 200% | 61 pt | 61 pt |

So cards are 64 pt tall. Above 130% text they are 60 pt and leave out the name; the face, the state and the screen reader label stay.

## 5. Measured results

A throwaway version of all twelve skills ran on top of PR #87, in the real game loop at 360 x 640. "Casting" means a script that taps each card when it is ready and at least two enemies are in range or a boss is on the field.

| Squad | Never casting | Casting |
| --- | --- | --- |
| Haruto and Mio, level 1 | Lose Dead Foundry, White Bastion, Aurora Gate and The Cold Heart | Lose the same four |
| Six E to C members, level 4 | Win all seven. White Bastion 13/15, The Cold Heart 9/20 | Win all seven. White Bastion 15/15, The Cold Heart 20/20 |
| Six B to S members, level 1 | Win all seven at full health | Win all seven at full health |

- The level 1 pair also lost every one of 120 more casting runs: 20 placements on each of the three later main routes, tapping either at once or at a good moment. None of them cleared wave 8.
- The level 4 squad cast 28 times on White Bastion and 30 times on The Cold Heart, about four casts a wave.
- Tapping every card at once did almost as well as waiting. So skills are fair to a beginner, and timing starts to matter with boss moves (ORION-64).
- Strong squads already win at full health, so skills cannot show there. ORION-65 raises the difficulty once all the new systems are in.

## 6. Trade-offs

- **Charge by time, not by attacks.** Attacks would reward fast members and made skills too rare in an earlier trial. Time is easy to show as a number.
- **Automatic aim, no choice of target.** Less control, but one tap works on a phone at 3x speed.
- **Reused effects instead of new art.** Skills look related to normal attacks. The banner and the sound mark the moment.
- **Skills make the game easier until ORION-65.** Tuning the climb now would mean doing it twice.

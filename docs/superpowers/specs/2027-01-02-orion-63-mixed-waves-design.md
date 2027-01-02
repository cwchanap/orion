# ORION-63: mixed enemy waves — design

**Plane:** [ORION-63 · Orion: Mixed enemy waves on the six later routes](https://app.plane.so/cwchanap/browse/ORION-63/).

**Blocked by:** nothing. **Blocks:** ORION-64 (boss moves). **Baseline:** main `5f20f0b`.

## 1. Goal and scope

On every route after Ember Road, each wave holds one enemy type, apart from the boss. The right answer never changes during a wave, so squad choice, placement and targeting matter little. After this change, waves 3 to 8 of those six routes send two or three enemy types, one group after the other.

**In scope**

- New wave tables for the six later routes.
- A small fix to the scanner's recommended members, so that every enemy type in a mixed wave gets an answer (section 4).
- Tests that guard the shape of the tables and the battle results.

**Non-goals**

- Ember Road, the health climb from ORION-61, prices, clear bonuses and enemy stats.
- New enemy types, art, text or screens. Overlapping or random spawns.
- Raising the difficulty again. ORION-65 does that once, after skills, boss moves and bonds are in.
- Keeping old Endless records comparable. Endless reuses each route's waves, so it becomes mixed there too. That is intended.

## 2. Wave tables

Names are the enemy ids without "Drone". The order is the spawn order. Waves 1 and 2 stay single because they introduce the route's enemies. The boss stays alone as the last group of wave 8.

| Wave | Frozen Rail Yard (`nebula-relay`) | Sunken Depot, side (`salvage-rift`) | Dead Foundry (`asteroid-foundry`) |
| --- | --- | --- | --- |
| 1 | 10 basic | 14 swarm | 8 basic |
| 2 | 6 shielded | 18 swarm | 6 armored |
| 3 | 5 basic, 2 shielded | 4 basic, 6 swarm | 5 armored, 5 basic |
| 4 | 5 shielded, 6 basic | 4 shielded, 8 swarm | 3 armored, 3 shielded |
| 5 | 12 swarm, 2 shielded | 2 regen, 18 swarm | 5 heavy, 6 swarm |
| 6 | 6 shielded, 4 regen | 5 regen, 10 swarm | 6 armored, 4 regen |
| 7 | 3 shielded, 4 regen, 4 swarm | 1 heavy, 6 swarm | 5 armoredHeavy, 6 shielded |
| 8 + boss | 6 shielded, 3 regenHeavy | 4 heavy, 12 swarm | 7 armoredHeavy, 7 armored |

| Wave | Aurora Gate (`aurora-gate`) | White Bastion, side (`void-bastion`) | The Cold Heart (`singularity-core`) |
| --- | --- | --- | --- |
| 1 | 8 basic | 6 armored | 10 basic |
| 2 | 4 shielded | 8 shielded | 6 armored |
| 3 | 3 shielded, 3 regen | 4 heavy, 4 armored | 3 armored, 3 shielded |
| 4 | 3 armored, 3 regen | 2 heavy, 4 regen | 4 armored, 4 regen |
| 5 | 6 shielded, 4 regen | 5 armoredHeavy, 6 shielded | 2 shielded, 14 swarm |
| 6 | 5 regen, 10 swarm | 5 armored, 4 regenHeavy | 5 armoredHeavy, 6 regen |
| 7 | 6 armoredHeavy, 4 regen | 7 armoredHeavy, 3 regenHeavy | 3 heavy, 5 shielded |
| 8 + boss | 5 shielded, 4 regenHeavy | 3 armoredHeavy, 5 regenHeavy | 2 armoredHeavy, 5 shielded, 2 regenHeavy |

**Same total toughness.** Health plus ice shell, summed over a route without its boss, stays within 2% of today. The ticket calls this "base health". Health alone moves by up to 5.5%, because ice-shelled enemies replace some others.

**Slightly more gold.** Kill gold without the boss rises by 0 to 6%. Sunken Depot gains 14% (884 to 1,004, its swarm bonus included), because that bonus pays extra for swarm enemies and there are more of them. This is accepted: it is an optional route, and ORION-65 rebalances at the end.

## 3. Architecture

- **Data only for the waves.** The private helper that builds the campaign tables takes a list of groups per wave instead of one group, and still adds the boss as the last group of wave 8. Ember Road has used mixed waves since the start, so the spawner, scanner, briefing totals, Codex and Endless need no change.
- **A gap between groups.** Without one, the last enemy of a group and the first enemy of the next are due at the same moment and appear on the same spot. So the same helper makes every later group wait the longer of the two groups' spawn intervals (0.85 to 1.2 seconds). Large, slow enemies keep their usual distance even behind a swarm. The boss keeps its 2.5 seconds.
- **The gap is in game time, not in frames.** The spawner catches up after a long frame: it adds every enemy that is due, and they can then appear together. At 3× speed, a stall of a third of a second is enough. That is how it works within a group today, and it stays.
- **Ember Road stays as it is.** It has the same overlap between groups today and keeps it, because its waves are out of scope. Changing the spawner instead would have changed Ember Road's timing too.
- **Campaign validation does not change.** "Two groups from wave 3" is a design choice for the shipped routes, not a rule every test route must follow. A catalog test checks it.

## 4. Scanner advice for mixed waves

The ticket says the scanner needs no work. That holds for its layout, but its advice has a gap. It recommends up to three combat styles and fills them from the first group. Three answers to the first enemy type leave no room for the second.

Example: Sunken Depot wave 5 sends 2 regrowing enemies, then 18 swarm enemies. A squad with Direct Fire, Chain Lightning, Corrosion and Fire Blast is told to use the first three, which all answer regrowth. Mio, the answer to the swarm, is not mentioned.

**Decision:** first go through the wave's traits and pick one answer for each trait that has none yet. Then fill the remaining places as today. The limit stays at three. It is one pure function in `GameBalance`, with no change to the UI.

**The order matters.** The first pass uses the wave's trait set, which the preview already builds in the fixed `EnemyTrait` order, and not the order of the groups. Ice shells have a single answer, Chain Lightning, and it also answers regrowth. If regrowth came first, Direct Fire could take the place that Chain Lightning needs, and four traits would no longer fit in three places.

With the new tables and today's rule, some squads of up to six styles get no answer to a trait on 10 of the 56 campaign waves, two of them on Ember Road. The new rule leaves no gap there, nor for any other mix of traits and styles (all 31 × 255 combinations checked).

## 5. What the tables do

Measured for this plan on the baseline, with the tables, the gap and the new advice rule in a throwaway copy. The battle proofs run the real game loop at 360 × 640 with no skills.

- Every proof from ORION-61 still holds: the level 1 starters win Ember Road and lose the last three main routes, and the six-member squad wins all seven routes at level 4 and at level 20.
- Health left at level 4, where it changes:

| Route | Today | Mixed |
| --- | --- | --- |
| Dead Foundry | 16 of 20, boss gets through | 20 of 20, boss killed |
| White Bastion | 9 of 15 | 13 of 15 |
| The Cold Heart | 5 of 20, boss gets through | 9 of 20, boss gets through |

- **White Bastion is sensitive to timing.** With other gaps between 0 and 1.5 seconds, the level 4 squad still won every time, but with 7 to 13 health, and the boss often got through. Later tickets that touch timing should expect this proof to move.
- Four existing tests fail because they hold old counts. With those updated, the full test suite passes.
- In English at 390 × 844, every group of the six routes fits on the dock's Incoming line without scrolling. At 320 × 568 the same is true for waves 1 to 7. In wave 8 the last groups need a swipe, as on Ember Road today. The line starts with "BOSS", and the scanner shows the boss on its own card.

## 6. Trade-offs

- **The scripted runs get slightly easier, not harder.** The gain here is variety. Tuning each ticket on its own would mean tuning the same routes four times.
- **Groups do not overlap.** One group finishes spawning before the next one starts. Types mix on the lane only when the second group is faster than the first, for example swarm behind heavy.
- **Frozen Rail Yard ends with ice-shelled enemies on purpose.** Its boss will restore ice shells in ORION-64.

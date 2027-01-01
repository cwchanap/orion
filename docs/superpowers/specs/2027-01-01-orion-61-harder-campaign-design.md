# ORION-61: a harder campaign — design

**Plane:** [ORION-61 · Orion: Make the campaign harder so recruits and levels matter](https://app.plane.so/cwchanap/browse/ORION-61/).

**Blocked by:** nothing. **Baseline:** main `800e51a`.

## 1. Goal and scope

The two free starters, Haruto and Mio at level 1, can clear all five main routes. At 390 × 844 they finish every one with full Hearth health. A player never needs a signal flare or a level. After this change, the later main routes need recruits to win, and levels decide the medal.

**In scope**

- Enemy health climbs wave by wave on every route after the first, by a fixed amount per route.
- Automated full battles that prove who should win and who should lose.

**Non-goals**

- Prices, starting gold, kill gold, Scrip, flare odds, member stats, enemy speed or wave composition.
- Endless difficulty, a difficulty setting or an easy mode.
- Equal difficulty across screen sizes. Ranges are fixed while the board grows with the screen, so a tablet is harder than a phone today. That stays.
- New screens, strings or art.
- Protection for existing saves. A player in the middle of a campaign simply meets the new numbers.

## 2. Main decision: a climb per route

Each route gets one number: the enemy health multiplier of its last wave. Health rises in a straight line from 1× in wave 1 to that number in wave 8.

| Route | Wave 8 | Wave 4, for scale |
| --- | --- | --- |
| Ember Road (`outpost-alpha`) | 1× | 1× |
| Frozen Rail Yard (`nebula-relay`) | 4× | 2.3× |
| Sunken Depot (`salvage-rift`, side) | 4× | 2.3× |
| Dead Foundry (`asteroid-foundry`) | 3.5× | 2.1× |
| Aurora Gate (`aurora-gate`) | 6× | 3.1× |
| White Bastion (`void-bastion`, side) | 6× | 3.1× |
| The Cold Heart (`singularity-core`) | 7× | 3.6× |

The numbers do not rise evenly because the routes differ in length, enemy mix and modifiers. Dead Foundry has the lowest number of the later routes and is still harder than Frozen Rail Yard.

**Why a climb.** Every battle starts with 150 gold (a little more with Sunken Depot's reward), whatever the squad. A flat raise was tried first: at 4× and above, even strong squads lost in waves 2 to 4, before they could afford upgrades. The easy part of a battle is the end, where 1,000 or more gold was usually left unspent, so that is where the difficulty goes.

**Why health.** It is the one enemy value the game already scales for a whole run, in Endless. Shields and regeneration scale with it. More enemies would also pay more gold, and faster enemies would punish small screens and slow players.

## 3. Architecture

- **The number lives on the route.** It sits on `StageDefinition` beside the Scrip rewards, with 1× as the default, so test routes need no change. Campaign validation accepts only a finite number of at least 1, written so that NaN and infinity fail too, as the map position check already does.
- **The climb is one pure method on `StageDefinition`**, `healthMultiplierForWave(waveIndex)`, with no extra rule file. Progress through the route is clamped between the first and the last wave. This matters after a win, when the session's wave index already points past wave 8: The Cold Heart must still read 7×, not 7.86×. A route with one wave or none stays at 1×.
- **`GameSession.enemyHealthMultiplier` stays the only source.** It already feeds both the spawned enemies and the next-wave preview. In a campaign run it asks the route. In Endless it keeps the existing loop growth.
- **No UI work.** The scanner already shows "ENEMIES +N% HEALTH" whenever the multiplier is above 1, in all three languages. So far only Endless reached it. It will now show from wave 2 on six routes, up to +600% in the last wave of The Cold Heart. The line sits in a wrapping row, so longer numbers have room.

## 4. What the numbers do

Measured with scripted players in the real game loop, mostly at 390 × 844.

- **Starters only:** they still clear the first two main routes, then lose the last three.
- **Six E to C members at level 4** win all five main routes at 360 × 640, the size CI uses. Health left: 20, 20, 16, 20 and 5.
- **Side routes at 360 × 640:** the same level 4 six win Sunken Depot with 20 of 20 health and White Bastion with 9 of 15. White Bastion is the tightest route, so it gets a full-battle proof like the main routes.
- **Bosses:** the level 4 six win Dead Foundry and The Cold Heart although the boss reaches the Hearth. On the other five routes they kill it. At level 20 the squad kills every boss.
- **Levels:** on The Cold Heart, the same six finish with about 5 health at level 1, 7 at level 4, 15 at level 10 and 20 at level 15. That is the step from Clear to Silver to Gold.
- **No grinding:** 20 whole campaigns were simulated from a fresh save, with random flares. Half used battle gold for levels and tier 3, half did neither. Every main route was won on the first attempt. Extra battles were needed only on the optional routes: Sunken Depot in 2 campaigns and White Bastion in 4, where it took up to 9 battles.
- **Upper limit:** a steeper set (4×, 7×, 7× and 8× on the last four routes) left players stuck on White Bastion for 25 battles and more, so it was dropped.

## 5. Trade-offs

- **The script is not a person.** It places and upgrades well and never hesitates, so a real player will find these numbers harder than the simulation does. That is why they stop well below the limit. Each route can be changed on its own, in one line.
- **Recruits matter more than levels for winning.** Six level 1 members can still scrape through The Cold Heart. Making levels strictly required needed the steeper set, which brought the grinding back.
- **Endless starts softer than the route it belongs to.** Its first loop stays at 1×, so existing records stay comparable. Applying the climb there as well would mix two kinds of growth.
- **On a tablet** (820 × 1180), a level 4 six loses The Cold Heart, already at 6×. The game is designed for phones, so this is accepted.

# Proposal: parallel-lanes map rework (lanes_03 a / b / c)

- Task: `lanes-rework` (ROADMAP 3.14), proposal stage. Decision record: [ADR 0055](../decisions/0055-heal-point-behind-hq-kick-from-tanks-lanes-rework.md).
- State: **David picked A (2026-12-03); built as `lanes_03`** (task `lanes03`, ROADMAP 3.17). `lanes_02` stays the Mode
  Match default. Changed from the plan: islands denser (18 islands, ~40 % of the inner area, gaps 20-24 m), the woods on
  the island edges dropped (trees only in the clearing, the pond pocket and the hedgerows), opening centre-line clearance
  8 m. The live builder is `tools/maps/lanes_03.py` in `gen_maps.py`; numbers in
  [numbers_lanes_03.json](maps/numbers_lanes_03.json). The sections below are the proposal as presented.
- Plans: [01_options.png](maps/01_options.png) (today's lanes_02 and the three options at one scale),
  [A](maps/02_option_a.png), [B](maps/03_option_b.png), [C](maps/04_option_c.png). David's copy is in
  `review/lanes_rework_2026-12-03/`.
- Candidate maps: [lanes_03a.json](maps/lanes_03a.json), [lanes_03b.json](maps/lanes_03b.json) and
  [lanes_03c.json](maps/lanes_03c.json). Each has a `.plan.json` sidecar with the side routes, the numbered crossings
  and notes; the numbers are in [numbers.json](maps/numbers.json).
  - They are real generator output: each passes the generator checks, a fairness check and the data validator (run
    on a scratch copy of `data/`).
  - They are not in `data/maps/`, so the game cannot pick them yet.
  - Tools: generator `tools/maps/gen_lanes_rework.py` with `lanes_rework_lib.py`, plans `render_proposal.py`
    ([tools/maps](../../tools/maps/README.md)).

## David's requirements
From 2026-12-03:
- "Make the parallel lanes map nicer, it is rough."
- Low obstacles "serve no purpose other than basically block you from movement".
- "You should not have healing and HQ at one place."
- "Add more ways to get around, not just straight lines. The map can be even bigger."

His clarification: "I want to keep 2 lanes where creeps are coming from, but have there ways around! also inside
the cliff, make it a little bit asymmetrical, take inspiration from W3 maps in Battleships."

| Requirement | A island chain | B braided roads | C river gorge |
|---|---|---|---|
| 1. Exactly two wave lanes (bending, no side route becomes a lane) | ✓ | ✓ | ✓ |
| 2. Ways around: flank routes, crossings, loops, and several paths **inside** the cliff area | ✓ web of island gaps, flank tracks | ✓ two inner roads + cross-cuts, sneak legs | ✓ bank track + high path on each side, bridge + fords, village bypass |
| 3. A little asymmetric, still fair | ✓ islands, openings, ruin vs pond | ✓ openings, cross-cuts, barn vs quarry | ✓ fords, openings, villages |
| 4. Battleships inspired | ✓✓ island chain, sneak leg, bay behind HQ | ✓ bay behind HQ, hidden passages | ✓ bay behind HQ, straits (fords) |
| Heal point behind the HQ, out of enemy artillery reach | ✓ 109 m | ✓ 110 m | ✓ 114 m |
| No low obstacles without a purpose | ✓ none | ✓ none | ✓ only the ford traps and the bridge rails |

## What we take from Battleships
These are structural ideas only, nothing copied. The map file itself is not online.

**Sources**
- The data of the open recreation [goetchstone/bships](https://github.com/goetchstone/bships):
  [map-layout.json](https://raw.githubusercontent.com/goetchstone/bships/main/data/json/map-layout.json),
  [terrain.json](https://raw.githubusercontent.com/goetchstone/bships/main/data/json/terrain.json),
  [SEMANTICS.md](https://raw.githubusercontent.com/goetchstone/bships/main/docs/SEMANTICS.md) and
  [TERRAIN.md](https://raw.githubusercontent.com/goetchstone/bships/main/packages/core/docs/TERRAIN.md). The
  recreation rebuilt its water mask from the pathing map and calls it "not 100% accurate".
- The Battleships Pro minimap on [epicwar #821](https://www.epicwar.com/maps/821).
- A [Crossfire video](https://www.youtube.com/watch?v=L6MjK5zd3Zs).
- For Battle Tanks: the [map overview](http://classic.btanks.net/wordpress/wp-content/uploads/mapbig_new_738x738.jpg),
  [btanks map overview](https://btanks.net/wordpress/knowledge-base/map-overview) and the
  [lane-pushing games review](https://lanepushinggames.com/article/battle-tanks).

**What the layouts show** (some of it read off the coordinates and the minimap)
1. Two creep lanes per team. Their mouths are narrow, with a pair of towers. The creep harbours stand apart from the
   HQ, so each lane is won or lost on its own.
2. Between the lanes lies an **island chain with many wide gaps**. You can cross almost anywhere in the middle band,
   but each gap is a choke. Ganks come "through the middle where you can't see": fog, not walls.
3. The **repair bay sits behind the HQ** at the back edge, offset to one side. The south team's bay is west of its HQ
   and the north team's is east of it. The way back to it is long.
4. One **sneak leg**: on one side you can reach the enemy's flank "without the harbour seeing you".
5. **Side objectives** (shops, trade pick-ups) sit on the outer edges, and a central delivery spot is the reason to
   leave the lanes.
6. The layout is not an exact mirror: the tower rows differ per side, while the overall structure is fair.

**Ideas each option uses**

| Idea | A | B | C |
|---|---|---|---|
| 1 narrow lane mouths + tower pair (our HQ AT bunkers) | ✓ | ✓ | ✓ |
| 2 island chain, cross anywhere through chokes | ✓ the core idea | partly (cross-cuts) | partly (fords, gorge openings) |
| 3 heal bay behind the HQ, offset to one side | ✓ | ✓ | ✓ |
| 4 sneak flank leg | ✓ | ✓ | bank track and high path (inside), village bypass |
| 5 side objective spot (marked, not built) | ✓ | ✓ | ✓ |
| 6 not an exact mirror, fair | ✓ | ✓ | ✓ |

## Common to all three
- **Skeleton, point-symmetric.** These parts are mirrored so both teams get the same:
  - the two lanes (they bend); they leave each HQ as one shared stem between the two bunkers and fork just in front
    of them, so the heal point stays out of reach;
  - the HQ, which keeps the shop and the respawn (spawn 15 m in front, five start places as on lanes_02);
  - the heal point;
  - the HQ AT bunkers;
  - the depots with their buildings and pillboxes;
  - the approach-cover house before each depot.
- **Per-side detail, deliberately not mirrored:**
  - the inner area (islands, ridges, clearings, ruins, ponds, woods);
  - where the openings sit;
  - the shape of the flank routes;
  - the dressing.
- **Heal point** (Battleships idea 3):
  - It sits 50 m behind the HQ point and 27 m to one side, with a 20 m ring, in a horseshoe of 12 m cliffs that is
    open only toward the HQ. You drive past the HQ and its shop to get there.
  - The nearest point an enemy can reach outside your base (lanes and every side route, base = within 60 m of your
    HQ) is 109 m (A), 110 m (B) and 114 m (C) away, beyond the howitzer's ~100 m. An enemy that shells it is already
    inside your bunkers' fire. Every flank track leaves its lane in front of the bunker pair, so the bunkers cover
    it.
  - In the candidate files it is a team-owned `repair` objective without `heal_frac_s`. That is valid today and heals
    nothing yet.
- **HQ AT bunkers** stand 52 m in front of the HQ, at both lane mouths, more than 60 m from every depot.
- **Depots:** one per lane per half, four in all. The building and the pillbox stand on the outer side. The sandbags
  and tank traps are gone.
- **Low obstacles:** none, except C's ford traps and bridge rails. Every hedgehog, sandbag and low wall of lanes_02 is
  gone. Shells fly over low obstacles, so they are never cover.
- **Cover:**
  - Every stretch of lane has high cover (a house, barn, cliff or wood) close by. lanes_02 has a 155 m stretch with
    none.
  - Before each depot there is an approach-cover house.
  - Each depot has 1-3 high cover pieces within 40 m.
- **Look when built:** world kit only:
  - farms and villages (`house`, `barn`);
  - woods (`tree` props on forest floor);
  - procedural cliffs with batter and ledges;
  - on C, front_01's river, bridge and fords.

  Woods and broken-up islands replace lanes_02's long cliff slabs (B259). No mood pictures were made: this stage is
  plans only.
- **Flank tracks (A, B)** keep 48-52 m from every depot (outside the rings) and have a hedgerow wood between them and
  the lane wherever they run within 50 m of it: cover from sight, not a wall (tanks can slip between the trunks).
- **Bots (3v3):** two bots on one lane and one on the other. That is what `lane_by_role` is meant to give; fixing it
  is B275. Bots keep to the lanes. Using the side routes is later bot work.

## The options

### A: Island chain (`lanes_03a`, 770 x 380 m)
- The lanes bend: 244 m apart at the depots and 140 m at the centre. Lane 763 m spawn to spawn.
- There are no walls along the lanes. Between them stand 16 irregular 12 m cliff islands, eight per half, with 18-30 m
  gaps. Together they make a web of streets.
- From a lane you see only into the gap in front of you; a tank inside the web is in the fog. Each lane has three
  openings per half and one centre crossing, past a ruin that keeps the centre gaps at 19 m.
- The west half has a ruin clearing and the east half a pond pocket.
- Outside each lane runs a flank track (735 m, 74 s, x1.23 the lane between its ends). The north one runs the whole
  length as the west team's sneak leg, from its own lane mouth to the enemy's; the south one is its point mirror for
  the east team.
- Asymmetric: island shapes and positions, the openings (west at x -147 / -77 / -14, east at +141 / +72 / +6), the ruin
  and pond pockets, the woods on the island edges, the flank track shape per half and the dressing.
- Risk:
  - The islands cover about 30 % of the inner area. It reads open, with large clearings, and hides less than B's
    roads. A denser chain (about 40 %) would hide more; see question 3.
  - Its woods are small (76 trees).

### B: Braided hidden roads (`lanes_03b`, 770 x 350 m)
- This is lanes_02 grown up. Cliff walls follow the bending lanes, with woods where the lanes bow out.
- Inside are **two hidden roads**, a north one and a south one, either side of a central ridge chain. They meet at
  three cross-cuts per half. The 20 m home throat stays.
- Each lane has three openings per half. Outside each lane a through sneak leg (718 m, 72 s, x1.25) runs from your
  lane mouth past both depots of that lane to the enemy's lane mouth, as on A.
- The west half has a ruined-barn clearing and the east half a quarry bowl (a hiding pocket, not a way through).
- Asymmetric: the wall pieces and their bow, the openings (west -160 / -108 / -62, east +170 / +118 / +70), the
  cross-cuts (-140 / -85 / -42 vs +132 / +80 / +40), the ridge pieces, barn vs quarry, the farm track shapes and the
  dressing.
- Risk:
  - The cross-cuts add little over the lane openings, since each opening reaches both roads.
  - Within each half the north and south sides look nearly alike; the asymmetry is between the halves.
  - The lanes are close at the centre (124 m), so a howitzer in the middle reaches both lanes.
  - The 4 m slits in the barn ruin are a likely place for bots to jam.

### C: River gorge (`lanes_03c`, 830 x 380 m)
- The lanes are S-curves. On each half the wave road runs through a village (a tight 30-45 m fight), and an open
  bypass loops round it.
- Between the lanes a river runs in a gorge, ending in a pond at each end. Cliff banks stand 17 m from the water; a
  bank track runs between cliff and water, and a high path in the woods behind the cliff, linked to it at the three
  openings per lane per half (each 24 m wide, 9 s lane to bank).
- Crossings over the river: a bridge at the centre (22 s lane to lane) and fords at x -135 (west) and +105 (east), 22 s.
  Tank traps narrow each ford to 8 m, one tank at a time. That is their purpose: the ford is the slow, risky way over.
  The west ford is 30 m from its team's depots, the east one 60 m; it stays fair because ford to own depot plus ford
  to enemy depot is 330 m for both and the crossing times differ by under 10 %.
- Asymmetric: the river pieces and the ford positions, the bank pieces and openings (west -190 / -135 / -70, east
  +182 / +105 / +66), the village houses, the bypass shapes, barns and woods.
- Risk:
  - It is the most generator and look work (water, bridge, fords) and the longest map.
  - The fords are a bot jam risk.
  - The east ford and the bridge are only 105 m apart.
  - The ford is not longer than the bridge (217 m vs 220 m); only the traps make it slow.

## Numbers
Times are for a medium tank at 10 m/s; heavy (6.5 m/s) in brackets. lanes_02 heals inside the HQ ring, so its heal
trips are not comparable one for one.

| | today lanes_02 | A island chain | B braided roads | C river gorge |
|---|---|---|---|---|
| Map size | 600 x 300 m | 770 x 380 m | 770 x 350 m | 830 x 380 m |
| Lane length spawn to spawn | 580 m | 763 m | 740 m | 793 m |
| Spawn -> own depot / centre | 16 / 29 s (45 s) | 23 / 38 s (59 s) | 22 / 37 s (57 s) | 22 / 40 s (61 s) |
| Lanes apart, depots / centre | 150 / 150 m | 244 / 140 m | 224 / 124 m | 230 / 220 m |
| Openings per lane per half | 1 | 3 | 3 | 3 |
| Lane to lane, best / mean | 12 / 14 s | 13 / 19 s | 12 / 17 s | 20 / 23 s |
| Heal round trip from centre | 58 s (HQ ring) | 87 s (133 s) | 84 s (130 s) | 89 s (138 s) |
| Heal round trip from own depot | 32 s (HQ ring) | 56 s (86 s) | 54 s (83 s) | 55 s (84 s) |
| Nearest enemy-reachable point to heal | 60 m (HQ ring) | 109 m | 110 m | 114 m |
| Trees | 18 | 76 | 122 | 117 |
| Build cost (beyond the shared pieces below) | - | small | small | medium (water, bridge, fords; ford jams) |

Healing at the fountain's 8 % per second from 35 % to 85 % takes about 6 s, plus 3 s out of combat. The drive is
what makes a heal trip long.

**Fairness, west (team 0) vs east (team 1).** The generator fails the build when any of these differ by more than
10 %. Drive times and heal trips are identical by construction, because the lanes are symmetric.

| | A | B | C |
|---|---|---|---|
| Lane to lane best / mean (s) | 13.2 / 18.6 vs 13.3 / 18.7 | 11.7 / 17.3 vs 11.7 / 17.2 | 20.3 / 22.8 vs 19.3 / 22.2 |
| Openings per lane, north / south | 3 / 3 vs 3 / 3 | 3 / 3 vs 3 / 3 | 3 / 3 vs 3 / 3 |
| High cover within 40 m of the two depots | 3, 4 vs 4, 3 | 2, 2 vs 2, 2 | 2, 2 vs 2, 3 |
| Nearest enemy-reachable point to heal | 109 vs 109 m | 110 vs 110 m | 114 vs 114 m |

## Recommendation
**A, the island chain, with the islands a little denser, as a new `lanes_03` next to lanes_02.**
- It is the most literal answer to "ways around, also inside the cliff, Battleships": the inner area is a web, not a
  corridor. You leave a lane through one of three openings, move unseen through the gaps and come out at another
  opening, the centre or the other lane.
- It keeps two bending wave lanes and the heal bay behind the HQ, and has no low obstacles at all.
- It costs no more than B and needs no water.
- B is the safe fallback, closest to what David played. C is the best-looking option but costs the most.

## Questions for David
1. **Which layout?** A, B, C, or a mix (say which parts). *Recommended: A.*
2. **Size and drive time.** A medium now needs 37-40 s from the spawn to the centre (29 s today), and a heal trip
   from the centre takes 84-89 s.
   - (a) as drawn;
   - (b) 10-15 % shorter (lane about 660 m, centre ~33 s);
   - (c) bigger still.

   *Recommended: (a), and shorten after a play if it drags.*
3. **Inside the cliff:**
   - (a) as drawn;
   - (b) denser, for more hiding and narrower chokes (A to about 40 % islands);
   - (c) more open.

   *Recommended: (b) for A, (a) for B and C.*
4. **Asymmetry:**
   - (a) as drawn: a little, only in the inner area, routes and dressing;
   - (b) more, for example one team's sneak leg on the north and the other's in the middle, still fair by the numbers;
   - (c) none.

   *Recommended: (a).*
5. **Heal point:**
   - (a) 50 m behind the HQ, off to one side, in a sheltered hollow the enemy cannot reach until your base falls (as
     drawn);
   - (b) closer, about 30 m behind (a round trip about 4 s shorter);
   - (c) open to attack from a side route.

   *Recommended: (a).*
6. **Small low obstacles:**
   - (a) gone, except the few with a purpose (as drawn);
   - (b) tanks crush small ones (hedgehogs, sandbags, fences) by driving into them; that is sim work, a collision rule
     plus a destroyed state;
   - (c) both.

   *Recommended: (a) now, (b) as a later idea.*
7. **A side objective** (the IDEAS row; Battleships idea 5). Each plan marks one spot for it.
   - (a) none for the first build;
   - (b) a neutral supply dump, gold while held, at the marked inner spot;
   - (c) the same on the outer edge, on a flank track.

   *Recommended: (a), then (b) after a play.*
8. **Map id:**
   - (a) a new `lanes_03`; lanes_02 stays selectable to compare, and lanes_03 becomes the Mode Match default once
     David has played it;
   - (b) replace lanes_02.

   *Recommended: (a).*

## What building the pick takes (task-sized pieces)
1. **`lanes03-map`** (coder, generator):
   - Move the chosen builder into `tools/maps/` as `build_lanes_03`, with the asymmetry support of
     `lanes_rework_lib.py`:
     - a symmetric skeleton plus a per-side detail block (`with b.asym():`, `mirror=False`, those ids taken out of the
       point-symmetry check and only that check);
     - the fairness check (a 3 m drive grid: crossing times, enemy reach to the heal point, cover at the depots, a
       10 % limit);
     - ADR 0031's "maps generated point-symmetric" amended to "symmetric skeleton, fair asymmetric detail" (a short
       ADR).
   - Write `data/maps/lanes_03.json` and add it to the start panel list.
   - Minimap check (`data/view/minimap.json`).
   - A GUT test that the map loads into `MatchWorld` (lane starts, structures).
   - A world-kit look pass (artist screenshots, critic).
   - Verify: Smoke plus one playtest.
2. **`heal-point`** (coder, sim, small):
   - A team-owned `repair` objective becomes that team's fountain centre. `MatchWorld` setup stores
     `fountain_points[team]` from it, or the HQ point when the map has none (as today), and
     `Depots.fountain_centre` returns it.
   - The rate and the combat delay stay as they are, and it still needs the HQ alive.
   - The neutral repair-yard rule skips team-owned yards.
   - The HUD ring and the minimap icon follow `fountain_centre`.
   - Bots heal at the fountain centre instead of their HQ spot (`match_bot.gd` recall / heal); the shop stays at the
     HQ.
   - Docs: the data README and the spec's "As built".
   - Tests: it heals only the owner, only out of combat and only while the HQ lives; maps without a heal point behave
     as today.
   - This is a smaller change than a new objective kind: no validator enum change, and existing maps are untouched.
   - Reviewer.
3. **`lanes03-bots`** (coder + balancer):
   - The 3v3 lane split (B275: two bots on one lane, one on the other).
   - Stuck checks at the openings and gaps (B277).
   - A 20-run match batch: does each side win sometimes, and are depots captured? The germany_never_wins review saw
     one capture in 8 runs on lanes_02.
   - Bots using the inner web and the flank tracks comes later.
- B would cost the same. C adds water, bridge and fords to the build, and bot jams at the fords.
- A side objective (question 7b) adds a neutral capture rule with gold while held, plus bot behaviour.

## Generator notes
- (Proposal stage) `gen_maps.py` was untouched; since `lanes03` it hosts `build_lanes_03` and the asymmetry support. `gen_lanes_rework.py` and `lanes_rework_lib.py` import
  `MapBuilder`, `run_checks` and `serialise` from it and add:
  - the asymmetric block;
  - the fairness check;
  - the plan checks:
    - the HQ bunkers have at least 30 m of open ground and stand more than 60 m from every depot;
    - each pillbox is 30-40 m from its depot;
    - the heal ring is at least 5 m inside the bounds;
    - every route and crossing centre line keeps at least 7 m from every obstacle (8.8 m for opening connectors,
      5.5 m on the bridge, 3.8 m at the ford gap);
    - the island gaps are at least 18 m;
    - no enemy-reachable point (lanes and every route, outside the owner's 60 m base circle) is within 100 m of the
      heal point;
    - every flank mouth leaves its lane in front of the bunker line, keeps >= 30 m from every depot and has high cover
      toward the lane where it runs within 50 m of it.
- Ids with `n` / `s` tokens are split (`house_w_n_o1`) so the point-mirror twin gets the right id.
- The heal round trip is measured from the lane point at x = 0 (or from the own depot), back along the lane to the
  spawn, then to the heal ring edge, and back the same way.
- Not built:
  - a blocked leg for the sneak horseshoe (the game has no one-way blocking, and a sealed leg would be a dead end);
  - a river island on C (the river pieces cannot form one without a larger redesign).

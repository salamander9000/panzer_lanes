# tools/maps: map generator and top-down render

`data/maps/front_01.json`, `lanes_01.json`, `lanes_02.json`, `lanes_03.json` and `skirmish_01.json` are **generated**. Edit `gen_maps.py` and regenerate; do not
edit the JSON by hand (`duel_arena.json` is hand-written and stays that way). Schema: [data/README.md](../../data/README.md#mapsidjson).

| Script | What |
|---|---|
| `gen_maps.py` | Python 3 stdlib only. Authors the **west half** (team 0) of each map, adds the point-mirror twin of every item at `(-x, -z)` (heading + 180, polys negated, teams swapped, id tokens `w<->e`, `n<->s`), runs the checks below and writes the JSON (one obstacle per line, 0.1 m, byte-stable: a fixed seed drives the tree jitter). Exits 1 and lists every problem when a check fails, writing nothing for that map. |
| `render_map.py` | Pillow. Reads a map JSON and renders a labelled top-down PNG: ground areas, lanes as road strips, water, cliffs, houses / barns, trees, hedges / walls, structures in distinct colours, objective rings with radius and label in team colour (blue team 0, red team 1, gold neutral), starts as arrows with the scenario name, 50 m grid, 100 m scale bar. |
| `lanes_03.py` | The live map `lanes_03` (island chain, [ADR 0055](../../design/decisions/0055-heal-point-behind-hq-kick-from-tanks-lanes-rework.md) amendment 2026-12-03; `gen_maps.py` hosts it as `build_lanes_03`). Symmetric skeleton (lanes, HQ, spawn, bunkers, depots, pillboxes, heal points, approach houses) plus per-half detail authored in `with b.asym():` blocks (not mirrored): the 18 islands, the openings, the ruin clearing (west) and pond pocket (east), woods, farms. Look pass (2026-12-04): islands are noisy convex blobs of 25-31 points, 10-12 m high (seeded per id); `road` decal chains along every street, the centre crossing and both flank tracks; copses and staggered hedgerows (`MapBuilder.tree_gap` 6 m on lanes_03, 9 m default); a 3-segment heal horseshoe; HQ compounds and woods behind the HQs; ~295 trees (edge woods and corner meadows in the fix round: streets 6-7 m, flank tracks 5-6 m). The islands are grown from per-half site tables by `cell_islands` (every site is an ellipse clipped by the bisector to its neighbours, shifted so neighbours end 20 m apart, and by the 15 m lane offset, the depot rings, the ruins and the pond; always convex). It also builds the plan sidecar (flank tracks, openings, streets through the web, centre crossing). `gen_maps.py` runs `run_checks`, the plan checks and the **fairness check** for it and fails the build on a violation. |
| `gen_lanes_rework.py` | Plan-stage candidates `lanes_03b` (braided hidden roads) and `03c` (river gorge) for the lanes_02 rework ([ADR 0055](../../design/decisions/0055-heal-point-behind-hq-kick-from-tanks-lanes-rework.md)); candidate A was built as the live lanes_03 (its proposal files `lanes_03a.*` stay as they were). Same asymmetry support and fairness check. Writes `design/proposals/maps/` (map JSONs, `*.plan.json` sidecars with routes, openings, numbered crossings, notes; `numbers.json` with the fairness table, entries of maps not built in a run are kept). Not live maps. |
| `lanes_rework_lib.py` | Helpers shared by `lanes_03.py` and `gen_lanes_rework.py`: polyline / band / island shapes, `cell_islands` (island chain by cells), `RBuilder` (asymmetric items), the common skeleton (HQ, heal point offset behind the HQ, bunkers, depots), extra checks, the 3 m drive grid (crossing times through the inner area, enemy reach), `Streets` (plan routes through the web on the grid), fairness and numbers. |
| `render_proposal.py` | Pillow. Renders the proposal plans (`01_options.png`: lanes_02 + the three options at one scale; `02`-`04`: one plan each, captions in the margins, legend built from what is drawn, numbers box with west / east columns), at most 3440 x 1440 px; imports `render_map.py`. `--live lanes_03 --out DIR` renders the plan of the live map as built (`01_plan.png`, from `data/maps/lanes_03.json`, `design/proposals/maps/lanes_03.plan.json` and `numbers_lanes_03.json`). |
| `lanes_03v2.py` | **Proposal** `lanes_03v2` (next version of the live lanes_03, for David to approve; own entry, not hosted by `gen_maps.py`, nothing under `data/` is touched): 900 x 460 m, symmetric skeleton + 4 front pillboxes per team (`pillbox_front_<w\|e>_<n\|s>_<lane\|inner>`, objective kind `bunker`, > 60 m from every own depot, one beside each lane and one at each inner gate of the front band at \|x\| 103), per-half web of cliff islands / forest blocks / clearings grown from a seeded hex lattice by `cell_islands` (streets 15 m, measured 14.8-18 m), flank tracks as 17 m forest paths between continuous forest strips, forest fill until the largest open circle is small, lone trees (2 x 2 m boxes). Writes `design/proposals/maps/lanes_03v2.json`, `lanes_03v2.plan.json` (plan sidecar: routes, openings, `forest_blocks` with visual trees and `look_proposed: "forest"`, `front_line`, `front_line_option` ghosts, `clearings`, gate coverage) and the `lanes_03v2` entry of `numbers.json` (other entries kept). `python3 tools/maps/lanes_03v2.py [--out DIR] [--force] [--variant w=,e=]` (about 2 min). |
| `lanes_v2_lib.py` | Helpers of `lanes_03v2.py`: widest hull from `data/tanks` (pass gap = hull + 2.5 m), raster + exact distance transform (largest open circle), forest strips along a polyline, visual tree fill, gap pairs, Dijkstra / flood on the 3 m drive grid. |
| `render_v2.py` | Pillow renders of the proposal into `review/lanes03_v2_2026-12-07/`: `01_compare.png` (today vs v2, one scale, callouts, numbers strip), `02_plan_v2.png` (v2 plan: legend, front line with the depot each gates, ghosts, clearings, numbers west / east), `03_tree_hitbox.png` (tree hit box before / after on the same 120 x 80 m area of today's map). `python3 tools/maps/render_v2.py [--only 01,02,03]`. |

```bash
python3 tools/maps/gen_maps.py                      # writes data/maps/*.json (the generated maps); lanes_03 also writes design/proposals/maps/lanes_03.plan.json and numbers_lanes_03.json; then bakes their terrain splats
python3 tools/maps/gen_maps.py --no-bake            # same without the bake (then run tools/bake_splat.sh [map_id ...] yourself)
tools/bake_splat.sh [map_id ...]                    # assets/maps/splat/<id>.res for every data/maps/*.json (also duel_arena, the hand-written one)
python3 tools/maps/gen_maps.py --out /tmp/x --only front_01
python3 tools/maps/render_map.py data/maps/front_01.json /tmp/front_01.png   # 2 px/m (lanes_01: 3 px/m)
python3 tools/maps/gen_lanes_rework.py              # lanes_03b/c proposal maps + numbers (--only lanes_03b, --out DIR)
python3 tools/maps/render_proposal.py               # proposal PNGs into review/lanes_rework_2026-12-03/ and design/proposals/maps/
python3 tools/maps/render_proposal.py --live lanes_03 --out review/lanes03_2026-12-03   # plan of the live lanes_03 as built
tools/validate_data.sh                              # then the usual validator / tests
```

## Checks (`run_checks`)

Unique ids; water has no height keys, cliffs are high with `height_m`; every poly convex; everything inside the
bounds; **point symmetry** (obstacles, ground, objectives with swapped teams, lanes as a set, starts except the
deliberately asymmetric `free_roam`); no two obstacles overlap (bridge rails over the river edge excepted); no
obstacle within lane half-width + 3 m of a lane centre line (water and rails excepted); lane centre lines cross water
only at fords / the bridge; every start hull (6 x 3 m) at least 0.5 m clear of obstacles and water; no foreign
obstacle inside an objective ring (the objective's own building and decor excepted); trees at least 9 m apart; canyon
corridor at least 18 m wide. Trees are culled (not failed) when they violate the lane (10 m), obstacle (6 m) or
objective-ring clearances; the count is printed.

**Asymmetric ids** (`RBuilder.asym()`, used by lanes_03): every id authored inside an `asym()` block is exempt from the point-symmetry check, and only from that check (overlaps, bounds, lane clearance, start hulls, ring clearance, trees all apply to it). The skeleton stays mirrored and is still checked.

**Plan checks** (`extra_checks`, lanes_03): the HQ bunkers have >= 30 m of open ground and stand > 60 m from every depot; each pillbox is 30-40 m from its depot; the heal ring is >= 5 m inside the bounds; every route, opening and crossing centre line keeps >= 7 m from every obstacle (8.0 m for the lane openings, the gaps are 18-30 m); islands are >= 18 m apart; every flank mouth leaves its lane in front of the bunker line, keeps >= 30 m from every depot and has high cover toward the lane where it runs within 50 m of it; no enemy-reachable point (lanes and every route, outside the owner's 60 m base circle) is within 100 m of a heal point.

**Fairness check** (`fairness`, lanes_03): from a 3 m drive grid the west (team 0) and east (team 1) numbers are compared and the build fails when they differ by more than 10 %: spawn to each own depot and depot to centre, heal round trips (from the centre and from the own depot), best / mean crossing time lane to lane through the inner area, the nearest enemy-reachable point to the heal point, the cover pieces within 40 m of the depots (+-1); the openings per lane per half must be equal. The lanes are point-symmetric, so the drive numbers match by construction; the check guards the per-half detail (islands, openings, routes).

**Island density** (lanes_03): the share of the island field (everything within 12 m of an island) that the islands cover, 31 % for the proposal's lanes_03a, 40 % for lanes_03. `ISLAND_GAP` (20 m, never below 18) and `LANE_OFF` (15 m) in `lanes_03.py` set the streets and the distance to the lanes.

`skirmish_01` (180 x 120 m, no lanes / objectives, [ADR 0043](../../design/decisions/0043-small-fights-first-fight-fits-the-screen.md)) has three extra checks (`CHECK_ARGS` in `gen_maps.py`): every gap between two obstacles is at least 10 m, the start places of a scenario are at least 8 m apart, and from every start place a straight drive along its heading is free of any obstacle (low walls too) for 25 m, in a corridor 4 m wide (`min_drive`: the barn stands 28 m from the place, nose 25 m; playtest 2026-12-01: a house in front of the spawn jammed a tank holding W).

**Splat bake.** The game loads the terrain splat of a map from `assets/maps/splat/<id>.res` (Git LFS; [art_style](../../design/specs/art_style.md): "Splat bake") instead of rasterising it for seconds at
map load. The file carries a staleness key (map JSON bytes + `map.terrain.splat` + `TerrainSplat.BAKE_VERSION`), so **any change of a map JSON makes its bake stale**: `gen_maps.py` (which hosts
`lanes_03.py`) runs `tools/bake_splat.sh` for the maps it wrote and exits 1 if that fails; commit the `.res` files with the JSONs. A hand edit of `duel_arena.json` needs `tools/bake_splat.sh duel_arena`.
`tests/unit/test_terrain_bake.gd` fails (naming the command) when a shipped bake is stale. `gen_lanes_rework.py` writes proposals, not live maps: no bake.

All values in the maps are `estimated` ([layout rationale](../../design/specs/README.md)).

## Checks of the lanes_03v2 proposal

`lanes_03v2.py` runs `run_checks` (the parts of one forest block share edges: their overlap reports are dropped), `extra_checks` (routes >= 5.5 m, lane openings >= 5.5 m from the centre line and >= 14 m wide between their cells, flank-track checks, HQ bunkers), the fairness check (10 %) with the new numbers, and:

- **Tree rule**: a lone tree is a 2 x 2 m axis-aligned box. No gap in (2, 6.2) m between a tree / forest piece and any other obstacle (6.2 = widest hull 3.7 m + 2.5 m; the parts of one forest excepted); trees keep >= 6.3 m from other obstacles or sit 0.6-1.9 m off a forest / cliff (closed). The dressing yields: violating lone trees are pruned and counted.
- **Streets**: every pair of cliff islands / forest pieces is >= 14 m apart or touching; measured widths (gaps 14-24 m) are reported (min / mean).
- **Front line**: 4 pillboxes per team, each forward of its depots (smaller \|x\|), > 60 m from every own depot (the sim pairs a depot with the nearest bunker within 60 m), gate within 25 m and >= 14 m clear.
- **Gate coverage** on the 3 m drive grid: with the 40 m discs round a team's front pillboxes blocked, the centre reaches the team's depots only through the flank-track corridor (reported); with the corridor blocked too, none. Plan routes that get into a team's side without passing a disc are listed (only the flank tracks).
- **Largest open circle** (radius of the biggest disc free of every obstacle; centres outside lane strips, objective rings, 60 m round HQ / heal point, flank tracks and plan routes): fail above 30 m, target 25 m.
- >= 6 clearings per half, each 20-40 m across; every objective reachable on the drive grid.
- Fairness adds spawn -> each own front pillbox and enemy spawn -> each front pillbox (sorted, 10 %).

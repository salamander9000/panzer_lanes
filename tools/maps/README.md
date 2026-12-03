# tools/maps: map generator and top-down render

`data/maps/front_01.json`, `lanes_01.json` and `skirmish_01.json` are **generated**. Edit `gen_maps.py` and regenerate; do not
edit the JSON by hand (`duel_arena.json` is hand-written and stays that way). Schema: [data/README.md](../../data/README.md#mapsidjson).

| Script | What |
|---|---|
| `gen_maps.py` | Python 3 stdlib only. Authors the **west half** (team 0) of each map, adds the point-mirror twin of every item at `(-x, -z)` (heading + 180, polys negated, teams swapped, id tokens `w<->e`, `n<->s`), runs the checks below and writes the JSON (one obstacle per line, 0.1 m, byte-stable: a fixed seed drives the tree jitter). Exits 1 and lists every problem when a check fails, writing nothing for that map. |
| `render_map.py` | Pillow. Reads a map JSON and renders a labelled top-down PNG: ground areas, lanes as road strips, water, cliffs, houses / barns, trees, hedges / walls, structures in distinct colours, objective rings with radius and label in team colour (blue team 0, red team 1, gold neutral), starts as arrows with the scenario name, 50 m grid, 100 m scale bar. |
| `gen_lanes_rework.py` | Plan-stage candidates `lanes_03a` (island chain), `03b` (braided hidden roads), `03c` (river gorge) for the lanes_02 rework ([ADR 0055](../../design/decisions/0055-heal-point-behind-hq-kick-from-tanks-lanes-rework.md)). Skeleton point-symmetric (mirrored); inner area, openings, flank routes and dressing are authored per half with `with b.asym():` (not mirrored; only their ids are filtered from the symmetry errors) and the build fails when the **fairness check** (west vs east: spawn to depots to centre, heal trips, best / mean crossing time, openings per lane per half, cover near depots, nearest enemy point to the heal point, 10 %) fails. Writes `design/proposals/maps/` (map JSONs, `*.plan.json` sidecars with routes, openings, numbered crossings, notes; `numbers.json` with the fairness table). Not live maps. |
| `lanes_rework_lib.py` | Helpers of the above: polyline / band / island shapes, `RBuilder` (asymmetric items), the common skeleton (HQ, heal point offset behind the HQ, bunkers, depots), extra checks, the 3 m drive grid (crossing times through the inner area, enemy reach), fairness and numbers. |
| `render_proposal.py` | Pillow. Renders the proposal plans (`01_options.png`: lanes_02 + the three options at one scale; `02`-`04`: one plan each, captions in the margins, legend built from what is drawn, numbers box with west / east columns), at most 3440 x 1440 px; imports `render_map.py`. |

```bash
python3 tools/maps/gen_maps.py                      # writes data/maps/front_01.json, lanes_01.json and skirmish_01.json
python3 tools/maps/gen_maps.py --out /tmp/x --only front_01
python3 tools/maps/render_map.py data/maps/front_01.json /tmp/front_01.png   # 2 px/m (lanes_01: 3 px/m)
python3 tools/maps/gen_lanes_rework.py              # lanes_03a/b/c proposal maps + numbers (--only lanes_03a, --out DIR)
python3 tools/maps/render_proposal.py               # proposal PNGs into review/lanes_rework_2026-12-03/ and design/proposals/maps/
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

`skirmish_01` (180 x 120 m, no lanes / objectives, [ADR 0043](../../design/decisions/0043-small-fights-first-fight-fits-the-screen.md)) has three extra checks (`CHECK_ARGS` in `gen_maps.py`): every gap between two obstacles is at least 10 m, the start places of a scenario are at least 8 m apart, and from every start place a straight drive along its heading is free of any obstacle (low walls too) for 25 m, in a corridor 4 m wide (`min_drive`: the barn stands 28 m from the place, nose 25 m; playtest 2026-12-01: a house in front of the spawn jammed a tank holding W).

All values in the maps are `estimated` ([layout rationale](../../design/specs/README.md)).

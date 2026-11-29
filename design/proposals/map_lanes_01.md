# lanes_01: village road + S-field

**5v5 map** — retained unchanged; larger teams: [map sizes proposal](map_sizes.md).

## Plain-language summary

- Start with the simple schematic: `/data/panzer_lanes/review/2026-11-30_map_schematic/01_schematic.png`.
- Each team starts at an HQ at one end of a 600 × 300 m map.
- The main lane is a road through a village; each half has one capturable depot.
- A second, S-shaped route goes through open fields and crosses the road at mid.
- Both HQs send groups of computer-controlled vehicles ("waves") along both routes; they first meet at mid.
- Push with your waves, take the enemy depot, then attack its HQ from either route.
- AT bunkers defend the HQs and depots; houses, low walls and hedges offer scattered cover.
- Tanks can leave the drawn routes: the field flank is open ground, not a fenced corridor.
- A medium crosses the full map width in about 55 s; the HQ road trip is about 47 s, the full S about 63 s.
- This is a mirrored layout idea for David to react to, not approved gameplay or a built map.

- Date: 2026-11-30
- Status: **draft proposal, pending David; no decision, approval or shipped gameplay**
- Scope: first Phase 3 / roadmap 3.1 map discussion, not implementation.
- Geometry source: [lanes_01_draft.json](lanes_01_draft.json), all coordinates and radii **estimated proposals**.
- Review: simple schematic above first; earlier detailed plan at
  `/data/panzer_lanes/review/2026-11-30_map_proposal/01_plan.png`, with a readable text mirror beside it.

## Intent and contract boundary

Recommend a **600 × 300 m**, point-symmetric village road with one S-shaped open-field route. A player should
recognise where waves meet, find low cover in the 40–70 m fighting band, and have room to manoeuvre around it.
Keep the first greybox flat, readable and cheap to change.

Basis: [GDD map and match](../GDD.md#the-map-and-match),
[progression Map / Waves / Depots and HQ / Support builds](../specs/progression.md),
[fair sight](../decisions/0016-fair-view-vision-range.md),
[hull-down](../decisions/0018-hull-down-smaller-target.md),
[ballistics](../decisions/0020-ballistic-shells-heat.md),
[support](../decisions/0022-support-role-builds.md), and [B050](../BUGS.md).
Role examples use the latest [roster proposal](../ROSTER_PROPOSAL.md), not the older progression roster grid.

**There is no Phase 3 map schema yet.** The JSON base uses the actual current
[map schema](../../data/README.md#mapsidjson): filename-matching `id = lanes_01_draft`, `name`, `bounds`,
box/poly obstacles with categorical `height`, `starts`, and `source = estimated`.
It is deliberately outside `data/maps/`. The separate **`proposal` extension is documentation and plot input**:
paths, waves, depots, HQs, spawns, shops, support candidates and numeric height targets are not a loader contract.
No claim is made that the live loader consumes those fields. Base `starts` are hypothetical HQ starts, not a duel preset.

## Topology: two routes, not three lanes

The **only formal depot lane** is the straight main road. The single field route joins the same HQ anchors,
forms a northwest pocket and its southeast mirror, and crosses the road at **(0,0)**.
Two simple independently point-symmetric HQ-to-HQ routes necessarily include the centre; the crossing is explicit,
not hidden by a bridge, split into two extra formal lanes, or solved with elevation.

The crossing is a predictable **wave meeting point, not a forced tank chokepoint**. Paths guide waves, not
movement rails. All unoccupied fields are playable; players may leave either polyline, bypass the crossing
through open ground, enter the road between houses, or take a wide exposed rotation. No bridge, river, ridge,
impassable field partition, or invisible lane boundary is proposed. The S is a suggested wave route, **not a
shortest path for flanking players**. Opposing waves would traverse each polyline in reverse directions.
The same wave menu on the secondary path is proposed; composition and distribution need the later match spec.

**Spec ambiguity:** progression says “one [depot] per lane per side half”; the brief asks for exactly **one per
side, two total**, with waves on both paths. Interpret the field path as a **secondary route, not another depot
lane**. Ask David to confirm before schema work. Do not silently add two more depots.

**HQ gate is route-independent:** propose that loss of the defending side's sole main-road depot unlocks damage
to that side's HQ from *any* direction. A tank coming through the field cannot bypass `hq_needs_depot`.
Exact loss/recapture/immunity transitions remain for the match rules spec, not this drawing.

## Coordinates and zones

Coordinates are `[x,z]` metres; west is negative x, north negative z. Bounds are `[-300,-150]..[300,150]`.
Every obstacle has a twin at `(-x,-z)`; ownership and starts swap under the same transformation.
West/east are seats, not a proposal to fix Allies/Germany to particular ends.

| Feature | West / first half | East / mirror | Purpose |
|---|---|---|---|
| HQ anchor / proposed body | (-260,0), 12 × 12 m | (260,0), same | Terminal attack objective |
| HQ shop radius | 26 m, centred on HQ | same | Own spawn area fits inside; no depot shop |
| Player spawn centre / clear disk | (-276,0), r7 m | (276,0), r7 m | Behind HQ, not inside its body; no invulnerability implied |
| Wave spawn | (-245,0) | (245,0) | In front of HQ; field connector to (-245,-22.5), mirrored |
| HQ AT bunkers | (-232,-27), (-232,27) | (232,27), (232,-27) | Two per HQ; footprints 6 × 6 m |
| Depot capture anchor / radius | (-130,0), r22 m | (130,0), r22 m | Exactly two depots; radius also provisional placement exclusion |
| Depot body / AT bunker | (-130,10), 6 × 6 m / (-130,35) | (130,-10) / (130,-35) | Body 1 m off road; one bunker per depot |
| Main wave path | (-260,0) → (-130,0) → (0,0) | → (130,0) → (260,0) | 12 m road width target, open verges |
| Field wave path | (-260,0) → (-220,-60) → (-150,-95) → (-70,-95) → (0,0) | reverse-negated continuation | Single S; no third lane |
| M: junction fight | (0,0), indicative r35 m | self-mirror | Most likely first meeting with equal routes/speeds |
| W / E: depot fights | (-130,0), indicative r39 m | (130,0), r39 m | Subsequent capture/defence fronts, not initial meeting predictions |
| Field pockets | x -150..-70, z near -95 | x 70..150, z near 95 | Scout rotation / side shots / vulnerable wave deployment |

The conceptual paths terminate at HQ anchors because HQs are attack targets, **not drive-through waypoints**.
Actual waves start at the separate wave spawn and join ahead of the HQ body; player spawns must route around it.
The checker includes future building footprints for clearance but does not turn them into current obstacles.
Spawn disk size is spatial allowance, not a decision about simultaneous team spawning or queueing.

### Cover rhythm and likely fights

- **Village road:** five house pairs, footprints roughly 14–18 m across, at staggered verges. They block cross-street
  and oblique sight and give retreat corners, while leaving the road open. Closest central walls leave a 16 m
  obstacle-free gap across z=0; the drawn carriageway is 12 m. House spacing is not a solid urban tunnel.
- **M, 62.8 m:** offset walls make the first junction exchange testable at the intended distance. The two route
  fronts can converge here, so congestion is a risk; free-field bypass is the relief, not another hidden lane.
- **W/E, 66.7 m:** offset walls around each depot let a wave-backed push contest defenders without approaching
  only into a bunker. Each position remains flankable; the depot's opposite shoulder is not sealed by houses.
- **Field:** long open stretches favour spotting and mobility. A barn pair at (-145,-125)/(145,125) provides
  sparse **high** escape cover, roughly 25 m from the nearest straight field-path segment to the barn edge.
  Small outer low walls give another pause but not invisibility. No safe, continuous covered flank is promised.
- **Hedges:** two short pairs mark field edges. They and grey low walls block movement and hull shots under
  current rules but **never sight**. They must not be drawn or described as stealth bushes.

### Measured wall firing positions (B050)

These are geometric test poses, not reserved slots or guaranteed AI behaviour. Reference hull is an **estimated
6 × 3 m** rectangle, aligned east/west; turret traverses to the opponent. All pose pairs have unobstructed
high-obstacle centre lines. Actual hull-down, muzzle clearance, angling and dispersion need the sim.

| Zone | Firing centres | Centre separation | Hull/front face to near wall |
|---|---|---:|---:|
| M | (-28.1,-14) ↔ (28.1,14) | 62.79 m | 0.50 m each |
| W | (-159.1,-18) ↔ (-102.9,18) | 66.74 m | 0.50 m each |
| E | (159.1,18) ↔ (102.9,-18) | 66.74 m | 0.50 m each |

Walls are 1.2 m thick × 12 m long. Gap calculation: **4.1 m centre offset − 0.6 m half-wall − 3 m half-hull
= 0.5 m** along x; not distance along the slanted shot. Sideways distance from illustrative road fighting
centres is about 14.0 m at M (±27.5,0) and 18.1 m at W/E (depot x ±27.5,0), within today's 20 m
`cover_seek_m`. The 0.5 m gap is a proposed manual test pose, **not** the current AI's `cover_gap_m = 2`.
Moving the hull back to a 2 m gap gives about 65.5 / 69.3 m pair separations, still in band.
This addresses the **map availability** part of B050, not its full-HP/loaded/reload-trigger behaviour.
Current `cover_reload_min_s = 4` still exceeds some gun reloads; no bot fix is included.

## Sight, range and ballistic feasibility

Reference today's **100 m sight / 110 m gun cap** (ADR 0016); not new balance values.
The three plotted sight circles are **upper bounds**, not visibility polygons and not vision through houses.
The main centreline is geometrically clear for 520 m, but a normal individual viewer still stops spotting at
100 m and its gun stops at 110 m. Houses principally break oblique lines, not this whole road sightline.
The western field's 80 m straight pocket is open; opposing rotations can first spot at ~100 m and close into
40–70 m if neither escapes. Long open-field lines remain sight-capped. House corners can delay contact to
well under 40 m; avoid treating the fight band as a guarantee. Smoke, wrecks, unit sight and team spotting
will change actual visible regions. No spotter or building sight radius is invented here.

**No proven house-lobbing claim.** Current schema has only `height: high/low`; `high` is opaque to sight and
currently stops shots, not “guaranteed lob-able.” Numeric `height_m` is future work under ADR 0020.
The extension records **3 m house/barn targets**, 1.1 m walls, 1.2 m hedges separately. These are neither
live obstacle keys nor a new gravity, projectile speed or gun-elevation decision.

Feasibility warning: there is **no gravity setting yet in current sim.json**. As an illustration only, a low
arc at 90 m/s, assumed g=9.81 m/s², muzzle 2.235 m and target height 0.96 m over 65 m has elevation ~1.13°
and apex **2.40 m**, not enough to clear a 3 m house anywhere. Use
`y(x)=h0+x*tan(theta)-g*x²/(2*v²*cos(theta)²)` with the low solution to the endpoint.
This is an illustrative calculation, not a simulation result or tuning proposal; it omits dispersion and
footprints. A peak above the roof alone would still not prove clearance across the **entire roof interval**.

**Gate before building the greybox:** check the actual shared ballistic helper against every relevant footprint
entry/exit at 40–70 m and 80–100 m, using current gun fit, muzzle, elevation limits, aim height and dispersion.
Do not change physics to rescue this map. If full houses cannot be cleared, recommend **roofless, low single-storey
sight-blocking ruins**, provisional 2.2 m target, still categorical `high`, or demonstrate arcs over measured low
cover to roof targets instead. Even the ruin height needs a checked trajectory; no guarantee of roof hits.

**Concrete ruin experiment for the later map task:** use `house_w4` (and its point mirror), whose x footprint is
−55..−41 m. An illustrative muzzle at (-73,-25), height 2.235 m, aiming at (-3,-25), height 0.96 m, has a
70 m horizontal shot and crosses the whole roof from 18..32 m of flight. With the same *assumed* g=9.81 and
90 m/s, the low arc is 1.386°: entry/exit heights are **2.474 / 2.389 m**, nominally above a 2.2 m ruined shell.
At 200 m/s with the same endpoints they are **2.022 / 1.801 m**, so the flatter shot intersects it.
This gives a specific mid-range arc-versus-flat-cover test without inventing new physics. It is an analytical
candidate only: muzzle placement, shell radius, aim/dispersion, spotting and the actual helper must still pass;
it does **not** establish clearance over the 3 m full-house target or make all arcing guns clear the ruin.

## Distances and medium travel time

Computed as the sum of Euclidean polyline segments, divided by an **illustrative 11 m/s medium**. These are
constant-speed, clear-route **lower bounds for following those paths**, excluding acceleration, turning,
collision avoidance, combat, capture and respawn. Open-field shortcuts can be shorter than the drawn S.
HQ rows measure from the conceptual HQ path anchor; add spawn staging/avoiding the HQ body for a real player.

| Trip, same for either seat | Path distance | Time at 11 m/s |
|---|---:|---:|
| Own HQ → own depot, main | 130.00 m | 11.82 s |
| Own depot → midfield, main | 130.00 m | 11.82 s |
| Own HQ → midfield, main | 260.00 m | 23.64 s |
| Depot → opposing depot, main | 260.00 m | 23.64 s |
| HQ → opposing depot, main | 390.00 m | 35.45 s |
| HQ → opposing HQ, main | 520.00 m | 47.27 s |
| HQ → first field pocket waypoint (-150,-95), mirrored | 150.37 m | 13.67 s |
| First field pocket waypoint → midfield, field | 198.00 m | 18.00 s |
| HQ → midfield, field | 348.38 m | 31.67 s |
| HQ → opposing HQ, full field | 696.76 m | 63.34 s |
| Field → midfield then main to opposing depot | 478.38 m | 43.49 s |
| Actual wave spawn → own depot, main | 115.00 m | 10.45 s |
| Actual wave spawn → midfield, field connector + S | 343.84 m | 31.26 s |

The full S costs **176.76 m / 16.07 s** more than the main anchor-to-anchor road; half-map rotation costs
about **8.03 s** extra. This makes the field a choice, not the fastest default reinforcement route. Do not infer
match duration from these times: income, capture and waves are not simulated here.

## Role opportunities and support candidates

Use Germany versus **US/UK** from the adopted draft roster; no Soviet examples or playable halftracks.
Do not change team sizes/caps: 10v10 is a roster design horizon, not approval that this map supports it.

| Role | Intended job / counterplay |
|---|---|
| Light | Starter Panzer II / Stuart, later Luchs / Chaffee: scout open pockets, threaten sides, leave via sparse farm cover; exposing yourself remains dangerous. Observe is not seeing through houses. |
| Medium | Panzer IV / Sherman: road flex, alternate wall and house corners; smoke can cover a rotation but is no map rule here. Howitzer fit tests are subject to the ballistic gate above. |
| Heavy | Matilda/Churchill, Brummbär/Tiger: hold road/depot shoulder with wave support; open fields and house exits allow side attacks. No guaranteed frontal win or one-shot. |
| TD | StuG / Jagdpanzer IV / M10: cover a street opening or field exit; short corners and exposed repositioning punish a static long-range perch. |
| Support | Panzer III/IV engineer, Matilda Scorpion / M32: repair behind a corner, fortify a shoulder, withdraw when the front moves; no playable halftrack support assumption. |

Stars are **candidate spots, not hard build slots**, not initial units, and not team ownership reservations:
S1 (-175,18) / mirror is rear road AT/repair staging; S2 (-72,-48) / mirror covers a field exit with
sandbags or an AT gun; S3 (-35,64) / mirror is a village fallback.
All six are free of proposed static footprints and outside **both** proposed depot radii. At actual build time
require free ground, **the builder's own sight**, and no placement inside the enemy half's depot radius, per
progression. A star confers no vision or permission, including when a depot changes ownership.
Check narrow AT arcs, footprint, path access, caps/decay and escape room later; no build menu/cost tuning here.
Tank traps are future movement-only blockers, not something to fake with current low cover (which also affects shots).
AA and call-ins are later.

## Alternatives considered

| Alternative | Benefit | Cost / why not first |
|---|---|---|
| River with two bridges | Immediately legible fronts and objectives | Forced bridge chokepoints; water/bridge rules and symmetry crossing need extra design. Weak first test of open flanking. |
| Denser village / parallel back streets | More retreat corners and close TD ambushes | More sub-40 m surprises and opaque geometry; readily becomes three formal lanes. Harder to read and to verify wave clearance. |
| Ridged open countryside | Strong visual landmarks and plausible hull-down | Actual elevation/trajectory/vision work not in current footprint schema; drawing fake ridges would imply unsupported rules. |

Recommend the flat road + S-field greybox first. All three remain discussion alternatives, not rejected design decisions.

## Questions for David (recommendations, not decisions)

1. **Keep the S and visible central crossing?** Recommend yes: a simple two-route first test, with unrestricted
   off-path field movement; do not add a bridge or third formal lane.
2. **Exactly two depots despite the wording “per lane”?** Recommend yes: main is the sole depot lane, field is a
   secondary wave route; apply the defending-depot HQ damage gate to every attack route.
3. **How many vehicles is the first map meant to carry?** Recommend test the existing planned first match size,
   then stress larger teams; don't claim 10v10 readiness from a symmetric drawing.
4. **Open-field detour worth ~8 s to midfield at medium speed?** Recommend retain initially for a meaningful
   rotation cost; shorten after actual movement/wave tests if it becomes a trap or unused.
5. **Full houses or low roofless ruins if arcs fail?** Recommend ruins / demonstrated low-cover arcs before any
   map-driven physics change, preserving explicit high sight blockers.
6. **Keep nearby offset walls as the first B050 experiment?** Recommend yes, but measure bot hull-down time
   separately; defer any full-HP seeking/hold rule to an AI brief rather than silently changing it.

## Later implementation / verification checklist

- [ ] Obtain layout direction; reconcile the depot/lane wording and route-independent HQ gate with the architect.
- [ ] Specify a Phase 3 map schema, typed loader and tests for paths, buildings, capture, spawn, shop and support;
  only then move approved geometry to `data/maps/lanes_01.json`. Keep future heights per ADR 0020.
- [ ] Check actual gun trajectories over complete obstacle intervals; choose houses/ruins after evidence, not
  the `high` label. Verify low-cover hull/turret/roof interactions and the exact-wall/border cases.
- [ ] Test wave forward/reverse joins, HQ endpoint stopping, multiple-unit width, opposing traffic at M,
  narrow turns and AT deploys. Current geometry checks do not simulate movement or prove no congestion.
- [ ] Test spawn occupancy and size-specific clearance, shop boundary, tank replacement, deaths/wrecks and exits.
- [ ] Test two depot captures/contests/healing; HQ immunity from **both routes**, recapture transitions and victory.
- [ ] Support build tests: own sight, free footprint, enemy depot-radius boundary, no path sealing / spawn blockage.
- [ ] Mirror-seat match seeds; compare time-to-contact, stuck rate, depot ownership, path usage, hull-down time,
  sight/shot distances, siege/roof hits and role survivability. B050 remains open until measured.
- [ ] Render/play the greybox at fair-view zooms; inspect path readability, long road exposure, early-heavy
  asymmetry, field escape cover and central traffic. Ask David about fun before dressing the village.
- [ ] After approval/implementation, architect updates spec “as built”, GDD if necessary, ROADMAP/STATUS,
  APPROVALS and review index. This proposal does not mark roadmap 3.1 complete or require a new ADR.

## Reproduce this proposal

From the repository root (or a task worktree):

```bash
python3 design/proposals/tools/map_schematic.py
python3 design/proposals/tools/map_proposal.py --plot
tools/validate_data.sh
tools/test.sh
tools/check_doc_links.sh
```

The Python checker validates the current base shape plus point symmetry, bounds, convexity, path simplicity,
4 m static obstacle clearance, future building/spawn/connector space, support candidates and wall poses.
It has small crossing/parallel/containment regression checks. It does **not** implement or validate gameplay,
ballistics, navigation around dynamic units, or an invented Phase 3 schema. Pillow draws the own-work plan from
the JSON; no external assets or manual drawing edits. Text tables are rounded explanations of those coordinates.

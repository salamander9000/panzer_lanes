# Two map sizes: small skirmish and broad front

- Date: 2026-11-30
- Status: **shaped proposal, pending David; not approved rules or an implemented map**.
- Feedback: David finds `lanes_01` suitable for 5v5; up to 10v10 needs more lanes and more things to do.
- Look first: `/data/panzer_lanes/review/2026-11-30_map_sizes/01_front_01_schematic.png`.
  Compare the unchanged small schematic beside it: `02_lanes_01_5v5.png`.

## Size by team size

| Players per team, including bots | Proposal | Space and jobs |
|---|---|---|
| 5 | [lanes_01](map_lanes_01.md), **600 × 300 m** | Existing village road + S-field route, waves on both, two depots; unchanged geometry |
| 6–7 | Test either size, not a third map yet | Prefer small for constant action; large only if bots can keep three fronts occupied |
| 8–10 | **front_01, 900 × 600 m** | Three wave lanes, six lane depots, six extra capturable sites in three mirrored pairs |

The large map has **three times the area**. Example opening: 3 north / 3 centre / 3 south + 1 roamer.
This is not a role cap or proof of capacity. Everyone still starts in lights.

## front_01 layout

Coordinates are `[x,z]` metres, north negative z; bounds are `[-450,-300]..[450,300]`.
HQ anchors are `(-400,0)` and `(400,0)`; seats are not fixed factions.

- **North road:** `(-400,0) → (-300,-200) → (300,-200) → (400,0)`.
- **Centre crossing:** `(-400,0) → (400,0)`.
- **South hedgerow:** reflection of north across z=0.
- Vehicle waves travel **both ways on every lane**. Outer lanes join only near HQs, not at midfield.
  Players can rotate off-path.
- River at x=0: permanent centre bridge and two permanent outer fords, so no single forced chokepoint.
  No bridge manipulation, water damage or speed tax. River blocking outside crossings needs navigation rules.
- Village northwest/southeast, woods southwest/northeast, fields between: **functional geometry rotates 180°**,
  including cover and objective access. Woods/hedges grant no automatic concealment; hills imply no elevation rule.
- Cover should retain **40–70 m fights / 100 m ordinary sight**. Bigger map, not longer guns.

All numbers are **estimated proposals**, not data schemas or balance settings. Building/spawn clearance,
wave width, cover and crossing approaches need a greybox pass; this is not a navigation/sight proof.

## Four objective types: six depots + six extra sites

| Objective / locations | Proposed effect and reason to leave the main fight | Proposed bot use |
|---|---|---|
| **Lane depots**, x=±220, z=-200/0/200: six | Existing capture, healing, team income, one AT bunker. Push waves to establish fronts. | Spread across lanes, escort waves, capture/defend depots; retreat to heal. |
| **Supply dumps**, `(-140,-95)` / `(140,95)` | Team gold over time while held: raid to deny income. No healing, shop or HQ unlock. Tune against snowball. | Spare medium/scout raids; don't abandon a failing lane to defend income. |
| **Repair yards**, `(-300,95)` / `(300,-95)` | Heal nearby allies while held, preferably out of combat: recover between lanes instead of returning home. **No respawn or shop**; prevent stacked healing exploits. | Hurt tanks choose a safe yard/depot; supports fortify approaches without sealing traffic. |
| **Observation posts**, `(-50,95)` / `(50,-95)` | **Local team spotting**, initially test ordinary 100 m sight with cover blocking it. Scout raid/defend job, not a global range buff or sight through houses. | Scouts contest/patrol; teammates exploit spotted targets, never hidden enemies. |

All extras start neutral. Six sites are three point-mirrored pairs, **not six new mechanics**.
Posts watch inter-lane approaches, not necessarily lane centres. Reuse contested-capture semantics; specify
capture times, rewards, healing/spotting restrictions and recapture after approval.
Rebudget total objective income for six depots plus dumps; do not blindly multiply the small map's payouts.

Support retains mobile repairs/builds: free ground, builder's own sight, outside enemy-half depot radii.
Defer AA sites to **Phase 4 call-ins** (from tier 2); AT camps and repairable bridges remain alternatives.

## Travel at 11 m/s

Rounded constant-speed **lower bounds** from HQ anchors, excluding acceleration, turns, obstacles, combat,
capture, respawn and spawn/body exits.

| Trip | Metres | Seconds |
|---|---:|---:|
| Across full bounds width | 900 | 82 |
| HQ → opposite HQ, centre | 800 | 73 |
| HQ → midfield, centre | 400 | 36 |
| HQ → opposite HQ, either outer lane | 1,047 | 95 |
| HQ → outer lane midfield, following that lane | 524 | 48 |
| Centre → either outer lane, straight cross-lane rotation | 200 | 18 |
| North → south, straight rotation | 400 | 36 |

Outer length = `2 × hypot(100,200) + 600`. Shortcuts/detours change trips; these do not predict match length.

## Six questions for David — recommendations, not decisions

1. **Two maps by team size?** Recommend unchanged `lanes_01` for 5v5, `front_01` for 8v8–10v10;
   playtest either for 6v6–7v7. No current team-limit or cap changes.
2. **900 × 600 m / 36 s to centre too spread out?** Recommend start there; shorten HQ approaches if
   reinforcement drags, not increase sight/gun ranges.
3. **Which extra jobs first?** Recommend the six supply/repair/observation sites; test incrementally, income first.
   Defer AA, camps and bridge manipulation.
4. **What should posts reveal?** Recommend local, cover-blocked shared spotting at ordinary range, not
   a global buff; scouts retain mobility, Observe and later call-ins.
5. **Forward respawn at yards?** Recommend healing only, no shop/respawn until holding/rotation tests.
6. **Three-lane HQ vulnerability?** Recommend holding any one enemy-half depot opens attacks from every
   direction, only while at least one remains held. This revises the spec's lane wording: agree recapture
   transitions before implementation. Extra sites never unlock HQs.

## Boundaries and next step

Basis: [GDD map and match](../GDD.md#the-map-and-match),
[progression depots/waves/support/bots](../specs/progression.md),
[roster and 10v10 horizon](../ROSTER_PROPOSAL.md),
[ADR 0016](../decisions/0016-fair-view-vision-range.md),
[ADR 0022](../decisions/0022-support-role-builds.md),
[ADR 0026](../decisions/0026-roster-families-configurations.md).
Extra-site effects and HQ gating are **proposed extensions**. No canonical rules, caps, economy or roadmap
completion changes here.

Before implementation: approve direction, specify navigation/capture/vision/HQ rules and build areas.
Test fair deterministic bots using team sight/public ownership, not omniscience. Measure lane occupancy,
stuck units, downtime, objective usage, income lead, seat bias and match length before adding art.

Reproduce both schematics (own-work Pillow; no external art):
`python3 design/proposals/tools/map_sizes_schematic.py`.

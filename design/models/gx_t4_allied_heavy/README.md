# gx_t4_allied_heavy: Allied heavy T4 garage pieces (hull, turret, heavy gun, howitzer, casemate)

- Date: 2026-12-16
- Made by: modeller group `gx_t4_allied_heavy`, task garage-t4 (rounds 1-2)
- What: garage-only cosmetic models for the tier 4 Allied heavy slots of the [modular garage](../../specs/modular_garage.md),
  **all DESIGNED by the game** ([ADR 0017](../../decisions/0017-reference-driven-tank-models.md) designed parts,
  [ADR 0065](../../decisions/0065-modular-visual-progression.md), [ADR 0067](../../decisions/0067-garage-only-game-design-models.md)):
  original fictional period-inspired game art (theme: T29-inspired heavy), built from our own builder part types; not a
  replica of any real vehicle or weapon, no real designations or calibres. No sim, data, roster or match change; no existing
  model file changed.
- Source / licence: own work (CC BY 4.0 like the other tank models); no drawing, photo or external mesh used. Reused pieces
  are our own `pershing` spec parts (running-gear pattern, cupola, loader's hatch, roof .50).
- Status: critic round 1: all five slots ready for David (S4 backlog only); round 2 = the orchestrator's short polish (budget, detail, deck star). Not shown to David yet.

Renders here (model only, round 2): `heavy4_front34.png`, `heavy4_cm_front34.png` (render_views, preview albedo), `t3_t4_top.png`
(top, baked maps: T3 pershing | T4 gx_al_heavy4 | T4 gx_al_heavy4_cm), `t3_t4_game_row.png` (same row at the game camera,
heading 35, native pixels x2). Critic pack: `/data/art/work/panzer_lanes/garage_t4/gx_t4_allied_heavy/round1/critic_pack.md`; round 2 renders `round2/`.

| Id / part | Garage slot (Allies) | Replaces (stand-in) | Files |
|---|---|---|---|
| `gx_al_heavy4` (`Hull` + tracks / wheels) | hull heavy T4 | `pershing` | `assets/models/tanks/gx_al_heavy4.glb` |
| `gx_al_heavy4` (`Turret`) | turret heavy T4 | `pershing` | same |
| `gx_al_heavy4` (`Gun`, = `Gun_gx_heavy_al4` in the variants glb) | gun heavy T4 | `pershing` gun | same |
| `gx_al_heavy4_variants.glb` `Gun_gx_how_al4` (+ `Muzzle_gx_how_al4`) | gun howitzer T4 | `m7_priest` gun | `assets/models/tanks/gx_al_heavy4_variants.glb` |
| `gx_al_heavy4_cm` | casemate heavy T4 | flat wedge proxy | `assets/models/tanks/gx_al_heavy4_cm.glb` |

Proposed `data/view/garage_playground.json` entries (the orchestrator's): hull / turret heavy[4] `{"model": "gx_al_heavy4",
"art_id": "gx_al_heavy4"}`; gun heavy[4] `{"model": "gx_al_heavy4", "art_id": "gx_al_heavy4"}`; gun howitzer[4] `{"model":
"gx_al_heavy4", "part": "Gun_gx_how_al4", "art_id": "gx_al_heavy4.G_how4"}`; casemate heavy[4] `{"art_id": "gx_al_heavy4_cm",
"name": "Super-heavy casemate (game design)", "hull": {"model": "gx_al_heavy4_cm", ...}, "turret": {"model": "gx_al_heavy4_cm", ...}}`.
None of the ids goes into `allied_paint.ids` (baked directly in the olive). Suggested display names: hull "Super-heavy hull
(game design)", turret "Super-heavy turret (game design)", gun "Heavy long gun (game design)", howitzer "Heavy assault howitzer
(game design)", casemate "Super-heavy casemate (game design)".

## The tier step T3 -> T4 (what tells them apart)

| | T3 `pershing` / `Gun_m3_90_m36` / `Gun_m4_105` / `gx_pershing_cm` | T4 (this folder) |
|---|---|---|
| hull | 6.3 m, six dual road wheels, sandshields to z 1.09, flat deck | **7.6 m**, **eight** dual road wheels (0.68 m), wider 0.62 m track, **four bolted armour skirt sections** to z 0.98 (wheels in full view), **raised engine deck** (stepped deck line), 56 deg one-piece glacis with two spare-track sections, two big transverse mufflers, travel lock |
| turret | rounded cast turret 2.9 m long | **huge long box-like cast turret** 3.6 m (4.0 m with the mantlet), 2.54 m wide, roof 1.00 m above the ring, **rangefinder-like ear housings** on both sides (3.3 m across), **big bustle** with a full-width box and a canvas roll |
| heavy gun | tube r 0.078 -> 0.066, muzzle 3.9-4.4 m ahead of the trunnion | tube **r 0.110 -> 0.094** with a bore swell, muzzle **5.75 m** ahead of the trunnion, **double-baffle brake** 0.50 m across (two wide baffles + front plate), **heavy box mantlet** 1.44 x 0.78 m with a thick collar |
| howitzer | thin plain tube (`Gun_m4_105`), stubby 95 (T2) | **short fat tube r 0.165**, **large box brake** 0.60 x 0.50 m with two ports a side, **recoil / cradle housing** over the tube and two recoil cylinders under it, tall 1.32 x 0.88 m mantlet; muzzle 3.45 m ahead |
| casemate | low, rounded cast, 56 deg front, roof 2.31 m, 3.0 m long | **tall welded box**, front 40 deg (a break against the 56 deg glacis), angled cheeks, sides flush with the hull walls, **4.3 m long**, roof **2.78 m**, heavy cast gun housing with a vertical 1.12 x 0.82 m face, bolted front / side appliqué, ear housings (family link with the T4 turret), crew door, on the 8-wheel T4 hull |

## Designed parts (ADR 0017; everything here is designed)

Every part list in the three specs is designed (`_doc` with "DESIGNED by the game" on the main pieces). What it borrows:

- Running-gear pattern, part types and determinism from `build_m24.py` / the `pershing` spec (torsion-bar dual road wheels
  on trailing arms, rear sprocket, front compensating idler; stretched to eight stations, 0.14 m further out for the wider
  track); cupola + vision blocks, loader's hatch and the roof .50 on its pintle copied from `specs/pershing.json` and moved.
- Plausibility: cast turret / welded casemate in the US late-war manner, ring dia 2.16 m on a 2.6 m roof, trunnion 6 cm
  behind the turret face, bustle underside rising from z 1.74 to 1.97 so it clears the raised deck at every traverse
  (bustle corner radius 2.50 m from the ring, deck front edge 2.55 m); the casemate's drivers' hatches move onto its roof.
- Read at the game camera: length, eight wheels, boxy turret with ears and the long gun with its double baffle (comparison
  sheets in the critic pack); the casemate reads by height and length.
- No overlay check: nothing here has a drawing.

Gun mounts (hull frame, Blender axes): turret ring (0, 0.30, 1.72); trunnion y 1.52, gun axis z 2.22 (turret face y 1.58);
casemate trunnion y 2.06, axis z 2.24, housing face y 2.16 (10 cm ahead of the trunnion, as `gx_pershing_cm`).

## Checks (round 1)

| Check | Result |
|---|---|
| Builder CHECK lines (ring, gun axis, muzzle, roof, turret height vs the spec's `data_fallback`) | all `ok` (the expected `WARN data file ... missing` for a garage-only id) |
| Determinism (two builds, sha256) | byte-identical, all three glbs |
| Triangles (baked glbs, round 2) | `gx_al_heavy4` **14,096** (Hull 3,464, Turret 2,394, Gun 1,150, tracks 2 x 1,212, wheels 2 x 2,332); `gx_al_heavy4_cm` **14,132** (Hull 3,124, Turret 2,770, Gun 1,150, tracks / wheels as above); `Gun_gx_how_al4` 1,110. Within the 14.3k bar (round 1: 14,452 / 14,976): inner road-wheel / idler discs and the hidden roller meshes dropped, three hidden return rollers, shocks on the end stations, link pitch 0.20, fewer bolts / slats, unbevelled small eyes |
| Bake (`texture_bake.py`, 2048, CUDA, round 2) | `gx_al_heavy4` 2,225 islands, 117 px/m; `gx_al_heavy4_cm` 2,178 islands, 120 px/m |
| Olive (painted-texel median, sRGB, sat > 0.2) | round 2: `gx_al_heavy4` (77, 71, 40) hue 50; `gx_al_heavy4_cm` (78, 72, 40) hue 51; m4_75 (78, 71, 40) hue 49; pershing (76, 70, 39) |
| `check_textures.gd -- gx_al_heavy4 gx_al_heavy4_cm` | 0 failures; 16.0 MB VRAM (21.3 MB with the camo albedo) |
| `check_weathering.gd` (round 2) | Hull mean alpha 0.77-0.78, Turret 0.94 (round 1 0.96: turret factor 0.85 for a little more grime), Gun 0.96, tracks 0.35, wheels 0.65 |
| Garage assembly (`GarageBuilder.build_parts` + `GarageFit`, scratch `garage_check.gd`, the seam test's measures; rerun after the round-2 bake) | **84 builds, 0 failures**: T4 hull with 11 Allied turrets; T4 turret on 11 hulls; 16 guns (light / medium / heavy / howitzer T0-T4 incl. `gx_al_light4`, `gx_al_medium4`) on the T4 turret; T4 heavy gun on 8 medium / heavy turrets; T4 howitzer on 4 heavy turrets; T4 casemate with 16 guns; both T4 guns on all 8 Allied casemates. No drop, no cap; slides <= 0.08 m; mantlet narrowing only on `gx_crusader_cm` (k 0.50); deepest burial 0.92 m (the Sherman 90 mm, its long rear) |

## Rebuild

```bash
python3 /data/art/work/panzer_lanes/garage_t4/gx_t4_allied_heavy/tools/make_specs.py   # optional: regenerate the specs (JSON is the source of truth)
blender -b --factory-startup -P assets/source/tanks/build_m24.py -- --spec assets/source/tanks/specs/gx_al_heavy4.json --out assets/models/tanks/gx_al_heavy4.glb
blender -b --factory-startup -P assets/source/tanks/build_m24.py -- --spec assets/source/tanks/specs/gx_al_heavy4.json \
    --variants assets/source/tanks/specs/gx_al_heavy4_variants.json --out assets/models/tanks/gx_al_heavy4_variants.glb
blender -b --factory-startup -P assets/source/tanks/build_m24.py -- --spec assets/source/tanks/specs/gx_al_heavy4_cm.json --out assets/models/tanks/gx_al_heavy4_cm.glb
for t in gx_al_heavy4 gx_al_heavy4_cm; do
  flock /tmp/opencode/pl-gt4-bake.lock blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank $t --device CUDA
done
tools/tank_texture_imports.sh gx_al_heavy4 gx_al_heavy4_cm && godot --headless --path . --import
```

`build_m24.py` runs unchanged (no new builder module was needed); the bake configs `bake/gx_al_heavy4.json` /
`bake/gx_al_heavy4_cm.json` name it in `builder`, so a fresh-checkout re-bake rebuilds its own input. Files: specs
`assets/source/tanks/specs/gx_al_heavy4.json`, `gx_al_heavy4_variants.json`, `gx_al_heavy4_cm.json`; textures
`assets/textures/tanks/gx_al_heavy4/`, `gx_al_heavy4_cm/` (albedo, camo albedo, normal, ORM, `_body.tres`, `_body_camo.tres`);
`.glb.import` files mapping `<id>_body` and `tank_track` like `gx_pershing_cm.glb.import`.

## Known gaps / limits

- Hidden return rollers carry no mesh (three brackets; the skirts cover them); road wheels and idler are single deep discs; shock absorbers on the first and last stations only.
- Backlog (critic round 1, proposed BUGS rows): `art | S4 | gx_al_heavy4 Gun_gx_how_al4 on its own T4 hull at heading 150: the tube shrinks to a short stub over the glacis, only the brake shows (B138 class)`; `art | S4 | Gun_gx_how_al4 cradle housing dwarfs the Matilda II turret face and stacks a second box in front of the casemate housings (garage mix)`.
- The garage never elevates guns: no clearance table (the long gun clears the hull and the raised deck at 0 deg; the
  bustle clears the raised deck at every traverse).
- No team plate proposal (garage only).

## Critique log

- Round 1 (modeller, 2026-12-16): built, baked, checked (above). Self-checks before handing over: glacis spare track got
  guide horns and a retaining bar (first version read as louvres); the casemate gun housing raised (the T4 gun's mantlet
  top stood proud of it, then once more after the bake showed a black occlusion strip on the housing top, 1 cm above the
  base gun's mantlet: housing top now 9 cm above it); the howitzer's tube, brake and recoil cylinders in the dark olive (it
  had no value step over the glacis at heading 150); budget pass (inner discs, hidden roller meshes, link pitch 0.18). Critic pack:
  `/data/art/work/panzer_lanes/garage_t4/gx_t4_allied_heavy/round1/critic_pack.md`.

- Critic round 1 (`/data/art/work/panzer_lanes/garage_t4/critic_r1_gx_t4_allied_heavy.md`): all five ready for David, no
  fix-now. S4 backlog: howitzer at heading 150 on its own hull; howitzer cradle vs small mounts; deck star split by the
  louvres / centre strap; over budget; flat turret side slabs and glacis centre. Taste for David: more grime on the big
  turret; the T4 gun comically long on the Crusader; the casemate ears could go.
- Round 2 (orchestrator's polish, 2026-12-16): (1) budget: both models within 14.3k (14,096 / 14,132 baked; list in
  Checks); (2) detail: per turret side a raised bead under the roof shoulder and two low lifting eyes, a jerrycan in its
  bracket on the right wall's front half; on the glacis between the spare-track sets a tow cable stowed in a U on two
  clamps and two lifting eyes on the upper glacis; turret weathering factor 0.6 -> 0.85 (mean alpha 0.96 -> 0.94; olive
  median unchanged within 1); (3) deck star 0.40 -> 0.36 m, moved forward (y -2.78) onto the plain centre strip; the centre
  strap now runs only behind it, the grilles stay clear (x +-0.22). Outlines unchanged. Rebuilt, rebaked both families,
  checks rerun (84 / 0, check_textures 0). Howitzer items left as backlog (above). Renders:
  `/data/art/work/panzer_lanes/garage_t4/gx_t4_allied_heavy/round2/`.

## Scratch tools (not in git)

`/data/art/work/panzer_lanes/garage_t4/gx_t4_allied_heavy/tools/`: `make_specs.py` (spec generator), `build.sh` (three
builds), `garage_check.gd` (headless `build_parts` + `GarageFit` over 84 combinations), `assemble.py` (Blender twin of
`build_parts`), `lookrow.py` (Cycles rows with the baked maps at the fitted game camera), `sheets.sh` (the round's
renders), `guns.py` (gun rows), `median.py` (olive median), `preview.py`, `sheet.py`, `gamecrop.py`.

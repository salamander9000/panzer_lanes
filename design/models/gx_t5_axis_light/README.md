# gx_t5_axis_light: garage tier 5, Axis light ("Falke light")

- Date: 2026-12-22 (round 1, critic round 1, round 2)
- Made by: modeller group `gx_t5_axis_light`, task garage-t5
- What: one garage-only model id with a variants glb for the [modular garage](../../specs/modular_garage.md), **designed by the game**
  ([ADR 0073](../../decisions/0073-garage-t5-game-design-models.md), [ADR 0017](../../decisions/0017-reference-driven-tank-models.md)). No sim, data,
  roster or match change; no existing model file changed.
- Look: David's selection 01 **A "Falke"** (2026-12-22), inspired by a 1960s West German reconnaissance tank prototype, the Spähpanzer Ru 251: a
  deliberate exception to the late-war period. Cosmetic shapes only, no weapon figures.
- Source / licence: own work (CC BY 4.0 like the other tank models), built from our own scripts. No external mesh, no traced or projected image.

| Id / part | Garage slot (Axis) | Suggested name | File |
|---|---|---|---|
| `gx_ax_light5` `Hull` (+ `TrackL/R`, `WheelsL/R`) | hull light T5 | "Falke light (game design)" | `assets/models/tanks/gx_ax_light5.glb` |
| `gx_ax_light5` `Turret` | turret light T5 | "Falke light (game design)" | same |
| `gx_ax_light5` `Gun` + `Muzzle` (= `Gun_gx_lg_ax5` in the variants glb) | gun light T5 | "Falke long gun (game design)" | same |
| `Gun_gx_ac_ax5` + `Muzzle_gx_ac_ax5` | gun autocannon T5 | "Falke autocannon (game design)" | `assets/models/tanks/gx_ax_light5_variants.glb` |

Garage specs (the coder's file): hull / turret / light gun `{"model": "gx_ax_light5"}`, autocannon `{"model": "gx_ax_light5", "part": "Gun_gx_ac_ax5"}`.


## References (eyes only; nothing of them is in the repo)

No freely licensed photo of the inspiring vehicle exists. Its shape comes from the written shape notes, sizes and the approved illustration of the
selection round (`/data/art/work/panzer_lanes/garage_t5_references/01/`); this session did not open the public photo pages again. The licensed photos show its **parent vehicle**
(Kanonenjagdpanzer: same running gear and lower hull family) and were used for wheels, rollers, fenders, side plates, brake and lamps:

| Photo page | Author | Licence |
|---|---|---|
| https://commons.wikimedia.org/wiki/File:Jagdpanzer_Kanone_(3665636187).jpg (left side) | Simon Q | CC BY 2.0 |
| https://commons.wikimedia.org/wiki/File:Jagdpanzer_Kanone_(3665633481).jpg (rear) | Simon Q | CC BY 2.0 |
| https://commons.wikimedia.org/wiki/File:Jagdpanzer_Kanone_(3665638547).jpg (front) | Simon Q | CC BY 2.0 |
| https://commons.wikimedia.org/wiki/File:Kanonenjagdpanzer_in_the_Mus%C3%A9e_des_Blind%C3%A9s.jpg | Shonagon | CC0 |
| https://commons.wikimedia.org/wiki/File:Jagdpanzer_Kanone_90,_Gunfire_museum_Brasschaat.jpg | Alf van Beem | CC0 |

Sizes (hull 6.2 m, width 3.0 m, height 2.49 m; five wheels, four rollers, rear drive): ja / en Wikipedia articles on the Ru 251. There is no
drawing, so there is **no overlay check**; proportions other than those are read from the illustration and estimates.

## Measured (built mesh)

| Item | Value |
|---|---|
| hull length / width / fighting deck / engine deck | 6.20 m nose edge to tail (6.31 with the flaps) / 3.00 m (3.09 over the lamps and flaps) / 1.42 m / 1.50 m |
| nose | sharp horizontal edge at h 0.92; upper plate 66 deg, lower plate 44 deg from the vertical |
| upper sides | lean in 43 deg, from a short upright edge at h 1.17 |
| running gear | 5 dual dished wheels 0.69 m at pitch 0.90 (y +1.85 .. -1.75), 4 return rollers, spoked idler in front (y +2.62), sprocket at the rear (y -2.62), track 0.45 m |
| ring | y +0.10, h 1.46 (collar r 1.10) |
| turret | 2.40 m wide at the base, casting 2.56 m long, 2.91 m with the rack; flat roof 0.565 over the ring (h 2.03); periscope top h 2.49 |
| gun axis / trunnion | h 1.76 (0.30 over the ring) / 0.65 m ahead of the ring |
| trunnion -> muzzle | light gun 3.55 m, autocannon 3.25 m (ring -> muzzle 4.20 / 3.90) |

## What tells T5 from T4 (`gx_ax_light4` "Luchs II")

| | T4 | T5 |
|---|---|---|
| hull | 5.32 x 2.96 m, tall (roof 1.90), pike nose, front drive, three rollers | **6.20 x 3.00 m, low** (1.42 / 1.50), one flat glacis to a sharp edge, sides leaning in, five spaced dished wheels, **rear drive**, four rollers |
| turret | narrow welded wedge with a long bin | **large rounded casting**, almost hull-wide, cupola, tall periscope tube, open rack, dischargers at the rear sides |
| light gun | short bulge at mid tube, closed slotted brake, box mantlet | dark grey throughout: slim tube, one **thick sleeve** behind a **long open two-window brake**, bulbous cast mantlet, **square searchlight box above it** |
| autocannon | one barrel with a pan drum on top | **two parallel barrels** 0.34 m apart with big conical flash hiders, compact housing seated on its mantlet, an ammunition box each side |

## Designed parts (nothing to compare them with)

- **Tail, engine deck, roof layout and left side**: unseen on the references. Exhaust louvres, intakes, tool chest, tarpaulin, spare links, tow gear, cupola, loader
  hatch, sights and rack are designed in the manner of the parent vehicle and of our T4 models.
- **Glacis fittings**: bolted panel, folded gun lock, splash rail, periscope positions.
- **Side plates**: flush locker lids, tool and cable positions (the parent carries its tools clamped there).
- **Autocannon**: an arcade invention throughout.
- **Paint**: late-war three-colour camouflage, crosses, number 304.
- Game-camera exaggeration: light gun tube r 0.074-0.080, sleeve 0.108, brake 0.128; autocannon barrels r 0.053-0.066, flash hiders 0.098 with dark bores.

## Files and rebuild

| File | What |
|---|---|
| `assets/source/tanks/make_spec_gx_t5_axis_light.py` | writes both specs (**edit this, not the JSON**) |
| `assets/source/tanks/build_gx_t5_axis_light.py` | garage-only builder over `build_gx_t4_axis_light.py` / `build_luchs.py` (unchanged): own running gear, twin barrels (`profile_x`), draped camo |
| `assets/source/tanks/specs/gx_ax_light5.json`, `gx_ax_light5_variants.json`, `bake/gx_ax_light5.json` | generated specs, bake config |
| `assets/models/tanks/gx_ax_light5.glb`, `gx_ax_light5_variants.glb` (+ `.import`), `assets/textures/tanks/gx_ax_light5/` | baked models and maps |

```bash
python3 assets/source/tanks/make_spec_gx_t5_axis_light.py
B="blender -b --factory-startup -P assets/source/tanks/build_gx_t5_axis_light.py -- --spec assets/source/tanks/specs/gx_ax_light5.json"
$B --out assets/models/tanks/gx_ax_light5.glb
$B --variants assets/source/tanks/specs/gx_ax_light5_variants.json --out assets/models/tanks/gx_ax_light5_variants.glb
blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank gx_ax_light5 --device CUDA --gpu-lock --gpu-min-free-mib 4096
tools/tank_texture_imports.sh gx_ax_light5 && godot --headless --path . --import
```

Another program can fill the GPU; a CUDA pass then comes back black with only an "Out of memory" log line (it happened here). Check the albedo median
after a bake (107, 93, 62; 0 % black) and the log for "out of GPU memory".

## Checks (round 2)

| Check | Result |
|---|---|
| Builds, twice (round 2) | byte-identical, all CHECK lines ok, no WARN |
| Triangles (baked) | **16,618**: Hull 4,344, Turret 2,578, Gun 1,436, TrackL/R 1,014 each, WheelsL/R 3,116 each; `Gun_gx_ac_ax5` 1,696. Over the ~15k target, under the 17k ceiling (T4: 14,822) |
| Bake (CUDA, 2026-12-22 18:13-18:19, fresh passes, the guarded `texture_bake.py`) | healthy: no out-of-memory line, `bake_health.py` ok; `check_bake_uv.py`: 0 faces off on every node of both glbs; 2048, 140 px/m, 5 markings; albedo median 107, 93, 62, 0 % black (T4 light 109, 94, 60; panther 116, 99, 62) |
| `check_textures.gd` / `check_weathering.gd` | 0 failures / Hull 0.75, Turret 0.83, Gun 0.93, tracks 0.35, wheels 0.58 |
| `check_attached.py` | 0 FAIL, 0 FREE, 16 WARN, 24 declared stand-offs (louvres, rack floor, searchlight box and its brackets); all 5 markings on one flat plate |
| Attachment | `cleat_gap.py`: 0 of 192 cleats off the belt; `check_loose_parts.py`: exit 0, 0 hanging, 0 NEAR (`near.sh`: near 0) |
| Camo UV ratio along / across | 0.92 or better on every visible flank and deck face; 1.15 only on the turret's hidden underside |
| Garage assembly (GarageBuilder + GarageFit, the seam test's criteria) | **70 combinations, 0 failures**: T5 hull x 13 turrets, T5 turret x 13 hulls and 13 guns, light gun x 13 turrets and 8 casemates, autocannon x 5 light turrets, the T5 set. Own guns never slide; the T4 autocannon slides 0.34 m onto the T5 turret; the T5 autocannon's neck sinks 21 cm past the face of the Pz II mantlets (both turrets) and shows through none of the Luchs, T4 and T5 turrets; the wide mantlet is narrowed on both pz2 turrets, gx_ax_medium4, gx_ax_heavy1 / 2 / 4 and four casemates (k 0.50-0.82) |
| Clearance gun / hull | light gun -8 deg over front and sides (-2 at 30 deg off the bow: mirrors), 0 deg over the engine deck; autocannon -10 / -8 / 0. The garage shows no poses |

**Camouflage**: the fold / face-cut recipe of the T4 model at `camo_scale` 1.15; both hull folds lie on plate edges (splash rail, tail edge), so there is no mirror
motif on the flank; turret and guns have no fold. New: the castings (turret shell, mantlets) carry `camo_ab`, the pattern draped along the surface, because a
box projection breaks it all round a leaning casting.

## Rounds

| Round | Critic said | Changed | Left |
|---|---|---|---|
| 1 (`/data/art/work/panzer_lanes/garage_t5/critic/axis_light_r1.md`) | identity yes, style yes, **fix round** for both assets. Fix now: (1) the camouflaged sleeve breaks the light gun's line over the glacis at heading 150; (2) false wear scars on the turret's rear left and a short one on the right; (3) a see-through slit between the autocannon and the Pz II turret | see round 2 | |
| 2 (pack: `/mnt/ssd_data/panzer_lanes/garage_t5/gx_t5_axis_light/round2/critic_pack.md`) | (the one fix round) critic round 2, final gate (`critic/axis_light_r2.md`): **both assets ready for David**; required correction, tracks only: 34 of 192 cleats up to 1.8 cm off the belt at the bends | (1) one dark grey from the mantlet flange to the brake, thickness step kept; (2) the casting got more, evenly turning facets (largest inner edge 33 deg, wear starts at 40 deg) and the rack rails are ten-sided and end deep inside it (a first round 2 bake still showed pale blobs where the six-sided rails entered): wear only on the lower rim, hatches and rack; (3) a narrower neck reaches 24 cm further back. Backlog taken along: lifting eyes, hatch stop and deck blocks in one plain colour; square, deep sprocket teeth at the belt's outer edge; the flat side turns softly into the bustle; searchlight 14 cm lower (top about 10 cm above the cupola, was 24); dark bores in the flash hiders | below |
| tracks (pack: `/mnt/ssd_data/panzer_lanes/garage_t5/gx_t5_axis_light/round3/`) | ready for David, no fix-now (`critic/axis_light_r3_tracks.md`); flash hider bores confirmed | own `build_track_t5`: the belt is cut at the links, every cleat stands on it with its whole foot. Exported from the healthy 15:03 passes (`--reuse-bake`): the four maps and the variants glb are byte-identical to the cleared files, in the base glb only the geometry of `TrackL` / `TrackR` differs (checked per node, attribute by attribute) | below |
| last attachment batch (images: `/mnt/ssd_data/panzer_lanes/garage_t5/gx_t5_axis_light/round4/raw/`) | | gaps of 0.4-4 mm closed: periscope glasses reach 7 mm into their housings, the two deck blocks sit 1 cm deep in the deck, the swing arms (1 cm thicker each way) reach over 1 cm into the hull and the inner wheel rims, sprocket hole marks 1 mm off the disc (was 4). Smoke dischargers 8 cm further back, clear of the cross. One fresh bake; tracks and both guns keep every vertex position | below |

Known limits and leftovers (filed in `design/BUGS.md`, art S4):

- Lifting eyes, hatch stop and deck blocks are plain blocks in one colour.
- On the Pz II turrets the autocannon is a pod on a short neck in front of the small mantlet (gun-mount critic: accepted, S4).
- Triangles over the ~15k target, under the 17k ceiling; the running gear takes 6.2k.
- Turret sides are flat for 1.2 m so the markings lie on one plate; a real casting would be rounder there.
- The light gun is short over the glacis when it points at the camera at far zoom (camera geometry, as B389).

Taste for David: the searchlight box is plain olive green (it reads from above) and not camouflaged as on the illustration; the number stands ahead of the cross, as on the illustration.

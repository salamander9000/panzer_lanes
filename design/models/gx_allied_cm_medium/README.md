# Allied medium casemates (garage-only): gx_crusader_cm, gx_m4_75_cm, gx_comet_cm

Task garage-art-complete (B382), modeller group `gx_allied_cm_medium`. Three **garage-only** integrated casemate looks for
the Allied medium hull tiers of the modular garage ([modular_garage spec](../../specs/modular_garage.md),
[ADR 0065](../../decisions/0065-modular-visual-progression.md), [casemate proposal](../../proposals/modular_casemates.md)). They
replace the flat olive wedge proxy of `factions.allies.casemate.medium[1..3]`. No match, sim, roster or `data/tanks` use; no
existing model, texture, spec or builder changed.

**Designed by the game** (ADR 0017 designed parts): stylised, period-inspired fictional superstructures, not replicas of any real
vehicle; no real-world designations or specs. Hull, running gear and hull details are copied from the approved base models
(`crusader`, `m4_75`, `comet`); everything named "superstructure", "gun housing / shield" and its kit below is designed.

## Look at these first

In this folder: `closeup_front34_<id>.png` (garage 3/4 with the tier gun) and `game_view_default_T1_T3.png` (game camera, T1 / T2 / T3).
Latest critic pack (scratch): `/data/art/work/panzer_lanes/garage_art_complete/gx_allied_cm_medium/round2/critic_pack.md`, sheets in
`round2/sheets/` there (round 1 in `round1/`); `00_before_after.png` shows the round 2 fixes:

| Sheet | What |
|---|---|
| `01_row_T1_T3.png` | the three casemates T1 / T2 / T3 at 3/4 front and rear, side, top, game camera |
| `02..04_slot_T*.png` | per slot: wedge proxy (before) / new casemate / same hull with its normal turret, garage 3/4 and game camera (default, heading 150, far) |
| `05_olive_check.png` | olive next to the `m4_75` |
| `06_joins.png` | superstructure-hull joins at low side angles |
| `07_guns_<id>.png` | each casemate with 8 guns (37 mm class up to the 90 mm class, the big 3-inch mantlet, a howitzer, twin MGs) |

Scratch tools (same folder, `tools/`): `make_gx_*.py` (spec generators), `gxlib.py`, `assemble_render.py` (garage-like assembly
renders with the baked atlases and the garage olive), `make_cfgs.py` / `compose.py` (sheets), `check_garage.gd`,
`check_textures_novariants.gd`, `hood_clear.py` (lowest gun vertex over the crusader driver's hood).

## The three looks (one Allied casemate language)

Shared language, kept apart from the Axis casemates (StuG / Jagdpanzer: low, flat, pointed or Saukopf noses): a sloped olive
superstructure of rolled plates standing **on** the hull roof with chamfered cheeks, a separate gun shield / housing standing proud
of the front plate (the chosen gun's own mantlet sits on its face), roof hatches with periscopes, bolted roof edges, stowage on the
sides or the rear, plain white Allied stars. Tier identity: T1 simple and bolted, T2 taller with a rounded cast housing and the most
kit, T3 long, low, well sloped, welded, with a crowned cast housing.

| id | Slot | Hull (copied) | Superstructure | Gun mount (Gun node) |
|---|---|---|---|---|
| `gx_crusader_cm` | Allied casemate medium T1 | `crusader` (Christie, five big wheels, guards and bins), repainted US olive | long and low (roof 0.60 m above the ring, 2.08 m), front 43 deg, sides 24, rear 15, bolted seams; **simple welded gun shield** (chamfered box, bolted face) standing on the front deck **left of the driver's hood**; two split roof hatches, periscopes with hoods, vent, aerial, grab rails, spare track links on the front plate, rear stowage bin | x -0.30 (offset left), trunnion y 1.64, axis z 1.87 (round 2: +7 cm, heavy mantlets clear the driver's hood) |
| `gx_m4_75_cm` | T2 (the first to judge) | `m4_75` (cast hull, VVSS, all hull details), minus the driver hatches under the superstructure | taller (0.70 m, roof 2.62 m), front 43 deg, sides 17, rear 15, cheek and rear chamfers; **rounded cast gun housing** (soft corners, crowned face) with bolted flange; bolted roof plate, commander's split round hatch, loader's hatch, periscopes with guards, vent, antenna pot, **roof AA machine gun on a pintle**, side stowage bins with a tarp roll and jerrycans, spare track links and pistol port on the rear | centreline, trunnion y 1.13, axis z 2.24 |
| `gx_comet_cm` | T3 | `comet` (Christie with return rollers, wide guards and bins), repainted US olive, minus the front roof hatches under the superstructure | long, low, well sloped (0.63 m, roof 2.24 m; front 55 deg, sides 30, rear 20), welded; side plates stand on the bins over the tracks; **crowned cast gun housing** with a chin; the comet turret's kit carried over: cupola with six periscopes, loader's hatch, **spare track links hung on the side plates** (dark link bodies with grouser, centre guide horn and pin ends), side lamp, rear bin with two canisters and a tarp roll | centreline, trunnion y 1.60, axis z 1.98 |

Every gun mount was checked with the garage's own assembly (below): the housing / shield face is 8-8.5 cm ahead of the trunnion, so
light mantlets (stuart, crusader, howitzers) sit in its dark gun slot and heavy ones (pershing, the 90 mm, the large 3-inch mantlet)
sit on its face or overlap it.

## Contract and data

- Base glb contract: `Hull` > `Turret` (the superstructure, origin on the base hull's ring point: crusader (0, 0.30, 1.48), m4_75
  (0, 0, 1.92), comet (0, 0.48, 1.61)) > `Gun` (the mount, own default gun: the base model's gun moved there) > `Muzzle`; `TrackL/R`,
  `WheelsL/R`. No `_variants.glb`.
- The specs' `data` key points at the spec itself; its `shape` block is the casemate's own shape for the builders' CHECK lines
  (garage-only, never a sim value).
- Proposed `data/view/garage_playground.json` entries (orchestrator): `factions.allies.casemate.medium[1..3]` =
  `{"art_id": "<id>", "name": "...", "hull": {"model": "<id>", "art_id": "<id>"}, "turret": {"model": "<id>", "art_id": "<id>"}}`.
  No `allied_paint.ids` entry: all three are baked directly in US olive drab.

## Files

| File | What |
|---|---|
| `assets/source/tanks/specs/gx_crusader_cm.json`, `gx_m4_75_cm.json`, `gx_comet_cm.json` | specs (source of truth; written by the scratch generators `tools/make_gx_*.py` in the scratch folder) |
| `assets/source/tanks/build_gx_uk_casemate.py` | new garage-only module: the British build path (`build_matilda2.py` + `uk_common.py`, unchanged) plus a spec key `gun_x` (Gun node moved sideways, Turret origin stays on the ring) |
| `assets/source/tanks/bake/gx_*.json` | bake configs (m4_75 olive look; `builder` key names the build script) |
| `assets/models/tanks/gx_*.glb` (+ `.glb.import`) | baked models |
| `assets/textures/tanks/gx_*/` | `<id>_albedo`, `_albedo_camo`, `_normal`, `_orm` (2048) + `<id>_body.tres`, `<id>_body_camo.tres` |

## Rebuild

```bash
# builders (deterministic: two builds byte-identical, checked)
blender -b --factory-startup -P assets/source/tanks/build_m4_75.py -- --spec assets/source/tanks/specs/gx_m4_75_cm.json --out <glb>
blender -b --factory-startup -P assets/source/tanks/build_gx_uk_casemate.py -- --spec assets/source/tanks/specs/gx_crusader_cm.json --out <glb>
blender -b --factory-startup -P assets/source/tanks/build_gx_uk_casemate.py -- --spec assets/source/tanks/specs/gx_comet_cm.json --out <glb>
# bake (the bake runs the builder named in bake/<id>.json when it has no cached input)
flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank <id> --device CUDA
tools/tank_texture_imports.sh <id>; godot --headless --path . --import
```

## Budgets

| id | Triangles (builder; the bake drops marking decals) | Hull / Turret / Gun | Texture |
|---|---|---|---|
| gx_crusader_cm | 12,848 | 2,344 / 2,324 / 356 | 2048 atlas, 1,330 islands, 167 px/m |
| gx_m4_75_cm | 15,764 | 3,942 / 2,888 / 590 | 2048 atlas, 2,695 islands, 142 px/m |
| gx_comet_cm | 13,262 | 2,110 / 2,124 / 844 | 2048 atlas, 1,303 islands, 143 px/m |

gx_m4_75_cm stays over the ~12k guide: 12.9k of it is the approved m4_75 hull and running gear, copied unchanged; round 2 cut
only what is never seen (the bolt heads' bottom caps inside the plates, all three models).

## Checks run (round 1)

Round 2 reran all of these after the rebuild and re-bake with the same results (51 / 51, 0 texture failures).

- Builder CHECK lines all ok against each spec's own `shape`; two builds byte-identical (sha256) for all three.
- `check_garage.gd` (scratch): `GarageBuilder.build_parts({model: id}, {model: id}, gun)` for each casemate with 17 guns (stuart,
  matilda2, crusader, m24, m4_75, comet, pershing, m4_75 `Gun_m1a1_76` / `Gun_m7_3in` / `Gun_m3_90_m36` / `Gun_m4_105`, stuart
  `Gun_m2hb_twin`, crusader `Gun_qf3in_how`, churchill `Gun_qf95_how`, pz2, pz4g, tiger1): 51 / 51 OK (Hull > Turret > Gun > Muzzle,
  tracks, wheels); `GarageArt.build` with the proposed casemate entries for T1-T3: OK.
- `check_textures.gd` (a scratch copy that accepts a model without `_variants.glb`): 0 failures for all three (external
  `<id>_body.tres`, baked shader, UV2, tracks on `tank_track.tres`).
- `check_weathering.gd`: Hull mean alpha 0.74 / 0.75 / 0.75, Turret 0.93 / 0.95 / 0.93, Gun ~0.95, tracks ~0.35.

## Paint

US olive drab swatches straight in the specs (`olive_drab`, `_dark`, `_worn`; the British specs' `uk:` roles mapped to them), baked
with the m4_75 recipe (olive edge wear, US camo option), British mud-band heights kept for the low hulls. Cast grain on the gun
housing / front plate (`bake/gx_m4_75_cm.json`, `gx_comet_cm.json`); the m4_75 cast hull keeps its grain above 1.05 m.

## Known gaps / limits

- The big 3-inch mantlet (`m4_75` `Gun_m7_3in`) towers over every housing; the 90 mm class overlaps the T1 shield's sides. Plausible
  for a heavy gun on a small casemate, a call for David.
- T1 (fixed in round 2): the gun mount went up 7 cm (roof +6 cm, shield +7 cm); the lowest gun vertex over the driver's hood is now
  1.53 (pershing) / 1.57 (90 mm) against the hood top 1.52 (was 1.46 / 1.50: they cut into it), `tools/hood_clear.py`.
- The `m4_75` gun's own shield lifting eyes float ~1.5 cm over its curved shield top (inherited from `m4_75`, visible when that gun
  is chosen); in the gx_m4_75_cm default gun they are seated (round 2).
- No elevation / traverse: the garage shows a fixed gun.
- The default Gun of each model is the base hull's own gun moved to the mount (the garage always replaces it).

## Critique log

- **Round 1** (critic `critic_round1.md` in the scratch folder): all three "ready for David", no fix-now. Backlog items the brief
  asked to fix in the one fix round:
  1. gx_m4_75_cm: "a block in the air ahead of the housing top" in the side ortho. Close-up: the default (m4_75) gun's shield lifting
     eyes, hanging 1.5 cm over the curved shield top. Seated on the shield (default gun only; the m4_75 gun part keeps it). Triangles
     16,020 -> 15,764 (bolt bottom caps); the rest is the approved M4 hull / running gear, left as is.
  2. gx_comet_cm: the side-plate track links read as pale louvres. Now dark link bodies (`rubber`: non-metallic, the track's value)
     with a grouser bar, a centre guide horn and pin ends in `track_steel`, rail in dark olive.
  3. gx_crusader_cm: gun mount +7 cm, shield +7 cm, roof +6 cm: heavy mantlets clear the driver's hood (numbers in Known gaps).
- **Round 2**: rebuilt, re-baked, checks rerun; pack `round2/critic_pack.md` (before / after of the three spots, T1-T3 row, joins).
  Left for David (critic's taste): the 3-inch mantlet on every housing, T3 "sleeker not bigger", the crusader's rust-red exhausts;
  backlog: T1 / T3 outlines similar at far zoom.

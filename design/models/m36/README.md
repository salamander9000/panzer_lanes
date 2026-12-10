# m36
- Date: 2026-12-03
- Made by: modeller for tier3-tanks (round 1, round 2 backlog fixes)
- What: 90 mm Gun Motor Carriage M36 "Jackson" (USA, tier 3 TD) as a conversion in the Sherman family
  ([ADR 0038](../../decisions/0038-conversion-models-as-family-variants.md)): `Hull_m36`, `Turret_m36`,
  `Gun_m3_90_m36` (+ `Muzzle_m3_90_m36`) in `assets/models/tanks/m4_75_variants.glb`, tank `data/tanks/allies/m36.json`
- Source / licence: own work; references linked only, never committed
- Status: critic round 1 "ready for David" (no fix-now); round 2 backlog fixes done, for the critic-expert; pending David. **The committed `m4_75_variants.glb` is still the baked HEAD file**:
  the round-2 build (unbaked, with the M36 nodes) is `/data/art/work/panzer_lanes/m36/build/final_r2_1.glb`; the family
  re-bake builds it from the spec (Rebuild)

Renders here (model only; the repo is public, so no third-party image is embedded): `game_view_default.png` (game
camera, 4 headings, M36 beside the M10 and the M4A1 75), `game_view_far.png`, `lineup.png` (M36, M10, M4A1 75, pz4g
at the game camera), `closeup_front34.png`, `closeup_rear34.png`, `closeups_turret.png`, `m36_vs_m10.png`,
`compare_photos.png` (the model at three photo angles), `ortho_side_top_front.png`, `poses.png`, `team_plate_preview.png`
(a team-blue 0.6 x 0.55 plate at the proposed spot, default and far zoom, 4 headings). Over the drawing and
beside the photos: critic pack `/data/art/work/panzer_lanes/m36/round2/` (scratch; round 1 in `round1/`).

## Variant

**Late-war M36 (1945) with the double-baffle muzzle brake** on the M10A1 hull (Ford GAA). Afvdatabase / Hunnicutt:
the brake could be fitted to all M36s except the first 600 (they lacked the equilibrator, elevation gear and travel
lock it needed); the data note asks for the brake, and it is the M36's clearest end feature against the M10's plain
M7 at the game camera. Not the post-war M3A1 with bore evacuator. Open top (no folding roof kit, which the second
drawing and most Taiwan / Yugoslav survivors carry), no crew, no .50 cal AA MG (as the M10).

## References

All files in `/data/art/cache/m36/` (outside git, table with URL / author / licence in `sources.md`).

- **Drawing (primary)**: drawingdatabase.com "M36 tank destroyer", `blueprints/m36-tank-destroyer.gif`, 1033x1301
  4-view (side, top, front, rear), open top, plain tube; <https://drawingdatabase.com/m36-tank-destroyer/>; author and
  licence: unknown, check.
- **Drawing (brake)**: same page, `blueprints/m36tank-destroyer.gif`, 1026x1224, M36 with muzzle brake and the
  folding roof kit; used only for the brake (125 px/m by the 5.97 m hull). Author / licence: unknown, check.
- **Photos** (Wikimedia Commons): Chengkungling 20111009, 玄史生, CC BY-SA 3.0,
  <https://commons.wikimedia.org/wiki/File:M36_Tank_Destroyer_Display_in_Chengkungling_20111009.jpg> (front left,
  brake, nose, shield, turret lugs); "Easy Tiger", Alan Wilson, CC BY-SA 2.0,
  <https://commons.wikimedia.org/wiki/File:M36_Jackson_%E2%80%98U.S.A.40191688%E2%80%99_%E2%80%9CEasy_Tiger%E2%80%9D_(51685299730).jpg>
  (bustle, horseshoe trunnion rim, nose); pic1-6, Alf van Beem, CC0,
  <https://commons.wikimedia.org/wiki/File:M36_tank_destroyer_pic6.JPG> (right side: grouser racks); Tanks Park,
  玄史生, CC0, <https://commons.wikimedia.org/wiki/File:M36_Tank_Destroyer_at_Tanks_Park,_Armor_School_20130302.jpg>
  (brake); Beijing, Morio, CC BY-SA 4.0 (rounded nose); wartime Dudelange Jan 1945 and Metz Nov 1944 (US Army Signal
  Corps, PD); more in `sources.md`.
- **Published**: afvdatabase.com "90mm GMC M36" after Hunnicutt (length without gun 597.2 cm, width 305 cm, tread
  211 cm, fire height **85 in = 2.16 m** (the page's "220 cm" is a conversion slip), ring 175 cm, overhang without
  brake 149 cm, +20 / -10).
- The hull is the approved M10's (`design/models/m10/README.md`, M10 drawing and photos).

## Scale check

Sheet 1, one scale along: side view hull 772.5 px = 5.972 m (published) and first-last road wheel 482.5 px = 3.73 m
ground contact -> **129.35 px/m**; turret top 332 px = 2.566 m. Front / rear views agree with the side within 1 % on
heights (129.35). The **top view is stretched across**: its hull width 395.5 px would be 3.06 m at 129.35 against
2.956 / 2.94 m in the front / rear views, and the turret base width agrees between top (284 px) and front view
(2.125 m) only at **133.6 px/m across**; the top view is read with 129.35 along / 133.6 across (tool
`/data/art/work/panzer_lanes/m36/tools/views.py`). Sheet 2 (brake): 746 px hull = 125 px/m.

## Measured dimensions

x right, y forward of the hull centre (midpoint of the 5.95 m hull, = the m4_75 / M10 centre), h above ground;
reading accuracy ~2 cm (1 px = 7.7 mm).

| Item | Value (m) | Data key | Notes |
|---|---|---|---|
| Hull length overall | 5.95 (fender tip +3.00 to rear plate -2.93) | `shape.hull.length_m` | the M10 hull; sheet 1 5.97 |
| Width (no stowage) | 2.96 over the upper hull crease | `shape.hull.width_m` | 3.03 over the new grouser racks (stowage, not hit volume); published 3.05 |
| Hull roof at the ring | 1.79 (sheet 1 1.797) | `shape.hull.height_m` | |
| Front inset | from 1.29, 1.345 at the roof | `front_inset_from_m`, `front_top_inset_m` | the M10's (same glacis) |
| Rear inset | from 1.29, 0.375 at the roof | `rear_inset_from_m`, `rear_top_inset_m` | the M10's |
| Ring centre y / h | 0.0 / 1.80 | `pivot_offset_m`, `ring_height_m` | the M10A1 ring (no ring drawn; turret base -1.04..+0.92 covers R 0.875) |
| Ring lateral offset | 0 | none | |
| Turret body | base: front plate y +0.92 (x +-0.69), widest x +-1.07 at y +0.34, rear wall -1.04; rim h 2.57: front plate +0.615 (leans back 21 deg), x +-0.90 (sides ~11 deg) | spec | top view (base outline), side view (front plate), front view (x +-0.69 plate, base 2.125 wide) |
| Bustle | top h 2.577, underside 2.0 from -1.10 back, rear face -1.93; half width 0.71 at -0.92 to 0.49 at the rear; rounded keel (rear view V to h 2.0) | spec | side, top, rear views |
| Turret box: length / width / height | **3.21** (shield front +1.27 to bustle rear -1.935) / **2.13** / **0.77** | `shape.turret.length_m` / `width_m` / `height_m` | data 3.9 / 2.5 / 0.95 (estimated) |
| Box centre from the pivot | **-0.33** | `shape.turret.box_offset_m` | data -0.35 |
| Gun axis height | **2.17** (side view tube centre 2.17, front view bore 2.18, published 85 in = 2.16) | `shape.muzzle.height_m` | data 2.2 |
| Trunnion y | 0.98 (side view boss centre) | spec `trunnion_y` | |
| Ring -> muzzle | **5.10** with the brake (sheet 2: tip 2.11 ahead of the hull front); plain tube ends 4.48 (sheet 1; published 2.985 + 1.49 = 4.475) | configuration `shape.muzzle.barrel_length_m` | data 4.9 (estimated); the shared gun file `m3_90` gets none |
| Gun shield | rounded "D" about the trunnion: top h 2.41, front +1.26, lower leg 1.88; x +-0.665 incl. the horseshoe rims; trunnion boss r 0.11 | spec | side / top / front views, photos |
| Tube | sleeve r 0.155 to +1.45; tube r 0.112 at +1.50 to 0.081 at +4.36 | spec | sheet 1 pixel scans (dia 0.224 / 0.155) |
| Brake | thread ring +4.36..+4.44 r 0.10, cone +4.44..+4.80 r 0.092-0.122, block +4.80..+5.10 r 0.137, two ports a side | spec | sheet 2 (block 0.30 long, dia 0.26-0.28) |
| Elevation | +20 / -10 all round, no clip (Clearance) | gun file (as data) | |
| Running gear | the base m4_75 VVSS | spec only | as the M10 |
| Nose cover (B363, 2026-12-10) | front y **2.85** at h 0.86 (was 2.64 at h 0.96); top joint (2.425, 1.285) and belly 0.41 unchanged; final-drive drums r 0.32 coaxial with the final drive (y 2.50, h 0.71) to 2.81, x 0.70..0.835 | spec | top view: front edge 2.855 (centre) .. 2.88; Beijing (Morio, CC BY-SA 4.0) and the base M4's HAVOC / M4A1 1944 sheet: the cover reaches about the track front |

## Drawing vs data

Build CHECK lines (WARN until the data proposal is applied):

```
GUN m3_90_m36 barrel_length_m 5.100 muzzle_y 5.100 tip 5.100 trunnion_y 0.980 axis_z 2.170
CHECK m3_90_m36 ring_z blueprint/model 1.800 data 1.800 diff -0.000 ok
CHECK m3_90_m36 gun_axis_z blueprint/model 2.170 data 2.200 diff -0.030 WARN
CHECK m3_90_m36 barrel_length_m blueprint/model 5.100 data 4.900 diff +0.200 WARN
```

**Data proposal** (`data_proposal.m36_shape` in `specs/m4_75_variants.json`; the provisional tank file
`/data/art/work/panzer_lanes/m36/m36_proposal_tank.json` applies it): `data/tanks/allies/m36.json`

```json
"shape": {
  "hull": {"length_m": 5.95, "width_m": 2.96, "height_m": 1.79, "front_inset_from_m": 1.29, "front_top_inset_m": 1.345,
           "rear_inset_from_m": 1.29, "rear_top_inset_m": 0.375},
  "turret": {"length_m": 3.21, "width_m": 2.13, "height_m": 0.77, "pivot_offset_m": 0.0, "box_offset_m": -0.33,
             "ring_height_m": 1.8},
  "muzzle": {"barrel_length_m": 5.10, "height_m": 2.17}
},
"configurations": [{"id": "gun_90", ..., "model": {"hull": "m36", "turret": "m36"},
                    "shape": {"muzzle": {"barrel_length_m": 5.10}}}]
```

Drop `shape.turret` and `shape.muzzle` from `estimated` (measured), fix `historical.dimensions_m.fire_height` to 2.16
(85 in). `data/guns/m3_90.json` unchanged (shared with the Pershing).

**models.json proposal** (`data/view/models.json`, like `m10`):

```json
"m36": {"scene": "res://assets/models/tanks/m4_75.glb", "offset_m": [0.0, 0.0, 0.0],
        "team_plate_position_m": [0.0, 0.79, 1.52], "team_plate_size_m": [0.6, 0.55]}
```

## Method as applied

1. Views mapped to metres (`tools/views.py`, per-axis top scale), pixel-grid crops (`tools/pxgrid.py`,
   `/data/art/work/panzer_lanes/m36/look/`) and pixel scans for every reading (tube, collar, brake, heights).
2. Coordinates in the scratch generator `/data/art/work/panzer_lanes/m36/tools/make_m36_spec.py`, which adds
   `hulls.m36`, `turrets.m36`, `guns.m3_90_m36`, `gun_turret.m3_90_m36` and `data_proposal.m36_shape` to
   `assets/source/tanks/specs/m4_75_variants.json` and leaves every other entry untouched (same JSON layout; checked
   key by key). Part types: turret body = one `loft_rings` (well floor, inner walls, rim, outer walls, bottom; rings
   sampled on 42 rays from (0, -0.1) between the base and rim plan outlines, so the curved sides and the front-plate
   corners follow the top view); bustle = its own y-loft of rounded keel sections whose front cap hides inside the
   body's rear wall; gun shield = `convex` D section with rounded ends, horseshoe rims as `convex` arc segments.
3. Hull: the `Hull_m10` parts copied one by one, with three changes (photos / drawing): the M10A1's **rounded one-piece
   nose cover** (the base M4A1's E4186 profile raised to the M10 glacis foot, as `Hull_m10` did with the sharp nose),
   the **Ford GAA exhaust deflector** at the lower rear (sheet 1 rear view: framed dark opening with vanes) instead of
   the twin diesel pipes, and the **grouser racks** on both upper side plates (sheet 1: ladder frame with six uprights
   and a slatted box; pic6, Chengkungling, Easy Tiger; the M10's appliqué bosses behind the rack are dropped); side
   stars moved ahead of the racks, deck star aft of the bustle.
4. Builder (`build_m4_75.py`, additive, only keys the M36 uses): gun key `gun` (data gun id; the key `m3_90_m36` gives
   node `Gun_m3_90_m36`, extras variant `m3_90`, the `Gun_<gun>_<turret>` lookup of `variant_assembly.gd`), gun key
   `barrel_length_m` (own-ring guns: the measured ring -> muzzle for a shared gun file without one), `data_check`
   (CHECK lines against the tank configuration's composed shape), muzzle empty named `Muzzle_<node suffix>`, turret
   extras `gun` lists data gun ids. Every existing node of `m4_75_variants.glb` is unchanged: per-node hashes
   (positions, normals, UVs, colours, indices, transform, extras) of all 18 old nodes equal a HEAD-builder build
   (`tools/nodecmp.py`); a base build with the new builder is byte-identical to the HEAD builder's (sha256
   96ea3533...); `assets/models/tanks/m4_75.glb` was never written (sha256 9e81b816... = HEAD).
5. Overlay every round (`tools/overlay_m36.py`, silhouettes at 129.35 px/m; `tools/plan_overlay.py` for the turret
   plan, which the hull outline hides in the top silhouette).

**Overlay (rounds 1-2)**: side **p50 0.8 / p95 7.0 cm** (turret + gun p50 0.8 / p95 7.0), top **1.5 / 12.4**, front
**0.8 / 7.0** (turret 1.5 / 8.5 in round 1, 9.5 in round 2 with the MG pedestal over the drawn mount); turret plan rings to the drawn lines: base p50 2.6 / p95 7.9, h 2.30 2.6 / 9.1,
rim 1.1 / 7.3 cm. Off by more than ~5 cm, and why: the brake beyond the drawn plain tube (sheet 1 has none: side and
top max 15-22 cm), the M10 hull's front mudguards and glacis-foot crease (sheet 1 draws the crease at 1.23, the M10
drawing and model 1.29), the turret rim corners in the front view (built x +-0.90 from the top view's rim line; the
front view draws 0.84), parts the drawing has and the model not (.50 MG, antenna) or the reverse (lifting eyes).

## Designed parts

None: every part follows the drawings or the photos. Game abstractions as on the M10: the base VVSS running gear
and track; the open well's interior is a dark stand-in (floor, breech, recoil guard rails, radio, ammo box).

## Variants / kits

No kits (the data has none). The Sherman kits are not offered on the m36 tank (its own file), so no `no_kit_parts`.

## Clearance (gun vs hull, `tools/clearance.py`, ray down from every gun vertex outside r 1.30 of the ring)

| Traverse (0 = ahead) | +20 | 0 | -10 | worst at -10 |
|---|---|---|---|---|
| 0 / 15 / 45-135 | 0.12 m | 0.15 m | 0.12 m | shield lower leg over the roof |
| 30 | 0.12 | 0.14 | **0.061** | over the driver's periscope |
| 90 | 0.135 | 0.22 | 0.137 | |
| 150 / 165 | 0.12 | 0.15 | 0.094 / 0.070 | tube over the rear deck edge / rear plate |
| 180 | 0.12 | 0.15 | **0.081** | tube over the deck edge (y -2.01) |

Depression -10 is clear on every arc (the M10 clips 4-9 cm at 180 / -10: the M36's trunnion is 6 cm higher and
further forward). The bustle (underside h 2.0) clears every hull roof fitting (highest 1.91) over the full traverse.

## Godot check

`godot --headless --path . --import` with the round-2 variants glb in place (put back to HEAD's baked file afterwards),
then (results in `/data/art/work/panzer_lanes/m36/build/checks_r2.txt`):

```
check_variants -- m10                                  1 combinations, 0 failures
check_variants -- m4_75                                12 combinations, 0 failures
check_variants -- m10 --data .../m36_proposal_tank.json
  COMBO gun_90/m3_90 no kits  hull m36  turret m36  tris 14648  muzzle 5.100 (data 5.100)  ok
check_weathering -- m4_75_variants
  Gun_m3_90_m36  alpha mean 0.947;  Hull_m36  0.748;  Turret_m36  0.945   (Hull_m10 0.732, Turret_m10 0.936)
```

`check_variants -- m36` itself needs the `models.json` entry (it loads `m36.glb` without it), so the m36 data was run
through the `m10` scene (`m4_75.glb`) with `--data`. With today's data (no `model` keys) it fails "no Gun_m3_90 in
the variants glb" for the base turret, as expected until the proposal lands. `check_textures` not run (unbaked).

## Triangles

| Node | Triangles (Blender) |
|---|---|
| Node | Round 1 | Round 2 |
|---|---|---|
| `Hull_m36` | 3,484 | **3,028** (Hull_m10 3,040: + racks, grousers, deflector; - the 12 bosses behind the racks); B363 nose: **3,148** |
| `Turret_m36` | 2,332 | **2,176** (Turret_m10 1,116) |
| `Gun_m3_90_m36` | 1,148 | **1,100** (Gun_m7_3in 548: brake, shield, horseshoe rims, boss) |
| M36 loadout with the base tracks and wheels (Godot, `check_variants`) | 15,308 | **14,648** (M10 13,048, M4A1 75 14,332); B363: 14,695 |

Per part counts: `/data/art/work/panzer_lanes/m36/tools/part_tris.py`. Round 2: turret lugs 20 -> 6 (-168), grousers
two bars -> one block per bay (-120), side bosses behind the racks (-336), trunnion bosses unbevelled (-144), lifting
eyes 4-sided (-48); added: horseshoe rims 11 segments (+96), MG pedestal (+~60).

## Paint and readability

- Family paint and weathering (m4_75 spec: olive drab, running-gear factor 0.65, stars light); weathering means as
  the M10 (Godot check above).
- Open top: well walls `olive_drab_dark`, floor `grille`, rim and bustle deck olive drab: an open dark well at the
  game camera (default and far), with the breech in it.
- Gun: family tube value (olive drab x0.92), real radii (r 0.112-0.081, brake 0.137, above the 0.06 minimum): at
  heading 150 the tube reads lighter than its shadow and ~0.75-0.85 of the lit glacis (pixels 81-102 vs 121), the
  brake as a knob at the end; at 60 / 240 / 330 a long line with the knob. Not the M10's dark tube (its critic round 2
  found the dark tube merging with its shadow).
- Castings: the turret body and bustle take the soft `olive_drab_worn` worn edge (`edge_paint`, 35 % broken), not
  the pale twin; small parts unbevelled / no worn edge.
- Reads apart from the M10 at default and far zoom: round well with the long bustle against the pentagon with the
  duckbill, the longer, thicker tube with the brake knob, grouser racks on the sides (`game_view_*.png`,
  `m36_vs_m10.png`, `lineup.png`).
- Stars: hull sides (0.42 m, ahead of the racks) and the engine plate (0.60 m at y -2.25, aft of the bustle; at
  heading 60 it is partly in the bustle's shadow).

## Team plate

Bustle deck, aft of the MG pedestal (y -1.13, flange r 0.075) and between the rear lifting eyes (x +-0.36 at y -1.78):
flat and clear from y -1.245 to -1.795 at x +-0.30. Turret frame (Godot): position **[0.0, 0.79, 1.52]** (y: deck
2.577 + 1.5 cm - ring 1.80; z = -(hull y -1.52)), size **[0.6, 0.55]** (round 1 proposed [0, 0.79, 1.35] / 0.7 x 0.6,
moved aft for the pedestal). Preview (Blender, team-blue plate in the Turret frame, game camera default and far, 4
headings): `team_plate_preview.png`: visible on the deck at every heading, not hidden by the turret walls; the
pedestal stands just ahead of it. It turns with the turret.

## Known gaps

- No .50 cal AA MG (prominent in photos; left off as on the M10: David's question); its pedestal is built (round 2).
  No antenna, no folding roof kit, no crew stowage (bags, nets), no spare track links.
- Hull from the M10 model: its flat driver hatches, boss layout and fenders (M10 critic backlog) carry over; the M36
  drawing's crease at 1.23 vs the M10's 1.29 is not followed (one hull for both).
- Turret side lean 11 deg: the top view's rim line (0.92) vs the front view (0.84) vs published 5 deg; built between.
- Bustle rear face plain apart from the rail (stowage in the photos); the open-well interior is a stand-in (critic
  backlog).
- The rear-deck star turns pale blue in shade at headings 60 / 90 and can read like the team colour (as on the M10;
  check in game after the bake).

## Texture (family re-bake 2026-12-03, TEXTURE_GUIDE / ADR 0039)

- The M36 parts share the m4_75 atlas (`assets/textures/tanks/m4_75/`, material `m4_75_body`). Config
  `assets/source/tanks/bake/m4_75.json` unchanged apart from `Turret_m36` added to the cast-grain nodes (the M36
  turret is a casting; per-node mask, no other part changes). No `edge_angle_deg` fix needed: the 90 mm tube shows
  no dashed chips along its facets (the Tiger's problem).
- `texture_bake.py -- --tank m4_75 --rebuild-input` (builder run into the input cache; base input identical apart from
  the re-encoded palette PNG). 6110 islands (was 4929), **69 px/m** (was 79), Cycles 458 s + composite 106 s on a
  loaded machine (load ~17). 22 markings (Hull_m36: hull-side and engine-deck stars).
- Checks: `check_textures -- m4_75` 0 failures, 7-8 draw calls, 16.0 MB VRAM (21.3 with camo); `check_variants`
  m4_75 12 / 0 failures, m10 1 / 0, m10 with `m36_proposal_tank.json` 1 / 0 (14,575 tris, muzzle 5.10);
  `check_weathering` Hull_m36 0.75, Turret_m36 0.95, Gun_m3_90_m36 0.95 (M10 0.73 / 0.94 / 0.95).
- M4 and M10 before / after (Godot, real GPU, same framing): mean pixel difference 0.02-0.43 / 765, no visible change.
  Shots, scratch: `/data/art/work/panzer_lanes/m36/bake/` (M36 via a scratch project copy with a `models.json` entry).
  Close-up limits: the brake's front face reads grainy; the two brake ports (`grille`) render pale grey, not
  dark; for the critic.

## Rebuild

```bash
python3 /data/art/work/panzer_lanes/m36/tools/make_m36_spec.py      # (scratch) writes the m36 entries
blender -b --factory-startup -P assets/source/tanks/build_m4_75.py -- --spec assets/source/tanks/specs/m4_75.json \
    --variants assets/source/tanks/specs/m4_75_variants.json --out assets/models/tanks/m4_75_variants.glb
godot --headless --path . --import
blender -b --factory-startup -P assets/source/tanks/render_variants.py -- --id m4_75 --out <dir> \
    --combos "M36=m3_90_m36+hull:m36" --views game,front34,rear34,ortho,poses
```

Two builds are byte-identical (round 2: sha256 1747e5d7...; round 1 4ac5aca3...). Then the family re-bake (`texture_bake.py -- --tank m4_75`).
Scratch tools (`/data/art/work/panzer_lanes/m36/tools/`): `build.sh` (generator + build + node compare), `render.sh`
(round renders from a render tree with the HEAD-builder unbaked base), `overlay_m36.py`, `plan_overlay.py`,
`clearance.py`, `lineup.py`, `sheets.py`, `nodecmp.py`.

## Critique log

- **Round 1** (modeller, 2026-12-03): first build. **Critic** (intermediate, `/data/art/work/panzer_lanes/m36/critic_round1.md`):
  identity yes, style mostly-yes, **ready for David, no fix-now**; S4 backlog: turret lean between the drawing's views,
  7-segment trunnion rims faceted, plain bustle rear (MG pintle in the photos), 15.3k tris over the guide, pale-blue deck
  star in shade, stand-in interior, M10 hull carry-overs; taste: brake, .50 cal, dark well.
- **Round 2** (modeller, 2026-12-03, backlog items the orchestrator picked): tris 15,308 -> 14,648 (hidden turret lugs,
  grouser bars, bosses behind the racks, boss bevels); trunnion rims 11 segments; .50 cal pedestal (flange, post,
  cradle; no gun) on the bustle deck at the drawn y -1.13; team plate moved aft to [0, 0.79, 1.52] / 0.6 x 0.55 and
  rendered (`team_plate_preview.png`). Kept (taste / backlog for David): brake, well colour, turret lean. Overlay
  unchanged (front turret p95 9.5 with the pedestal), clearance unchanged (-10 clear on every arc, min 6.1 cm).
  Awaiting the critic-expert.

- **B363 nose round 1** (modeller, task sherman-nose, 2026-12-10; family fix, David A58): the rounded cover was
  ~0.2 m too shallow (front 2.64, 0.12 ahead of the sprocket axis). Now front 2.85 at h 0.86 with final-drive drums
  (profile y at h 0.45 / 0.65 / 0.85 / 1.05 / 1.15: before 2.31 / 2.57 / 2.63 / 2.62 / 2.58, after 2.51 / 2.78 / 2.85 /
  2.80 / 2.73; final-drive end 2.68 -> 2.81); top joint, flange, bolts unchanged, tow shackles moved onto the surface
  (y 2.88 at h 0.58). Top-view nose overlay p50 / p95 4.5 / 21.5 -> 1.0 / 3.4 cm (all 1.0 / 12.5 -> 1.0 / 6.0); side
  unchanged (hidden behind the sprocket). Nothing else on the M36 changed (geometry diff per node: only the nose
  box). Gun clearance over the nose at -10: 0.64 m ahead, 0.47 m at 30 deg; depression table unchanged.
  `check_variants -- m36`: gun_90/m3_90 ok (14,695 tris, muzzle 5.10); the gun_90/m7_3in FAIL (gun posed for turret
  m10) is pre-existing (same on the committed glbs). Family re-bake. Pack:
  `/data/art/work/panzer_lanes/sherman_nose/round1/index.md`; `closeup_front34.png` re-rendered.
  **Critic** (fresh, family, `/data/art/work/panzer_lanes/sherman_nose/critic_r1_family.md`): **ready for David**, no
  fix-now.

## Taste for David

- Brake (built, 1945) or the plain early tube (the first 600, and most WWII photos).
- No .50 cal on the bustle (as the M10) or add one to both.

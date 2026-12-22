# m4_75
- Date: 2026-11-29
- Made by: artist for m4-model
- What: M4A1 (75) Sherman, Pressed Steel Car mid production (Aug 1943), reference-driven model built with the blueprint-plane method: `assets/models/tanks/m4_75.glb`
- Family split (2026-12-01, [ADR 0026 amendment 2026-12-01](../../decisions/0026-roster-families-configurations.md#amendment-2026-12-01-david-own-role-conversions-are-their-own-tanks)): the M10 is now a tank of its own (`data/tanks/allies/m10.json`); its parts stay in `m4_75_variants.glb` and `data/view/models.json` points `m10` at `m4_75.glb`
- Source / licence: own work; references linked only, never committed
- Status: pending David; realism pass: critic-expert round 2 "ready for David", build-fault fixes applied (2026-12-01)

**For David** (side-by-side sheets, local only, not in git): look at
`/data/panzer_lanes/review/2026-11-30_m4_75_model/01_compare_photos.png` first (model next to the museum photos), then
`02_compare_style_pz4g.png` (next to your style reference and the pz4g), `03_blueprint_overlay.png`,
`04_game_view_default.png`, `05_game_view_far.png`, `06_closeup_front34.png`, `07_closeup_rear34.png` in the same folder.
Earlier rounds: `/data/art/work/panzer_lanes/m4_75/round1/` ... `round4/`.

## Realism pass (round 1, 2026-11-30)

David: "a little bit more realistic". Same silhouette, style, palette, node contract and data box; parts follow the
drawing / photos (nothing designed). Spec generator now `/data/art/work/panzer_lanes/model_realism/m4_75/tools/make_spec.py`
(+ `make_variants_spec.py`); round renders and before / after sheets in `/data/art/work/panzer_lanes/model_realism/m4_75/round1/`.

- **B054 fixed**: spare links, travel-lock base and clamp use `rot` -35.8 deg (flat on the 54 deg glacis; they stood
  ~72 deg off it). The links are T48 links now (steel body, rubber block, end connectors) and moved to x -0.55 between
  the left hood and the siren (at x -0.86 they ran through the lifting eye and the headlight guard). `Hull_m4a1`
  follows (built from the same spec).
- **Bevels that were never built** (B053 on this model): spec key `bevel_normals` updates face normals before each
  bevel, so the `obox` / `box` / `lathe` parts get the bevel they name (appliqué, splash guard, doors, hatches,
  ventilator, bogie brackets...). Small fittings that don't read stay unbevelled (`NO_BEVEL` in the generator); faces
  lying on the hull keep sharp edges (`bevel_skip`, as in build_pz4g.py).
- **Quick Fix appliqué**: a real raised step (48 mm plate, outer face 3.3 cm proud), 9 mm bevel with the worn edge,
  a dark fillet weld round it; the turret cheek patch the same way (HAVOC shows the plate edge as a step).
- **Turret base**: the dark ring disc on the hull roof is r 0.96 (was 1.12, the "black halo" from above), the ring
  collar r 0.89 sits inside the casting outline: only a narrow shadow line shows (La Roche pic01: no guard ring).
- **M34A1 gun shield**: 1.0 m wide (was 0.92), side edges rounded in plan (r 0.11) on the drawn side profile; a cast
  collar round the gun at the face (r 0.128) and a sleeve to the tube; coax port with its rim; the telescope opening is
  round (HAVOC), not a slot.
- **Road wheels**: 0.30 m wide (was 0.34), dished disc between a proud hub and the rim lip, dark `rubber` tyres (were
  `rubber_light`), return-roller tyres dark too; bogie arms 7 x 11 cm (were 8 x 12).
- **Engine deck after the photos** (Sherman Minutia early M4A1 / M4 deck photos and PSC page, below): the slatted
  "intake grille" was wrong for this deck: it is the solid **armoured air intake cover** inside the U splash guard
  (centre fitting, two locking handles); the full-width rear grille was wrong too: the doors run back to a fixed rear
  plate (seam line) with **cast air scoops** over the grouser-compartment grilles at the rear corners; one standard
  **hinge** per door at its front edge, locking bolts at the rear corners; lifting **loops** (round bar) instead of
  blocks on the glacis corners (La Roche pic01) and the rear deck; the rear fuel-cap pair went (the scoops sit there).
- **Hull sides**: bolt row on the sand-shield strip (La Roche pic09). Nothing else added: the real M4A1 sides are bare.
- **Antenna pot**: cast pot (flange, tapered body) with an insulator cap; no rod (as before).
- **Weathering** (shared, `paint.weathering`): opted in, moderate (`mud` 0.45, wheels factor 0.5 so the dark tyres keep
  their contrast); alpha arrives in Godot (`check_weathering.gd`). Preview sheets 18 / 19 in the round folder.
- **Variants**: `Hull_m4a2` keeps its approved parts (the generator copies them from the pre-pass base spec) except
  the narrower turret-base shadow disc; `Turret_m4_105` follows the base turret parts (collar, antenna pot); the 105's
  M52 shield keeps its width further forward (B056: blunter from above). Side kit unchanged (standing it off would
  widen the hit box, see open questions in the report).

Not changed: hull / turret shells, glacis, running-gear layout, tracks, gun tube, stars, worn-edge recipe
(the edge-highlight question stays David's), data. Hull width over the appliqué 2.69 m (x +1.349 / -1.355 incl. the
left cable eye; was +1.345): the data box (2.62) was already 4 cm short of the Quick Fix plates.

### Round 2 (critic fix round, 2026-12-01)

Critic round 1 (`/data/art/work/panzer_lanes/model_realism/m4_75/critic_r1/critic_round1.md`): mesh ready; fix the
weathering strength, the pale rims on thin parts, the small-part bevels, the gun-shield side outline and the deck star.
Renders: `/data/art/work/panzer_lanes/model_realism/m4_75/round2/`.

- **Weathering** on the shared `palette.json` defaults (re-read before the build; the pz4g's strength). Mean mask
  M4 / pz4g: hull tops 0.28 / 0.28, turret tops 0.10 / 0.14, lower hull 0.33 / 0.39, tracks 0.64 / 0.64; only M4
  overrides: running gear factor 0.65 (tyre contrast; pz4g 1.0) and the stars light (`paint_min.white` 0.08 and the
  module key `paint.weather_paint_scale` {white: 0.4}: the stars' mask x 0.4).
- **No pale rims on thin parts**: part key `edge_wear: false` (U splash guard, door, nose flange, gun shield, rotor
  ears, cheek patch; M4A2 / T23 / 105 hatch rings, ventilators, frames); small fittings unbevelled again (hatch rings,
  ventilator, gun collar, splash guard, intake cover, hinges, travel-lock base, spare links, bogie spring housing).
- **Gun shield / ears**: plan corner r 0.145 (was 0.11) and the profile drawn in toward the side face (its height
  -25 % at the side), the rotor-shield ears are rounded castings (r 0.05 corners) instead of 7 x 12 x 36 cm boxes:
  the side outline reads as a rounded mantlet blending into the turret front (HAVOC).
- **Engine deck**: the deck photos show **one** engine door (no centre seam) with two hinges and two handle slots
  near its rear corners: built so; the star (0.70 m, was 0.82) sits on the door clear of the hinges and the rear seam.
- Checked: T23 + 76 mm at -12 deg clears the M4A2 glacis links and the M4A1 glacis fittings (round2 sheets 21 / 22);
  rear heading at the game camera (20).

### Build faults after critic-expert round 2 (2026-12-01)

Critic-expert round 2 (`/data/art/work/panzer_lanes/model_realism/m4_75/critic_r2/critic_round2.md`): ready for
David; three cheap build faults fixed without a further critic round: the turret-side stars lift 8 mm (the faceted
shell poked through at 4 mm: two pinholes each); `turret_lifting_eye` is a proud round-bar loop on the rear side
wall (was a half-sunk box reading as a dark dent); the deck-to-rear worn band ends on the face column at |x| 0.97
(band key `x_max`), so it no longer runs down the rounded lower rear corners as a saw-tooth. 14,332 triangles.
Renders `/data/art/work/panzer_lanes/model_realism/m4_75/r3/`.

## Designed parts

None on the base: every part follows the drawing or a photo (References). In the variants, the **T23** (76 mm) and
**M4(105)** turrets on the small-hatch cast M4A1 hull are **game combinations of real parts**: each turret, gun and
mount is real and built from its own references (Variants below), but the M4A1(76)W used a different 47 deg cast hull
and the 105 came on welded hulls; the shop lets any configuration sit on this hull. Nothing on them is invented.

## Look at these first (model only; the repo is public, so no third-party image is embedded)

1. `compare_photos.png`: the model at the three photo angles (HAVOC 3/4 front left, La Roche 3/4 rear right and
   right side; photos linked below; side by side: `final/01_compare_photos.png`).
2. `game_view_default.png`: follow camera pitch 55 deg, fov 40, 103 m (hull 98-113 px at 2560x1440), native-pixel
   crops, 3 headings, the recommended in-game light (see Lighting).
3. `game_view_far.png`: 200 m across at 2560x1440 (155 m), hull 66-75 px.
4. `closeup_front34.png`, `closeup_rear34.png` (approval light).
5. `blueprint_overlay.png`: orthographic side / top / front / rear with the measured and published dimensions (the
   version over the drawing is `final/03_blueprint_overlay.png`).

Style target: [design/concepts/tank_style](../../concepts/tank_style/README.md); sister model: [pz4g](../pz4g/README.md).

## Variant

**Pressed Steel Car M4A1(75), accepted ~Aug 1943**: the most typical M4A1 (PSC built 3,700 of 6,281), chosen by the
historian (Sherman Minutia pages on PSC M4A1, hoods / hatches, differential cover, VVSS, tracks, gun mounts, pistol
port; Hunnicutt via afvdatabase). Modelled:

- One-piece cast hull, small elongated drivers' hoods with periscopes (no vision slots), no cheek appliqué in front
  of the hoods, one-piece rounded differential cover with tow shackles and a bolted flange, bow MG ball (right),
  headlights with guards, siren, travel lock, lifting eyes, tow cable across the nose and a stowed cable on the left
  side, two spare track links on the glacis.
- "Quick Fix" appliqué: 2 plates right, 1 left, plus the patch on the turret's right cheek.
- Heavy-duty VVSS: bracket with a stepped face, volute spring housing and springs, swing arms, track skid, return
  roller on a trailing arm; pressed-spoke twin road wheels; plain-plate 13-tooth sprocket with a dished, bolted hub;
  solid disc idler; rubber block track with centre guides and end connectors. No sand shields (attachment strip only).
- Low-bustle turret, no pistol port, split commander's hatch, no loader's hatch (loader's periscope only), ventilator,
  gunner's periscope with guard, blade sight, antenna pot (antenna left off, see Known gaps); M34A1: wide gun shield
  that elevates with the gun in front of the fixed rotor shield with cheek ears; 75 mm M3 plain tube, muzzle level
  with the nose (0 overhang).
- Rear: bulbous cast rear plate / exhaust deflector, air cleaners on the lower rear corners, lower rear doors, pintle,
  tow eyes, tail lights with guards, sledgehammer; deck with the armoured air intake cover inside the U splash guard,
  hinged engine doors, fixed rear plate with cast air scoops at the corners, fuel caps, lifting loops, shovel, axe,
  mattock and crowbar in clamps (realism pass; the earlier slatted grilles were not this deck).
- Lustreless Olive Drab No. 9 (approximate), white stars on the hull sides, turret sides and the engine doors (air
  recognition; the turret roof is too crowded by the hatch and periscopes). No tactical number.

**Deviations**: the drawing (labelled "Sherman V") shows a three-piece bolted nose; the model follows the historian and
the HAVOC photo (one-piece cover). No museum survivor is an unmodified mid-1943 tank (Bovington "Michael" is early, La
Roche has later fittings, HAVOC is restored); details were taken where the photos agree with the historian's list.

## References

All files in `/data/art/cache/m4_75/` (outside git). Proportions only; never traced mesh-for-mesh or shipped.

**Primary drawing**: `blueprints/tb_m4a1_75_sherman_v_60116.png`, 817x1166 4-view (side from the right, top, front,
rear on one sheet), the-blueprints.com id 60116 "M4A1 75mm Sherman V", sent in by Dr Dan Saranga; author and licence:
unknown, check. <https://www.the-blueprints.com/blueprints/tanks/tanks-m/60116/view/m4a1_75mm_sherman_v/>

- Checked, not used for measuring: drawingdatabase `M4A1_Sherman_1944.gif` (M4A1(76)W, 47 deg hull; confirms the
  hull roof ~1.88-1.92), `m4a2-sherman.gif` (M4A2(76) HVSS), the-blueprints 47623 (M4A1(76)),
  <https://drawingdatabase.com/m4-sherman/>.
- Published data: theshermantank.com M4A1 spec sheet (Hunnicutt values: length 230 in, width 103 in, height over
  hatch 108 in, fire height 88 in, ground contact 147 in, tread 83 in, 20 x 9 in road wheels, 22 in idler, 13-tooth
  sprocket, pitch dia 25.04 in), <https://theshermantank.com/wp-content/uploads/M4A1-Early-spec-sheet-1.pdf>
  (`docs/M4A1-Early-spec-sheet.pdf`).

**Drawing scale (per-axis mismatch)**: the drawing is not isotropic against the published dimensions. Longitudinal
137 px/m (5.84 m overall length and the 3.73 m ground contact between the first and last wheel), vertical 129 px/m
(2.74 m over hatch, 2.235 m fire height, 0.508 m road wheel), transverse 133 px/m (2.62 m width, 0.42 m track). With
one scale either the length (+5 %) or the heights (-6 %) would be off, so each view was resampled per axis to 137 px/m:
`blueprints/views/{side,top,front,rear}.png` + `views.json` (origin, right / up vectors, native scales; tool
`/data/art/work/panzer_lanes/m4_75/tools/views.py`). The top view is also ~4 cm asymmetric about the centreline.

**Photos** (`photos/`, Wikimedia Commons, `photos/sources.json`):

- 3/4 front left: `havoc_wilson.jpg`, M4A1(75) "HAVOC", Alan Wilson, CC BY-SA 2.0, <https://commons.wikimedia.org/wiki/File:M4A1(75)_Sherman_%E2%80%98USA3038210%E2%80%99_%E2%80%9CHAVOC%E2%80%9D.jpg>
- 3/4 rear right, right side, fronts: `laroche_pic08.jpg`, `laroche_pic09.jpg`, `laroche_pic01/04/06.jpg`, M4A1 at La Roche-en-Ardenne, AlfvanBeem, CC0, <https://commons.wikimedia.org/wiki/File:M4A1_Sherman_at_La_Roche-en-Ardenne_pic09.JPG> (pic01 ... pic08 alike)
- Rear: `denver_rear.jpg`, M4A1 "DENVER", Alan Wilson, CC BY-SA 2.0, <https://commons.wikimedia.org/wiki/File:M4A1_Sherman_%E2%80%983028659_D-27%E2%80%99_%E2%80%9CDENVER%E2%80%9D_(49750885656).jpg>
- 3/4 front left: `fortlewis_side.jpg`, Articseahorse, CC BY-SA 4.0, <https://commons.wikimedia.org/wiki/File:M4A1_Sherman_at_Fort_Lewis_Military_Museum_side_view.jpg>
- Left side (early M4A1, wide angle, bogies): `bovington_michael_left.jpg`, Morio, CC BY-SA 4.0, <https://commons.wikimedia.org/wiki/File:M4A1_Sherman_(T74195)_left_2017_Bovington.jpg>
- 3/4 front: `ste_mere_jebulon.jpg`, Jebulon, CC0, <https://commons.wikimedia.org/wiki/File:M4A1_Sherman_Sainte-M%C3%A8re_Eglise.jpg>
- Engine deck (realism pass, `photos/minutia/`, `sources.txt`): Sherman Minutia "Sherman engine decks", early M4A1
  and early M4 deck photos, <http://the.shadock.free.fr/sherman_minutia/engine_deck/engine_decks.html>, and the
  PSC M4A1 page (air intake cover, cast air scoops, door hinges; photos 16 / 19 / 22),
  <http://the.shadock.free.fr/sherman_minutia/manufacturer/m4a1psc/m4a1_psc.html>; author / licence: unknown, check.
- Historian's further list (not downloaded): JBLM 3/4 front, Sherman 30158756 side, MVTF DSC_0895 / 0900 / 0905 /
  0906 / 0917 (CC BY-SA 2.0), IF 42227 (CC0).

## Measured dimensions

x = metres forward of the hull centre (midpoint of the 5.84 m overall length), h = height above ground. Reading
accuracy about ±3 cm.

| Item | Value (m) |
|---|---|
| Overall length | 5.84 (track front +2.92, rear fender lip -2.93) |
| Width over sponsons / over tracks | 2.60-2.62 / 2.53 (track centres x ±1.055 = 2.11 tread, 0.42 wide) |
| Sponson floor | h 1.15 |
| Hull roof (ring) | h 1.92, flat from x -0.80 to +1.40 |
| Glacis | x +1.40 h 1.92 to x +2.37 h 1.22: 54 deg from vertical (data 56) |
| Nose (differential cover) | rounded, to x +2.84 at h 0.80 (B363, 2026-12-10; was 2.56 at h 0.92), final-drive drums r 0.32 to 2.82, belly h 0.41-0.43 |
| Engine deck | 8.5 deg down from x -0.80 (h 1.92) to x -2.63 (h 1.632); rear plate / deflector curves down to x -2.795 h 1.205 |
| Upper hull | near-vertical sponson sides with a ~2.4 cm bulge, 26-34 cm shoulders (front view: sides vertical to ~h 1.85) |
| Turret | ring centre x 0.0 (plan centre; ring not drawn), base h 2.0, crown h 2.645, hatch top 2.74 (published over hatch); width 2.0; rear x -0.97 (covers the 1.75 m inner ring), front x +0.90, gun shield to x +1.12 |
| Gun axis | h 2.205 side / 2.24 front view; published 2.235 used |
| Muzzle | x +2.80 (inside the overall length: 0 overhang) |
| Road wheels | Ø 0.508 (drawn 0.48-0.51), centres x -1.69, -0.93, -0.21, 0.55, 1.28, 2.04 (pairs 0.76, bogies 1.48 apart); h 0.374 as built (drawn 0.30; track thickness) |
| Return rollers | Ø 0.24, trailing 0.46 behind each bogie centre, h 0.885 |
| Sprocket | centre x 2.52 h 0.70, 13 teeth, tips Ø 0.76 (pitch Ø 0.636) |
| Idler | centre x -2.45 h 0.75, Ø 0.56 |
| Track | 0.42 wide, 6 in pitch (79 links), top run h ~1.10-1.14 (drawn 1.12) |

## Modelling method (David's blueprint-plane method, as applied)

1. The 4-view sheet was cut into side / top / front / rear views resampled to one scale (above) with origin = hull
   centre on the ground and the view's right / up vectors.
2. Every part was placed on metric grid crops of the views (top, then side, then front / rear) and photos for what the
   drawing doesn't show; the values live in `/data/art/work/panzer_lanes/m4_75/tools/make_spec.py` (scratch), which
   writes the explicit coordinates into `assets/source/tanks/specs/m4_75.json`: cast hull sections lofted along Y,
   turret as the convex hull of plan outlines at 10 heights, hood blisters as point rings on the glacis, boxes on
   sloped plates, lathes.
3. `assets/source/tanks/build_m4_75.py` builds the glb headless and deterministically, reusing `build_pz4g.py` (part
   types, track loop, CHECK lines) and `build_tank.py` (palette, edge wear, grime, materials, export).
4. Overlay check every round: orthographic renders at the view scale over the drawing, distance from every silhouette
   edge pixel to the nearest drawn line. Final: side p50 1.5 / p95 8.8 cm, top 5.8 / 11.7, front 1.5 / 12.4, rear 1.5 /
   12.4. The p95 / max come from parts the drawing doesn't show the same way (sprocket plate and hub, end connectors,
   tow cables, travel lock, siren, tools); the top p50 is the left-side cable plus the drawing's own asymmetry.

## Blueprint vs data

The data file carries the measured values (shape keys updated, items dropped from `estimated`, drawing and spec sheet
in `refs`); the build checks them every time (unchanged by the realism pass):

```
CHECK ring_y         blueprint/model 0.000 data 0.000 diff +0.000 ok
CHECK ring_z         blueprint/model 1.920 data 1.920 diff +0.000 ok
CHECK gun_axis_z     blueprint/model 2.220 data 2.235 diff -0.015 ok
CHECK muzzle_y       blueprint/model 2.800 data 2.800 diff +0.000 ok
CHECK hull_roof_z    blueprint/model 1.920 data 1.920 diff +0.000 ok
CHECK turret_height  blueprint/model 0.725 data 0.725 diff +0.000 ok
```

Data shape now: hull 5.84 x 2.62 x 1.92; turret 2.05 x 2.0 x 0.725 above the ring, pivot 0.0, box offset +0.13, ring
height 1.92; barrel (ring to muzzle) 2.80, muzzle height 2.235. Armour unchanged.

## Godot check

`godot --headless --path . --import`, then `/data/art/work/panzer_lanes/m4_75/tools/check_glb.gd` (outside the repo):

```
m4_75 [Node3D] (0.0, 0.0, 0.0)
  Hull [MeshInstance3D] (0.0, 0.0, 0.0)
    TrackL [MeshInstance3D] (0.0, 0.0, 0.0)
    TrackR [MeshInstance3D] (0.0, 0.0, 0.0)
    Turret [MeshInstance3D] (0.0, 1.92, 0.0)
      Gun [MeshInstance3D] (0.0, 0.315, -0.75)
        Muzzle [Node3D] (0.0, 0.0, -2.05)
    WheelsL [MeshInstance3D] (0.0, 0.0, 0.0)
    WheelsR [MeshInstance3D] (0.0, 0.0, 0.0)
CONTRACT Hull>Turret>Gun>Muzzle: Hull>Turret>true>true
Muzzle global (0.0, 2.235, -2.8)
TrackL under Hull mat res://assets/textures/tanks/tank_track.tres
TrackR under Hull mat res://assets/textures/tanks/tank_track.tres
WheelsL under Hull mat res://assets/textures/tanks/tank_palette.tres
WheelsR under Hull mat res://assets/textures/tanks/tank_palette.tres
```

## Triangles

| Node | Round 1 | Round 2 | Round 3 | Round 4 | Round 5 | Realism 1 | Realism 2 | Final |
|---|---|---|---|---|---|---|---|---|
| Hull | 2,698 | 2,902 | 2,984 | 3,564 | 3,730 | 4,542 | 4,008 | 4,008 (B363 nose: 4,128) |
| Turret | 1,156 | 1,202 | 1,150 | 1,214 | 1,222 | 1,466 | 1,358 | 1,390 |
| Gun | 444 | 444 | 444 | 444 | 512 | 650 | 590 | 590 |
| TrackL / TrackR | 1,396 each | 1,616 each | 1,568 each | 1,568 each | 1,520 each | 1,520 each | 1,520 each | 1,520 each |
| WheelsL / WheelsR | 2,688 each | 2,836 each | 2,816 each | 2,908 each | 2,676 each | 2,748 each | 2,652 each | 2,652 each |
| **Total** | **12,466** | **13,452** | **13,346** | **14,174** | **13,856** | **15,194** | **14,300** | **14,332** (B363: 14,452; Godot 14,339) |

Final: turret lifting loops (+32); loadouts 14,332 (base) to 16,832 (T23, M4A2, both kits). Realism 2: small-fitting
bevels off again, fewer strip bolts / loop and scoop segments. Realism 1: +1.3k, about two thirds from bevels the spec always named but the build skipped (B053), the rest from the
deck parts, links, loops, bolts and the rounder gun shield; the hidden collar cap, scoop bevels and small-fitting
bevels were cut to stay near 15k.

## Paint and readability

- `olive_drab` (80, 76, 49) in `palette.json` (index 3; OD No. 9 approximated, lifted a little for the ground
  contrast). New cells, none used by pz4g: `wood_dark` (tool handles), `olive_drab_worn` (122, 115, 80: worn edges on
  the castings), `olive_drab_dark` (hatch lids, periscope housings, hinges), `rubber_light` (tyres until the realism pass; now `rubber`).
- **Edge highlights**: narrow bevels on the plates and fittings (hoods' periscopes, gun / rotor shield, ears, hatches,
  fenders, appliqué, rear plate, nose flange, bogies, deck parts) take the shared pale edge-wear twin; the rounded
  castings get `olive_drab_worn` along the shoulder crests, the deck-to-rear edge and the turret's lower rim
  (`worn_bands`), plus the sprocket hub rim and road-wheel / idler rims. 15 % of the bevel faces (25-35 % of the band
  faces) are left unworn, picked by a fixed hash of the face position (`paint.edge_break`), so the lines are broken
  like the pz4g's camo-broken edges rather than pinstripes.
- **Value contrast** (vertex colour): dark collar at the turret base (x0.38 up to the casting's rim), a worn rim line
  just above it, turret walls x0.88 against a full-value roof, hull sides x0.86 against the tops, hull roof x0.9 below
  the turret roof, running gear x0.84, gun x0.92; dark ring disc r 1.12 on the hull roof (r 0.96 since the realism pass).
- Stars are real geometry (10-triangle fans, split once on the curved castings and projected onto them): 0.35 m on the
  hull sides, 0.40 m on the turret sides, 0.82 m flat on the engine doors.

## Lighting

Same as the pz4g ([pz4g Lighting](../pz4g/README.md#lighting)): approval renders with `render_views.py` `APPROVAL`
(Cycles, AgX, key sun 3.6 W/m2 turned 22 deg away from the visible tank end, sky fill 0.42); game views with the
recommended in-game light `INGAME` (DirectionalLight3D (-48, -75, 0), energy 1.6, shadows, sky ambient 0.6, AgX,
SSAO). That light is in the game: `data/view/world.json` `light`, applied by `game/view/world_light.gd` (see
[art_style "In game"](../../specs/art_style.md#in-game-2026-11-30)).

## Known gaps

- No antenna rod (the 0.5 m stub of round 4 was dropped in round 5; the cast pot stays, reshaped in the realism pass). The thin rod next to the gun at
  heading 2 in the game views is the gun's own shadow.
- Track: rubber blocks with centre guides and outer end connectors (outer face and top only); no chevron shape;
  static geometry while the texture scrolls (like pz4g). Only the outer sprocket plate is modelled.
- Not modelled: brush guard, .50 cal, idler adjuster, tactical / bumper numbers, sand shields.
- Upper hull sides lean in only ~0-3 deg (the front view draws them vertical); the cast look comes from the shoulders,
  the bulge and the rounded rear.
- Hood blisters are convex hulls of 4 point rings: smooth but slightly faceted in close-ups.
- The recommended in-game light is a Blender approximation; Olive drab on the greybox green ground stays a
  low-contrast pairing by nature (shape, shadow, the dark ring band and the white stars carry it).

Leftovers from the round 5 critic (design/BUGS.md B046, B049; builder determinism B047, data B048), after the
realism pass:

- (major, open) Edge highlights on the hull crests read as cream dashes: not touched (David's question below); the
  pale rims the pass had added on thin parts are off again (round 2).
- (major, partly) Hull sides and deck sparse: appliqué step, deck cover / hinges / scoops / loops, strip bolts done;
  no extra stowage was added because the photos of this variant show bare sides and no deck stowage beyond the
  pioneer tools (adding more would be invented).
- (done) Black halo round the turret base; (done) M34A1 shield wider and rounder with a collar (round telescope
  port per HAVOC instead of a slot); (done) road wheels thinner / darker / dished, slimmer arms (still wide drums seen
  from above: the real VVSS wheel is 9 in wide).
- Game camera: low ground contrast far out (no camo; only the stars carry it); the gun is a thin stick from above at
  heading 1.
- In the game: `data/view/models.json` lists `m4_75` (base glb + `m4_75_variants.glb` assembled per loadout by the view).

## Rebuild

```bash
blender -b --factory-startup -P assets/source/tanks/build_m4_75.py -- --spec assets/source/tanks/specs/m4_75.json \
    --out assets/models/tanks/m4_75.glb [--blend /data/art/work/panzer_lanes/m4_75/x.blend] [--strict]
godot --headless --path . --import
```

Two builds give byte-identical glbs (bmesh returns duplicates / bevels / convex hulls in an address-dependent order;
`build_m4_75.py` sorts bevel edges, rebuilds convex hulls canonically and sorts verts / faces before export). The
build rewrites the shared `assets/textures/tanks/palette.png` / `track.png` from `palette.json`.

**Swapping the gun (variants such as the 76 mm M1 or the 105 mm howitzer, later)**: everything that elevates with the
gun is one self-contained block, `gun` in the spec, built by `build_gun()` into the `Gun` node: `profile` (tube lathe
`[[y, r]]` along +Y in world coordinates, tip = ring y + data `shape.muzzle.barrel_length_m`), `segs`, and `parts`
(gun shield / mantlet, sleeve, coax and sight ports, muzzle brake...; ordinary part types). The trunnion is the spec's
`trunnion_y` at the data gun-axis height. A variant spec either copies `m4_75.json` and replaces `gun`, or sets
`"gun_ref": "assets/source/tanks/specs/guns/<name>.json"` (a file holding just the gun block), which `load_gun()`
uses instead of `gun`. Its data file (`data`) supplies the barrel length and axis height, so the CHECK lines and the
`Muzzle` empty follow. Fixed turret parts (rotor shield and its ears, the turret shell) stay in `turret`; a different
mantlet that doesn't elevate belongs there. Armour kits would be extra parts in `hull` / `turret`.

Since the realism pass the spec generators, render / sheet scripts and per-part triangle counter (`part_tris.py`)
are in `/data/art/work/panzer_lanes/model_realism/m4_75/tools/` (work dir, not in git). Earlier review renders and sheets: `/data/art/work/panzer_lanes/m4_75/tools/` (`make_spec.py`, `views.py`, `grid.py`,
`render_ortho.py`, `overlay.py`, `renders.py`, `sheets.py`, `repo_images.py`, `check_glb.gd`); work dir, not in git.

## Variants (upgrade guns and kits, ADR 0025)

- Date: 2026-11-30, artist for model-variants (round 1, fresh critic, fix round 2)
- What: `assets/models/tanks/m4_75_variants.glb` next to the unchanged base `m4_75.glb`
  ([ADR 0025](../../decisions/0025-model-variants-parts-glb.md), [ADR 0024](../../decisions/0024-upgrades-change-the-model.md));
  spec `assets/source/tanks/specs/m4_75_variants.json` (written by the scratch generator
  `/data/art/work/panzer_lanes/model_variants/m4/tools/make_variants_spec.py`)
- Status: pending David; realism pass: critic-expert round 2 "ready for David", build-fault fixes applied (2026-12-01)
- For David: `/data/panzer_lanes/review/2026-11-30_model_variants/02_m4_variants.png` (game camera + close-ups), then
  `03_m4a2_vs_photo.png` (M4A2 hull vs photos and the drawing overlay) and `04_t23_vs_photo.png`; model-only copies
  here: `variants_game_view.png`, `variants_closeup.png`

```bash
blender -b --factory-startup -P assets/source/tanks/build_m4_75.py -- --spec assets/source/tanks/specs/m4_75.json \
    --variants assets/source/tanks/specs/m4_75_variants.json --out assets/models/tanks/m4_75_variants.glb
godot --headless --path . --import
godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- m4_75 \
    --proposal res://assets/source/tanks/specs/m4_75_variants.json     # 12 loadouts, exit 1 on a failure
blender -b --factory-startup -P assets/source/tanks/render_variants.py -- --id m4_75 --out <dir> \
    --combos "T23=m1a1_76;all-on=m1a1_76+hull:m4a2+track_links+side_plates" --views game,front34
```

`m4_75.glb` is not rebuilt. `build_m4_75.py` was refactored into build steps (base output still byte-identical to the
committed glb); the variants build runs the same base steps in-process, so `Hull_m4a1`, `Turret_m34a1`, `Gun_m3_75`
and `Muzzle_m3_75` equal `Hull`, `Turret`, `Gun`, `Muzzle` of `m4_75.glb` (positions, normals, UVs, colours,
indices, transforms compared per node). Two variants builds are byte-identical.

**Nodes** (all top level; glTF extras on each):

| Node | Extras | What |
|---|---|---|
| `Hull_m4a1` | slot hull, variant m4a1, attach Hull, base | the approved cast M4A1 hull (copy of `Hull`) |
| `Hull_m4a2` | slot hull, variant m4a2, attach Hull, kit m4_front_applique | **Fisher M4A2(75) large-hatch welded hull** (winter 1943/44): one-piece 47.7 deg glacis from (+1.60, h 1.92) to (+2.37, h 1.22), flat vertical sides 2.62 wide with a weld lip at the roof edge and the glacis edge proud of the sides, flat roof, deck 8.5 deg as the M4A1; cast sharp-nose differential cover with a crease rib, bolted flange; two large drivers' hatches in the roof with periscopes, roof ventilator, bullet-splash strip; MG ball in a cast boss, headlights in welded brush guards, siren, travel lock, lifting eyes, tow cable; factory 1 in sponson plates (2 right, 1 left, as the M4A1's Quick Fix); deck: one armoured intake grille behind the turret (half the deck width), engine doors with the star, rear grille, armoured filler caps; rear plate 10 deg down below the sponson line with a bolt row, grouser-hole covers, curved sheet deflector, twin exhausts, tail lights, pintle, sledgehammer. Running gear, tracks, ring (h 1.92, y 0) shared, so no `ring_pos` |
| `Turret_m34a1` | slot turret, variant m34a1, attach Hull, base | copy of `Turret` |
| `Turret_t23` | slot turret, variant t23, attach Hull, gun m1a1_76 | **T23** (76 mm): cast shell 2.06 wide, roof h 2.70, rear -1.25 with the rounded undercut, flat-ish front for the M62 mantlet; all-round vision cupola (top 2.95) right rear with 6 blocks, loader's split hatch (D82081, mid 1944), rear ventilator, periscopes, blade sight, lifting eyes, bustle rail; stars on the sides. No rotor shield |
| `Turret_m4_105` | slot turret, variant m4_105, attach Hull, gun m4_105 | **M4(105)**: the 75 casting with the high bustle (rear raised, ~8 cm longer), oval loader's hatch, second ventilator on the rear roof, narrower M52 rotor shield without ears, no cheek appliqué; split commander's hatch (vision cupola came later) |
| `Gun_m3_75` + `Muzzle_m3_75` | slot gun, variant m3_75, attach Turret, turret m34a1, base | copy of `Gun` (muzzle 2.80) |
| `Gun_m1a1_76` + `Muzzle_m1a1_76` | ... turret t23 | 76 mm M1A1, **mid 1944**: plain tapered tube with the M1A1C thread protector (no brake: brakes reached the lines in the fall of 1944); M62 one-piece mantlet: wide flat rounded rectangle 1.30 x 0.58 m, 0.25 proud of the casting front, elevates with the gun (as the base gun shield does); collar, coax and sight ports, canvas-cover studs. Trunnion y 0.80; muzzle 4.20 |
| `Gun_m4_105` + `Muzzle_m4_105` | ... turret m4_105 | 105 mm howitzer M4: short fat plain tube (r 0.124-0.135, 1.4x round 1; ~2x the 75's), thick recoil collar (r 0.155), dark wide bore recessed in the muzzle face, no brake; round bulbous M52 shield (lofted superellipse 1.0 x 0.6 m, 0.30 proud) with four big screws, lifting hooks, sight and coax ports; muzzle 2.85 |
| `Kit_side_plates` | slot kit, variant side_plates, attach Hull, for m4a1 | side kit on the cast hull: four irregular field-welded salvaged plates per side (Third Army early 1945), different layouts left and right: 0.72-1.0 x 0.46-0.58 m, 6-14 cm gaps and one stepped overlap per side, each turned 2-5 deg in its plane and leaning 2-4 deg out at the top, 6.5 cm thick plus 0-3.5 cm steps; dark olive drab (other-tank paint) with one bare-steel plate per side; dark weld bead round every plate (a backing plate 2.5 cm larger); no worn edge band. Covers the Quick Fix plates, the left tow cable and the base hull stars; one star repainted per side |
| `Kit_side_plates_m4a2` | ... variant side_plates, for m4a2 | the same layout on the welded hull, taller plates (up to 0.58 m); they swallow the factory sponson plates, so only one kind of rectangle shows |
| `Kit_track_links_m4a2` | slot kit, variant track_links, attach Hull, for m4a2 | spare T48 links welded in strips on the 47 deg glacis (4 + 6 + 4 links, pins, grousers, retaining bars), clear of the MG ball, headlights and travel lock (Ede M4(105) photo) |

**Side kit choice**: irregular field-welded salvaged plates over the sponsons (Third Army practice from Dec 1944 /
early 1945, Zaloga via the historian) rather than track links on the sides. The darker / bare-steel plates with dark
weld seams make a broken dark band along each side from the game camera, and they look improvised next to the
factory plates of the base (which stays "early, less armour"). Spare links stay the front-kit add-on.

**Data the model needs** (not changed here; `data_proposal` in the variants spec, applied in memory by
`check_variants.gd --proposal`):

- `data/guns/m3_75.json` `barrel_length_m` 2.95 -> **2.80** (the approved model and `m4_75.json` shape.muzzle say 2.80;
  with 2.95 the sim muzzle sits 15 cm ahead of the model; the 76 mm's 4.20 still matches the drawing: 4.46 with the
  brake, ~4.2 without).
- `data/kits/m4_front_applique.json`: `model.hull` **"m4a2"** and `model_parts` **["track_links"]** (drop `sandbags`:
  David's front kit is the M4A2 hull; no sandbag mesh is built).
- Turret selection by gun (ADR 0024 `model.turret`): m3_75 -> m34a1, m1a1_76 -> t23, m4_105 -> m4_105 (today in the
  `Gun_` extras `turret`).

**Hit box per variant** (data terms, measured on the meshes; Hull frame, ring centre y 0):

| Variant | Value |
|---|---|
| M4A2 hull | `shape.hull` length **5.86** (track front +2.92 to deflector / fender -2.94; published 5.93 counts the M4A2 nose and rear plate on its own drawing), width **2.62** (2.67 over the factory plates), height **1.92** (roof; ring unchanged) |
| Side kit | width over the plates **2.82** on both hulls (x up to ±1.41); length and height unchanged |
| T23 + 76 mm | `shape.turret` length **2.47** (mantlet front +1.22 to rear -1.25; 2.52 over the bustle rail), width **2.06**, height **0.78** (roof h 2.70; cupola top 2.95 excluded like the base hatches), `box_offset_m` **-0.01**, `pivot_offset_m` 0.0, `ring_height_m` 1.92; `shape.muzzle` height **2.235** (drawing 2.25, within 2 cm), barrel 4.20 |
| 105 mm | `shape.turret` length **2.21** (M52 shield front +1.16 to bustle -1.045), width **2.0**, height **0.725**, `box_offset_m` **+0.06**, pivot 0.0, ring 1.92; `shape.muzzle` height 2.235, barrel **2.85** (kept: afvdatabase gives 0 in overhang for both the 75 and the 105 and the photos can't separate 2.80 from 2.85, so the data value stands) |
| 75 mm (base) | unchanged: 2.05 x 2.0 x 0.725, box +0.13; muzzle 2.235, barrel 2.80 |

**Triangles** (Godot count per loadout, `check_variants.gd`; parts: Hull_m4a2 4,288 vs 3,730, T23 1,892, 105 turret
1,744 vs 1,222, 76 mm gun 756, 105 mm gun 688 vs 512, side plates 468, glacis links 1,084):

| Gun (turret) | M4A1, no kits | M4A1 + side kit | M4A2 (front kit) | M4A2 + side kit |
|---|---|---|---|---|
| 75 mm (M34A1, base) | 13,856 | 14,324 | 15,498 | 15,966 |
| 76 mm (T23) | 14,770 | 15,238 | 16,412 | 16,880 |
| 105 mm (M4(105)) | 14,554 | 15,022 | 16,196 | 16,664 |

**Method**: blueprint planes on the M4A3(76)W 4-view (`/data/art/cache/model_variants/m4a2/M4A3_Sherman_1945.gif`,
drawingdatabase, isotropic 185.8 px/m, author and licence unknown, check; same 47 deg hull and T23 turret, HVSS and
sandshields drawn), aligned on the sprocket / idler and hull roof (m4 y = drawing y - 0.30, z - 0.06); measured on
metric grid crops and pixel scans (glacis, roof, deck, turret levels, gun axis, mantlet, cupola); the M4A2(76)W
drawing `m4a2-sherman.gif` (not isotropic) for the M4A2 rear plate, deflector and exhausts; photos for what drawings
don't show. Orthographic silhouettes (`render_variants.py --views silhouette --px_per_m 185.8`) over the drawing:
`/data/art/work/panzer_lanes/model_variants/m4/renders/ov2/overlay_a2t23.png` (also on sheet 03): glacis, roof, deck,
turret profile and plan within a few cm; differences are the drawing's HVSS / sandshields / M4A3 rear and the muzzle
brake (drawn) vs the mid-1944 plain tube.

**References** (local only, `/data/art/cache/model_variants/*/sources.txt`; proportions only, never traced):

- M4A2: `m4a2/kyiv_m4a2_75_47deg.jpg` (Pavlo1, CC BY-SA 4.0, <https://commons.wikimedia.org/wiki/File:M4A2_Sherman,_Kyiv.JPG>),
  `m4a2/kubinka_m4a2_galin_pd.jpg` (PD, <https://commons.wikimedia.org/wiki/File:M4A2_Sherman_in_the_Kubinka.jpg>),
  `m4a2/spb_m4a2_76_vvss.jpg` (Terminator216, CC BY-SA 4.0, <https://commons.wikimedia.org/wiki/File:M4A2(76).jpg>),
  `m4a2/grabow_1945_m4a2_76_pd.jpg` (US Army Signal Corps, PD, <https://commons.wikimedia.org/wiki/File:M4A2_Lend-Lease_Tank_at_Grabow_Germany_May_1945.jpg>);
  drawings `M4A3_Sherman_1945.gif`, `m4a2-sherman.gif` (<https://drawingdatabase.com/m4-sherman/>, unknown, check).
  No free photo of a museum M4A2(75) large-hatch tank exists; the 76 mm survivors share the hull.
- T23: `t23/saumur_m4a1_76w_ballymena_wilson.jpg` (Alan Wilson, CC BY-SA 2.0), `t23/saumur_m4a1_76w_hvss_vanbeem.jpg`
  (AlfvanBeem, CC0), `t23/bastogne_m4a3_76w_hvss.jpg` (CC BY 4.0; author in sources.txt); the drawing above.
- M4(105): `m4_105/bastogne_m4_105_vvss.jpg` (Ad Meskens, CC BY-SA 4.0,
  <https://commons.wikimedia.org/wiki/File:Bastogne_War_Museum_M4(105)_VVSS_Sherman_105mm_tank.jpg>),
  `m4_105/latrun_m4_105.jpg` (Bukvoed, CC BY 2.5, <https://commons.wikimedia.org/wiki/File:M4-Sherman-105mm-latrun-3.jpg>).
- Kits: `sherman_kits/ede_m4_105_spare_tracks_glacis.jpg` (Joost J. Bakker, CC BY 2.0); text sources in the historian's
  notes (`/data/art/work/panzer_lanes/model_variants/refs_notes.md`).

**Deviations / shortcuts**: the T23 and the 105 turret also sit on the cast M4A1 hull (M4A1(76)W used a different,
47 deg cast hull; the 105 came on welded hulls): a game shortcut the shop allows. The M4A2's factory plates follow
the M4A1's 2 right / 1 left layout (the historian estimated 2 per side, +-0.15 m). The M4A2's large-hatch hood
casting at the glacis top is a straight splash strip.

**Base glacis fittings (found while checking; fixed by the realism pass, B054)**: in `m4_75.json` the spare links, the travel-lock
base and the travel-lock clamp used `rot` [+35.8, 0, 0] on a glacis that falls forward, so their thin axis is ~72 deg
off the glacis normal: the two spare links stand off the 54 deg plate like fins and the clamp / base blocks sit
twisted (section renders: `/data/art/work/panzer_lanes/model_variants/m4/base_glacis_side.png`). The sign should be
negative (the M4A2 parts use -GL_DEG). `Hull_m4a1` is a base copy and carries the same tilt.

**Critique log (variants)**

- Round 1 (fresh critic): T23 yes, 105 partly (barely distinct at the game camera), M4A2 hull yes (meets David's
  request), side kit partly (no at the game camera), all-on mostly.
- Round 2 (artist, fix round): 105 tube 1.4x thicker with a dark recessed bore and a thick recoil collar, round M52
  shield 0.30 proud; side kit rebuilt as irregular field-welded plates (sizes, gaps, steps, tilts, dark olive drab /
  bare steel, dark weld beads, no pale edge band) that also cover the M4A2 factory plates; T23 M62 mantlet 1.30 x 0.58,
  0.25 proud; M4A2 sharp nose angular in plan (front face 0.88 wide, chamfered corners). 105 barrel kept at 2.85.
- Round 2 (fresh critic): T23 yes, 105 yes close up / partly at the game camera, M4A2 hull mostly yes (the boxy
  one-piece glacis David asked for; rear not rendered), side kit partly (still reads flush from above), all-on yes.
  Remaining (not fixed, one fix round per task): side kit thickness / outline at the game camera, the 105 outline from
  above, M4A2 rear render, T23 roof tone, traverse / elevation extremes (76 mm over the glacis links) not rendered:
  [BUGS](../../BUGS.md) B056.

## Texture bake (2026-12-01)

Baked albedo / normal / ORM on one 2048² atlas for the family (`assets/textures/tanks/m4_75/`, material `m4_75_body`;
[ADR 0039](../../decisions/0039-baked-tank-textures.md), recipe in
[art_style](../../specs/art_style.md#texture-bake-2026-12-01)). Plain olive drab (option: black patches, `m4_75_albedo_camo.png`); the M4A2 / T23 / 105 parts and the M10 conversion share the atlas. The builder's pale edge-wear strips (B046) are painted as base paint; welded hulls (M4A2, M10) get a thin olive worn edge (`bake/m4_75.json`). Critic-expert: 3 rounds (reports in
`/data/art/work/panzer_lanes/tank_texture/critic_round*.md`). Evidence for David:
`/data/panzer_lanes/review/tank_texture_look_2026-12-01/` (A24). Rebake: `blender -b --factory-startup -P
assets/source/tanks/texture_bake.py -- --tank m4_75` after any builder run.

## Nose depth (B363, 2026-12-10)

David A58: the cast differential cover of the whole Sherman family was ~0.25-0.3 m too shallow (critic-expert R2 on
the Priest; the front 4 cm ahead of the sprocket axis, the tracks leading it by ~0.4 m). Fixed on the base hull
(`Hull` = `Hull_m4a1`), `Hull_m4a2`, `Hull_m10`, `Hull_m36` (their READMEs) and m7_priest; nothing else changed:
per-node geometry diff against the committed specs' build (`/data/art/work/panzer_lanes/sherman_nose/tools/geodiff.py`):
Turret, Gun, Tracks, Wheels, every Turret_ / Gun_ / Kit_ node identical, the hulls differ only inside y 1.95..2.88,
h 0.39..1.26 (the nose). The family atlas was re-baked (6,154 islands, 68 px/m; was 6,110 / 69).

**References for the nose** (proportions only, kept out of git): the-blueprints 60116 top view (this model's sheet,
three-piece nose: centre front 2.69, final-drive ends 2.79; crude); drawingdatabase `M4A1_Sherman_1944.gif` side + top
views aligned (<https://drawingdatabase.com/m4-sherman/>, author and licence unknown, check): the cover's plan front
0.32 m ahead of the sprocket axis and 0.06 m behind the track front, straight across; HAVOC photo (Alan Wilson,
CC BY-SA 2.0, above): the rounded cover reaches about the track front, the final-drive ends are drums round the
final drive. The M10 / M36 / M7 drawings agree on 0.31-0.34 m ahead of the sprocket axis. The model follows the M4A1
1944 sheet and the photo (and the family relation); the 60116 sheet's three-piece centre (15 cm further back) is
another casting.

| Hull (cover) | | before | after |
|---|---|---|---|
| m4_75 / `Hull_m4a1` (E4186 rounded) | front y at h 0.45 / 0.65 / 0.85 / 1.05 / 1.15 | 2.28 / 2.50 / 2.56 / 2.53 / 2.47 | 2.52 / 2.79 / 2.83 / 2.75 / 2.62 |
| | final-drive end (x 0.80) | 2.68 (drive stub r 0.19) | 2.81 (drum r 0.32, x 0.70..0.835) |
| | lead over the sprocket axis (y 2.52) / behind the track front (2.92 data, 2.966 grouser tips) | +0.04 / 0.37-0.41 | +0.31 / 0.09-0.13 |
| `Hull_m4a2` (E8543 sharp) | crease front (h 0.85) / at x 0.6 / final-drive end | 2.62 / 2.53 / 2.68 | 2.70 / 2.78 / 2.82 |

`Hull_m4a2` (asked: is it the same fault?): yes. Its sharp cover sat 9 cm behind the M10's identical casting on the
same lower hull (crease 2.63 vs the M10 drawing's 2.71) and had no final-drive ends forward of the crease (the M10
drawing's top view: 2.85 outboard of the 2.72 crease face). Fixed: crease +0.08 (weighted to 0 at the top joint and
the belly, rib moved with it), drums r 0.33 with an inboard taper (x 0.52..0.835).

Top joint (glacis foot 2.37, 1.22), bolt flange, bolts and tow cable unchanged; tow shackles moved onto the new
surface (y 2.85 at h 0.62; M4A2 2.57). Data `shape.hull.length_m` unchanged: the cover stays 0.08 m behind the data
track front. Gun clearance over the nose (gun at -10, rays down onto nose faces only): 75 mm 0.76 m straight ahead,
0.68 m at 15 deg; whole-hull depression tables unchanged (`/data/art/work/panzer_lanes/sherman_nose/round1/clearance_m4_family.txt`).
Overlay (scratch `round1/02_*`): side unchanged (the cover is hidden behind the sprocket in every side view); top-view
nose box against 60116: p50 3.0 -> 10.5 cm (the sheet's three-piece centre, above), M4A2 2.5 -> 1.0.
Checks: `check_variants -- m4_75` 3 combos ok (75 14,339, 76 15,011, 105 14,607 tris); the `gun_75` "no Gun_qf17" FAIL
is pre-existing (same on the committed glbs); `check_textures` 0 failures; `check_weathering` Hull 0.757, Hull_m4a2
0.733. Rebuild: `python3 /data/art/work/panzer_lanes/sherman_nose/tools/nose_patch.py <worktree>` (scratch, idempotent)
wrote the spec changes; builder, bake and imports as above.

## Critique log

- **Round 1** (fresh-session critic): reads as a Sherman "mostly"; pz4g style "partly" ("smooth toy vs detailed
  miniature"): sprocket a smooth drum, bare hull, orange tool handles, olive drab too light / yellow, edge lines like
  painted trim on the mantlet and hoods, thin tracks and suspension; minor: squat turret, narrow rotor shield, small
  stars, weak turret top, antenna.
- **Round 2** (artist): toothed 13-tooth sprocket, tools / siren / travel lock / tow cable, thicker appliqué, darker
  OD, soft worn swatch on castings, chunkier track with end connectors, volute springs, trailing roller arm, bigger
  hatch / ventilator / periscope, wider rotor shield with ears, bigger stars plus an engine-deck star, shorter
  antenna. **Critic**: "mostly" / "not yet": upper hull and turret slab-sided and flat-topped (not cast), edge
  highlights invisible, flat surfaces, pixelated decals, stray "30".
- **Round 3** (artist): rounded hull sections (18 cm shoulders), rounded deck and glacis edges, worn line on the
  shoulder crests, tapered and crowned turret pushed to the drawn front, mesh stars 12 % smaller, deck star moved,
  "30" removed, bevelled bogies, bolts, tow eyes, spare links, thicker barrel. **Critic**: "mostly" / "close": hull
  still flat welded slabs; highlights read as pinstripes; density below pz4g.
- **Round 4** (artist): cast hull rebuilt (bulging sides, 26-34 cm superellipse shoulders, bulbous rear, glacis
  corners rounded in plan, hoods flared), continuous stripes removed for broken narrow bevels, turret walls lowered
  into a crown, hatch top at 2.74, dark hatches / periscopes, 14-16-sided hubs, side tow cable, OD +7 %, antenna stub.
  **Critic**: reads as M4A1 (75) **yes**; matches pz4g "mostly": highlights weaker, large surfaces plainer, less
  ground contrast.
- **Round 5** (artist, final): worn edges ~2x wider and lighter (`olive_drab_worn` 122, 115, 80), broken 15 % (bands
  25-35 %), back on the shoulder crests, deck-to-rear edge, turret lower rim, gun-shield outline, bogies and the
  sprocket hub rim; tops lighter than sides by face slope, turret roof lighter than the hull roof, running gear x0.84,
  lighter tyres (`rubber_light`); drivers' hoods ~30 % lower as smooth cast blisters; sprocket teeth 40 % shallower,
  track 80 mm (+18 %); bracket step, bigger return roller and arm, rounded gun-shield side edges; barrel back to ~real
  +5 %; antenna dropped; gun built by a swappable `build_gun()` / `gun_ref`. **Critic**: reads as M4A1 (75)
  **yes** (second round in a row); pz4g style / quality "mostly" (shapes and bevels at the pz4g standard, less surface
  interest). Ranked leftovers in Known gaps. Rounds stopped here (5 rounds; remaining points are polish).
- **Realism pass round 1** (modeller, 2026-11-30): see "Realism pass" above (B054, bevels, appliqué step, turret
  base, gun shield, wheels, deck after the photos, weathering opt-in, 105 shield). **Critic**: mesh ready, identity /
  proportions yes, style / game read / variants mostly; fix: weathering too strong vs pz4g, pale rims on thin parts
  as tape, small-part bevels (15.2k), boxy shield side outline, deck star over the seam; larger depression render.
- **Realism pass round 2** (modeller, 2026-12-01): all five fixed (see "Round 2"), one-door deck per the photos,
  14,300 tris. Left: the cream dashes on the hull crests (David's question), B049 (thin gun from above), B056 (105
  outline, side kit as scoped); shader look (dust colour, streaks) is the artist's. **Critic-expert**: ready for
  David; three cheap build faults (star pinholes, sunk turret lifting eye, saw-tooth band end) fixed after it without
  a further round ("Build faults after critic-expert round 2"), 14,332 tris.
- **B363 nose round 1** (modeller, task sherman-nose, 2026-12-10): deeper cover on all Sherman hulls (above);
  pack `/data/art/work/panzer_lanes/sherman_nose/round1/index.md`. **Critic** (fresh, family,
  `/data/art/work/panzer_lanes/sherman_nose/critic_r1_family.md`): **ready for David** for M4A1, M4A2, M10 and M36
  hulls, no fix-now; agrees with following the M4A1 1944 sheet over 60116's three-piece nose; only the nose changed
  (before / after diffs). Backlog: sharp-nose V notch from above (BUGS B368). Taste: final drives blended into the corners.
- **Edge-highlight oscillation (question for David)**: R1 pale lines too strong ("painted trim") -> R2 soft twin, none
  visible -> R3 continuous worn bands read as pinstripes -> R4 / R5 broken bevels too sparse, then "cream dashes /
  tape". The critics disagree on the target; David's eye decides how strong and how continuous the worn edges on an
  all-olive-drab tank should be (and whether OD value should rise further for ground contrast).

## Attached-details fix (2026-12-21)

Rule: MODEL_GUIDE 2 rule 19 / ADR 0072. Seats only, no change to the armour, gun or running gear; re-baked. Coordinates
are spec metres (x right, y forward, z up).

- `cmd_hatch_hinge` x2 (base `Turret`, `Turret_m34a1`, `Turret_m4_105`): y -0.59 / 0.09 -> -0.525 / 0.025, height 0.07 -> 0.06 with
  the same top: the whole block rests on the ring.
- Also: `Turret_t23` rear `turret_lifting_eye` (0.70, -1.10, 2.62) -> (0.670, -1.058, 2.53), on the casting (stood 8 cm off).
- Left: `Hull_m10` / `Hull_m36` tail-light guards, tools and grousers, `tow_shackle`, `weld_bead` (backlog).

`check_attached` m4_75: FAIL 173 -> 167, FREE 28 -> 26 (rest = fleet backlog, not touched). `check_textures`, `check_weathering`: 0 failures. `check_variants`: the failure on `qf17` (in `data/`, no mesh yet) is the same with the old glb.
Before / after close-ups (scratch): `/data/art/work/panzer_lanes/attached_details/fleet/m4_75/`. Waits for a fresh critic.

### Round 2 (2026-12-22, after the fleet critic)

- `Hull_m10` / `Hull_m36` `tail_light_guard`: two `tail_light_guard_side` plates per lamp (12 mm, designed, as on the Pershing) carry the cover on the rear plate; it stood free 9 cm off. Base tank and the other hulls unchanged; family re-baked.
- Left: `Hull_m4a2` `tail_light_guard` (1 cm off its lamp), M10 / M36 shovel, crowbar and nose bolts (backlog).

### Round 3 (2026-12-22, after critic round 2)

- `Turret_t23` `rear_stowage_rail_post`: inner end y -1.22 -> -1.09, into the casting (it ended 10 cm short). The rail is unchanged.
- `Hull_m36` side racks: uprights and rails 30 mm, grousers 40 mm, boxes and slats 10 mm square to the side plate, onto it; rails
  45 mm deep (was 30) so they still stand 15 mm proud of the uprights. No new parts; the racks are ~2.4 cm narrower per side.
- Family re-baked with the fixed decal strip (a9d10f0): 6,200 islands, 68 px/m, no leftover marking faces. `check_attached`: FAIL 167 -> 151,
  FREE 22 -> 10. The rail and posts are cylinders, which it does not measure: checked with a mesh-island scan and close-ups.

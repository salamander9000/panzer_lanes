# m4_75
- Date: 2026-11-29
- Made by: artist for m4-model
- What: M4A1 (75) Sherman, Pressed Steel Car mid production (Aug 1943), reference-driven model built with the blueprint-plane method: `assets/models/tanks/m4_75.glb`
- Source / licence: own work; references linked only, never committed
- Status: pending David

**For David** (side-by-side sheets, local only, not in git): look at
`/data/panzer_lanes/review/2026-11-30_m4_75_model/01_compare_photos.png` first (model next to the museum photos), then
`02_compare_style_pz4g.png` (next to your style reference and the pz4g), `03_blueprint_overlay.png`,
`04_game_view_default.png`, `05_game_view_far.png`, `06_closeup_front34.png`, `07_closeup_rear34.png` in the same folder.
Earlier rounds: `/data/art/work/panzer_lanes/m4_75/round1/` ... `round4/`.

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
  tow eyes, tail lights with guards, sledgehammer; deck with the armoured intake grille and U splash guard, engine
  doors, rear grille, fuel caps, lifting rings, shovel, axe, mattock and crowbar in clamps.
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
| Nose (differential cover) | rounded, to x +2.56 at h 0.92, belly h 0.41-0.43 |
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
in `refs`); the build checks them every time:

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

| Node | Round 1 | Round 2 | Round 3 | Round 4 | Final (round 5) |
|---|---|---|---|---|---|
| Hull | 2,698 | 2,902 | 2,984 | 3,564 | 3,730 |
| Turret | 1,156 | 1,202 | 1,150 | 1,214 | 1,222 |
| Gun | 444 | 444 | 444 | 444 | 512 |
| TrackL / TrackR | 1,396 each | 1,616 each | 1,568 each | 1,568 each | 1,520 each |
| WheelsL / WheelsR | 2,688 each | 2,836 each | 2,816 each | 2,908 each | 2,676 each |
| **Total** | **12,466** | **13,452** | **13,346** | **14,174** | **13,856** |

## Paint and readability

- `olive_drab` (80, 76, 49) in `palette.json` (index 3; OD No. 9 approximated, lifted a little for the ground
  contrast). New cells, none used by pz4g: `wood_dark` (tool handles), `olive_drab_worn` (122, 115, 80: worn edges on
  the castings), `olive_drab_dark` (hatch lids, periscope housings, hinges), `rubber_light` (tyres).
- **Edge highlights**: narrow bevels on the plates and fittings (hoods' periscopes, gun / rotor shield, ears, hatches,
  fenders, appliqué, rear plate, nose flange, bogies, deck parts) take the shared pale edge-wear twin; the rounded
  castings get `olive_drab_worn` along the shoulder crests, the deck-to-rear edge and the turret's lower rim
  (`worn_bands`), plus the sprocket hub rim and road-wheel / idler rims. 15 % of the bevel faces (25-35 % of the band
  faces) are left unworn, picked by a fixed hash of the face position (`paint.edge_break`), so the lines are broken
  like the pz4g's camo-broken edges rather than pinstripes.
- **Value contrast** (vertex colour): dark collar at the turret base (x0.38 up to the casting's rim), a worn rim line
  just above it, turret walls x0.88 against a full-value roof, hull sides x0.86 against the tops, hull roof x0.9 below
  the turret roof, running gear x0.84, gun x0.92; dark ring disc r 1.12 on the hull roof.
- Stars are real geometry (10-triangle fans, split once on the curved castings and projected onto them): 0.35 m on the
  hull sides, 0.40 m on the turret sides, 0.82 m flat on the engine doors.

## Lighting

Same as the pz4g ([pz4g Lighting](../pz4g/README.md#lighting)): approval renders with `render_views.py` `APPROVAL`
(Cycles, AgX, key sun 3.6 W/m2 turned 22 deg away from the visible tank end, sky fill 0.42); game views with the
recommended in-game light `INGAME` (DirectionalLight3D (-48, -75, 0), energy 1.6, shadows, sky ambient 0.6, AgX,
SSAO), not yet applied in Godot (B036).

## Known gaps

- No antenna (the 0.5 m stub of round 4 was dropped in round 5; the cast pot stays). The thin rod next to the gun at
  heading 2 in the game views is the gun's own shadow.
- Track: rubber blocks with centre guides and outer end connectors (outer face and top only); no chevron shape;
  static geometry while the texture scrolls (like pz4g). Only the outer sprocket plate is modelled.
- Not modelled: brush guard, .50 cal, idler adjuster, tactical / bumper numbers, sand shields.
- Upper hull sides lean in only ~0-3 deg (the front view draws them vertical); the cast look comes from the shoulders,
  the bulge and the rounded rear.
- Hood blisters are convex hulls of 4 point rings: smooth but slightly faceted in close-ups.
- The recommended in-game light is a Blender approximation; Olive drab on the greybox green ground stays a
  low-contrast pairing by nature (shape, shadow, the dark ring band and the white stars carry it).

Leftovers from the round 5 critic (design/BUGS.md B046, B049; builder determinism B047, data B048):

- (major) Edge highlights read as cream dashes / tape: wanted thinner, continuous, less saturated (lighter olive, not
  cream) strips fading out along the glacis edge, sponson shoulder, deck rim and turret roof edge.
- (major) Hull sides and deck sparse against pz4g: appliqué plates want a real raised step with a highlighted rim;
  more stowed tools / track tools, deck lifting rings, grille detail; the engine deck reads as a big flat area.
- Dark collar round the turret base reads as a black halo from above: narrower, an olive guard with a narrow shadow
  line.
- (minor) M34A1 gun shield small / boxy: wider, rounder face, deeper collar, sight slot.
- (minor) Road wheels read as thick grey drums: thinner, darker tyres, clearer dished hubs, crisper bogie arms.
- Game camera: low ground contrast far out (no camo; only the stars carry it); the gun is a thin stick from above at
  heading 1.
- Not wired into the game yet: the glb is not referenced by `data/view/models.json` (later game-side task).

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

Review renders and sheets: `/data/art/work/panzer_lanes/m4_75/tools/` (`make_spec.py`, `views.py`, `grid.py`,
`render_ortho.py`, `overlay.py`, `renders.py`, `sheets.py`, `repo_images.py`, `check_glb.gd`); work dir, not in git.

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
- **Edge-highlight oscillation (question for David)**: R1 pale lines too strong ("painted trim") -> R2 soft twin, none
  visible -> R3 continuous worn bands read as pinstripes -> R4 / R5 broken bevels too sparse, then "cream dashes /
  tape". The critics disagree on the target; David's eye decides how strong and how continuous the worn edges on an
  all-olive-drab tank should be (and whether OD value should rise further for ground contrast).

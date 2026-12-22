# pz4g
- Date: 2026-11-29 (polish 2026-11-30, model-realism rounds 1-2 2026-11-30 / 12-01)
- Made by: artist for tank-model-g
- What: Pz IV Ausf. G late (L/48, no Schuerzen), reference-driven model built with the blueprint-plane method: `assets/models/tanks/pz4g.glb`
- Family split (2026-12-01, [ADR 0026 amendment 2026-12-01](../../decisions/0026-roster-families-configurations.md#amendment-2026-12-01-david-own-role-conversions-are-their-own-tanks)): the Jagdpanzer IV and Brummbär are now tanks of their own (`data/tanks/germany/jagdpanzer_iv.json`, `brummbaer.json`); their parts stay in `pz4g_variants.glb` and `data/view/models.json` points both ids at `pz4g.glb`
- Source / licence: own work; references linked only, never committed
- Status: pending David (A4 changes done 2026-11-30: flat turret front, edge highlights, plate-separating light);
  model-realism round 2 (2026-12-01) waits for a fresh critic, see [Model realism](#model-realism-2026-11-30)

**For David** (polish, 2026-11-30; side-by-side sheets, local only, not in git):
`/data/panzer_lanes/review/2026-11-30_pz4g_polish/01_before_after.png` (look at this first: before vs after, 3/4 front / rear, game camera default and far),
`/data/panzer_lanes/review/2026-11-30_pz4g_polish/02_compare_reference.png`, `/data/panzer_lanes/review/2026-11-30_pz4g_polish/03_game_views.png` (with the proposed in-game light).
Previous sheets: `/data/panzer_lanes/review/2026-11-29_pz4g_model/`.
Model-only copies in this folder: see the list below.

## Look at these first (model only; the repo is public, so no third-party image is embedded)

1. `compare_reference.png`: David's reference angle (60 deg off the nose front-left, 25 deg down, 45 mm, 10.5 m).
   Side by side with his reference (polycount screenshot, link in the style README): `final/01_compare_reference.png`.
2. `compare_photos.png`: the Kubinka '432' 3/4 front angle and the Latrun rear-left angle (photos linked below;
   side by side: `final/02_compare_photos.png`).
3. `game_view_default.png`: follow-camera pitch 55 deg, fov 40, **103 m** so the hull is ~100 px long at 2560x1440
   (98-113 px by heading; ADR 0016 moves the camera out), native-pixel crops, 3 headings, game ground, the
   recommended in-game light (see Lighting).
4. `game_view_far.png`: 200 m across at 2560x1440 (155 m), hull 66-75 px.
5. `closeup_front34.png`, `closeup_rear34.png` (approval light, see Lighting).
6. `blueprint_overlay.png`: orthographic side / top / front / rear with the measured dimension lines (the version over
   the blueprint is `final/03_blueprint_overlay.png`).

Style target and analysis: [design/concepts/tank_style](../../concepts/tank_style/README.md).

## References

All files in `/data/art/cache/pz4g/` (outside git). Proportions only; never traced mesh-for-mesh or shipped.

**Primary blueprint**: `blueprints/ddb_panzer.gif`, 1205x1600, Russian magazine 4-view "Pz.IV Ausf.G M1:35"
(side, top, front, rear on one sheet, same scale), from <https://drawingdatabase.com/panzer-iv/>
(`https://drawingdatabase.com/wp-content/uploads/2015/05/Panzer.gif`); author and licence: unknown, check. It is the
same drawing as David's sheet `blueprints/david_sheet_thumb.jpg` (480x638 Google thumbnail he linked; Yandex found no
bigger copy, this GIF is the full-size one; the-blueprints.com has it as 1280x1680 behind a login, id 35163, preview
`tb_pz_kpfw_iv_ausf_g-35163_preview.jpg`). Views cut to `blueprints/views/{side,top,front,rear}.png` with
`views.json` (px per metre, origin pixel = hull centre on the ground, facing).

- Scale check: 1059 px fender to fender = 5.92 m -> **178.9 px/m** (side and top share scale and x-alignment); road
  wheel 83.5 px = 0.467 m (published 0.47), ground contact 3.53 m (published 3.52), cupola top 2.65 m (published 2.68),
  width 2.89 m (2.88). Front / rear views: 179 px/m from the width over tracks; their heights read 1.4 % taller.
  5.92 m is the Jentz figure (H, also given for G); 5.89 m is quoted for the G elsewhere; the drawing fits 5.92 better.
- Ausf. check: G hull and turret, no Schuerzen; **but the gun is the L/43** (muzzle 0.69 m past the fender tip,
  overall 6.63 m = early G). Late G differences a secondary source must cover: L/48 barrel +0.375 m (overall 7.02 m,
  the-blueprints vector previews `tbv_7378_pzkpfw_iv_ausf_g_wm.jpg` / `tbv_5952_panzer_iv_ausf_g_wm.jpg`, 1:50, list
  7020 x 2880 x 2680), turret side vision ports often deleted, bolted 30 mm add-on plates on the driver and nose plates,
  spare track links on the glacis (photo `kubinka_432_wilson.jpg`).
- Secondary: `blueprints/ddb_pzkpfw_iv_ausf_h_1943.gif` (1541x2160, drawingdatabase, H with Schuerzen; hull / running
  gear cross-check), the-blueprints previews `tb_*_preview.jpg` (500 px, G / H / J; 35164 "H without additional
  armouring" is a clean side view).
- Style-of-sheet example only (a different tank, not used for measurements): `blueprints/example_sheet_style.jpg`
  (<https://blenderartists.org/uploads/default/original/4X/a/2/7/a2741eef7ecf22a58f1ca7cf46656559ea6884ef.jpg>).

**Photos** (`photos/`, Wikimedia Commons):

- 3/4 front, best: `kubinka_432_wilson.jpg`: late G '432' Kubinka, right-front, L/48, camo, spare tracks; Alan Wilson, CC BY-SA 2.0,
  <https://commons.wikimedia.org/wiki/File:Panzer_IV_Ausf.G_%E2%80%98432%E2%80%99_-_Patriot_Museum,_Kubinka_(38390152712).jpg>
- 3/4 front-left: `munster_veppar.jpg`: G '413' Munster; Veppar, CC BY-SA 4.0, <https://commons.wikimedia.org/wiki/File:Panzer_IV_Ausf_G_Munster.jpg>
- Side (left), near orthographic: `munster_schol.jpg`: same tank; Σχολαστικος, CC BY-SA 3.0, <https://commons.wikimedia.org/wiki/File:Panzerkampfwagen_IV_Ausf._G,_Deutsches_Panzermuseum,_Munster.jpg>
- Front: `latrun1.jpg`: G at Latrun; Bukvoed, CC BY 2.5, <https://commons.wikimedia.org/wiki/File:Pz-IVG-latrun-1.jpg>
- 3/4 rear-left: `latrun4.jpg`: same Latrun G (caution: Syrian post-war turret basket, cupola MG, exhausts); <https://commons.wikimedia.org/wiki/File:Pz-IVG-latrun-4.jpg>
- Rear: `saumur_hollaender.jpg`: Pz IV (H/J) Saumur, straight rear, muffler and rear plate; Matthias Holländer, CC0, <https://commons.wikimedia.org/wiki/File:Panzer_IV_Saumur.JPG>
  (Latrun rear `latrun3.jpg` has Syrian vertical exhausts: don't copy.)
- Extra: `kubinka_mike01-03.jpg` (G Kubinka, front-left, front, side-right; Mike1979 Russia, CC BY-SA 3.0),
  `huhu_g.jpg` (G Munster front, PD), `darkone_*.jpg` (Munster details, CC BY-SA 2.0), `tormentor_g.jpg` (wartime winter G,
  PDM), `f2_llewelyn_b.jpg` (F2 wheels / bogies close-up, Hugh Llewelyn, CC BY-SA 2.0).

## Measured dimensions

From the primary blueprint unless noted. x = metres forward of the hull centre (midpoint fender to fender), h = height
above ground. Reading accuracy about ±3 cm; "est." = not drawn directly, inferred.

| Item | Value (m) |
|---|---|
| Length fender tip to fender tip | 5.92 (x +2.96 / -2.96) |
| Hull nose (top edge of nose plate) / rear plate | x +2.77 / x -2.42 (armoured hull 5.19 long; fenders overhang 0.19 front, 0.54 rear) |
| Lower hull width (between tracks) | 1.86 (front view) |
| Superstructure width | 2.36 as built (front view 2.39, photos 2.2-2.4; the top view's diagonal lines contradict the photos and were not used) |
| Width over fenders / over tracks | 2.89 / 2.85 (track 0.40 wide) |
| Fender top / bottom edge | h 1.31 / 1.24; front fender end slopes down at ~50 deg, rear ~30 deg |
| Superstructure roof | h 1.74 |
| Engine deck | h 1.67, sloping to 1.60 at the rear plate |
| Driver plate | h 1.29 to 1.74 (0.45 high), front at x +1.89; vertical (10 deg); bolted add-on band above h 1.57 |
| Glacis | from x +1.89 h 1.29 to x +2.77 h 1.01: 0.92 long, 72 deg from vertical |
| Nose plate | h 1.01 down to ~0.48, ~12 deg; lower nose curves back under |
| Turret ring centre | x -0.10 as built (ring not drawn: turret base -0.07..-0.13, Munster side photo -0.05..-0.10), ring Ø 1.68 (data), 6.65 cm left |
| Turret base (hull roof) / roof front / roof rear | h 1.74 / 2.24 / 2.36 (turret 0.62 high at the rear) |
| Mantlet face / turret front plate | x +0.90 / +0.82 (1.01 / 0.93 ahead of the ring) |
| Turret rear plate / bin rear | x -0.98 at the base, behind the bin (-0.93 until 2026-12-21) / -1.79 |
| Turret door plate (each side) | one flat plate from the fold at x -0.12 back to x -0.87 (base) / -0.80 (roof), tapering ~15 deg in plan; half width 1.00 -> 0.805 at the base, 0.705 -> 0.53 at the roof; door with hinges x -0.13 to -0.76 |
| Turret width base / roof | 2.02 / 1.45-1.55 as built (front view: roof 1.47); side plates 25 deg |
| Turret front plate | flat, 10 deg; a hexagon in the front view: 1.20 wide at the base (h 1.74), widest 1.78 at h 2.00, 1.55 at the roof edge (h 2.24). Triangular cheek plates fill its lower corners back to the side plates at x +0.35 (0.45 ahead of the ring). Gunner's visor left of the mantlet, small round port right (polish, 2026-11-30; blueprint front / top view, Kubinka photos) |
| Mantlet (external box) | 0.79 wide x 0.41-0.47 high, h 1.83-2.24, ~0.22 deep |
| Cupola | centre x -0.75 on the **turret centreline** (bulges through the rear plate), Ø 0.75, top h 2.62-2.65 |
| Stowage bin | x -0.91 to -1.79 (0.88), h 1.76-2.28 (0.52), ~1.1 wide est. |
| Gun axis | h 2.06 (drawing shows ~1 deg elevation) |
| Muzzle | L/43 drawn: x +3.65; **L/48: x ~+4.02-4.06** (1.10 past the fender tip, 7.02 overall) |
| Muzzle brake | 0.32 long, Ø 0.21 (double baffle), then a 0.14 collar; barrel Ø 0.11 at the muzzle, 0.13 mid, 0.20-0.26 at the sleeve |
| Road wheels | Ø 0.47, centres h 0.31, x +1.88, +1.38, +0.89, +0.39, -0.13, -0.64, -1.15, -1.64 |
| Bogies | 4 pairs (1-2, 3-4, 5-6, 7-8), pitch ~0.50 within and between pairs |
| Return rollers | Ø 0.26, x +1.45, +0.55, -0.47, -1.50, h 0.98 (last one 0.91) |
| Sprocket (front) | centre x +2.45, h 0.76; Ø ~0.84 with the track wrapped (~0.70 teeth) |
| Idler (rear) | centre x -2.36, h 0.56, rim Ø ~0.62 |
| Track | 0.40 wide; top run h 1.18 (top surface); ground contact 3.53 |
| Muffler | horizontal drum across the rear plate, ~1.45 long, Ø ~0.40, centre h ~1.1, sticks ~0.1 behind the plate; small generator muffler upper left (rear view) |

## Modelling method (David's blueprint-plane method, as applied)

1. The primary 4-view sheet was cut into side / top / front / rear images with a scale and origin each
   (`/data/art/cache/pz4g/blueprints/views/views.json`: 178.9 px/m, origin = hull centre on the ground; front / rear
   rescaled 1.4 % vertically to the side view). `/data/art/work/panzer_lanes/pz4g/round0/pz4g_planes.blend` has them as image planes around the
   model: top on the ground, side, front and rear standing.
2. Every part was placed on the views in turn (top, then side, then front / rear) on metric grid crops of the same
   aligned views, and written into `assets/source/tanks/specs/pz4g.json` as explicit coordinates: side profiles
   extruded across the hull, (X, Z) sections lofted along Y, two-ring lofts with 3D vertices (turret shell, bin),
   boxes placed on the sloped plates (glacis, driver plate, nose, turret sides, deck), cylinders and lathes. Parts the
   drawing doesn't show well came from the photos (Kubinka '432' for the late-G front: appliqué, spare links, mantlet).
3. `assets/source/tanks/build_pz4g.py` turns the spec into the glb, headless and deterministic. Ring position and
   height, gun axis and ring-to-muzzle come from `data/tanks/germany/pz4g.json`; the build prints a CHECK line per
   measured value and warns above 2 cm (`--strict` fails).
4. Check: orthographic renders of the glb at the blueprint's exact pixel scale, composited over the blueprint;
   distance from every silhouette-edge pixel to the nearest drawn line. Final: side p50 0.6 / p95 6.1 cm, top 2.2 / 7.3,
   front 1.1 / 6.7, rear 1.7 / 7.8 (antenna left out; the max values are parts the drawing lacks, e.g. the L/48 extension).

## Blueprint vs data

The data file now carries the measured values; the build checks them every time:

```
CHECK ring_y         blueprint/model -0.100 data -0.100 diff +0.000 ok
CHECK ring_z         blueprint/model 1.740 data 1.740 diff +0.000 ok
CHECK gun_axis_z     blueprint/model 2.060 data 2.060 diff +0.000 ok
CHECK muzzle_y       blueprint/model 4.020 data 4.020 diff -0.000 ok
CHECK hull_roof_z    blueprint/model 1.745 data 1.740 diff +0.005 ok
CHECK turret_height  blueprint/model 0.608 data 0.620 diff -0.012 ok
```

Still not in data (art only): the ring sits 6.65 cm left of the centreline (the sim has no lateral key), the turret
shell extends 1.00 m ahead / 0.83 m behind the ring (1.69 m with the bin); the data box covers that: length 2.7 m, `box_offset_m` -0.35.

## Godot check

`godot --headless --path . --import`, then a small script outside the repo
(`/data/art/work/panzer_lanes/pz4g/tools/check_glb.gd`) loads the imported glb:

```
pz4g [Node3D] (0.0, 0.0, 0.0)
  Hull [MeshInstance3D] (0.0, 0.0, 0.0)
    TrackL [MeshInstance3D] (0.0, 0.0, 0.0)
    TrackR [MeshInstance3D] (0.0, 0.0, 0.0)
    Turret [MeshInstance3D] (-0.0665, 1.74, 0.1)
      Gun [MeshInstance3D] (0.0, 0.32, -0.65)
        Muzzle [Node3D] (0.0, 0.0, -3.47)
    WheelsL [MeshInstance3D] (0.0, 0.0, 0.0)
    WheelsR [MeshInstance3D] (0.0, 0.0, 0.0)
CONTRACT Hull>Turret>Gun>Muzzle: Hull>Turret>true>true
Muzzle global (-0.0665, 2.06, -4.02)
TrackL under Hull mat res://assets/textures/tanks/tank_track.tres
TrackR under Hull mat res://assets/textures/tanks/tank_track.tres
WheelsL under Hull mat res://assets/textures/tanks/tank_palette.tres
WheelsR under Hull mat res://assets/textures/tanks/tank_palette.tres
```

## Triangles

| Node | Round 1 | Round 2 | Round 3 | Final | Polish | Realism r1 | Realism r2 |
|---|---|---|---|---|---|---|---|
| Hull | 2,228 | 2,346 | 2,186 | 2,182 | 2,182 | 2,998 | 2,884 |
| Turret | 1,094 | 1,130 | 1,202 | 1,110 | 1,166 | 1,486 | 1,398 |
| Gun | 476 | 684 | 524 | 524 | 684 | 684 | 684 |
| TrackL / TrackR | 1,556 each | 2,178 each | 1,614 each | 1,614 each | 1,614 each | 1,614 each | 1,614 each |
| WheelsL / WheelsR | 3,912 each | 6,008 each | 2,400 each | 2,400 each | 2,400 each | 2,296 each | 2,296 each |
| **Total** | **14,734** | **20,532** | **11,940** | **11,844** | **12,060** | **12,988** | **12,786** |

Realism r1: B053 bevels on every `box` / `obox` part +704 (hull +448, turret +256), spare wheels and rack +262,
brake cowls +40, fender hinges +32, rounder mantlet +64; minus the never-seen inner caps of the road wheels and
return rollers (-104 per side). Realism r2: pyramid bolts dropped (-228), unbevelled faces that lie against a
plate (`bevel_skip`, about -190), fender equipment and deck crate +~230 (round-0 right-fender tools that the drawing
does not show removed).

Polish: turret +56 (convex-hull shell with the flat front plate and cheeks, loader's port), gun +160 (16 sides
instead of 12: the muzzle brake no longer reads square close up).

Above the <= 10k aim: the remaining cuts (10-sided road wheels, fewer link blocks) show in close-ups. The trims kept the
Pz IV look: no hidden tyre halves, ring inner walls, swing arms, hull-side track faces; flat quads for holes.

## Paint and readability

`ger_late_patches` (palette slot 1: medium hard-edged three-tone, moderate contrast) on the hull;
`ger_late_turret` (slot 2: smaller, softer patches) on the turret and gun, offset 1.9 m so its patches don't continue
the hull's. Vertex-colour value contrast: dark band round the turret base (x0.36 at the ring up to 0.20 m, polish:
was x0.45 / 0.16 m), darker mantlet face and gun (x0.72), hull roof and deck x0.80 against a full-value turret roof; a
dark disc on the roof round the ring (r 1.16 m) is the ring gap from above. Balkenkreuz on the hull sides and rear
plate, "814" on the bin sides and rear (the left turret side carries the vision port).

- **Edge highlights** (polish, generic in `build_tank.py`, see `assets/source/tanks/README.md` "Palette"): every
  face a bevel creates on a convex edge takes the palette's worn-paint twin of its paint (`edge_wear` in
  `palette.json`: paint x1.12 mixed 34 % towards a pale worn tone (222, 214, 190); camo keeps its pattern, just
  lighter). Close up it is a clean light line on every plate edge (2-4 cm wide, the bevel width); from the game
  camera it is a sub-pixel lift that brightens the turret roof outline and the hull roof edges a little. No spec key:
  every tank from either builder gets it.
- **Running gear in fixed colours** (`node_camo` `WheelsL` / `WheelsR`: null): road wheel discs, bogies, rollers,
  sprocket and idler in plain dunkelgelb, rubber tyres dark grey (`rubber`), dark hub caps (`steel_dark`); no more
  random camo patches on the wheels.
- **Antenna** 1.4 m (was 2 m), radius 7 -> 3.5 mm tapered, `steel_dark`: a faint short tick at the game camera.

## Lighting

**Approval renders** (`render_views.py` `APPROVAL`, `world_light("approval", key_azimuth(eye))`): Cycles, AgX; key
sun 3.6 W/m2, 2 deg disc, 40 deg high, azimuth 22 deg from the camera turned away from the tank end the camera sees
(so on a 3/4 front view the long side and the roof take the light and the driver / turret front plates sit a step
darker; the glacis is lit like the roof); sky fill = vertical gradient of the duel ProceduralSky colours at 0.42;
contact shadow and corner occlusion come from Cycles itself.

**In-game light** (Godot 4.7 Forward+; recommended 2026-11-29, applied in game 2026-11-30; approximated in Blender by
`render_views.py` `INGAME`, `--light ingame`). The values live in `data/view/world.json` `light`, applied by
`game/view/world_light.gd`; see [art_style, In game](../../specs/art_style.md#in-game-2026-11-30):

| Setting | Value | As built (`data/view/world.json` `light`) |
|---|---|---|
| DirectionalLight3D `rotation_degrees` | (-48, -75, 0): sun from the west-south-west, 48 deg high; shadows fall east-north-east, the turret's shadow lands on the deck beside it | (-48, -75, 0), as recommended |
| `light_energy`, `shadow_enabled` | 1.6, on (PSSM 2 splits, `shadow_blur` 1.0) | 1.6, shadows on; 4 PSSM splits over a range that follows the camera distance, 4096 shadow map, filter quality 3 (see art_style) |
| `light_angular_distance` | 1.5 (slightly soft shadow edges) | 1.5 until 2026-12-10, then 0 with `shadow_blur` 0.5 (PCSS dithered the shadows, B121; [art_style](../../specs/art_style.md#in-game-2026-11-30)) |
| Environment ambient | `ambient_light_source` = Sky, `ambient_light_sky_contribution` 1.0, `ambient_light_energy` 0.6 (the existing ProceduralSkyMaterial: lighter from above, ground colour from below, so roofs and sides differ even in shade) | as recommended (sky, contribution 1.0, energy 0.6) |
| Tonemap | `tonemap_mode` AgX, `tonemap_exposure` 1.0 (Filmic with `tonemap_white` 6 as the fallback) | AgX, exposure 1.0 |
| SSAO | on: `ssao_radius` 1.0, `ssao_intensity` 2.0, `ssao_power` 1.5, `ssao_detail` 0.5, `ssao_horizon` 0.06, `ssao_sharpness` 0.98, `ssao_light_affect` 0.15 | on, as recommended |
| Outline | none needed at default zoom; if the far view still merges tanks with the ground, a 1 px dark (0.08) inverted-hull `next_pass` on the hull and turret, far zoom only | none by default (`data/view/models.json` `outline`, off; works when switched on) |

Blender equivalents: sun strength = pi x Godot energy (Godot's lights drop the 1/pi of a Lambert diffuse), world
strength = Godot ambient energy with the sky colours as the background. SSAO is approximated by Cycles' occlusion.

## Known gaps

- Track link blocks and guide horns are fixed geometry while the track texture scrolls (accepted, round 1); the track
  texture is the generic 64 px link tile since realism r1 (shared with the M4).
- Not modelled: Notek light (left out, David 2026-12-01; the drawing's right front fender item is drawn as a plain
  box), Zimmerit, tool detail beyond blocks, bolts (the pyramid bolts were dropped in realism r2).
- Weathering is only a mask in the vertex alpha; the look depends on the Godot tank shader (the Blender preview mixes
  the mask 1:1 towards flat dust / mud colours and is only a hint).
- Camo is box-projected: small seams where a bevel switches between side and top projection (the edge-wear twin uses
  the same projection, so the light edge lines follow the patches).
- Edge highlights only exist where the spec asks for a bevel: lathes (cupola, wheels, barrel, muzzle brake) and
  unbevelled small parts have none; at the game camera the line is sub-pixel, the plane lighting does most of the work.
- Antenna on the hull roof right rear sits inside the sweep of the turret Schuerzen kit (the real H moved it to the
  rear deck) and, pre-existing, also inside the bare turret's bin sweep (traverse about 32-83 deg) and the gun's
  (233-242 deg); the real one folded into its trough. Needs a Hull variant / kit-dependent antenna position, or a
  folding antenna in the view.
- Deck crate (realism r2) is cut by the barrel at -10 deg depression over the rear (traverse 173-191 deg); not seen
  today (the view never depresses the gun), would show with a wreck's gun droop (joins B019).
- Hull Schuerzen kit: the right hanger arms rest 3 cm into the antenna trough (left as is, reads as resting on it).
- Turret side vision port on the gunner's side only (late-G practice; the Kubinka photo shows the other side).
- At 200 m the turret separates mainly through light and shadow (the recommended in-game light) and the dark ring
  band; under the current flat game light it stays weak.
- 12.8k triangles (12,786; above the 10k aim; realism r1 +0.9k for the B053 bevels, r2 -0.2k).

## Rebuild

```bash
blender -b --factory-startup -P assets/source/tanks/build_pz4g.py -- --spec assets/source/tanks/specs/pz4g.json \
    --out assets/models/tanks/pz4g.glb [--blend /data/art/work/panzer_lanes/pz4g/x.blend] [--strict]
godot --headless --path . --import
```

The build rewrites the shared `assets/textures/tanks/palette.png` / `track.png` from `palette.json` (deterministic).
Review renders and sheets: scripts in `/data/art/work/panzer_lanes/pz4g/tools/` (`round2_renders.py`, `render_ortho.py`,
`overlay.py`, `sheets_r4.py`, `check_glb.gd`) and, for the polish, `/data/art/work/panzer_lanes/pz4g/polish/tools/`
(`edit_spec.py`, `renders.py`, `sheets_polish.py`, `bp_overlay.py`); work dir, not in git.

## Model realism (2026-11-30)

David (2026-11-30): pz4g and m4_75 a little more realistic, more real textures; they stay the style bar for the tier
0-2 models. Round 1 (modeller, model-realism); scripts and renders in `/data/art/work/panzer_lanes/model_realism/pz4g/`
(`tools/edit_spec_r1.py` applies the spec changes; `round1/sheets/01-05` are the sheets with references, local only).

All changes are real parts from the drawing or the photos; nothing designed.

| Change | Source | Reads at the game camera |
|---|---|---|
| B053: every `box` / `obox` with a `bevel` is now bevelled in the base build too (appliqué, visors, hatches, tool box, tow brackets, mantlet ...), so they get the worn edge line | builder fix | sub-pixel; close-ups crisper |
| Two spare road wheels (twin wheels, the running-gear profile) in a rack on the left fender against the superstructure: centres y +0.150 / -0.327, h 1.52; rack outer plate h 1.29-1.43, end brackets at y +0.415 / -0.613 | blueprint side + top view (wheels 0.20 wide over x -1.27..-1.47; outer face kept at x -1.44 = the fender edge / data box, 2.6 cm in) | yes, a dark bump on the left side |
| Brake cooling-air cowls on both glacis brake hatches (teardrop 0.24 x 0.17, 7.5 cm high at the rear, centre x +-0.637, y 2.19) | blueprint top view, Kubinka '432' | 1-2 px |
| Front fender flap hinge (both sides, y 2.80) | Kubinka '432' | no |
| Mantlet plate edges rounder (bevel 0.05, 2 segments) like the cast-edged outer mantlet; size and position unchanged (drawing) | photos (B039: "thin flush strip") | a lighter top edge |
| Weathering mask (`paint.weathering`, palette defaults) in the vertex alpha: mud low down, dust on upward faces, under the fenders; turret 0.9, gun 0.5, tracks 0.75, wheels 0.85 | builder feature, see [tank builder](../../../assets/source/tanks/README.md#weathering-mask-paintweathering-opt-in) | via the Godot shader |
| Track texture: 64 px link tile (gap and pin, worn grouser bar, recesses, centre guide, dirt) | builder feature | the track reads as links close up |
| Hidden inner caps of road wheels / return rollers dropped (budget) | - | no |
| Variants: turret Schuerzen a step darker overall (vertex shade 0.7 at the low edge, 0.86 above; was 0.8 / 1.0), so it is no longer the brightest ring from above (B055) | - | yes |

**Round 2** (2026-12-01, after the round-1 critic, `critic_round1.md` in the work dir):

| Change | Source | Reads at the game camera |
|---|---|---|
| Fender equipment, right: jack with lever and foot under the cross (y 0.50-1.48), starting crank (y 1.74-2.04), tow cable with its eye on the front fender (y 1.84-2.62), a small box at the fender front (y 2.66-2.78, unidentified on the drawing, kept a plain box), wooden antenna trough on the superstructure side / deck edge (y +0.60..-1.34). Left: jack ahead of the superstructure (x -1.12, y 1.90-2.13), wooden jack block (x -1.29..-1.44, y 1.72-2.04), shovel on the rear fender (head at y -0.8) beside the tow cable. The round-0 right shovel, crowbar and tool box and the left jack position were not on the drawing (removed / moved) | blueprint top view; Kubinka '432' (jack, trough); Munster | yes: dark / light streaks along both fenders |
| Low wooden crate on the rear engine deck (0.60 x 0.36 x 0.17 m); kept low so it clears the turret bin and the turret Schuerzen over the full traverse | wartime photo `tormentor_g.jpg` (a taller crate; not on the drawing: the side overlay counts it, p50 0.6 -> 1.1 cm) | yes, a brown block on the deck |
| Muffler and exhaust pipes in `exhaust_rust` (sooted, desaturated) and a soot vertex shade round the exhaust (x0.72 within 0.3 m, fading out at 0.95 m: muffler, rear plate, rear deck edge) | critic: "untouched orange-brown tin can" | rear views |
| Weathering defaults rebalanced (mask = how much the shader weathers): roofs / deck / fenders ~0.3, turret roof <= 0.2 (Turret 0.6), tyres / tracks 0.6-0.7 (tracks floor 0.55 all round), lower hull / nose / glacis foot / fender undersides 0.4-0.5 (`mud_high`, `under`), markings 0.35 (`paint_min`), exhaust 0.25; preview now mixes 100 % of the mask | critic round 1 | via the shader |
| Pyramid bolts removed (base and front-plates kit); no bevel on the faces that lie against a plate | critic round 1 (budget, "stray x marks") | no |

Clearance (script `tools/clearance.py`, all-on turret Schuerzen over 360 deg in 2 deg steps): spare wheels / rack
to the skirt 5.3 cm (wheel top h 1.747, skirt bottom 1.80); hull + hull Schuerzen to the turret skirt 0.5 cm at the
closest (crew hatch hinge, front); the deck crate clears. **The base antenna (hull roof right rear) is inside the
turret skirt's sweep** (0 cm at 268 deg): an old conflict of the kit, not of this pass (see open points).

Not changed (looked at, kept): hull, turret shell, cupola, gun, running gear and tools already sit on the drawing
(tool positions checked on the top view); the Notek has no reference in the cache (not added).

Checks round 2: CHECK lines all ok; overlay side p50 1.1 / p95 6.7 cm (deck crate, from a photo), top 2.2 / 7.3,
front 1.1 / 6.7, rear 1.7 / 7.8; base and variants byte-identical between builds; `check_variants.gd` 8 / 0
failures; `check_weathering.gd`: hull alpha mean 0.77, tracks 0.36, wheels 0.37, turret 0.89; hull x -1.44..1.44.

Checks round 1: CHECK lines unchanged (all ok); overlay side p50 0.6 / p95 6.1 cm, top 2.2 / 7.3, front 1.1 / 6.7, rear
1.7 / 7.8 (unchanged: the new parts sit inside the silhouettes; the spare wheels and cowls match the drawn ones on the
side / top overlays); two builds byte-identical (base and variants); `check_variants.gd -- pz4g` 8 combinations, 0
failures; `check_weathering.gd`: COLOR_0 arrives in Godot as RGBA with the mask (hull alpha mean 0.83, wheels 0.55,
turret 0.94; m4_75.glb all 1.0). Hull mesh x -1.44..1.44 (inside the data width 2.88).

## Variants (upgrade guns and kits, ADR 0025)

- Date: 2026-11-30, artist for model-variants (round 1 + critic fix round)
- What: `assets/models/tanks/pz4g_variants.glb` next to the unchanged base `pz4g.glb` ([ADR 0025](../../decisions/0025-model-variants-parts-glb.md));
  spec `assets/source/tanks/specs/pz4g_variants.json`
- Status: pending David
- For David: `/data/panzer_lanes/review/2026-11-30_model_variants/01_pz4g_variants.png`; model-only copies here:
  `variants_game_view.png` (game camera, native crops), `variants_closeup.png` (3/4 front)

```bash
blender -b --factory-startup -P assets/source/tanks/build_pz4g.py -- --spec assets/source/tanks/specs/pz4g.json \
    --variants assets/source/tanks/specs/pz4g_variants.json --out assets/models/tanks/pz4g_variants.glb
godot --headless --path . --import
godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- pz4g    # every loadout, exit 1 on a failure
blender -b --factory-startup -P assets/source/tanks/render_variants.py -- --id pz4g --out <dir> \
    --combos "L/24=kwk37_l24;all-on=kwk40_l48+track_links+front_plates+schuerzen_hull+schuerzen_turret" --views game,front34
```

Both builds sort their meshes (the B047 fixes; the base build too since realism r1), so two builds are
byte-identical, and both bevel `box` / `obox` parts (B053).

**Nodes** (all top level; extras on each):

| Node | Extras | What |
|---|---|---|
| `Gun_kwk37_l24` + `Muzzle_kwk37_l24` | slot gun, variant kwk37_l24, attach Turret, turret base | KwK 37 L/24 (stock): fat recoil sleeve 0.44 m out of the mantlet, thick jacket, thin last 0.24 m, no brake; muzzle 2.05 m from the ring |
| `Gun_kwk40_l43` + `Muzzle_kwk40_l43` | ... variant kwk40_l43 | KwK 40 L/43 with the single-chamber **ball brake** (F2 / early G): near-sphere 0.21 m (1.8x the tube), one horizontal slot each side; tube 10 % thinner than the L/48's; muzzle 3.80 m |
| `Gun_kwk40_l48` + `Muzzle_kwk40_l48` | ... variant kwk40_l48 | copy of the base gun (same content), double-baffle brake; muzzle 4.12 m |
| `Kit_track_links` | slot kit, variant track_links, attach Hull, for base | spare links in dark steel with rust horns (the base row is worn grey): +2 each end of the base glacis row, a full-width row of 13 on the upper glacis (over the brake hatches, two bars), 8 on the nose, 3 on the driver plate |
| `Kit_front_plates` | ... attach Hull | bolted plates over the base appliqué: nose (between the tow brackets, 35 mm) and 75 mm cheek plates either side of visor / MG ball (6 + 4 bolt heads, 7.5 cm proud of the appliqué) |
| `Kit_schuerzen_hull` | ... attach Hull | 5 plates per side (20 mm, bevelled, 28 mm gaps, cut front / rear corners, leaning out to 3.33 m at the top), one hanger strap over each plate top, rail, arms and braces; inner faces plain sand; camo 1.5x smaller than the hull's; crosses move onto the skirts |
| `Kit_schuerzen_turret` | ... attach Turret | 8 mm turret skirt open at the front, two-leaf doors opposite the side hatches, 3 supports per side; inner face plain sand, camo 1.3x smaller; "814" on its rear sides |

Gun nodes: origin on the trunnion, transform = pose in the Turret frame. The mantlet stays part of the base `Turret`
(it does not elevate in the base either), so a gun swap changes only the tube / sleeve / brake.

**Triangles** (Godot count, `check_variants.gd`; parts: L/24 gun 252, L/43 596, L/48 684, links 860, plates 188,
hull skirts 1,612, turret skirt 804):

| Gun | no kits | + front kit | + Schuerzen | all-on |
|---|---|---|---|---|
| L/24 | 12,354 | 13,250 | 14,770 | 15,666 |
| L/43 | 12,698 | 13,594 | 15,114 | 16,010 |
| L/48 (base) | 12,786 | 13,682 | 15,202 | 16,098 |

(Realism r2 base; front kit = links 764 (upper row 9 links, gaps over the brake cowls) + plates 132 without the
pyramid bolts.)

**Hit box** (data terms, measured on the kit meshes): Schuerzen: `shape.hull.width_m` 2.88 -> **3.33** (plates;
3.36 over the hanger straps); turret over the skirt 2.54 wide (2.60 with hinges), 3.03 long (1.14 ahead of the ring to 1.89
behind), centre 0.37 behind the ring: `shape.turret` width 2.0 -> **2.55**, length 2.7 -> **3.05**, `box_offset_m`
-0.35 -> **-0.37**; heights unchanged (skirt top 1.75 m hull, 2.27 m turret, both under the existing box tops). Front
kit: hull length unchanged (nose links end 2.91 m ahead of the centre, fender tip 2.96). Guns: `barrel_length_m`
2.05 / 3.80 / 4.12 and `height_m` 2.06 already match the models.

**References** (local only, `/data/art/cache/model_variants/pz4g/sources.txt`, proportions only):
L/24: Bundesarchiv Bild 146-1979Anh.-001-10 (Ausf. F1 side, CC BY-SA 3.0 de,
<https://commons.wikimedia.org/wiki/File:Bundesarchiv_Bild_146-1979Anh.-001-10,_Panzer_IV,_Ausf._F-1.jpg>);
L/43 ball brake: Bundesarchiv Bild 169-0084 (CC BY-SA 3.0 de,
<https://commons.wikimedia.org/wiki/File:Bundesarchiv_Bild_169-0084,_Russland,_Panzer_IV.jpg>), length checked on
the primary G drawing (drawn L/43 muzzle 3.65 vs data 3.70); Schuerzen: the H drawing
`/data/art/cache/pz4g/blueprints/ddb_pzkpfw_iv_ausf_h_1943.gif` (drawingdatabase, unknown, check; side / top / front,
~197 px/m) and Bundesarchiv Bild 101I-695-0406-03 (CC BY-SA 3.0 de,
<https://commons.wikimedia.org/wiki/File:Bundesarchiv_Bild_101I-695-0406-03,_Russland,_Panzer_IV_am_Waldrand.jpg>),
101I-700-0272-17A (rails without plates); front kit: Kubinka '432' (above). Ball vs double baffle on the L/43: both
are historical (the primary drawing shows a double-baffle L/43 = mid G); the ball brake is the F2 / early-G gun the
shop line (L/24 -> L/43 -> L/48) follows and reads different from the L/48 close up; at the game camera the length
(0.32 m) is the difference.

**Duplicate markings**: the base hull crosses sit behind the skirts (hidden); the base "814" on the bin sides sits
behind the turret skirt and only shows in slivers from above, so the skirt carries the readable number (kept). Hiding
base markings would need a Hull_ / Turret_ variant (not worth it).

**Critique log (variants)**

- Round 1 (fresh critic): L/24 yes, L/43 mostly, L/48 yes, front kit mostly (barely different from the base at the
  game camera), Schuerzen yes (style mostly), all-on yes. Fixed: L/43 brake a real near-sphere 1.8x the tube with one
  horizontal slot, tube 10 % thinner; skirt inner faces plain sand (were camo in shade: a dark cage from above),
  milder dark band on the turret skirt; kit links dark steel / rust and a second full-width row on the upper glacis;
  cheek plates 75 mm thick, 7.5 cm proud, bevelled, bolted (checked in the export); skirt plates 20 mm with bevel and
  edge highlight, one hanger strap per plate, 28 mm gaps; skirt camo scaled 1.5x (hull) / 1.3x (turret) smaller;
  L/24 sleeve thicker and longer. Markings: see above (no change).
- Round 2 (fresh critic): L/24 mostly (G mantlet on an F1 gun: a game shortcut), L/43 yes (real ball brake), L/48 yes,
  front kit mostly (dark link rows read at the game camera; cheek plates still hard to see), Schuerzen yes (style
  mostly), all-on yes. Remaining (not fixed, one fix round per task): L/43 and L/48 hard to tell apart at the game
  camera, turret skirt the brightest ring from above, cheek plates, turret number cut by the skirt edge, skirt camo /
  plate seams: [BUGS](../../BUGS.md) B055.

## Lessons from pz4h

1. Skirts hid everything that makes a Pz IV a Pz IV: the 8 small wheels in 4 bogies, the big sprocket, the return rollers
   and the toothed track edge. From the game camera the hull became a featureless slab.
2. The front had no stepped profile (vertical nose, nearly flat glacis, vertical driver plate with visor and ball MG);
   it read as a generic wedge.
3. The turret was a wide flat box with a skirt "crown" and a tiny cupola; the real one is narrow at the roof (1.5 m),
   sloped sides, a box mantlet in front and a big cupola bulging out of the rear plus a deep bin.
4. Proportions were invented: turret too far forward and too flat, superstructure too tall/plain, thin gun without the
   collar and double-baffle brake silhouette, no fender lines.
5. Spotty camo and big markings on plain boxes add noise instead of shape; shape must read before paint.

## Texture bake (2026-12-01)

Baked albedo / normal / ORM on one 2048² atlas for the family (`assets/textures/tanks/pz4g/`, material `pz4g_body`;
[ADR 0039](../../decisions/0039-baked-tank-textures.md), recipe in
[art_style](../../specs/art_style.md#texture-bake-2026-12-01)). Dunkelgelb with the spec's Olivgrün / Rotbraun patches (option: spray bands, `pz4g_albedo_camo.png`); the Jagdpanzer IV and Brummbär conversion parts share the atlas. Round 2 found the light paint went near-black in shade (deep-pocket AO + dark mud); the shared defaults now floor AO / cavity and use light dried mud. The builder's pixel-grid number geometry is removed by the bake; "814" is painted. Critic-expert: 3 rounds (reports in
`/data/art/work/panzer_lanes/tank_texture/critic_round*.md`). Evidence for David:
`/data/panzer_lanes/review/tank_texture_look_2026-12-01/` (A24). Rebake: `blender -b --factory-startup -P
assets/source/tanks/texture_bake.py -- --tank pz4g` after any builder run.

## Attached-details fix (2026-12-21)

David: the turret side escape doors floated (up to 166 mm of air behind the rear leaf). Rule:
[ADR 0072](../../decisions/0072-attached-details-rule.md).

**Cause: the shell, not the doors.** On `ddb_panzer.gif` (top view) the side plate folds just **ahead** of the door
(y -0.12), and the door lies on one flat plate that tapers ~15 deg inward back to y -0.87. The H drawing's top view and
the Latrun photo (`latrun4.jpg`) show the same. Our shell ran parallel to y -0.62 and turned in under the rear leaf.
Turret half width against the drawn outline (read off the drawing, about +-1 cm): up to 15.8 cm too wide beside the
door before (y -0.75, hinge included), within 1.1 cm now.

| Part | Before | After |
|---|---|---|
| Shell side fold (base) | y -0.62, half width 1.01 | y -0.12, half width 1.01 |
| Shell rear corner (base) | y -0.93, half width 0.72 | y -0.88, half width 0.805; rear plate y -0.98 at half width 0.56 |
| Shell roof corners | y -0.55 (half 0.727), y -0.80 (0.56) | y -0.11 (half 0.741), y -0.80 (0.540): solved so that the door plate is flat |
| Doors, frame, ports, hinges (both sides) | rot 25 deg tilt; y -0.115 to -0.795 (frame) | tilt 24.45, yaw 15.10 deg, on the door plate; centre y -0.458 (was -0.455) |
| Leaf / frame length | 0.32 each / 0.68 | 0.285 each / 0.61 (drawn: ~0.62 with the hinges); heights unchanged |
| Pistol ports | on the old corner, y -0.72 to -0.75 | on the rear corner plate, y -0.86 to -0.89, as drawn |
| `crew_hatch` (both) | flat, 0 -> 19 mm wedge at the front edge | tilted 3.08 deg to the roof, y 1.33 -> 1.297, seated |
| Jagdpanzer IV `jp_hatch_hinge` / `jp_cdr_periscope` | 20 mm above the roof / 2 cm over the lid's edge | extended down into the roof / moved 3.5 cm back onto the lid |

- **Data**: no change needed. The turret bounding box is identical (2.00 wide, y -1.815 to 0.970, top 2.625), and so
  are the CHECK lines. The plan is narrower only behind y -0.12, inside the data box.
- **Schuerzen kit**: not moved. Its doors (hull y -0.10 to -0.66) still face the side hatches, whose centre stayed put.
- **Checks**: `check_attached` all 14 turret `hatch_*` parts and both `crew_hatch` OK, 0.0 mm; `check_variants` 0 failures;
  `check_textures` 0; `check_weathering` and `validate_data` pass; base 12,786 triangles before the bake (unchanged);
  overlay p50 / p95 unchanged in all four views (the turret sides lie inside the hull outline there).
- **Left** (as before this fix): the rear hull cross crosses a 15 mm step, a bin latch covers 0.8 % of the rear "814",
  and the other `check_attached` FAIL / FREE parts (track links, skirt hangers, racks, muzzle brake ports). Old and new
  model against the same checker version: FAIL 116 -> 108, FREE 47 -> 47, no verdict got worse.
- The PNGs in this folder predate the fix and still show the old turret sides.

## Critique log

- **Round 1** (fresh-session critic, 2026-11-29): "partly, close to yes" (same family as the Kubinka '432' photo,
  proportions right). (1) road wheels too thick with dark wide tyres, read as car tyres; (2) tracks a smooth band, no
  link blocks, horns or sag; (3) bogies are slabs, return rollers almost invisible; (4) muzzle brake reads as a square
  box, mantlet a plain sleeve; (5) high-contrast camo blobs cut across edges, turret lost in the hull from above, side
  doors too small, bin slightly tall, barrel thin at the far view. Grousers / horns as static geometry accepted (known gap).
- **Round 2** (fresh-session critic): "Yes, mostly" (reads as a Pz IV, slightly simplified / toy-like; shape right).
  (1) tracks a thin smooth band with fine teeth: needs chunky alternating link blocks, guide horns, deeper sprocket
  teeth; (2) mantlet undersized and flat; (3) flat faces: bolts on the appliqué and plate edges, hatch hinges, 2-3x
  bevels, gunner's-side vision port only; (4) glacis spare links read as a radiator grille, brake hatch lids weak;
  (5) camo crosses the turret / hull boundary: medium hard-edged patches, darker turret base, lighter turret roof.
  Also: trim toward <= 10k triangles where the game camera can't see it.

- **Round 3** (fresh-session critic): "Yes - clearly reads as a Pz IV G in the reference style". One major: camo hides
  the turret outline and the turret / hull line from the game camera ("a camo lozenge with a stick" far out). Minor:
  turret soft / domed from above (bevels too round), cupola a stacked "wedding cake", plain wheel hubs, spare links and
  antenna not noticed.
- **Round 4** (artist, final polish): turret camo smaller / softer and offset, dark ring band and disc, lighter turret
  roof than hull roof, darker mantlet and gun (picked from a 5-variant test strip); turret bevel back to 0.022; cupola
  one cylinder with 5 vision blocks and a flat hatch (top 2.62); dark hub caps; spare links in worn-metal value with
  gaps and horns; 2 m rod antenna.
- **Round 4 final critic** (fresh session, on `final/`): "Yes. Clearly reads as a Pz IV G in the reference style,
  remaining points minor." Minor, ranked: (1) turret still blends into the hull at the gun-toward-camera heading
  (break the pattern at the ring / turret 5-10 % darker / stronger ring shadow; note round 3 asked for a lighter
  turret, so this is a judgement call for the in-game pass); (2) turret a bit boxy, mantlet block could be thinner;
  (3) road wheels pick up random camo colours (fixed tyre / hub colours wanted); (4) muzzle brake faceting reads
  square close up; (5) antenna a stray line in the game views. Not fixed (one fix round per task); filed in
  [BUGS](../../BUGS.md) B036-B038 (turret box offset: B018, fixed).
- **Polish** (pz4g-polish, 2026-11-30, after David's A4 changes): flat 10 deg turret front plate with 25 deg sloped
  sides and small corner cheeks (blueprint front / top view, `kubinka_mike02.jpg`); generic edge highlights in
  `build_tank.py` (bevel faces on convex edges map to lighter palette twins, `palette.json` `edge_wear`); approval
  light and a proposed in-game light ([Lighting](#lighting)); stronger turret base band; fixed running-gear colours
  (no camo), 1.4 m thinner antenna, 16-sided barrel and brake. 12,060 triangles.
- **Polish critic** (fresh session, on `polish/`): turret front **yes** (flat plate, sloped sides, matches the Kubinka
  front photo); edge lines clean close up but ~1 px at the game camera, where the **lighting** makes the plates read:
  clear with the proposed light, weak with the current game light; turret separation good at default zoom with the
  proposed light, acceptable far; with the current light still blends far out. No regressions (wheels better).
  Remaining: (1) adopt the in-game light (game/ task, B036); (2) camo busy at the far zoom; (3) mantlet a thin, nearly
  flush strip (raise it 3-4 cm, wider); (4) turret corner cheeks read as triangles at 3/4; (5) edge lines invisible at
  game zoom (brighten turret top edges only, if David wants them in game). (2)-(5) filed as B039.
- **Model realism round 1** (modeller, 2026-11-30): B053 bevels in the base build, spare road wheels and rack on the
  left fender, glacis brake cowls, fender flap hinges, rounder mantlet edges, weathering mask in the vertex alpha,
  64 px link track texture, darker turret Schuerzen (B055). 12,988 triangles. Waits for a fresh critic; see
  [Model realism](#model-realism-2026-11-30).
- **Model realism round 1 critic** (fresh session, `/data/art/work/panzer_lanes/model_realism/pz4g/critic_round1.md`):
  fix round (light). Identity, proportions, style yes; game camera mostly: the realism step barely shows at 100 px.
  Fix now: weathering balance (60 % preview washed out the camo and the turret / hull contrast; markings stuck on;
  muffler a new orange tin), fender equipment from the drawing, fund it by dropping the pyramid bolts and hidden
  bevels, script-check the turret Schuerzen against the spare-wheel rack. Taste for David: soft vs hard camo edges,
  dusty vs clean, dark vs muddy tyres.
- **Model realism round 2** (modeller, 2026-12-01): all of the fix-now list (see [Model realism](#model-realism-2026-11-30));
  12,786 triangles. Notek left out (David via the orchestrator). Waits for a fresh critic.
- **Model realism round 2 critic** (critic-expert, `critic_round2.md`): ready for David. Fixed before the commit
  (no further round): the hull Schuerzen hanger arm / brace on the left moved into the V between the spare wheels
  (y -0.09, brace on the rack plate's top edge; the right one stays at y +0.05); the upper link row of the track-links
  kit leaves a gap over each brake cowl (links at 0, +-0.14, +-0.28, +-0.42, +-0.80; 13 -> 9 links); left jack block
  3 cm back, left jack 10 cm forward (3 cm still met the front-plates cheek plate). `critic_r2/overlap.py ... kits`:
  none of these left; what remains is the same plate-on-plate contact the approved kits had plus the antenna trough
  under the right hanger arms and the antenna in the turret skirt's sweep (known gaps). The shader grain finding
  (fix now 3) is for the shader, not the model.

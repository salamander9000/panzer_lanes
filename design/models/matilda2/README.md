# matilda2
- Date: 2026-12-01
- Made by: modeller (B) for models-t1
- What: Matilda II (A12, Infantry Tank Mk II) Mk III / IV with the QF 2-pdr, reference-driven model built with the
  blueprint-plane method: `assets/models/tanks/matilda2.glb`; variants `matilda2_variants.glb` (2-pdr, 3-inch CS)
- Source / licence: own work; references linked only, never committed
- Status: pending David (critic-expert round 2: ready for David after a touch-up; touch-up done)

**For David**: `/data/panzer_lanes/review/models_t1_2026-12-01/30_matilda2_vs_photos.png`,
`31_matilda2_game_view.png`, `32_matilda2_variants.png`, `33_matilda2_overlay.png`; the questions for him are under
[Taste for David](#taste-for-david). Earlier rounds: `/data/art/work/panzer_lanes/models_t1/matilda2/round1/`,
`round2/`, `round3/` (final).

## Look at these first (model only; the repo is public, so no third-party image is embedded)

1. `game_view_default.png`: follow camera pitch 55 deg, fov 40, 103 m, 2560x1440 native pixels (hull 96-114 px),
   recommended in-game light, 4 headings; matilda2 beside pz4g and m4_75 at the same scale.
2. `game_view_far.png`: 155 m (~200 m across), hull 64-76 px.
3. `closeup_front34.png`, `closeup_rear34.png` (approval light).
4. `variants_closeup.png`, `variants_game_view.png`: 2-pdr vs 3-inch CS.
5. `blueprint_overlay.png`: orthographic side / front / rear / top with the measured heights and stations (the
   version over the drawing: `33_matilda2_overlay.png` in the review folder, scratch / review only; every image in this
   folder is our own render, no drawing or photo pixels).

Style target: [design/concepts/tank_style](../../concepts/tank_style/README.md); sister models: [pz4g](../pz4g/README.md),
[m4_75](../m4_75/README.md).

## Mark modelled

**Mk III / IV** (twin Leyland diesels; the most numerous marks): exhaust pipes along **both** sides of the engine deck
(the Leyland arrangement; the AEC Mk II / IIA had one), Besa coax, no turret signal lamp (deleted on the Mk IV).
The primary drawing is titled "Mk IIA" but draws the twin-pipe Leyland deck, so it was used for the hull and turret;
the Mk III-labelled drawingdatabase sheet agrees in layout.

Modelled: armoured side skirts with five mud chutes each (the first one longer), lower access panels with hinge lugs,
cast front skirt caps over the idlers, the track's front run under the caps and the rear run round the sprocket,
the lower rims of the ten small road wheels (five bogies of two) and the jockey wheel under the skirts; cast rounded
nose with tow shackles and headlamps, glacis up to the driver's visor, superstructure with 30 deg sides and angled
front corners and a ledge along the skirt top, the raised driver's plate on the glacis, spare track links and lockers
on the front mudguards; engine deck with the front louvre group (7 slats), the rear louvre group on the sloped deck
(12 slats), long lockers on the pannier tops, two exhaust pipes along the deck sides and down the rear corners into the
two strapped silencers on the lower rear plate (Latrun); cast turret with the flared base, front bulging and its
corners rounded in plan, rounded cast cheeks round the mantlet recess, full rounded rear, commander's cupola left rear,
loader's hatch, periscopes, a lifting lug (left), two smoke dischargers on the right, rear bin (right) and tube (left),
aerial; Allied white stars on the glacis, the skirt front sections and both turret sides.

**Deviations / choices**:
- **Rear auxiliary fuel tank dropped** (round 2, critic): both drawings show a drum on brackets across the top of the
  rear. It is the Matilda's auxiliary fuel tank (35.9 gal, Fletcher 1994 via Wikipedia "Matilda II"; critic-expert's
  identification: in the rear drawing the exhausts pass it on the way down to the lower silencers), not an exhaust
  part, and no photographed Mk III / IV museum tank carries it (Latrun, Kubinka, Borden, Bovington, IWM). The exhausts
  run down the rear corners into the two lower silencers as on the Latrun tank. **Question for David**: leave it off,
  or add it later as an optional kit (round 1 geometry: centre y -2.98 h 1.49, r 0.205, x +-0.58).
- **Allied white star** (orchestrator decision, round 2; **question for David**): British tanks carried the white
  star in 1944 and it gives the same Allied read as the m4_75. 0.50 m on the glacis, 0.36 m on the skirt front
  sections under the long mud chute (y +1.70, h 0.46), 0.32 m on the turret sides. Set in one place for every British tank: `specs/uk_scheme.json` `mark`
  (`null` = no marks); positions in the tank spec. No census numbers or unit signs (would not read at the game camera).
- Rivets and bolt rows left out (style rule).

## References

All files in `/data/art/cache/matilda2/` (outside git). Proportions only; never traced mesh-for-mesh or shipped.

**Primary drawing**: `blueprints/tb_71892.png`, 2201x3096 4-view (left side, front, rear, top), the-blueprints.com id
71892 "A12 Matilda Mk.II Infantry Tank Mk.IIA", sent in by Dr Dan Saranga; author and licence: unknown, check.
<https://www.the-blueprints.com/blueprints/tanks/tanks-a/71892/view/a12_matilda_mkii_infantry_tank_mkiia/>

- CS gun: `blueprints/tb_74991.png` (2376x3131, id 74991 "A12 Matilda Mk.II CS Infantry Tank", same hand; unknown,
  check), <https://www.the-blueprints.com/blueprints/tanks/tanks-a/74991/view/a12_matilda_mkii_cs_infantry_tank/>
- Cross-checks: `blueprints/ddb_matilda_10.jpg` (790x1076, "Tank Infantry Mk II Matilda III", M1:35, Russian magazine
  sheet, <https://drawingdatabase.com/matilda-ii/>; unknown, check), the-blueprints 69445 / 69446 (Mk IV, other hand) /
  71891 / 74990 (`blueprints/tb_*.png`).
- Published: length 5.61 m (18 ft 5 in), width 2.59 m (8 ft 6 in), height 2.51 m (8 ft 3 in) (Wikipedia "Matilda II",
  The Tank Museum); track 14 in.

**Drawing scale**: side view nose (cap) .. hull rear 1919 px = 5.61 m -> **342.1 px/m**; at that scale ground ..
cupola top = 2.505 m (published 2.51): isotropic on length and height. The top view is 2.3 % narrower than its own
length scale would make it 2.65 m wide, the front / rear views are stretched sideways on the sheet (945 / 931 px over
the skirts), so the top view was resampled across to 2.59 m (349.8 px/m) and the front / rear views to 2.59 m across
and 2.505 m up (`blueprints/views/{side,top,front,rear}.png`, `views.json`; tool
`/data/art/work/panzer_lanes/models_t1/matilda2/tools/views.py`). Over the tracks the drawing measures ~5.80 m (5.91 as built with the chunky links) and
over the rear drum 6.06 m: the published 5.61 is the hull (nose cap .. rear plate). The top view's turret, mantlet
and gun sit ~0.1-0.2 m further forward than in the side view; the side view (isotropic, checked) was used for every
longitudinal turret / gun position.

**Photos** (`photos/`, Wikimedia Commons, `photos/sources.json`):

- `kub_cs_wilson1.jpg`, `kub_cs_wilson2.jpg`: A12 Matilda Mk III CS '20', Patriot Museum Kubinka, Alan Wilson,
  CC BY-SA 2.0, <https://commons.wikimedia.org/wiki/File:A12_Matilda_Mk.IIICS_%E2%80%9820%E2%80%99_-_Patriot_Museum,_Kubinka_(37682478734).jpg>
  (and ...37682485674)
- `borden1.jpg`, `borden2.jpg`: Matilda II, Base Borden Military Museum, JustSomePics, CC BY-SA 4.0,
  <https://commons.wikimedia.org/wiki/File:Matilda_II_Base_Borden_Military_Museum_1.jpg>
- `latrun1.jpg`, `latrun2.jpg`, `latrun3.jpg`: Matilda at Latrun, Bukvoed, CC BY 2.5,
  <https://commons.wikimedia.org/wiki/File:Matilda-latrun-1.jpg> (-2, -3)
- `iwm_mk4_1.jpg`, `iwm_mk4_2.jpg`: Matilda IV, Imperial War Museum, Panhard, CC BY 2.5,
  <https://commons.wikimedia.org/wiki/File:Matilda_IV_Tank_Imperial_War_Museum_London_1.jpg>; `iwm_mk4_3.jpg` (Fat yankey, CC BY-SA 2.5)
- `bov_mk2a_wilson.jpg` (Hugh Llewelyn, CC BY-SA 2.0), `bov_golden_miller.jpg` (Andrew Skudder, CC BY-SA 2.0),
  `bov_191.jpg` (Hohum, CC BY-SA 3.0), `kub_cs_3.jpg` (Hornet Driver, CC BY-SA 3.0), `kub_cs_4.jpg` (Mike1979 Russia,
  CC BY-SA 3.0), `puckapunyal_cs.jpg` (Bukvoed, CC BY 2.5); URLs in `sources.json`.

## Measured dimensions

From the primary drawing (side view unless noted). y = metres forward of the hull centre (midpoint of nose .. hull
rear), h = height above ground. Reading accuracy about +-3 cm; "est." = not drawn directly, inferred.

| Item | Value (m) |
|---|---|
| Hull (nose cap .. rear plate) | 5.61 (y +2.805 / -2.805); over the tracks 5.91 (track +2.85 / -3.06 as built), over the drawn rear fuel tank 6.06 |
| Width over the skirts | 2.59 (skirt plates x +-1.235..1.295; top / front views, resampled) |
| Skirts | bottom h 0.215, top h 1.20 (rising from the cap top h 1.01 at y +2.57), rear end cut y -2.83 h 1.00 |
| Mud chutes | y +1.74..+0.86 (long one), +0.71..+0.12, -0.04..-0.63, -0.78..-1.37, -1.52..-2.09; h 0.66..0.94 (photos: openings in the upper part of the skirt) |
| Skirt caps | y +2.42..+2.805, h 0.63..1.01, x 0.80..1.295 (front view) |
| Superstructure | sides 30-34 deg from (x 1.295, h 1.20) to the roof edge (x 1.10, h 1.50) (rear / front views); front corners angled in plan from (x 1.25, y +0.85) to (x 0.63, y +1.65) (top view); roof h 1.52 |
| Glacis / nose | roof front edge y +1.72 h 1.40 (top view / side view diagonal), glacis down to h 1.02 at y +2.55 (~65 deg), rounded nose to y +2.62, belly h 0.40 (est., photos) |
| Engine deck | h 1.52 to y -1.55, rear deck sloping 15 deg to h 1.20 at y -2.76; louvres y -0.75..-1.45 and -1.60..-2.45 (top view) |
| Rear auxiliary fuel tank (drawn, dropped in round 2) | centre y -2.98 h 1.49, r 0.205, x +-0.58 (side / top / rear views) |
| Turret ring | centre y **+0.17** (centre of the rounded turret rear; turret base mid-point +0.18), h **1.52** (hull roof) |
| Turret | base y +0.92 .. -0.69, flared base half-width 0.86 (h 1.53) -> walls +-0.72 from h 1.85 (front / rear views); front plate y +0.92 (base) .. +0.83 (roof), half-width 0.52; roof h 2.245; cupola top h 2.505 (published height 2.51) |
| Mantlet / cheeks | cast cheeks and inner mantlet block to y +1.16 at the gun axis (side view); recess x +-0.38, h 1.70..2.12 (front view) |
| Gun axis | h **1.88** (side view 1.876, CS drawing 1.878; the front view reads 1.95, that view runs high) |
| 2-pdr muzzle | y **+2.54** (0.27 m behind the nose) -> ring-to-muzzle **2.37**; tube d 0.09-0.11 drawn, collar at the muzzle |
| 3-inch CS muzzle | y **+2.505** (CS drawing: 0.30 m behind the nose) -> ring-to-muzzle **2.335**; plain tube d 0.10 drawn |
| Road wheels | d 0.36, centres h 0.245, y +1.45, +1.06, +0.69, +0.32, -0.05, -0.41, -0.78, -1.18, -1.55, -1.93 (only the lower rims show below the skirts) |
| Jockey / idler / sprocket | jockey y +1.86 h 0.31 d 0.38 (est.); idler y +2.53 h 0.70 d 0.42 under the cap; sprocket y -2.72 h 0.68 pitch d 0.44 |
| Track | 0.38 wide (front view 0.39; published 14 in), top run on skids at h ~0.90-0.97 (seen through the mud chutes) |

## Modelling method (as applied)

1. The 4-view was cut into side / top / front / rear views at 342 px/m with origin = hull centre on the ground
   (`views.py`), metric grid crops of every region (`grid.py`) for reading coordinates.
2. Parts placed top view first, then side, then front / rear, written by the scratch generator
   `/data/art/work/panzer_lanes/models_t1/matilda2/tools/make_spec.py` into `assets/source/tanks/specs/matilda2.json`
   (side profiles extruded across X, convex hulls of explicit points for the superstructure and the turret shell,
   boxes on sloped plates, lathes) and `matilda2_variants.json`.
3. `assets/source/tanks/build_matilda2.py` (+ `uk_common.py`) builds the glbs headless and deterministically.
4. Overlay check every round: orthographic Workbench renders at the view scale over the drawing, distance from every
   silhouette-edge pixel to the nearest drawn line (`render_ortho.py`, `overlay.py`). Round 2: side p50 0.9 / p95
   11.4 cm, top 2.3 / 17.5, front 0.6 / 4.4, rear 1.2 / 6.1 (round 1: 0.9 / 9.9, 0.9 / 17.5, 0.6 / 4.1, 0.9 / 6.1). Side
   p95 = the dropped rear drum (drawn, not modelled), aerial bracket and turret-rear fittings drawn differently, the
   rounder turret front; top p50 / p95 = the drum outline and the top view's turret / mantlet / gun drawn ~0.15 m
   further forward than in the side view (the side view was followed). Not covered by a drawing: the nose below the skirt caps (photos),
   the lower silencers' exact shape (Latrun photo).

## Drawing vs data (the drawing wins; data follow-up for the orchestrator)

`data/tanks/allies/matilda2.json` shape values are estimates (B108). CHECK lines of the build:

| Value | Measured (drawing / model) | Data | Diff |
|---|---|---|---|
| hull length_m | 5.61 (over the tracks 5.91) | 5.61 | 0 |
| hull width_m | 2.59 | 2.59 | 0 |
| hull height_m (roof) | **1.52** | 1.85 | -0.33 |
| turret ring_height_m | **1.52** | 1.85 | -0.33 |
| turret pivot_offset_m | **0.17** | 0.20 | -0.03 |
| turret length_m | **1.85** (y -0.69 .. +1.16 incl. cheeks / mantlet) | 1.95 | -0.10 |
| turret width_m | **1.71** (flared base; walls 1.44) | 1.85 | -0.14 |
| turret height_m (roof above the ring) | **0.725** (cupola top 0.985) | 0.66 | +0.065 |
| turret box_offset_m | **+0.07** | +0.10 | -0.03 |
| muzzle height_m | **1.88** | 2.10 | -0.22 |
| barrel_length_m 2-pdr (ring-to-muzzle) | **2.37** | 2.70 | -0.33 |
| barrel_length_m 3-inch CS | **2.335** | 2.0 (cs_3in configuration shape) | +0.335 |

Notes: the CS tube is as long as the 2-pdr outside the mantlet on both the CS drawing and the Kubinka photos (the
howitzer's 1.9 m bore starts further forward than the 2-pdr's 2.08 m); `data/guns/qf3in_how.json` has no
`barrel_length_m`, so check_variants falls back to the tank's 2.7.

## Godot check

`godot --headless --path . --import`, then `check_variants.gd -- matilda2`:

- with `data/tanks/allies/matilda2.json`: 2 combinations, **2 FAIL**, only on the data ring (h 1.85, pivot 0.20 vs
  model 1.52 / 0.17) and barrel (2.70 vs 2.37 / 2.335);
- with the measured values (`--data /data/art/work/panzer_lanes/models_t1/matilda2/matilda2_measured_data.json`, a
  scratch copy of the data file with the table above, `--proposal res://assets/source/tanks/specs/matilda2_variants.json`):
  **2 / 2 ok** (node contract, ring, muzzle 2.370 / 2.335).

Node contract: Hull > Turret (1.52, ring y 0.17 -> Godot z -0.17) > Gun (trunnion y 0.95, h 1.88) > Muzzle;
TrackL / TrackR (`tank_track`), WheelsL / WheelsR under Hull; `.glb.import` files map `tank_palette` / `tank_track`
to the shared materials. Two builds are byte-identical (base and variants).

## Triangles

| Node | Round 1 | Round 2 | Final (touch-up) |
|---|---|---|---|
| Hull | 4,828 | 4,928 (drum out; stars, ledge, driver's plate in) | 5,048 (mud-chute plates) |
| Turret | 1,160 | 1,368 (rounded front, cheeks, stars) | 1,368 |
| Gun (2-pdr, base) / Gun_qf3in_how | 404 / 356 | 404 / 384 | 404 / 384 |
| TrackL / TrackR | 1,128 each | 1,128 each | 1,128 each |
| WheelsL / WheelsR | 1,064 each | 1,064 each | 1,064 each |
| **Total** 2-pdr (gun_40) / 3-inch CS (cs_3in) | **10,776** / **10,728** | **11,084** / **11,064** | **11,204** / **11,184** (unchanged by the realism pass) |

The skirts hide most of the running gear: wheels are 2-ring lathes (only the lower rims show), no bogies, no return
rollers; the budget goes to the skirt pieces (openings, bevels), louvres and the turret.

## Paint and readability

- **British scheme: SCC 2 Service Colour Brown, plain** (UK basic colour 1941-44; decision for models-t1, 2026-12-01):
  `uk_scc2` (100, 80, 58), `uk_scc2_dark` (70, 56, 41: hatches, periscopes, exhausts, cupola lid, shackles),
  `uk_scc2_worn` (132, 110, 82: worn edges on the castings: nose, skirt caps, superstructure, turret, cheeks, mantlet),
  `uk_scc2_light` (158, 136, 102: dusty gun tubes, round 2), palette cells 26-29 (edge-wear twins 58-61). **One place to change**: `assets/source/tanks/specs/uk_scheme.json`
  (also used by the Crusader). David may switch to Caunter / Light Stone desert or SCC 15 olive drab: add the
  swatches (and a camo pattern for Caunter) to `palette.json`, change the names in `uk_scheme.json`, rebuild.
- At the game camera the nations read apart by hue: warm SCC 2 brown vs dunkelgelb camo (pz4g) vs greenish olive drab
  (m4_75) (`game_view_default.png`, `game_view_far.png`).
- Vertex-colour value contrast: dark ring band and turret collar, turret walls x0.86 vs roof, hull sides x0.84 vs
  tops, hull roof x0.9, engine deck a further x0.9 behind the turret (round 2), running gear x0.8.
- **Gun read** (round 2, game-camera exception): the tube is painted `uk_scc2_light` (a dusty barrel), so the short
  gun reads as a light line over the brown glacis at every heading and at far zoom (round 1's dark x0.52 gun merged
  with the turret shadow). Gun length unchanged.
- Nation read: hue (SCC 2 brown vs pz4g dunkelgelb camo vs m4_75 olive drab) plus the Allied white stars.

**Realism pass** (2026-12-01, [art_style "Realism pass"](../../specs/art_style.md), [ADR 0035](../../decisions/0035-shared-tank-surface-shader.md)):
- Opted in: `paint.weathering` (dust / mud mask baked into COLOR_0 alpha by `build_tank.finalize`, base and variants;
  `Gun_*` weather as `Gun`). One override of the palette defaults: the high mud band ends at 1.05 m instead of 1.3 m,
  because the Matilda's armoured skirts reach 1.2 m and would otherwise be mud-tinted almost to the top, which turned
  the SCC 2 brown into the grey-tan of the dust at the game camera. `check_weathering.gd`: Hull alpha mean 0.63 (mask
  0.37), Turret 0.90, Gun 0.94, tracks 0.35, wheels 0.38 (pz4g: Hull 0.77, Turret 0.89, tracks 0.36).
- Exhaust pipes and the two lower silencers in `exhaust_rust` (palette 92).
- Thin-part rule in `uk_common.build_part` (inherited by the Crusader): no edge wear on parts thinner than 5 cm
  (skirt lugs, ledge, spare links, hatches, periscopes, coax, aerial ...) or with `edge_wear: false`; bevels keep
  their normals updated first (B053 was already handled); `bevel_skip` supported.
- Link track texture and the shared `tank_surface.gdshader` come through the `.glb.import` material mapping.
- Game camera with the Blender weathering preview (`render_views.py --weathering preview`, a hint only; the game
  shader caps dust lower): the dusty SCC 2 still reads apart from the dunkelgelb pz4g (darker, uniform, no camo);
  against the m4_75 olive drab the hue gap is smaller (warm grey-brown vs grey-olive) and the stars are shared, so
  the turret / hull shape carries that pair.
- Edge highlights: the shared edge-wear twins on bevelled plates, `uk_scc2_worn` on the castings, 15 % broken.

## Variants (ADR 0025)

`matilda2_variants.glb`: `Gun_qf2_40` (+ `Muzzle_qf2_40`, extras slot gun, variant qf2_40, attach Turret, turret base,
base true; same build step as the base `Gun`) and `Gun_qf3in_how` (+ `Muzzle_qf3in_how`). No Turret_ / Hull_ nodes:
the CS used the same turret. Each Gun_ node carries its own inner mantlet block, gun boss, coax Besa and sight
aperture (they elevate together, as on the real tank).

- **2-pdr** (gun_40, base): slim tapering tube with sleeve steps, light tube, pale `metal_worn` muzzle collar and face;
  muzzle 2.37 from the ring.
- **3-inch CS** (cs_3in): fat plain tube (~2x the drawn diameter, r 0.10) with a dark muzzle swell (r 0.122) and a wide
  dark bore, bigger gun boss; same inner mantlet, coax and sight as the Kubinka Mk III CS photos show; muzzle 2.335
  from the ring (CS drawing).
- Game-camera exceptions (noted in the spec `_doc` of each gun): tube radii (2-pdr ~+40 %, CS ~+100 % over the
  drawn tubes) and the muzzle-end value (pale 2-pdr tip vs dark CS swell and bore). Round 2: at the default zoom the CS
  reads as a fat tube with a dark end and the 2-pdr as a thin line with a pale tip at all four headings
  (`variants_game_view.png`).

Gun ids are mapped once in `specs/matilda2.json` `gun_ids` (`base` -> `qf2_40`, `cs` -> `qf3in_how`).

## Gun clearance over the hull (round 2, `tools/clearance.py`: vertical gap from every gun vertex to the hull top)

| Gun | Turret 180 (straight back) | Turret 160 (over an exhaust pipe) | Turret 90-140 |
|---|---|---|---|
| 2-pdr | clears -15 (1 cm at -15) | touches the pipe from **-11** | clears -15 (12-21 cm) |
| 3-inch CS | touches the rear louvres from **-13** | touches the pipe from **-9** | clears -15 (16 cm) |

Data / game follow-up (B019 equivalent): over the rear arc (turret beyond ~150 deg) depression should stop at about
-8 deg for both guns (the data has -15 for the 2-pdr). Model not changed.

## Known gaps (final)

- Glacis side plates, the two ribbed locker lids beside the nose, handrails, tow cable, tools, census numbers / unit
  signs not modelled; the driver's hood is a flat slab.
- Mud chutes are square-cornered (the real ones have rounded corners); a dark sloped chute plate sits inside each.
- Turret roof rear corners 5-7 cm squarer than the drawn roof circle; flanks smooth (see Taste).
- Track links are static geometry (texture scroll in game, like pz4g); idler and jockey are plain discs; the front
  track run under the caps stays in shadow.
- One flat brown apart from tone steps (taste: a desert scheme or camo would raise the density).
- Drawing licence "unknown, check": sheet 33 (overlay on the drawing) stays in scratch / review.

## Rebuild

```bash
python3 /data/art/work/panzer_lanes/models_t1/matilda2/tools/make_spec.py      # scratch generator -> specs
blender -b --factory-startup -P assets/source/tanks/build_matilda2.py -- --spec assets/source/tanks/specs/matilda2.json \
    --out assets/models/tanks/matilda2.glb [--blend x.blend] [--strict] [--data <tank data json>]
blender -b --factory-startup -P assets/source/tanks/build_matilda2.py -- --spec assets/source/tanks/specs/matilda2.json \
    --variants assets/source/tanks/specs/matilda2_variants.json --out assets/models/tanks/matilda2_variants.glb
godot --headless --path . --import
godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- matilda2 \
    [--data <measured data json> --proposal res://assets/source/tanks/specs/matilda2_variants.json]
```

Review renders and sheets: `/data/art/work/panzer_lanes/models_t1/matilda2/tools/` (`views.py`, `grid.py`,
`pxcrop.py`, `render_ortho.py`, `overlay.py`, `lineup.py` (game-camera lineups), `sheet_photos.py`, `sheets.py`,
`round.sh`, `fetch_commons.py`); work dir, not in git.

## Critique log

- **Round 1** (modeller, 2026-12-01): first build from the drawing. **Critic**: fix round. Identity yes (2-pdr),
  mostly (CS); proportions very good (side p50 0.9 / p95 9.9 cm); style mostly (lower density than pz4g / m4_75).
  Fix now: (1) 2-pdr and CS identical from the top-down game camera; (2) the gun has no value / length read at the
  game camera; (3) drop the rear-top drum (on no museum Mk III / IV), pipes down the rear corners; (4) turret faceted
  and boxy against the cast turret. Plus (orchestrator) a nation read: the Allied white star. Backlog: skirt-top seam
  reads as a gap, plain glacis, tone steps, gun depression over the rear, drawing licence.
- **Round 2** (modeller): CS tube ~2x the drawn diameter with a dark muzzle swell and bore, 2-pdr slim with a pale
  collar / face; gun tubes in `uk_scc2_light` (no dark gun shade); rear drum and its brackets removed, exhausts down
  the rear corners into the lower silencers; turret front bulging and its corners rounded in plan (4 segments), cheeks
  rounded (convex hull of 4 pulled-back profiles), thinner bevels (0.012 / 0.01); Allied white stars (glacis, skirts,
  turret sides) from `uk_scheme.json` `mark`; skirt-top ledge, raised driver's plate, engine deck a tone darker; the
  right lifting lug removed (smoke dischargers there). Gun clearance measured (table above). Overlay side 0.9 / 11.4,
  top 2.3 / 17.5, front 0.6 / 4.4, rear 1.2 / 6.1 cm (the drawing's drum is no longer matched). check_variants:
  data 2 FAIL (ring / barrel, as round 1), measured 2 / 2 ok; two builds byte-identical; 11,084 / 11,064 triangles.
  **Critic-expert**: ready for David after a touch-up (both guns). Identity yes, proportions very good, style
  mostly-to-yes; the gun reads at every heading, the variants read apart from the top-down camera, round 1's four
  findings resolved. Touch-up: skirt stars hung off the skirt's lower front edge; green ground showed through the end
  mud chutes at 3/4 views; the dropped drum is the auxiliary fuel tank (README wording). Backlog: square chute
  corners, glacis locker lids / flat driver's hood, turret roof rear corners squarer than drawn.
- **Touch-up** (modeller, final, no further critic round): skirt stars moved fully onto the plate (centre y +1.70,
  h 0.46, mirrored); a dark sloped chute plate inside each mud chute (lower lip up and in to the hull side, `grille`);
  README: auxiliary fuel tank. check_variants: data 2 FAIL (ring / barrel only, as before), measured 2 / 2 ok; two
  builds byte-identical; 11,204 / 11,184 triangles; overlay unchanged (side 0.9 / 11.4, top 2.3 / 17.5, front
  0.6 / 4.4, rear 1.2 / 6.1 cm).

- **Realism pass** (modeller, after the rebase onto model-realism; no critic round): weathering opted in (base and
  variants, high mud band to 1.05 m), exhausts / silencers in `exhaust_rust`, no edge wear under 5 cm; renders and
  review sheets 30-33 redone with the weathering preview. check_weathering ok; check_variants data 2 FAIL (ring /
  barrel only), measured 2 / 2 ok; two builds byte-identical; triangles unchanged.

## Taste for David

- **CS tube at twice the real diameter** (a game-camera exception): close up a stovepipe; the real CS tube is as slim
  as the 2-pdr. It is what tells the two apart from above. Keep, or thinner and accept a weaker variant read.
- **Light "dusty" barrels** (`uk_scc2_light`): read from above, look like a differently painted gun close up.
- **Allied white star on a Matilda** and where (glacis, skirt front sections, turret sides); the glacis star does the
  work at the game camera. Set in `specs/uk_scheme.json` `mark` (`null` = off).
- **Turret flanks**: round 1's critic asked for curved flanks; round 2's critic-expert notes the photos show flat flank
  facets with a hard bolted front corner (round only at the rear and the cheeks). The model keeps rounded cheeks and
  smooth flanks as a middle; this partly reverses round 1, so it is David's call.
- **Paint**: plain SCC 2 brown, or Caunter / Light Stone desert or SCC 15 olive drab (`uk_scheme.json`).
- **Rear auxiliary fuel tank**: leave off, or later as an optional kit.

## Texture bake (2026-12-02, texture-rollout)

Baked, painted, weathered textures as pz4g / m4_75 ([ADR 0039](../../decisions/0039-baked-tank-textures.md), recipe
[TEXTURE_GUIDE](../../process/TEXTURE_GUIDE.md)), base and every variant part in one 2048² atlas
(`assets/textures/tanks/matilda2/`, `assets/source/tanks/bake/matilda2.json`). British SCC 2 (`base_swatch` uk_scc2, tones `uk_scc2` [110,82,52], `_dark` [76,56,36], `_light` [164,142,106] for the gun tubes), white stars painted in; camo option SCC 14 blue-black patches (off, threshold 0.455); cast turret and hull nose (`cast`). Edge wear thin and broken toward a lighter SCC 2 tan (critic t1: was a cream band). Mud band for the low deck: `mud_z` [0.4, 1.0], `splash_z` 1.3, `film.z` [0.4, 1.3]. 156 px/m. On screen (123,103,82), hue 31. Tris 11204 -> 11044 (CS 11184 -> 11024). check_textures 0 failures (16.0 MB VRAM,
21.3 with the camo albedo; 7-9 draw calls), check_variants unchanged. Review: `review/texture_rollout_2026-12-02/` `22_matilda2_closeup.png`, `62_matilda2_camo.png`.

## Attached-details fix (2026-12-21)

Rule: MODEL_GUIDE 2 rule 19 / ADR 0072. Seats only, no change to the armour, gun or running gear; re-baked. Coordinates
are spec metres (x right, y forward, z up).

- `turret_bin`: (0.52, -0.48, 2.10) square to the hull with an open corner -> (0.604, -0.434, 2.075) turned 45 deg, tangent to the
  round wall (71892 top view draws it tangent, at x 0.65, y -0.36). Same size, no bracket needed.
- Also: `driver_periscope` z 1.54 -> 1.461 (stood 7.5 cm above the roof); three `spare_link`s per side 2 cm down onto the guard.
- Left: `mud_chute_recess` reads FREE (a dark recess plate behind the skirt opening).

`check_attached` matilda2: FAIL 4 -> 3, FREE 9 -> 2 (rest = fleet backlog, not touched). `check_textures`, `check_weathering`: 0 failures. `check_variants`: the failure on `qf6_57` (in `data/`, no mesh yet) is the same with the old glb.
Before / after close-ups (scratch): `/data/art/work/panzer_lanes/attached_details/fleet/matilda2/`. Waits for a fresh critic.

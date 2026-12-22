# m24
- Date: 2026-12-01
- Made by: modeller for models-t2 (round 2; critic round 1: ready for David)
- What: Light Tank M24 Chaffee (1944-45 production), reference-driven model built with the blueprint-plane method:
  `assets/models/tanks/m24.glb` (75 mm Gun M6 in the M64 mount, data gun `m3_75`) + `m24_variants.glb` (`Hull_m24`,
  `Turret_m24`, `Gun_m3_75`, all `base`: one configuration today)
- Source / licence: own work; references linked only, never committed
- Status: round 2 done (critic S3 items fixed), for David: `/data/panzer_lanes/review/models_t2_2026-12-01/40_m24_vs_photos.png`, `41_m24_game_camera.png`, `42_m24_closeups.png`

## Look at these first (model only; the repo is public, so no third-party image is embedded)

1. `compare_photos.png`: the model at the photo angles (Bovington "Hemlock III" front 3/4 and side, Gary Todd
   front-right, R.O.C. Marine Corps rear). The side-by-side sheet with the photos is in the critic pack.
2. `game_view_default.png` (103 m, hull ~85-97 px at 2560x1440) and `game_view_far.png` (155 m, ~56-65 px), in-game
   light, native crops and 2x.
3. `closeup_front34.png`, `closeup_rear34.png`, `closeup_side.png`, `closeup_top.png` (approval light).
4. `lineup.png`: m4_75 (Sherman 75) | m24 | stuart (37) at the same scale, 3/4, side and game camera: the M24's 75
   against the Sherman's 75 and the Stuart's 37.
5. `poses.png` (turret / gun extremes), `blueprint_ortho.png` (orthographic views at the drawing scale; the overlay on
   the drawing is in the critic pack only).

## Variant and production standard

**M24, 1944-45 production as fielded in Europe**: welded rolled-plate hull (Hunnicutt: "Hull, rolled homogeneous
steel; welded assembly"), cast gun shield and cast turret front, rolled turret sides and rear (right side 25 deg,
left 20 deg), 60 deg glacis with the bolted hexagonal transmission access plate, 45 deg lower front plate with the
bolted final-drive bars, commander's vision cupola on the left, loader's hatch on the right, bow .30 in a ball mount
(right), .50 M2HB on the post mount at the turret rear, T85E1 rubber chevron track (as drawn; T72 steel on early
tanks).

- **No sandshields** (state choice, as the Stuart): the drawing has them, the museum tanks (Bovington "Hemlock III",
  Gary Todd's, the R.O.C. Marine Corps tank) and the Dec 1944 Signal Corps photo do not. Without them the five
  road wheels, the return rollers and the track top run read from the side. The fenders and their outer rail stay.
- **Gun**: the 75 mm Gun M6 has **no muzzle brake** (Hunnicutt, "Additional length, muzzle brake: None (M6)"); the
  M17 is the variant with the M5 brake. Museum tubes show a short muzzle collar (drawn 0.11 m dia x 0.14 m) and a
  thread band at mid-length; both are modelled. The long dark sleeve over the front third of the tube in the
  Signal Corps photo (`wartime_side_sc.jpg`) is taken for a canvas muzzle cover, not a counterweight: not modelled.
- .50 M2HB (round 2): barrel a third shorter and thinner than round 1 (0.40 m barrel + 0.20 jacket, r 0.016 / 0.024),
  so from above it reads as a short stub on its post and not as a second gun beside the 75.
- Pistol port (touch-up after critic-expert round 2): a rounded-rectangle door 0.28 x 0.32 m, 2.5 cm proud, on the
  RIGHT turret wall in the rear half (todd_b.jpg; hull y -0.50, z 1.94: measured on the photo, 0.47-0.77 depending on
  the scale reference, and the door seen edge-on in the 75203 top view at y -0.40 .. -0.67); the left wall is bare
  (hemlock_a_wilson.jpg). The right turret star moved forward of it (y +0.10). `closeup_port_right.png`.
- Stowage: one long box on the left fender (as Hemlock III), a shorter one on the right, shovel and crowbar on the
  front fenders, tow cable along the right fender. No crew (the .50 is unmanned, pointing forward).

## References

All in `/data/art/cache/m24/` (outside git); proportions only, never traced or shipped.

**Primary drawing**: `blueprints/tb_75203_m24-chaffee-2-2.png`, 2374 x 3130 4-view (side from the left with the front
to the left, front, rear, top), the-blueprints.com id 75203 "M24 Chaffee", sent in by Dr Dan Saranga; author and licence
unknown, check. <https://www.the-blueprints.com/blueprints/tanks/tanks-m/75203/view/m24_chaffee/>. Production M24 with
sandshields, T85E1 track and the .50 on its post mount. Cross-check: `tb_79686_m24-chaffee-6.png` (id 79686, same
sender, with a 1 m scale bar: 337 px/m on the bar, but 331 px/m on the length and fire height, road wheels drawn
squeezed: first to last wheel 2.73 m against the published 2.85; front view not isotropic, so not used). The other 18
the-blueprints M24 sheets: `blueprints/sources.txt`.

**Published data**: Hunnicutt, *Stuart*, data sheet "Light Tank M24" (`/data/art/cache/stuart/docs/StuartDataSheets.pdf`,
local reading only, copyright Presidio Press): length w/o gun with sandshields 198 in (5.029 m), with gun 219 in, gun
overhang 21 in (0.533), width over sandshields 118 in (3.0 m), height over the AA MG 109 in, tread 96 in, ground
clearance 18 in, fire height 73 in (1.854 m), ring 60 in inside, tyres 25.5 x 4.5 in, idler 22.5 x 5 in, sprocket 13
teeth pitch dia 22.979 in, track 16 in (T72) / 14 in shoe 16.5 in over the end connectors (T85E1), pitch 5.5 in, 75
shoes, ground contact 112.25 in; armour angles (glacis 60, lower front 45, sides 12, upper rear 0, lower rear 42,
turret sides 25 / 20); 75 mm M6 116.38 in muzzle to breech face, no brake. Also afvdatabase.com (as the data file).

**Photos** (`photos/`, Wikimedia Commons, metadata in `photos/sources.json`): Bovington "Hemlock III" side, front 3/4
and front (`hemlock_{a,b,c}_wilson.jpg`, Alan Wilson, CC BY-SA 2.0); Gary Todd front-right and side
(`todd_{a,b}.jpg`, CC0); R.O.C. Marine Corps front and rear (`roc_{front,rear}.jpg`, RGZ95, CC BY-SA 4.0); Alf van Beem
"Rebel" and museum tanks (`rebel{1,2,3}_vanbeem.jpg`, `at_vanbeem.jpg`, `pic2_vanbeem.jpg`, `bridgehead_vanbeem.jpg`,
CC0); side and rear (`side_benzene.jpg`, `back_benzene.jpg`, Benzene, CC BY 2.5); Dec 1944 Signal Corps side 3/4
(`wartime_side_sc.jpg`, public domain); Joost J. Bakker (`bakker.jpg`, CC BY 2.0, gun close-up); 9 more in the folder.

## Drawing scale (per axis)

75203 is close to isotropic but not exactly, so each view is resampled to 344 px/m
(`blueprints/views/{side,top,front,rear}.png` + `views.json`; tool `/data/art/work/panzer_lanes/models_t2/m24/tools/views.py`):

| Axis | px/m | From |
|---|---|---|
| longitudinal | 346 | hull from the nose / front fender (x 361) to the rear tail-light guard (x 2093) = 5.006 m (198 in = 5.029); wheel centres first to last 986 px = 2.85 m (ground contact 112.25 in = 2.851) |
| vertical | 340.6 | fire height 73 in = 631.5 px (gun axis y 355.5, ground y 987); front view 339.3 |
| transverse | 347.7 top, 351.7 front, 345.7 rear | over the sandshields 118 in = 1043 / 1055 / 1037 px |

Checks that disagree: road wheels drawn 0.633 (horizontal) / 0.655 (vertical) dia against 25.5 in = 0.648; the
fender's front extension (x 338) would make the length 5.07.

Origin: y = midpoint of the hull length above (source x 1227 in the side and top views); z = ground (top of the drawn
ground line = grouser tips); x = centreline (middle of the sandshields; gun axis 1.5 cm off).

## Measured dimensions

y forward of the origin, z above ground; reading accuracy about +-2 cm unless noted. Data column: `data/tanks/allies/m24.json`
(estimates from published numbers, no drawing measured), for comparison (data proposal below).

| Item | Measured (m) | Data today |
|---|---|---|
| Hull length | 5.08 over the model (front fender lip +2.54 to tail-light lens -2.545; nose +2.49, rear plate -2.47) | 5.03 |
| Width | 3.02 over the fender rails (+-1.51); 2.84 over the tracks (+-1.422, published tread + 16 in); hull body +-0.95 (lower) / +-1.02..0.965 (upper, 12 deg sides) | 2.9 |
| Hull roof (ring) | 1.52 at the ring (glacis top edge 1.47, roof rising to 1.52 at y 1.0); engine deck 7.4 deg from (y -0.70, 1.52) to (-2.47, 1.29) | 1.45 |
| Glacis | 60 deg from the nose (y 2.49, z 1.00) to the roof edge (1.68, 1.47), small cheek chamfers to the sides | 60 deg |
| Lower front | 45 deg from the nose to the belly front (1.95, 0.46); belly 0.46 (18 in = 0.457) | - |
| Rear | upper rear vertical y -2.47 from 1.10 to the deck (1.29); lower rear 42 deg to the belly (-1.89) | - |
| Fenders | top z 1.25 (plate 1.233, rail 1.274 / 1.195 in the drawing), y -2.13 .. +2.24, sloped ends to (2.53, 0.99) / (-2.50, 1.09) | - |
| Turret ring | centre y +0.20 (+-5 cm: ring not drawn; middle of the turret lower body y 0.98 .. -0.62 = 0.18, middle of the widest plan 0.1 .. 0.4), z 1.52 | pivot +0.2, ring 1.45 |
| Turret | gun shield face +1.30 to rear face -1.355 (box 2.66 long, centre -0.03), +-0.985 at the wall foot (z 1.74-1.78), roof 2.275 = 0.755 above the ring, lower collar r 0.80, bustle underside 1.75 -> 1.80, cupola top 2.485 (left, centre x -0.32 y -0.12) | 2.7 x 2.1 x 0.98, box -0.1 |
| Gun | axis 1.854 (fire height; side 1.85); muzzle y 3.05 (side 3.03, top 3.06, published 2.515 + 0.533 = 3.048): **ring to muzzle 2.85**; trunnion y ~0.95; shield face y 1.30, sleeve to 1.54; tube OD 0.076 at the muzzle to 0.109 at the sleeve | muzzle 2.8 @ 1.85 (gun file 2.80) |
| Road wheels | dual, dia 0.648 (published), y +1.486 / +0.767 / +0.042 / -0.673 / -1.364, z 0.392; tyres x 1.045-1.16 and 1.29-1.395 | - |
| Return rollers | 3 dual, y +1.133 / +0.381 / -1.014 (between wheels 1-2, 2-3, 4-5), z 0.93, dia 0.28 (drawing 79686, photos) | 3 |
| Sprocket | front, 13 teeth, pitch dia 0.584, centre y 2.156 z 0.71 | 13 |
| Idler | rear, dual, dia 0.572, centre y -2.02 z 0.716 | - |
| Track | x 1.016-1.422, pitch 0.1397 (loop 75 links) | 0.41 |

## Method as applied (round 1)

1. `views.py` resampled the four views of 75203 per axis (above); `mgrid.py` / `grid.py` metric crops, pixel scans
   (gun profile, wheel tyres, fender lines, turret rear) and `fitcircle.py` gave the coordinates; `make_spec.py` (scratch,
   `/data/art/work/panzer_lanes/models_t2/m24/tools/`) writes `specs/m24.json` and `specs/m24_variants.json` from them.
2. `build_m24.py` builds the glbs headless (imports `build_stuart.py`): lower hull as one side profile between the
   tracks, upper hull as one convex plate group (glacis, roof, sloping deck, 12 deg sides, cheek chamfers), fenders as
   strips with an outer rail and sloped ends, the turret shell as the convex hull of four plan levels (ring collar,
   wall foot, roof, bustle), the M64 gun shield as a convex casting on the Gun node; torsion-bar running gear.
3. Overlay every round: orthographic Workbench renders at 344 px/m over the resampled views (`renders.py ortho`,
   `overlay.py`), distance from every model silhouette edge pixel to the nearest drawn line.

## Overlay (round 2; round 1 the same except side p95 8.7)

| View | p50 | p90 | p95 | max (cm) |
|---|---|---|---|---|
| side | 0.6 | 4.7 | 9.0 | 22.4 |
| top | 0.6 | 2.6 | 4.9 | 7.8 |
| front | 0.9 | 8.1 | 16.3 | 23.3 |
| rear | 0.6 | 6.7 | 14.0 | 23.3 |

The p95 / max come from what the drawing shows and the model leaves out or places differently: the sandshields
(front / rear / side views: the drawn plates over the track top run), the drawn .50 post mount and its ammo box,
the antenna and the headlight / siren on the drawing's turret and fenders, and the track (T85E1 chevrons drawn with
the end connectors). All parts are covered by the drawing except the stowage boxes, tools and cable (photos).

## Godot check

`godot --headless --path . --import`, then
`godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- m24 --proposal res://assets/source/tanks/specs/m24_variants.json`:

```
COMBO gun_75/m3_75 no kits   hull m24   turret m24   tris  12448  muzzle 2.850 (data 2.850)  ok
CHECK m24: 1 combinations, 0 failures
```

Since the data carries the proposal (touch-up), `check_variants.gd -- m24` passes without `--proposal`. Before that the combination failed on the estimates: Turret origin (h 1.52, y +0.20) not
on the data ring (h 1.45), muzzle 2.850 from the ring vs the gun file's 2.800. `check_weathering.gd -- m24 m24_variants`:
every mesh has the mask in alpha (mean mask: hull 0.30, turret 0.07, gun 0.06, tracks 0.66, wheels 0.45). Build CHECK
lines: ring_y ok, gun axis ok (1.854 vs 1.85); WARN ring / roof 1.52 vs 1.45, muzzle 3.05 vs 3.00, turret height 0.755
vs 0.98. Two builds of each glb are byte-identical (sha256).

## Triangles

| Node | Round 1 | Round 2 |
|---|---|---|
| Hull | 2,914 | 2,914 |
| Turret | 1,352 | 1,352 |
| Gun (75 mm M6 + M64 shield) | 506 | 626 (rounded cast shield) |
| TrackL / TrackR | 1,448 each | 1,128 each (no guide horns on the top run) |
| WheelsL / WheelsR | 2,726 each | 2,606 each (ten dual wheels, arms, shocks, dual rollers, sprocket, idler) |
| **Total** | **13,120** | **12,360** (touch-up: 12,448; hull 2,954 rounded muffler ends, turret 1,400 pistol port) |

The first build was 15.7k; trimmed by fewer segments on the road wheels (14 -> 12), rollers and idler, flat inner wheel
discs (only the tyre band is seen between the discs), no sprocket bolts, unbevelled bump stops. Round 2: no centre-guide
horns under the track top run (not seen from the game camera), one band less on the road-wheel discs (-760 net).

## Paint and readability

**Realism pass (ADR 0035)** as m4_75 / stuart: `paint.weathering` on the palette.json defaults with the m4's overrides
(running gear factor 0.65, white floor 0.08), `weather_paint_scale` white 0.4, the shared `tank_surface` shader through
the same `.glb.import` external-material mapping, the shared 64 px/link track texture. Bevel rule: normals before every
bevel, `edge_wear: false` on plates and fittings under ~5 cm (fenders, rails, lips, hatch lids, guards, lifting eyes,
grille parts, mufflers' straps).

Olive drab (`olive_drab`) with the shared edge wear (`edge_break` 0.15), value shading by face slope (tops lighter than
sides), dark turret ring band, hull deck a step darker than the turret roof (turret against hull from above), running
gear x0.84, gun x0.90. Road-wheel and idler rims in the wheel olive (round 2: the pale `olive_drab_worn` ring is gone;
the photos show grey-green rims). Stars: turret sides (0.40) and the engine deck (0.62, between the engine doors and the grille);
none on the hull sides (the side wall above the fender is only 0.27 m high and mostly behind the stowage boxes).
Mufflers (round 2): painted body in `olive_drab_dark` (photos: painted like the hull, sooted), only the closed, rounded outlet end in
`exhaust_rust` with a 6 cm black tailpipe (touch-up; roc_rear.jpg) as the M4A2's exhaust pipes, black outlet, no edge wear (round 1 all `exhaust_rust` read pinkish-grey);
the deck grille dark with olive slats. Gun shield: no edge-wear line (`edge_wear: false`, as m4_75's M34A1).

**The 75 at the game camera**: the M6 is a thin, light tube (OD 0.076-0.109 m). The model's tube is r 0.058-0.066 with a
0.07 muzzle collar (+25-50 % over the real tube, about the Sherman 75's r 0.063-0.074), so the shared `m3_75` reads as the
same class of gun as the Sherman's and clearly heavier than the Stuart's 37 (r 0.037-0.043) in `lineup.png`.

## Designed parts

None: the M24 is a real vehicle and every part follows the drawing or the photos.

## Data proposal (`m24_variants.json` `data_proposal`, applied by `check_variants.gd --proposal`)

- `shape.hull`: length **5.08**, width **3.02**, height **1.52**, `front_inset_from_m` **0.99**, `front_top_inset_m`
  **0.95** (vertical to the front fender tip's top, then the line through the glacis top edge (y 1.68, z 1.47) to the
  roof height at y 1.59: plates, fenders and the hull roof inside; fittings outside it: headlight guards up to 0.5 m,
  driver periscopes 0.14 m, the bow MG barrel), `rear_inset_from_m` **0**, `rear_top_inset_m` **0** (the mufflers
  fill the deck corners to y -2.46 at z 1.49-1.52; the plates-only line would be from 1.29 / top inset 1.85 along the
  7 deg deck, which ADR 0030 treats as a deck).
- `shape.turret`: length **2.66**, width **1.97**, height **0.755**, `pivot_offset_m` **0.20**, `box_offset_m` **-0.23**,
  `ring_height_m` **1.52**.
- `shape.muzzle`: `barrel_length_m` **2.85**, `height_m` **1.854**.
- Configuration `gun_75`: `shape.muzzle.barrel_length_m` **2.85** (ring to muzzle; the shared gun file `m3_75` keeps the
  Sherman's 2.80, and the configuration override wins in the sim, B105).

## Known gaps (round 1)

- Turret front: the cast "beak" cheeks either side of the shield are flat convex facets (the shield itself is rounded
  since round 2).
- Road wheel discs are smooth dishes (no bolt circle on the hub); return rollers and idler simplified to two discs.
- The fender stowage boxes are plain boxes (no hasps); no spare track links; tail lights are simple drums.
- No antenna mast (only the base), no siren, no rear stowage rack.
- The front fender ends are single sloped plates (the real ones are boxed with side plates on some tanks).
- Gun depression at the rear: the sim's -10 over the deck clears (muzzle z ~1.49 at y -2.65, deck 1.29); the real M64
  mount is +15 / -10 (B145: the gun file's +25 applies).

## Team plate (proposal for `data/view/models.json`)

The roof is crowded: loader's hatch (x +0.38, y +0.05, r 0.25), cupola (x -0.32, y -0.12, r 0.40), periscopes at
y +0.45 / +0.62, ventilator (x +0.10, y -0.62), .50 post (x +0.30, y -0.74). Clear areas: behind the cupola, x -0.45 ..
-0.05, y -0.56 .. -0.88 (0.40 x 0.32), or ahead of the hatches between the periscopes, x -0.25 .. +0.20, y +0.32 ..
+0.62 (0.45 x 0.30). Proposal `team_plate_position_m` **[-0.25, 0.77, 0.92]** (Godot Turret frame: x, up from the ring,
z = -(hull y - ring y); = Blender x -0.25, hull y -0.72, z 2.29, 1.5 cm over the roof) with a plate of about
[0.4, 0.3]; the default 0.8 x 0.7 does not fit anywhere without covering a hatch rim.

## Critique log

- **Round 1** (modeller, 2026-12-01): first build from the measured spec; self-checks against the photos and overlays
  fixed the rear (rear plate continued over the tracks with the sloped fender corners, round tail-light drums), the
  front fender lips along the slope, the .50 post at the drawing's y -0.74, lower mufflers, headlight guards as bars,
  no glacis star; tri budget 15.7k -> 13.1k. Critic pack: `/data/art/work/panzer_lanes/models_t2/m24/critic_r1/`.
- **Critic round 1** (`/data/art/work/panzer_lanes/models_t2/m24/critic_round1.md`): ready for David; identity yes,
  proportions good, style mostly. S3: gun shield reads as a slab box, the .50 competes with the 75 from above, overlay
  footer said "M5A1 Stuart"; backlog: pale wheel-rim ring, mufflers pinkish-grey, 13.1k tris. Taste for David: no
  sandshields, stars, turret cleaner than the hull, the .50 fitted.
- **Round 2** (modeller, 2026-12-01): gun shield rebuilt as rounded-rectangle sections (corner r 0.08 at the back to
  0.15 at the face, face inset 0.09: the bulbous M64 casting of bakker.jpg) without the cream edge line; .50 barrel a
  third shorter and thinner; wheel and idler rims in the wheel olive; mufflers painted body with a rusty outlet end;
  overlay footer fixed; no guide horns, one wheel band less: 12,360 tris. Silhouette and overlay unchanged (side p95
  8.7 -> 9.0 from the shield). Pack `/data/art/work/panzer_lanes/models_t2/m24/critic_r2/`. Left: the turret cheeks
  either side of the shield stay flat facets; taste items for David as above.
- **Critic-expert round 2** (`/data/art/work/panzer_lanes/models_t2/m24/critic_round2.md`): ready for David; one fix:
  the pistol port was a round boss on the wrong (left) wall; backlog: muffler ends read as open pipes.
- **Touch-up** (modeller, 2026-12-01): left-wall boss removed; rounded-rectangle pistol port door on the right wall
  (y -0.50, z 1.94); right turret star forward to y +0.10; muffler ends closed and rounded with a 6 cm outlet.
  12,448 tris; overlay unchanged except front / rear p95 16.9 / 14.3. Renders `/data/art/work/panzer_lanes/models_t2/m24/r3/`.

## Texture bake (2026-12-03, texture-rollout)

Baked, painted, weathered textures as pz4g / m4_75 ([ADR 0039](../../decisions/0039-baked-tank-textures.md), recipe
[TEXTURE_GUIDE](../../process/TEXTURE_GUIDE.md)), base and every variant part in one 2048² atlas
(`assets/textures/tanks/m24/`, `assets/source/tanks/bake/m24.json`). m4_75 olive drab, stars painted in; camo option m4_75 black patches (off); m4_75 thin welded edge wear; cast M64 shield (`Gun`, `Gun_m3_75`) and turret front 0.45 m. Mud band as matilda2 (deck 1.52 m): `mud_z` [0.4, 1.0], `splash_z` 1.3, `film.z` [0.4, 1.3]. Critic fix round: the turret-side stars moved onto one flat facet each (spec `paint.markings` only: left size 0.34, right 0.28; a 0.4 star fits on no single facet; the old one was cut by a facet line). 170 px/m. On screen (107,102,74), hue 51. Tris 12448 -> 12358. check_textures 0 failures (16.0 MB VRAM,
21.3 with the camo albedo; 7-9 draw calls), check_variants unchanged; critic tier 2: ready. Review: `review/texture_rollout_2026-12-02/` `31_m24_closeup.png`, `71_m24_camo.png`.

## Attached-details fix (2026-12-21)

Rule: MODEL_GUIDE 2 rule 19 / ADR 0072. Seats only, no change to the armour, gun or running gear; re-baked. Coordinates
are spec metres (x right, y forward, z up).

- `turret_lifting_eye` 1 (both sides): (0.66, 0.72, 2.31) above the shoulder -> (0.778, 0.727, 2.046) on the front side wall,
  as drawn (75203 side / front view). Eye 2: tilt -25 -> +25.5 deg, it now follows the bustle roof.
- Also: hull `lifting_eye` 1 z 1.50 -> 1.432, tilted with the hull corner; `aa_ammo_box` 12 mm in, touching the receiver
  (declared stand-off).

`check_attached` m24: FAIL 28 -> 24, FREE 10 -> 0 (rest = fleet backlog, not touched). `check_textures`, `check_weathering`: 0 failures. `check_variants`: 0 failures.
Before / after close-ups (scratch): `/data/art/work/panzer_lanes/attached_details/fleet/m24/`. Waits for a fresh critic.

### Round 2 (2026-12-22, after the fleet critic)

- `mortar_port`: 6 cm down onto the front roof, turned to its slope (24 deg).
- `antenna_base`: (0.55, -1.05) over the bustle edge -> (0.48, -0.90) on the roof, foot below the slope (75203 top view draws it at y -0.88).
- Scan finds, also seated: `driver_hatch` 1.9 cm and `hull_ventilator` 1.6 cm down, `headlight_post` foot carried down to the glacis,
  `ventilator` 1 cm down, `driver_periscope` housing carried down over the roof edge (same top and glass; its front hung up to 6 cm clear).
- Scan: every cyl / lathe base rim and every loose mesh island of the glb against the rest of the mesh (`check_attached` does not
  measure cyl / lathe). No other hover on turret or hull.
- `check_attached`: FAIL 24, FREE 0, unchanged.

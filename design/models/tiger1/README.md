# tiger1
- Date: 2026-12-03 (round 3, final)
- Made by: modeller for tier3-tanks (ROADMAP 4.1, tier 3 first round)
- What: Pz.Kpfw. VI Tiger Ausf. E (Sd.Kfz. 181), tier 3 German heavy, 8.8 cm KwK 36 L/56; reference-driven model
  ([ADR 0017](../../decisions/0017-reference-driven-tank-models.md)): `assets/models/tanks/tiger1.glb` (base) and
  `assets/models/tanks/tiger1_variants.glb` (ADR 0025: `Turret_e`, `Gun_kwk36_l56`, both extras `base`; needed by
  `check_variants`, one gun, no kits)
- Builder: `assets/source/tanks/build_tiger1.py` (thin: imports `build_luchs.py` and adds the Tiger running gear),
  specs `assets/source/tanks/specs/tiger1.json`, `tiger1_variants.json` (guns + `data_proposal`)
- Source / licence: own work; references linked only, never committed
- Status: critic-expert round 2 (final bar): ready for David; its two optional S4 fixes done in round 3 (last round).
  Baked 2026-12-03 (Texture section)

## Look at these first (model only; the repo is public, so no third-party image is embedded)

1. `game_view_default_x2.png` / `game_view_far_x2.png`: Godot, shared tank shader, duel light and ground, follow
   camera pitch 55 deg, fov 40 at 1440 px (default 103 m, far 154.5 m), the Tiger beside pz4g and m4_75, hull headings
   0 / 35 / 90 / 150 / 180 / 270 / 320 (150 = gun toward the camera), the proposed team plate in blue on the Tiger.
   Crops are native pixels enlarged x2 nearest-neighbour; `game_view_default.png` / `game_view_far.png` are the same at
   x1. A 6 m hull is ~95 px at default, ~63 px at far (2560x1440 equivalent).
2. `closeup_front34.png`, `closeup_rear34.png`, `closeup_side.png` (left), `closeup_side_right.png`, `closeup_front.png`,
   `closeup_top.png` (Blender, approval light, weathering preview).
3. `compare_photos.png`: the model at the angles of the four Bovington photos (side by side with the photos: scratch,
   see the critic pack).
4. `poses.png` (traverse / elevation extremes), `lineup.png` (Pz IV G | Tiger I | M4A1 at one scale, 3/4 and side),
   `blueprint_ortho.png` (model orthos at the drawing's 320 px/m; the overlay on the drawing stays out of git).
5. `ingame_close.png`: Godot close 3/4 front and rear with the in-game material.

## Variant modelled and why

**Mid production, summer-autumn 1943**: rubber-tyred interleaved road wheels in three overlapping visible rows, the
low cast commander's cupola with periscopes, the escape hatch in the right rear turret wall, no Feifel air filters, no
smoke dischargers, single headlight, loader's periscope; Zimmerit not modelled (art_style "As built"). Why: it is the
brief's default and it is what the best sheet draws (the-blueprints.com 88047: rubber wheels, low cupola, no Feifel,
no turret track links). The photos are of the Bovington Tiger 131 (early: drum cupola, Feifel filters, smoke
dischargers; same hull, turret, gun and running gear) and the Saumur / Munster Tigers (late: steel wheels, Zimmerit):
they settle the details the sheet hides (nose, visor, wheel faces, wheel order per side, mufflers) but not the
production-specific parts, which follow the sheet. Spare track links across the nose plate come from the Tiger 131
photos (common unit practice), see Known gaps.

## References

All files in `/data/art/cache/tiger1/` (outside git); list with URLs, authors and licences in
`/data/art/cache/tiger1/sources.md`. Proportions and shapes only; never traced mesh-for-mesh or shipped.

- **Primary drawing**: `blueprints/tb_88047.png`, the-blueprints.com "Sd.Kfz.181 Pz.Kpfw.VI Ausf.E Tiger" 4-view (side,
  top, front, rear on one sheet), 2801 x 3161 px,
  <https://www.the-blueprints.com/blueprints/tanks/ww2-tanks-germany-2/88047/view/sdkfz181_pzkpfwvi_ausfe_tiger/>;
  author: unknown, check; licence: unknown, check (kept out of git; proposed BUGS row below). Views:
  `blueprints/views/` (`views.json`, 320 px/m).
- **Second drawing** (left and right side of a late Tiger: the wheel order per side, the nose cheeks):
  `blueprints/tb_79945.png`, the-blueprints.com 79945; unknown, check. Looked at, not used for numbers: 72517 (1943),
  72518 (1944), 40191, 69968, 75356, 15898.
- **Photos** (Wikimedia Commons): Bovington Tiger 131 by Morio (CC BY-SA 4.0: `bov_left_2017`, `bov_frontleft_2017`,
  `bov_frontleft2_2017`, `bov_rearright_2017`, `bov_track_2017`, `bov_collection_2017`), David Holt (CC BY-SA 2.0:
  `bov_highbury_062..065`), Simon (CC BY 2.0: `bov_sdkfz181`); Saumur '221' by Alan Wilson (CC BY-SA 2.0:
  `saumur_221_a/b`), Matthias Holländer (CC0: `saumur_1`), Rama (CC BY-SA 2.0 fr: `saumur_mg7803`); Munster by Raboe001
  (CC BY-SA 3.0: `munster_041/048/049`). URLs in `sources.md`.
- **Text**: Alan Hamby, Tiger I Information Center "Suspension" (<https://www.alanhamby.com/suspension.shtml>): 800 mm
  wheels, 3 per axle, 8 torsion bars per side with the arms leading on one side and trailing on the other, sprocket 10
  spokes / 20 teeth, idler 0.70 m, combat track 725 mm, 96 links. David Byrden, tiger1.info "Wheels with external tyres"
  (<https://tiger1.info/EN/ExternalTyreWheels.html>): five wheel rows per side, the double-tyred wheels between the guide
  horns. Published dimensions: `data/tanks/germany/tiger1.json` `historical` (Haynes / Jentz / Hamby).

## Scale check

The sheet is ~2 % longer per metre across and up than along (as the M4 sheet), so it is resampled per axis to one
320 px/m (`/data/art/work/panzer_lanes/tiger1/tools/views.py`, docstring = the evidence):

| Axis | Dimension (published) | Sheet | px/m |
|---|---|---|---|
| along | length 6.316 m (track front .. muffler guards, side 752..2765 px) | 2013 px | 318.7 |
| along | length gun forward 8.45 m (muzzle 90 .. 2765 px) | 2675 px | 316.6 |
| along | top view 718..2736 px (6.316 m) | 2018 px | 319.5 -> **318.5** |
| up | hull roof 1.78 m (ground 972, roof 395 px) | 577 px | 324 |
| up | fire height 2.195 m (gun axis 258 px) | 714 px | 325 -> **324** |
| across | track guards 3.705 m (top view 994..2195 px) | 1201 px | 324 |
| across | combat track 0.725 m (front view 158..392 px) | 234 px | 323 -> **324** |

Cross-checks at those scales: ground contact 1st..8th axle 3.58 m (published ~3.6); cupola top 2.87 m (published
3.00 m is the early drum cupola); overall over the tracks in the front view 3.63 m (published 3.547: the sheet's tracks
splay). The sheet draws the road wheels 0.75-0.76 m across: the model takes the published 0.80 m (photos agree:
wheel / hull length 0.127 on the Tiger 131 left photo after perspective).

## Measured dimensions

From the side / top / front / rear views at 320 px/m (`grid2.py` metric crops); y = metres forward of the origin (the
midpoint of the overall length), h = height above the ground; reading accuracy about +-2-3 cm; "est." = not drawn.

| Item | Value | Data key | Notes |
|---|---|---|---|
| Hull length overall | **6.32** (y +3.16 track front .. -3.18 muffler guards) | `shape.hull.length_m` | origin = its midpoint |
| Width | **3.70** over the track guards (tracks 3.547, superstructure 3.17) | `shape.hull.width_m` | guards are fixed hull, no skirts |
| Hull roof at the ring | **1.78** | `shape.hull.height_m` = `shape.turret.ring_height_m` | side view 1.78-1.80 |
| Front: lean starts / inset at the roof | **1.30 / 0.80** | `front_inset_from_m` / `front_top_inset_m` | built mesh (`insets.py`): track / nose / mudguard tips within 0.03-0.10 of the front up to h 1.3, driver's plate 0.76-0.83 behind it at 1.4-1.78 |
| Rear | **0 / 0** | `rear_inset_from_m` / `rear_top_inset_m` | the muffler guards stand to h 2.0 at y -3.18 |
| Ring centre y (pivot) | **+0.15** | `shape.turret.pivot_offset_m` | ring not drawn: centre of the horseshoe's rear arc (top view; turret base 1.31 .. -1.00 -> 0.155) |
| Ring lateral offset | 0 | none | the front view draws the gun ~4 cm right of centre: not modelled |
| Turret box | **3.03 x 2.33 x 0.83** | `shape.turret.length_m` / `width_m` / `height_m` | mantlet nose y 1.53 .. bin rear -1.50; walls +-1.165; roof 2.61 (cupola to 2.82 excluded) |
| Turret box centre from the pivot | **-0.135** | `shape.turret.box_offset_m` | mantlet included (B148) |
| Gun axis height | **2.145** | `shape.muzzle.height_m` | tube outline 2.065..2.21, barrel 2.02..2.265 (published fire height 2.195) |
| Trunnion y; muzzle tip y | 1.10 (est.); **5.28** | spec `trunnion_y` | brake tip, side view |
| Ring -> muzzle | **5.13** | `shape.muzzle.barrel_length_m` and `gun_88` `shape.muzzle.barrel_length_m` (proposal, round 2) | published gun overhang 2.116 past the hull front 3.16 -> 5.28 |
| Elevation | -8 / +15 (gun file) | `data/guns/kwk36_l56.json` | depression by traverse: Clearance below |
| Road wheels | 0.80 dia (published), centres h 0.50, 8 stations y 2.005, 1.455, 0.937, 0.434, -0.083, -0.601, -1.119, -1.637 (pitch 0.52) | spec only | side view hubs 1120..2280 px |
| Wheel rows (x of the row centre) | r1 1.70 (outer), r2 1.585, r3 1.41 (double tyre, 0.20 wide), r4 1.235, r5 1.12; tyres 0.095 wide | spec only | est. inside the 0.725 track; rows 1-2 from the photos |
| Sprocket | y 2.67, h 0.73, track wrap r 0.37, teeth r 0.395, 20 teeth, 10 spokes | spec only | track front 3.13-3.16 (side view) |
| Idler | y -2.30, h 0.55, wrap r 0.34 (0.70 m published) | spec only | track rear -2.72..-2.77 |
| Track | 0.725 wide, x 1.0485..1.7735, link 0.075 + grouser 0.025, pitch 0.130 (94 links on the 12.23 m loop; published 96) | spec only | no return rollers: the top run rests on the wheels |

## Drawing vs data

| Value | Model (drawing) | Data now (`tiger1.json`, estimates) | Data proposal (`tiger1_variants.json` `data_proposal.tank.shape`) |
|---|---|---|---|
| Hull L x W x H | 6.32 x 3.70 x 1.78 | 6.32 x 3.55 x 1.78 | 6.32 x 3.70 x 1.78 |
| Hull front inset (ADR 0030) | vertical to 1.30, 0.80 at the roof | none (box, B083) | `front_inset_from_m` 1.30, `front_top_inset_m` 0.80 |
| Hull rear inset | vertical | none | 0 / 0 |
| Ring: pivot / height | +0.15 / 1.78 | 0.0 / 1.78 | +0.15 / 1.78 |
| Turret box | 3.03 x 2.33 x 0.83, centre -0.135 | 2.6 x 2.5 x 0.95 | 3.03 x 2.33 x 0.83, `box_offset_m` -0.135 |
| Muzzle height / ring -> muzzle | 2.145 / 5.13 | 2.2 / 5.3 | 2.145 / 5.13 (tank `shape.muzzle` and the `gun_88` configuration) |
| Configurations | - | `gun_88`, planned `breakthrough` | the file's list unchanged except `gun_88` `shape.muzzle.barrel_length_m` 5.13 (`tank.configurations` replaces the whole list: re-copy it if the historian changes it) |

`build_tiger1.py` applies the proposal in memory and prints `DATA file ...` where the file differs;
`check_variants.gd -- tiger1 --proposal res://assets/source/tanks/specs/tiger1_variants.json` does the same.

## Method as applied

1. The 88047 sheet cut into side / top / front / rear at one 320 px/m with per-axis resampling and the origin
   (`/data/art/work/panzer_lanes/tiger1/tools/views.py` -> `/data/art/cache/tiger1/blueprints/views/`); metric grid crops
   with labels (`grid2.py`) for reading coordinates.
2. Every part placed on the views and written as coordinates into `specs/tiger1.json` by the scratch generator
   `/data/art/work/panzer_lanes/tiger1/tools/make_spec.py` (each part's `_doc` names the view it was read from): the
   hull as two side-profile prisms (lower hull with the deck and undercut nose, superstructure with the 9 deg driver's
   plate and the rear plate leaning back), the track guards and mudguards as lofted sections (top plate falling outwards,
   outer lip), the horseshoe turret as a convex shell of measured base / roof points (front plate, tapering straight
   sides, semicircular rear, roof sloping down over the front 0.8 m), the cast mantlet as a loft of rounded-rectangle
   sections in the Gun node (it moves with the gun), boxes / lathes / cylinders for the fittings.
3. `build_tiger1.py` turns the spec into the glbs (headless; two builds byte-identical). It runs `build_luchs.main()`
   with its own running gear: eight stations per side, A / B stations carrying rows (1, 3, 5) / (2, 4), the pattern
   mirrored between the sides (left: outer wheel first behind the sprocket, Tiger 131 left photo; right: inner wheel
   first, Saumur right photo and the 88047 side view), `full` lathe wheels for rows 1-2 (dished disc, hub boss, black
   tyre ring; 22 / 18 segments), `simple` 6-segment discs for the hidden rows 3-5, sprocket and idler with `build_luchs._spoked_ring` at a per-side ring x.
4. Overlay (`render_ortho.py` + `overlay.py`, model silhouette edge to the nearest drawn line): **side p50 0.3 / p95 4.1 cm
   (max 10.9), top 0.3 / 6.6 (11.9), front 0.9 / 5.3 (10.6), rear 0.9 / 6.9 (14.1)**. The sheet is dense with lines, so
   p50 flatters; the tails: the left side is rendered against a sheet whose wheel order is the right side's (the outer
   wheels sit one station off: up to ~11 cm at the tyre edges), the nose links and tow shackles (photos, not on the
   sheet), the exhaust stubs and muffler guards' top (5-10 cm). Round 3 rear: p50 1.2 / p95 5.6 cm (the drawing's corner "boxes"
   are the sloped mud flaps, now built as flaps).
5. Checks: `check_variants --proposal` 1/1 ok, `check_weathering` healthy, clearance script, Godot captures at the game
   camera next to pz4g / m4_75.

## Designed parts

None: every part is real and drawn or photographed. Parts not on the overlay's drawing: the nose spare links (Tiger 131
photos), the rows 3-5 wheel positions across the track (estimated inside the published 0.725 m track from the
tiger1.info layout), the trunnion position (est.).

## Variants / kits

One configuration (`gun_88`, stock 8.8 cm KwK 36 L/56), no kits. `tiger1_variants.glb` holds `Turret_e` and
`Gun_kwk36_l56` (extras `base`) so `check_variants` can assemble the loadout. The planned `breakthrough` preset
(smoke dischargers, not built) would be a turret kit later: the NbK 39 triple dischargers on the turret front corners
(Tiger 131 photos).

## Clearance (gun vs hull, tracks and wheels; `clearance.py`, 15 deg steps, the gun mesh incl. the mantlet)

| Turret yaw | Lowest clear elevation | Contact |
|---|---|---|
| 0-30, 330-345 (front arc) | -8 (gap 3-4 cm) | none |
| 45, 135, 225, 315 | -8 (0-1 cm) | mantlet lower corner grazes the deck tow cable / rod clamps |
| 60, 300 | -6 | mantlet corner on the tow cable eye, <= 1 cm at -8 |
| 75, 105, 255, 285 | -4 | mantlet corner on the deck stowage, 1 cm at -6..-8 |
| 90, 270 | -8 (3 cm) | none |
| 120, 240 | -4 | 1-2 cm at -6..-8 |
| 150, 210 | -6 | tube on the muffler guard tops / rear deck, 7 cm at -8 |
| 165, 195 | -4 | 1 cm at -6, 8 cm at -8 |
| 180 | -8 (1 cm) | none |

Elevation +15 is clear (the mantlet's rear edge stays under the sloped roof; poses). Proposal for the sim / data (not
this task; B135): depression -4 deg over the rear quarters 150-210 and -6 deg at the sides, or accept the contact (not
visible at the game camera).

## Godot check

```
godot --headless --path . --import
godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- tiger1 --proposal res://assets/source/tanks/specs/tiger1_variants.json
COMBO gun_88/kwk36_l56 no kits                 hull base  turret e     tris  13978  muzzle 5.130 (data 5.130)  ok
CHECK tiger1: 1 combinations, 0 failures, 0 configurations skipped (no model yet)
```

Without the proposal: 1 / 1 failure, from the data (ring pivot 0.0 vs 0.15, barrel 5.3 vs 5.13).
`check_weathering.gd -- tiger1 tiger1_variants`: Hull alpha mean 0.74, Turret 0.87, Gun 0.95, tracks 0.34, wheels
0.57 (running-gear factor 0.6 since round 2, as m4_75 / stuart / m24; variants alike). Build CHECK lines (ring y / h, gun axis, muzzle, hull roof, turret height) all ok against the
proposal. Two builds of each glb are byte-identical (round 3: sha256 `2a8b8ed9...` base, `272924f3...` variants). The
`.glb.import` files map `tank_palette` / `tank_track` to the shared materials exactly as `luchs.glb.import` does (diffed in
round 3; no extracted `tiger1*_palette.png` / `_track.png`); in Godot the vertex colours show (dark gun, turret ring band,
black tyres: `ingame_close.png`).

## Triangles

| Node | Count |
|---|---|
| Hull | 3,158 (incl. the builder's marking decals, which the bake deletes) |
| Turret | 1,480 |
| Gun (with the mantlet) | 908 |
| TrackL / TrackR | 1,136 each |
| WheelsL / WheelsR | 3,080 each (20 wheel bodies, sprocket, idler per side) |
| **Total** | **13,978** |

Above the ~12k aim because of the running gear (40 wheel bodies; the Luchs has 10): rows 1-2 are 22 / 18 segments
(round 2: no polygon rims in the close-ups), sprocket / idler hubs 16, idler ring 20; paid by rows 3-5 at 6 segments
(never seen), no axle stubs, the tyre's hidden inner face dropped. At the MODEL_GUIDE ceiling (~14k for a Tiger).

## Paint and readability

pz4g scheme: dunkelgelb with `ger_late_patches` on the hull, `ger_late_turret` on turret and gun (shift 1.9 m), plain
running gear with near-black `rubber` tyres (running-gear weathering factor 0.6 so they stay dark), edge highlights from the bevels (none on thin plates / fittings: `edge_wear: false`), `paint.weathering`
with the palette defaults (hull roof 1.78, next to the Pz IV's 1.74 the defaults were tuned on), exhaust outlets in
`exhaust_rust`. Vertex shade (rule 13 recipe): dark band at the turret base x0.36 up to 0.20 m, gun and mantlet x0.72,
hull roof / deck x0.8 against the turret roof, soot round the exhausts. Radiator grilles in `track_steel` with three
bars (`grille` black read as four holes at the game camera). Balkenkreuz on both superstructure sides under the turret
and on the rear plate right of the right muffler; "232" on both turret sides (on the straight wall, clear of the
ports) and on the bin's rear.
**Gun**: the real outline, no thickening: front tube r 0.066-0.074 (>= the 0.06 minimum at ~16 px/m), rear barrel
r 0.122, sleeve r 0.155; the brake (r 0.13 front chamber, r 0.16 centre ring, 0.60 m long) reads apart from the pz4g 75's
(r 0.115, 0.32 m) by size and its raised ring. At heading 150 the tube reads as a 2 px line over the bow and the ground
(`game_view_default_x2.png`).

## Team plate (proposal for `data/view/models.json`, Turret node frame: x right, y up from the ring, z = -(hull y - ring y))

The flat rear roof between the cupola (x -0.91..-0.05) and the loader's hatch (x >= 0.43), behind the ventilator (y <=
-0.12) and clear of the roof plug and the rear wall: `team_plate_position_m` [0.18, 0.86, 0.68], `team_plate_size_m`
[0.42, 0.55] (plate bottom 1.5 cm over the roof h 2.61). The front roof is sloped (9 deg) and the flat strip ahead of
the ventilator is only 0.25 m deep. Seen in the Godot captures (blue).

```json
"tiger1": {"scene": "res://assets/models/tanks/tiger1.glb", "offset_m": [0.0, 0.0, 0.0],
           "team_plate_position_m": [0.18, 0.86, 0.68], "team_plate_size_m": [0.42, 0.55]}
```

## Known gaps (round 1)

- Zimmerit not modelled (art_style "As built").
- Nose spare links from the Tiger 131 photos (not on the mid-production sheet); a call for David: keep (detail, the
  famous front) or drop.
- The wheel rows 3-5 x positions are estimated inside the track (not visible); the double row 3 is one 0.20 m disc.
- Both sides use the same eight station positions; on the real tank the leading / trailing arms shift the left and right
  stations by a few cm (the row order per side is modelled).
- Tracks: the shared track texture, no chevron grousers or guide horns (horns would sit between the wheel rows).
- Tow cables / cleaning rods on the deck after the top view as plain cylinders; tools as small blocks.
- Turret ring guard radius from the drawing's outer arc (r 1.235), front part not concentric on the sheet.
- The turret is centred; the front view draws the gun ~4 cm right of the centre line.
- Baked 2026-12-03 (see Texture).
- Rear: the 131's single tool box (left, high on the rear plate) is not built: no photo of a mid-production Tiger shows it.

Proposed BUGS rows from critic-expert round 2 (backlog, close-up only):

- `art | S4 | tiger1: mantlet reads as a rounded pillow (corner r 0.12-0.16 m on a 0.58 m casting, tapering nose); bov_frontleft_2017 / bov_highbury_063 show a flat-faced slab with ~4-6 cm edge radius and a raised collar round the sleeve (closeup_front.png, ingame_close.png)`
- `art | S4 | tiger1: the two KFF periscope holes above the visor are open black holes (plugged or gone on a mid-1943 Tiger) (closeup_front34.png)`
- `art | S4 | tiger1: turret vision-slit bosses are plain discs with no slit; the left "232" abuts the boss with 0.5 cm to spare (closeup_side.png)`
- `art | S4 | tiger1: deck tools, clips and tow cables are plain blocks and cylinders (closeup_top.png); ok at the game camera`
- `art | S4 | tiger1: gun toward the camera at 150 reads as a 2 px line over the camo'd bow (game_view_far_x2.png); same as pz4g, only with a gun-value step for all tanks`

## Proposed BUGS rows

- `art | S4 | tiger1: the-blueprints.com 88047 / 79945 drawings (licence unknown) kept out of git; overlays only in /data/art/work/panzer_lanes/tiger1/round1/`
- `data | S4 | tiger1: depression by traverse (rear quarters -4, sides -6) not in the sim (B135); see design/models/tiger1/README.md Clearance`

## Rebuild

```bash
python3 /data/art/work/panzer_lanes/tiger1/tools/make_spec.py   # scratch generator -> specs/tiger1*.json
blender -b --factory-startup -P assets/source/tanks/build_tiger1.py -- --spec assets/source/tanks/specs/tiger1.json --out assets/models/tanks/tiger1.glb
blender -b --factory-startup -P assets/source/tanks/build_tiger1.py -- --spec assets/source/tanks/specs/tiger1.json \
    --variants assets/source/tanks/specs/tiger1_variants.json --out assets/models/tanks/tiger1_variants.glb
godot --headless --path . --import
```

Review renders and sheets: `/data/art/work/panzer_lanes/tiger1/tools/` (`views.py`, `grid2.py`, `render_ortho.py`,
`overlay.py`, `clearance.py`, `insets.py`, `part_tris.py`, `renders.py`, `capture_game.gd`, `game_sheet.py`,
`sheets.py`); work dir, not in git.

## Critique log

- Round 1 (modeller, 2026-12-02): first build. Critic pack `/data/art/work/panzer_lanes/tiger1/round1/` (index
  `round1/README.md`).
- **Critic round 1** (`critic`, intermediate; `/data/art/work/panzer_lanes/tiger1/critic_round1.md`): ready for David.
  Identity yes, style mostly, proportions very close, game read at every heading, no build faults. Optional S4: tyres
  read tan and faceted at 12-16 segments; hubs / sprocket / idler facets; 13.9k tris. Taste for David: camo (late-war
  patches on a 1943 Tiger), Tiger 131 nose links, quieter edge wear than pz4g.
- **Round 2** (modeller, orchestrator's list): tyres near-black (the `rubber` tyre ring now r 0.31..0.40, 9 cm deep as on
  the 131 photo; running-gear weathering factor 0.6 so the preview / in-game mud no longer turns them tan), rows 1 / 2 at
  22 / 18 segments, hub boss on the wheel lathe; sprocket and idler hubs 16 segments (drawn by `build_wheels_tiger`,
  `hub_segs`), idler ring 20; paid by rows 3-5 at 6 segments, no axle stubs, the tyre's hidden inner face dropped:
  14,010 tris (13,882 before). Nose links and camo unchanged (taste, with David). Data proposal: `tank.configurations`
  added (the file's list, `gun_88` with `shape.muzzle.barrel_length_m` 5.13). Checks: `check_variants --proposal` 1 / 0
  failures, weathering healthy (wheels 0.57), two builds byte-identical. Refreshed: close-ups, `compare_photos.png`,
  `lineup.png`, `ingame_close.png`, game views default / far (`poses.png`, `blueprint_ortho.png` are round 1: hull,
  turret and gun unchanged). Pack `/data/art/work/panzer_lanes/tiger1/round2/`.

- **Critic-expert round 2** (final bar; `/data/art/work/panzer_lanes/tiger1/critic_round2.md`): ready for David. Round-2
  fixes landed (black tyres in Godot, round wheels / hubs / sprocket / idler); wheel order per side confirmed on both
  sides. Optional S4: (1) the rear corner boxes are a double reading of the mud flaps; (2) the front mudguards float
  7 cm above the deck at the driver's plate (see-through wedge; reverses round 1's "no gaps"). Backlog: mantlet pillow,
  KFF holes, slit bosses (Known gaps). Taste: camo, nose links, quiet edge wear, muffler guards in camo vs burnt.
- **Round 3** (modeller, last round): `rear_box` cubes deleted; `rear_flap` now the full track width (x 0.96..1.80), hinged
  on the rear plate at h 1.28 and sloping to h 0.78 at y -3.0, with a hinge bar (clear of the track's rear arc by
  ~27 cm); the front mudguards' inner edge lies on the deck plane (h 1.40 at y 2.40 -> 1.27 at 3.00, x 0.945), no gap.
  `.glb.import` files checked identical to luchs'; no extracted images. 13,978 tris. Checks: `check_variants --proposal`
  1 / 0 failures, weathering healthy, two builds byte-identical (`2a8b8ed9...`). Refreshed: close-ups, `ingame_close.png`,
  game views default / far, `poses.png`, `blueprint_ortho.png`. Pack `/data/art/work/panzer_lanes/tiger1/round3/`.

## Texture (baked 2026-12-03, TEXTURE_GUIDE / ADR 0039)

- Config `assets/source/tanks/bake/tiger1.json`: the pz4g recipe (default albedo = the spec's dunkelgelb +
  `ger_late_patches` / `ger_late_turret`; camo option = pz4g `spray3`; German chip colour), no cast grain (rolled plate;
  the cast mantlet shares the Gun node with the barrel), default weather heights (hull roof 1.78 m). One per-tank
  value: `edge_wear.edge_angle_deg` 31 (default 28): the 12-segment gun has 30 deg facets, and at 28 every facet line
  of the 5 m tube took edge wear and chips (dashed dark lines along the barrel).
- Input rebuilt from the round-3 builder (`--rebuild-input`, sha256 identical to the committed glbs). Bake: 1695
  islands, 133 px/m (one gun, no kits: denser than the ~76-80 of the bigger families), Cycles 97 s + composite 81 s.
  6 markings (crosses on both sides and the rear, "232" on both turret sides and the bin).
- Maps `assets/textures/tanks/tiger1/tiger1_{albedo,albedo_camo,normal,orm}.png`, materials `tiger1_body.tres` /
  `tiger1_body_camo.tres`, both `.glb.import` files map `tiger1_body` as pz4g's.
- Checks: `check_textures` 0 failures, 7 draw calls, 16.0 MB VRAM (21.3 MB with camo); `check_variants` 1 / 0
  failures, 13,558 tris (decal geometry deleted); `check_weathering` Hull 0.74, Turret 0.95, Gun 0.95, tracks 0.34,
  wheels 0.58.
- Shots (Godot, real GPU, `look_shots`): `baked_close.png` (front close-up), `baked_game.png` (game camera x3 crop,
  Tiger | pz4g | m4_75). Rest in `/data/art/work/panzer_lanes/tiger1/bake/` (far, rear, shaded heading 150, camo
  option game / close; `first/` = the 28 deg bake).
- Seen: a darker grey rectangle on each front mudguard top (also before the bake fix; not visible at the game camera);
  camo patches on the gun sleeve are per-face blocks close up (B167 kind).

## Taste for David

- Nose spare links (Tiger 131 practice) on a mid-production Tiger: keep or drop.
- Camo: the shared late-war patches; a 1943 Tiger would often be plain dunkelgelb or with thin olive / brown bands.
- taste: muffler guards in full camo, where the 131 photo has them burnt and rusty.

# churchill
- Date: 2026-12-01
- Made by: modeller for models-t2
- What: Churchill VII (A22F, Infantry Tank Mk IV) with the QF 75 mm, reference-driven model built with the
  blueprint-plane method: `assets/models/tanks/churchill.glb`; variants `churchill_variants.glb` (QF 75 mm = VII,
  QF 95 mm howitzer = VIII)
- Source / licence: own work; references linked only, never committed
- Status: round 3 done (critic-expert round 2: ready for David after the guard fix, done); renders for David in `/data/panzer_lanes/review/models_t2_2026-12-01/` (50-52)

Earlier rounds and the critic pack: `/data/art/work/panzer_lanes/models_t2/churchill/` (`r1/`, `critic_r1/`, `r2/`, `critic_r2/`, `r3/`, `critic_r3/`).

**For David**: `/data/panzer_lanes/review/models_t2_2026-12-01/50_churchill_vs_photos.png`,
`51_churchill_game_camera.png` (with the matilda2 / crusader), `52_churchill_variants.png` (75 mm vs 95 mm, default and
far zoom); the questions for him are under [Taste for David](#taste-for-david).

## Look at these first (model only; the repo is public, so no third-party image is embedded)

1. `game_view_default.png`: follow camera pitch 55 deg, fov 40, 103 m, 2560x1440 native pixels (churchill hull
   93-114 px), recommended in-game light with the Blender weathering preview, 4 headings; churchill beside crusader,
   matilda2, pz4g and m4_75 at the same scale.
2. `game_view_far.png`: 155 m (~200 m across), hull 63-76 px.
3. `closeup_front34.png`, `closeup_rear34.png` (approval light).
4. `variants_closeup.png`, `variants_game_view.png`: QF 75 mm (VII) vs QF 95 mm howitzer (VIII).
5. `blueprint_overlay.png`: orthographic side / front / rear / top with the measured heights and stations (the
   version over the drawing is in the critic pack, scratch only).

Style target: [design/concepts/tank_style](../../concepts/tank_style/README.md); sister models:
[crusader](../crusader/README.md), [matilda2](../matilda2/README.md), [pz4g](../pz4g/README.md), [m4_75](../m4_75/README.md).

## Mark modelled

**Churchill VII** (A22F, 1944; the data's `gun_75`) and **Churchill VIII** (`cs_95`: the same hull and turret with the
QF 95 mm tank howitzer). The primary drawing is titled Mk VII and draws the VII's features: the composite cast / welded
turret with the raised all-round vision cupola, round side escape doors, round driver's vision port, heavy nose; the
VIII sheet by the same hand (the-blueprints 75088) differs only in the gun and mantlet.

Modelled: hull between the panniers (lower nose plate, vertical nose plate with the round driver's port, the hull
Besa ball mount and the driver's periscope housing, short upper glacis, ledge, tow hook; roof with the driver's and
co-driver's hatches and periscopes; engine deck plates, hatch, rear louvres; rear plate with the access door, tow hook
and bar, exhaust pipes, tow eyes); the panniers the track runs round, with the outer side-plate rail, the round escape
door and hinge plates, three columns of spare links, the side stowage bin and the hooded side air intake (Mk III on);
front mudguard boxes over the track horns with their rubber mud flaps and rear mudguard boxes; 11 bogies a side, each
with two small road wheels side by side, carrier, swing link and coil spring (9 loaded, the first and last raised);
front idler and toothed rear sprocket under the guards; the track's top run exposed on the pannier tops between the
guards (cast links, 0.2032 m pitch). Turret: one convex cast shell with the flared base collar, vertical walls, rounded
roof edge and the roof sloping down to the front, the left-rear chamfer, front-face gun recess flanked by two tall
slots, internal mantlet block (on the gun), cupola with six vision blocks, loader's hatch, two periscopes, sight dome,
vent, rear stowage bin, the stowage tube on the left-rear chamfer, two aerials, lifting eyes; Allied white stars.

**Deviations / choices**:
- **Turret plan**: every sheet of this hand (71996, 75086, 75088, 48451) draws the left-rear chamfer the stowage tube
  sits on (side and rear views agree), so it was kept; the right side is drawn ~5 cm fuller than the left and was
  trimmed to x 0.885 (the front view's walls are +0.93 / -0.96, the top view's +0.92 / -0.87).
- **Gun on the centre line**: the front view draws the 75 mm 5 cm right of centre, the top view 5 cm left; the sim has
  no lateral muzzle offset (B067), so x 0.
- **Front guards fitted** as in the drawing and the Bovington VII (the Duxford tank has none and shows the idler).
- Plain SCC 2 brown from `specs/uk_scheme.json` (museum tanks are olive drab, SCC 15; David picks the British scheme
  once for every British tank). Tow cable, tools, census numbers and unit signs left out; rivets and bolt rows left
  out (style rule).

## References

All files in `/data/art/cache/churchill/` (outside git). Proportions only; never traced mesh-for-mesh or shipped.

**Primary drawing**: `blueprints/tb_71996.png`, 1971x2656 4-view (left side, front, rear, top), the-blueprints.com id
71996 "Churchill Mk.VII A22 Infantry Tank Mk.IV", sent in by Dr Dan Saranga; author and licence: unknown, check.
<https://www.the-blueprints.com/blueprints/tanks/tanks-c/71996/view/churchill_mkvii_a22_infantry_tank_mkiv/>

- VIII (95 mm) gun and mantlet: `blueprints/tb_75088.png` (1966x2971, id 75088 "Churchill Mk.VIII A22 Infantry Tank
  Mk.IV", same hand; unknown, check),
  <https://www.the-blueprints.com/blueprints/tanks/tanks-c/75088/view/churchill_mkviii_a22_infantry_tank_mkiv/>
- Cross-checks (same hand, unknown, check): `tb_75086.png` (VII), `tb_48451.png` (VII, other layout), `tb_44171.png`,
  `tb_75087.png`, `tb_75090.png`, `tb_75554.png`, `tb_81647.png`; URLs in `blueprints/sources.txt`.
- Published (Wikipedia "Churchill tank"; Osprey "Machine of the month: Churchill"; wardrawings.be / onwar Churchill
  data; alternatehistory.com quoting the turret ring): length 24 ft 5 in (7.44 m), width 9 ft 2 in (2.79 m) without the
  side air louvres, 10 ft 8 in (3.25 m) with them, height 8 ft 2 in (2.49 m), ground clearance 0.51 m, track 22 in
  (0.559 m), pitch 8 in (0.2032 m), 70-72 links, 11 bogies a side, turret ring 54 in (1.37 m).

**Drawing scale**: the side view gives **250 px/m** on the published length (mud-flap face x 43 .. rear tow fittings
x 1903 = 1860 px = 7.44 m); at that scale ground .. periscope tops is 2.49 m (published 2.49; turret roof 2.44), the
track 0.54 m wide (22 in = 0.559), the width over the panniers 2.77-2.84 m (published 2.79 without the louvres). The top
view is skewed 0.75 deg on the sheet (its outline drifts 22 px over the length) and runs 38 px behind the side view
(matched on the air intakes, the turret and both ends); the front and rear views are 3-4 % larger (261 / 259 px/m on
2.80 m over the panniers). Over the air intakes the drawing gives 3.35-3.42 m (published 3.25). Views:
`blueprints/views/{side,top,front,rear}.png`, `views.json`; tool `/data/art/work/panzer_lanes/models_t2/churchill/tools/views.py`.

**Photos** (`photos/`, Wikimedia Commons, `photos/sources.json` with page URL, author, licence for each):

- Churchill VII T173250, IWM Duxford: `dux_t173250.jpg` (Alan Wilson, CC BY-SA 2.0)
- Churchill VII T347848M, Bovington: `bov_4536837336.jpg`, `bov_4536840780.jpg` (Simon Q, CC BY 2.0);
  `bov_dh126_mk7.jpg` (David Holt, CC BY-SA 2.0)
- Churchill VII, IWM London: `mk7_6264406515.jpg`, `mk7_6264403375.jpg` (Tony Hisgett, CC BY 2.0);
  `mk7_6064672455.jpg` (Hugh Llewelyn, CC BY-SA 2.0)
- Wartime (public domain): `iwm_kid902.jpg` (VII from above), `churchill_vii.jpg`, `iwm_kid1265.jpg`
- Cast VII-style turret front: `mk5_bov_5974558039.jpg` (Jim Linwood, CC BY 2.0)
- The QF 95 mm howitzer piece: `iwm_kid961.jpg` (Cromwell VI, public domain); `mk8_23454714320.jpg` (Bovington,
  labelled VIII; Hugh Llewelyn, CC BY-SA 2.0; its gun could not be confirmed as the 95 mm)
- Others (earlier marks, Crocodiles, `carrick*`, `cote112`, `hill112_*`, `southsea`, `chapeltown`, `astonia`,
  `mk5_*`, `kub107`) were looked at for the hull and running gear only.

## Measured dimensions

From the primary drawing at 250 px/m (side view unless noted). y = metres forward of the hull centre (midpoint of
the 7.44 m), h = height above ground. Reading accuracy about +-3 cm; "est." = not drawn directly, inferred.

| Item | Value (m) |
|---|---|
| Length | 7.44 (mud-flap face y +3.72 .. rear tow fittings -3.72); over the tracks 7.18 as built (+3.67 / -3.51) |
| Width | 2.80 over the panniers (front view, by definition; top view 2.77-2.84); 3.40 over the air intakes (drawn; published 3.25) |
| Hull between the panniers | x +-0.80 (top view +-0.76..0.78); nose plate y +2.72 (top view), h 1.20..1.56 (front view); belly 0.54 (front / rear views; published clearance 0.51); roof 1.66 (front / rear views 1.64-1.66) to y -2.95, louvred rear deck sloping to the rear plate top y -3.50 h 1.42 (the side view's rear guard outline hides it), upper rear plate to 0.98, lower rear plate sloping to the belly at y -3.30 (data 25 mm @ 64; rear view sees the plates 0.53..1.64) |
| Panniers | x 0.80..1.40; side plate front edge y 3.12 (h 0.87..1.60), lower edge sloping to the bottom h 0.70 at y 2.78, bottom 0.70 to y -2.62, rear edge y -2.72 |
| Front guards | y 2.45..3.72, x 0.78..1.42, top 1.655 to y 3.07 (built 1.675, 2 cm over the track grousers), rounded front (column scan: 1.60 at 3.38, 1.50 at 3.48, 1.40 at 3.58, 1.30 at 3.65, 1.20 at 3.68) down to the flap face y 3.72 h 1.06; flaps h 0.795..1.06 |
| Rear guards | y -2.70..-3.53, top 1.67 rounded down to h 1.0 |
| Escape door | centre y 1.13 h 1.01, d 0.50 |
| Side bin / air intake | y -0.53..-2.03 h 0.93..1.23 / y -0.60..-2.05, box h 1.25..1.55, hood ridge 1.62; out to x 1.66 / 1.70 |
| Turret ring | centre y **+0.11** (midpoint of the turret base: side view 1.17 .. -0.94, top view 1.15 .. -0.945; no ring drawn), h **1.66** (hull roof) |
| Turret | base skirt 1.66..1.79 (flaring 4.5 cm; round 2), walls 1.79..2.34 bulging 1.2 cm at mid height (front face top 2.27), plan corners filleted 0.32 (front) / 0.33 (right rear) / 0.12 (chamfer ends) on the drawn corner points (round 2), flat roof **2.45** (side view 2.44-2.48) sloping down to 2.31 at the front; front face y 1.15, rear face -0.945, width 1.77 at the walls (+0.885 / -0.86), 1.81 over the skirt, 1.88 with the tube; rear bin y -0.93..-1.55, h 1.86..2.37, x +-0.47; cupola centre y -0.20 x -0.42, d 0.72 |
| Gun axis | 75 mm h **2.02** (side 2.01-2.06, front 1.99-2.04); 95 mm h **1.97** (VIII sheet: 5-9 cm lower in the recess) |
| 75 mm | tube d 0.125 -> 0.095 drawn, collar y 2.68..2.78, muzzle brake y 2.80..3.08 (d 0.14 -> 0.185); muzzle y **3.08** -> ring-to-muzzle **2.97**; trunnion y 1.00 (est.: 0.15 behind the face) |
| 95 mm | (VIII sheet, aligned on the turret front face) tube d 0.15, counterweight collar y 1.80..2.16 d 0.195; muzzle y **2.16** -> ring-to-muzzle **2.05**; gun axis / trunnion **5 cm lower** than the 75 mm, as drawn: the VIII side view puts the bore 9 cm lower (1.945 vs 2.035, both sheets at their own scale with the turret roof at the same height), its front view 5 cm lower in the same recess; 1.97 taken (round 2: confirmed on both views) |
| Road wheels | d 0.316 (drawn; published 10 in), loaded centres h 0.232 at y +1.92 .. -1.85 (9, spacing 0.471: even fit of the drawn hubs, which scatter +-4 cm), raised y +2.628 / -2.464 h 0.41 |
| Idler / sprocket | track envelope round the front horn centre y 3.12 h 1.06 r 0.44 (track front 3.67 with the grousers), rear y -3.02 h 1.08 r 0.38 (track rear -3.51; drawn -3.525) (round 3); sprocket teeth r 0.36 |
| Track | x 0.82..1.355 (0.535; published 0.559), top run inner face 1.545, outer + grousers 1.62..1.66 |

## Modelling method (as applied)

1. The 4-view was cut into side / top / front / rear views at 250 px/m with origin = hull centre on the ground
   (`views.py`; top view de-rotated 0.75 deg); metric grid crops (`grid.py`) and hub detection on the side view for the
   wheel centres were used to read coordinates.
2. Parts placed top view first, then side, then front / rear, written by the scratch generator
   `/data/art/work/panzer_lanes/models_t2/churchill/tools/make_spec.py` into `assets/source/tanks/specs/churchill.json`
   and `churchill_variants.json` (side profiles extruded across X, convex hulls of explicit points for the guards, the
   intake and the turret shell, boxes, lathes).
3. `assets/source/tanks/build_churchill.py` runs the British build path (`build_matilda2.py` steps + `uk_common.py`,
   both unchanged: matilda2 / crusader glbs rebuild byte-identical) with the Churchill running gear (bogies), a gun
   block's own `axis_z` for the variants, and the hull-end inset rows; headless and deterministic (two builds
   byte-identical, base and variants).
4. Overlay check: orthographic Workbench renders at 250 px/m over the drawing, distance from every silhouette-edge
   pixel to the nearest drawn line (`render_ortho.py`, `overlay.py`). Round 1-2: side p50 0.8 / p95 6.0 cm; round 3: **side p50 0.8 / p95 5.6 cm, top 1.6 /
   5.2, front 1.6 / 7.2, rear 1.6 / 7.6**. Side p95 = the track's front run behind the flap (the model's envelope runs
   5-10 cm ahead of the drawn run), the tow cable / fittings drawn over the side plate edges and the aerial bases; top
   p95 = the spare links and door hinge standing 2-4 cm off the side plate; front / rear p95 = the air intakes (drawn
   tilted outward) and the rear fittings. Not covered by the drawing: the hull nose behind the horns (front view + Bovington photo), the
   bogie details (photos), the 95 mm piece's real shape (IWM KID 961).

## Drawing vs data (the drawing wins; data proposal in `specs/churchill_variants.json`, fitted into `data/` in round 3; the Data column is the pre-fit estimate)

`data/tanks/allies/churchill.json` shape values are estimates (B108). CHECK lines of the build:

| Value | Measured (drawing / model) | Data | Diff |
|---|---|---|---|
| hull length_m | 7.44 (over the tracks 7.18) | 7.44 | 0 |
| hull width_m | **2.80** (3.40 over the intakes) | 3.25 | -0.45 |
| hull height_m (roof) | **1.66** (guards 1.67) | 1.75 | -0.09 |
| front_inset_from_m / front_top_inset_m | **1.30 / 0.45** (guard front rounding: model inset 0.07 at 1.3, 0.14 at 1.4, 0.27 at 1.5, 0.32 at 1.6, 0.65 at the guard top 1.655) | 1.4 / 0.8 | -0.10 / -0.35 |
| rear_inset_from_m / rear_top_inset_m | **1.5 / 0.60** (tow eyes / rear guards to 1.5, then the guards' rounding and the sloping rear deck: 0.48 at 1.6) | 0 / 0 | new |
| turret ring_height_m | **1.66** | 1.75 | -0.09 |
| turret pivot_offset_m | **0.11** | 0.30 | -0.19 |
| turret length_m | **2.74** (mantlet 1.19 .. bin -1.55; shell 2.16) | 2.70 | +0.04 |
| turret width_m | **1.88** (shell 1.81 over the base skirt + the tube) | 2.30 | -0.42 |
| turret height_m (roof above the ring) | **0.79** (cupola 0.87) | 0.74 | +0.05 |
| turret box_offset_m | **-0.29** | +0.05 | -0.34 |
| muzzle height_m | **2.02** (95 mm 1.97) | 2.05 | -0.03 |
| barrel_length_m 75 mm (ring-to-muzzle) | **2.97** | 3.30 (`qf75.json` and the tank) | -0.33 |
| barrel_length_m 95 mm | **2.05** | 2.50 (cs_95 configuration shape) | -0.45 |

The proposal also gives `cs_95` its own `shape.muzzle` (2.05 at 1.97). The muzzle sits behind the track horns (the
75's brake ends 0.64 m behind the mud flaps): the shell starts inside the hull's hit box in front of the turret.

## Godot check

`godot --headless --path . --import`, then `check_variants.gd -- churchill`:

- with `data/tanks/allies/churchill.json` (round 3: the data is fitted to the proposal below): **2 / 2 ok** (muzzle
  2.970 / 2.050); before the fit it failed only on the ring (h 1.75, pivot 0.30) and barrel (3.30 / 2.50);
- with the proposal (`--proposal res://assets/source/tanks/specs/churchill_variants.json`): **2 / 2 ok** (node
  contract, ring, muzzle 2.970 / 2.050).
- `check_weathering.gd -- churchill churchill_variants`: Hull alpha mean 0.77, Turret 0.91, Gun 0.95, tracks 0.35,
  wheels 0.43 (crusader: Hull 0.74, Turret 0.87, tracks 0.34).

Node contract: Hull > Turret (1.66, ring y 0.11 -> Godot z -0.11) > Gun (trunnion y 1.00, h 2.02) > Muzzle;
TrackL / TrackR (`tank_track`), WheelsL / WheelsR under Hull; `.glb.import` files map `tank_palette` / `tank_track`
to the shared materials. No `Kit_` parts: the data has no kits for this family.

## Triangles

| Node | Round 1 |
|---|---|
| Hull | 2,866 (round 3: 2,914, guards wrapped round the track) |
| Turret | 1,374 (round 2: 1,564, filleted corners and the base skirt) |
| Gun (75 mm, base) / Gun_qf95_how | 420 / 420 |
| TrackL / TrackR | 1,568 each |
| WheelsL / WheelsR | 2,048 each (11 bogies: outer disc 10 segments, inner disc 8, carrier, link, spring; idler, sprocket) |
| **Total** 75 mm (gun_75) / 95 mm (cs_95) | round 1 **11,892**; round 2 **12,082**; round 3 **12,114** (tracks 1,560 each) |

## Paint and readability

- British scheme from `specs/uk_scheme.json` (SCC 2 brown, plain), Allied white stars: a flat top-facing star on the
  engine hatch (clear of the turret bin's sweep), both pannier side plates between the spare links and the side bin,
  both turret sides. Realism recipe: `paint.weathering` with the palette defaults, the high mud band ending at 1.05 m
  as on the matilda2 / crusader (the pannier side plates reach down to 0.70); exhaust pipes in `exhaust_rust`; no edge
  wear on parts under 5 cm.
- Tone steps as the crusader: dark ring band and turret collar, turret walls x0.86 vs roof, hull sides x0.84 vs tops,
  hull roof x0.9, engine deck a further x0.9, running gear x0.8.
- **Gun read (game-camera exception, differs from the matilda2 / crusader)**: the Churchill's muzzle stops between
  its own track horns, so the gun lies over the dusty hull top rather than the ground; the crusader-style light tube
  vanished there (round 1 first lineup). The 75's tube is `uk:dark` (r 0.066..0.060, drawn 0.0625..0.0475) with a
  pale `metal_worn` brake: a dark line with a pale tip over the nose gap.

## Variants (ADR 0025)

`churchill_variants.glb`: `Gun_qf75` (+ `Muzzle_qf75`, extras slot gun, variant qf75, attach Turret, turret base,
base true; same build step as the base `Gun`) and `Gun_qf95_how` (+ `Muzzle_qf95_how`, trunnion 5 cm lower). No
Turret_ / Hull_ nodes: the VIII used the VII turret and hull.

- **75 mm** (gun_75, base): sleeve, dark tube, collar, pale single-baffle brake in `uk_scc2_light` (round 3; was bare-steel `metal_worn`) with its side port; internal mantlet
  block in the recess; coax Besa left of the gun.
- **95 mm howitzer** (cs_95, Churchill VIII): fat dark tube with the muzzle counterweight collar (drawn on 75088, the
  real piece on the Cromwell VI, IWM KID 961), deeper mantlet block with a gun boss; muzzle 2.05 from the ring.
- Game-camera exceptions (spec `_doc` of each gun): 95 mm tube r 0.109 (+45 % over the drawn 0.075) and collar r 0.137
  (+40 % over the drawn 0.0975), both `uk:dark` (round 2: round 1's r 0.16 collar in `steel_dark` read as a grey can wider
  than the mantlet recess); 75 mm tube dark with the pale brake. At the default zoom the 75 reads as a long dark line with a pale tip reaching the horns,
  the 95 as a short fat dark stub 1 m ahead of the turret, at all four headings (`variants_game_view.png`); at far zoom
  (round 2, with the slimmer collar in the tube tone) the read is the length: the 75's pale tip at the horns vs the
  stub ending over the nose hatches, at all four headings (review sheet 52).

## Team plate (proposal for `data/view/models.json`)

`team_plate_position_m` **[-0.05, 0.80, -0.15]** with `team_plate_size_m` **[0.6, 0.4]**: on the turret roof (Turret
frame, y 0.79 = roof above the ring + 1 cm), in the clear patch between the loader's hatch / cupola (behind) and the
periscopes and sight dome (ahead); the default 0.8 x 0.7 plate would cover the cupola and the hatch.

## Gun clearance over the hull (`tools/clearance.py`: vertical gap from every gun vertex to the hull top)

| Gun | turret 0 | 30 | 60-120 | 150 | 180 (straight back) |
|---|---|---|---|---|---|
| 75 mm | clears -12 (1 cm) | front guard from **-9** | clears -12 (20-34 cm) | from **-11** | engine deck from **-7** |
| 95 mm | driver's periscopes from **-9** | clears -12 (2 cm) | clears -12 (7-24 cm) | clears -12 (2 cm) | engine deck from **-7** |

Data / game follow-up (B135): depression over the rear arc should stop at about -6 deg; the 95 over the front at
about -7 (real howitzer -5).

## Known gaps (round 2)

- Tow cable along the side plate, tools, the side plate's bolt strips and the rails at the pannier top edge, the
  front guards' stiffening ribs, headlamps not modelled.
- Bogie castings are boxes / rods; the inner road wheels are plain discs.
- Track links are static geometry (texture scroll in game); the front run behind the flaps is a straight envelope. The
  guards are wrapped round the track envelope with 1.6-1.8 cm to spare (`critic/r2/guard_check.py`: 0 vertices outside).
- One flat brown apart from tone steps.
- Drawing licence "unknown, check": overlays on the drawing stay in scratch / review.

## Rebuild

```bash
python3 /data/art/work/panzer_lanes/models_t2/churchill/tools/make_spec.py      # scratch generator -> specs
blender -b --factory-startup -P assets/source/tanks/build_churchill.py -- --spec assets/source/tanks/specs/churchill.json \
    --out assets/models/tanks/churchill.glb [--blend x.blend] [--strict] [--data <tank data json>]
blender -b --factory-startup -P assets/source/tanks/build_churchill.py -- --spec assets/source/tanks/specs/churchill.json \
    --variants assets/source/tanks/specs/churchill_variants.json --out assets/models/tanks/churchill_variants.glb
godot --headless --path . --import
godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- churchill \
    [--proposal res://assets/source/tanks/specs/churchill_variants.json]
```

Review renders and sheets: `/data/art/work/panzer_lanes/models_t2/churchill/tools/` (`views.py`, `grid.py`,
`pxcrop.py`, `render_ortho.py`, `overlay.py`, `lineup.py`, `rvw.py`, `clearance.py`, `sheets.py`, `round.sh`,
`fetch_commons.py`); work dir, not in git.

## Critique log

- **Round 1** (modeller, 2026-12-01): first build from the drawing. Overlay side 0.8 / 6.0, top 1.6 / 5.2, front
  1.6 / 7.2, rear 1.6 / 7.6 cm. During the round: the guns first vanished at the game camera (light tube over the
  dusty hull) -> dark 75 tube with a pale brake, fatter 95; the turret got rounder vertical corners and a 4-step
  rounded roof edge; the turret plan kept the drawn left-rear chamfer with the tube on it; the front-face slots added;
  front guard rounding re-read by a column scan of the side view; the rear deck slopes down to a lower rear plate
  (the drawn rear guard outline hides the deck). check_variants: data 2 FAIL (ring / barrel only), proposal 2 / 2
  ok; two builds byte-identical; 11,892 triangles.
  **Critic**: ready for David (both guns); identity yes, proportions on the drawing, style mostly (flat brown on big
  plates, turret flatter than the cast VII), variants read apart. Optional polish: turret softness; depression clips
  (data follow-up, B135). Backlog: 95 mm collar a grey can wider than the recess, black slots on the front guard tops,
  confirm the 95's lower trunnion, no tow cable / tools / headlamps, track front run 5-10 cm ahead of the drawn run.
- **Round 2** (modeller, polish asked by the orchestrator): turret corners filleted in plan (0.32 front, 0.33 right
  rear, 0.12 at the chamfer ends) on the drawn corner points, a 4.5 cm flared base skirt and a 1.2 cm wall bulge;
  95 mm tube r 0.109 / collar r 0.137 (+45 / +40 % over drawn), collar in the tube's `uk:dark` (no grey can); the
  "black slots" on the front guard tops were the track's grouser tops touching the guard top (both at 1.655: dark
  link texture z-fighting through), fixed by raising the guard top to 1.675 (2 cm, inside the drawing's line width);
  the 95's trunnion 5 cm lower confirmed on both VIII views (table above). Overlay unchanged (side 0.8 / 6.0, top
  1.6 / 5.2, front 1.6 / 7.2, rear 1.6 / 7.6); check_variants data 2 FAIL (ring / barrel), proposal 2 / 2 ok; two
  builds byte-identical; 12,082 triangles. Left: the depression clips (B135, data), tow cable / tools / headlamps,
  track front run, flat brown (scheme).

- **Round 2 critic-expert**: ready for David with one fix: the track came through the guards (front noses 1.2 cm at
  h 1.35-1.41, rear guards up to 5.2 cm from h 1.03 to 1.61; the scrolling texture would crawl there). Backlog: depression
  limits (B135), flat front-face slots, road wheels like balls in close-up, no tow cable / tools / headlamps.
- **Round 3** (modeller, last touch-up): rear track envelope r 0.44 -> 0.38 (track rear -3.51, drawn -3.525), front
  envelope 3 cm back (y 3.12); both guard profiles are now the convex hull of the drawn profile and the track's outer
  envelope (links + grousers) inflated 2 cm, written in order: `guard_check.py` 0 / 0 vertices outside (closest 1.6 /
  1.8 cm inside), rear guard top 1.675. 75 mm brake in `uk_scc2_light`. Overlay side 0.8 / 5.6 (was 6.0), top 1.6 / 5.2,
  front 1.6 / 7.2, rear 1.6 / 7.6 cm. Data now fitted to the proposal: check_variants passes without `--proposal`
  (2 / 2 ok); check_weathering unchanged; two builds byte-identical; 12,114 triangles.

## Taste for David

- **Dark 75 mm tube** with a pale brake (unlike the light tubes of the matilda2 / crusader): the Churchill's gun lies
  over its own hull, where a light tube disappears.
- **95 mm tube ~40-45 % fatter than drawn** (round 2; round 1 had +60 %): with its length, what tells the VIII from
  the VII from above.
- **Allied white stars** (engine hatch, pannier sides, turret sides), as the other British tanks.
- **Paint**: plain SCC 2 brown (`uk_scheme.json`); a 1944 Churchill VII would be SCC 15 olive drab.
- **Front guards** fitted (drawing, Bovington) vs the Duxford tank without them (idler and horn visible).

## Texture bake (2026-12-03, texture-rollout)

Baked, painted, weathered textures as pz4g / m4_75 ([ADR 0039](../../decisions/0039-baked-tank-textures.md), recipe
[TEXTURE_GUIDE](../../process/TEXTURE_GUIDE.md)), base and every variant part in one 2048² atlas
(`assets/textures/tanks/churchill/`, `assets/source/tanks/bake/churchill.json`). British SCC 2 block as matilda2 / crusader (tones, `base_swatch`, SCC 14 camo option off, thin tan edge wear), stars painted in; cast turret. Mud band as pz3 (deck 1.66 m). The QF 75's pale brake reads ~7 % less than before the bake but still apart from the 95 mm CS stub (critic). 153 px/m. On screen (119,100,81), hue 30 (the measure counts the dark track runs over the panniers). Tris 12114 -> 11964. check_textures 0 failures (16.0 MB VRAM,
21.3 with the camo albedo; 7-9 draw calls), check_variants unchanged; critic tier 2: ready. Review: `review/texture_rollout_2026-12-02/` `32_churchill_closeup.png`, `72_churchill_camo.png`.

## Attached-details fix (2026-12-21)

Rule: MODEL_GUIDE 2 rule 19 / ADR 0072. Seats only, no change to the armour, gun or running gear; re-baked. Coordinates
are spec metres (x right, y forward, z up).

- `rear_hitch` x2: (+-1.10, -3.62, 1.40) free behind the rounded guards -> (+-0.70, -3.49, 1.475), 0.46 long: lugs let into the
  rear deck corners above the exhausts, where 71996 draws them (x 0.67, z 1.4-1.6). Rear end still y -3.72, so the length and
  the hull insets hold. Declared stand-off (cantilever).
- Also: `tow_hook` 4.8 cm back onto the nose plate; both turret `periscope`s 1.8 cm down and tilted 3.2 deg onto the roof.

`check_attached` churchill: FAIL 2 -> 2, FREE 5 -> 0 (rest = fleet backlog, not touched). `check_textures`, `check_weathering`: 0 failures. `check_variants`: the failure on `qf6_57` (in `data/`, no mesh yet) is the same with the old glb.
Before / after close-ups (scratch): `/data/art/work/panzer_lanes/attached_details/fleet/churchill/`. Waits for a fresh critic.

### Round 2 (2026-12-22, after the fleet critic)

- `sight_dome`: 3.5 cm down and tilted 3.2 deg onto the front roof, like the periscopes.
- Scan: every cyl / lathe base rim and every loose mesh island of the glb against the rest of the mesh (`check_attached` does not measure cyl / lathe). Turret and hull: no other hover (the side tube stands on its two brackets, the exhausts on the rear plate).
- `check_attached` totals unchanged (FAIL 2, FREE 0). Left (critic, backlog): the hitches read as square beams, the drawing has a shorter lug with a rounded eye.

# wespe
- Date: 2026-12-09 (round 1, critic R1 + critic-expert R2 ready for David, polish round)
- Made by: modeller for model-wespe
- What: Sd.Kfz. 124 **Wespe** (10.5 cm leFH 18/2 (Sf.) auf Fahrgestell Panzerkampfwagen II), reference-driven model
  ([ADR 0017](../../decisions/0017-reference-driven-tank-models.md)), casemate convention
  ([ADR 0037](../../decisions/0037-casemate-model-gun-mount-as-turret.md)), baked textures
  ([ADR 0039](../../decisions/0039-baked-tank-textures.md)): `assets/models/tanks/wespe.glb` and `wespe_variants.glb`
  (one gun, `Gun_lefh18_105`). **Model only**: no data/ entry, no game integration
  ([ADR 0051](../../decisions/0051-artillery-mode-on-howitzer-tanks.md): dedicated SPG tanks come later).
- Source / licence: own work; references linked only, never committed
- Status: **ready for David** (critic R1, critic-expert R2); polished (brake, team plate); review folder
  `/data/panzer_lanes/review/spg_models_2026-12-09/wespe/`

## Look at these first (model only)

1. `lineup_game_camera.png`: the Wespe between the Pz II and the Brummbär at the default game camera (Godot, real GPU,
   game light, baked textures; native crop shown 4x nearest).
2. `game_view_default.png`, `game_view_far.png`: headings 0 / 35 / 90 / 150 / 180 / 270 / 320, native pixels.
3. `closeups.png` (front 3/4, rear 3/4, side, top, into the open compartment), `turntable.png`, `poses.png`
   (traverse ±17°, elevation +42° / -5°), `closeup_brake.png`, `ortho_model_only.png`, `team_plate_proposal.png`.

The sheets with the drawing or the photos in them (overlay, vs photos) stay in the work folder
(`/data/art/work/panzer_lanes/wespe/round1/`, `round3/`, each with `INDEX.md`): the drawing's licence is unknown.

## Version modelled and why

A **typical series-production Wespe, 1943-44** (Feb 1943 - mid 1944, ~676-682 gun vehicles): the lengthened Pz II
chassis with the engine moved to the middle, front sprocket, **five road wheels, three return rollers**, rear idler;
the production **three-sided driver's hood** (the round hood was the prototype's only, tanks-encyclopedia); the open
fighting compartment at the rear with sloped 10 mm side walls, angled front plates and the two curved shields flanking
the gun, fold-down rear door; the **leFH 18/2 with its muzzle brake**. The drawing (the-blueprints 79881) and the
Saumur and Munster vehicles agree on all of it. Differences between production lots that do **not** change the
silhouette and are left out: the volute-spring bump stops added on wheels 1-2 (and later 5) during production; the
crews' extra stowage. The Kubinka vehicle shows a plain muzzle without the brake (a replaced barrel?); not built, the
brake is on the drawing, at Saumur and Munster and is what the type is known for. No second version with a clearly
different silhouette was found, so no question for David on the version.

## References

All files in `/data/art/cache/wespe/` (outside git), list with URLs, authors and licences in `sources.txt`. Proportions
and details only; never traced mesh-for-mesh, imported or shipped.

- **Primary drawing**: `blueprints/tb_79881.png`, the-blueprints.com 79881 "Sd.Kfz. 124 Wespe 10.5cm leFH18-2
  Fahrgestell auf Geschutzwagen PzKpfw II (Sf)", 1830 x 2482, 4-view (side, top, front, rear); sent in by Dr Dan
  Saranga, original author and licence **unknown, check**. Views cut at one scale in `blueprints/views/` (`views.json`).
- **Photos** (Wikimedia Commons): Saumur, Musée des Blindés: Alan Wilson (CC BY-SA 2.0), Alf van Beem pic-1..4 (CC0),
  Matthias Holländer (CC0), Duch.seb (CC BY-SA 4.0); Munster, Panzermuseum: Werner Willmann (CC BY 2.5, incl. the
  fighting compartment), Masur (CC0, interior), Banznerfahrer 0307-0309 (CC BY-SA 3.0; 0307 is the museum plate with
  4.81 / 2.28 / 2.30 m), Darkone (CC BY-SA 2.5), baku13 (CC BY-SA 3.0); Kubinka: Galin V. P. (public domain), Mike1979
  Russia (CC BY-SA 3.0), Uwe Brodrecht (CC BY-SA 2.0); wartime: Bundesarchiv 146-1983-003-15 and 101I-311-0913-23
  (CC BY-SA 3.0 de).
- **Text**: tanks-encyclopedia.com "10.5 cm leFH 18/2 (Sf.) ... Wespe" (M. Pantelic 2021, after Kagero / Wings & Wheels):
  dimensions, 550 mm road wheels, 755 mm sprocket, 650 mm idler, three 220 mm return rollers, 300 mm track of 108 links,
  -5 / +42°, traverse 20° (or 17°) each way, hood, shields, rear door, ammunition stowage; ww2-weapons.com (traverse 17°
  left / 17° right, -5 / +42°).

## Scale check

| Dimension | Published | Drawing at 333 px/m |
|---|---|---|
| Overall length (track front .. muffler) | 4.81 m (all sources, Munster plate) | 1604 px = 4.817 m |
| Height (ground .. shield top) | 2.30 m | 763 px = 2.29 m |
| Road wheel | 550 mm | outer line 186 px = 0.559 m |
| Idler | 650 mm | 0.65 m (r 0.326) |
| Width | 2.28 m | front view 795 px at 346 px/m = 2.30 m; top view 775 px = 2.33 m at 333 (resampled across to 2.28) |
| Track width | 300 mm | front view 108 px = 0.31 m |

The side view is isotropic at **333 px/m** (three dimensions agree within 0.5 %); the top view matches the side view
along the length (compartment front 737 vs 741 px) and is 2 % wide across (resampled to the published 2.28 m); the
front and rear views are drawn at ~346 px/m (resampled to 333). Overall model: **4.84 x 2.28 x 2.285 m** (the track
wraps 2.4 cm further forward round the sprocket than drawn; the shield top 1.5 cm under the published 2.30).
Track loop 9.87 m = 109.7 links of 90 mm (published 108 links: +1.5 %, the drawing's sprocket - idler span).

## Measured dimensions

Metres; y = forward of the hull centre (midpoint of the 4.81 m), h = height above the ground; read on the views as
pixel runs (`tools/runs.py`), ±1-2 cm. "est." = not drawn.

| Item | Value | Data key / note |
|---|---|---|
| Hull length overall (track front .. muffler, no gun) | 4.81 (y +2.40 .. -2.41); model 4.837 | `shape.hull.length_m` 4.81 |
| Width: fenders ±1.14 (published 2.28); compartment base / sponsons ±1.10; over the tracks 2.19 (0.795-1.095 a side) | 2.28 | `shape.hull.width_m` 2.28 (no skirts) |
| Compartment base / deck / glacis top at the compartment front | h 1.42 (side 1.414, front 1.427, rear 1.42) | `shape.hull.height_m` 1.42 in the proposal; the open walls reach 2.285 (see "Drawing vs data") |
| Fighting compartment walls | front corner top h 2.285 (y -0.625), side wall top falling to 1.89 at y -2.05, rear wall top 1.83 (y -2.11); walls lean in 17° (±1.10 at the base, ±0.836 at the top) | hit volume: question for the data task |
| Front | nose plate 13° to the nose top edge y 2.24 h 0.93; glacis 16° up to y 0.49 h 1.42; front plates from the side-wall corner (y -0.354 base / -0.625 top) to the fold (X ±0.74 base / ±0.45 top) | ADR 0030: front leans back from h 0.93 (nose top); at the deck (1.42) the front is at y 0.49 (inset 1.92) |
| Rear | hull rear plate vertical y -2.245 from h 0.55 to 1.42; rear wall leaning in to y -2.11 at h 1.83 | rear inset from 1.42; 0.14 at 1.83 |
| Driver's hood | wedge on the glacis, X -0.43 .. +0.10 at the base (y 1.72), roof h 1.42 from y 1.54 (X -0.36 .. +0.08) back to the deck (X -0.58 .. +0.21 at y 0.49); front plate 28° | centred 0.17 m left of the centre line |
| Gun traverse pivot (gun mount = `Turret` origin) | x 0, y -0.68, h 1.42 (centre of the shield arcs in the top view) | casemate: `turret.casemate`, `gun_arc_deg` 17 |
| Trunnion (`Gun` origin) | y -0.45, h 1.915 | est. (leFH 18 cradle rear; not visible on the drawing) |
| Gun axis height | 1.915 (brake and tube centres 1.914-1.916) | `shape.muzzle.height_m` |
| Hull centre -> muzzle | 2.08 (brake front face 2.077) | configuration `shape.muzzle.barrel_length_m` 2.08 |
| Elevation / traverse | -5 .. +42° / ±17° (ww2-weapons; tanks-encyclopedia "20 or 17") | gun file proposal `lefh18_105` |
| Gun mount box (rel. the pivot) | x ±0.626, y -0.333 .. +0.759, h 0 .. 0.865 (MOUNTBOX) | |
| Road wheels | Ø 0.55, h 0.31, y +1.337 / +0.757 / +0.177 / -0.403 / -0.983 (drawn 1.342 / 0.751 / 0.168 / -0.398 / -0.977, evened to the 0.58 pitch) | spec only |
| Return rollers | Ø 0.22, (y, h) (1.26, 0.89), (0.17, 0.855), (-0.92, 0.85) | |
| Sprocket / idler | (2.00, 0.625) Ø 0.755 / (-1.815, 0.58) Ø 0.65 | |
| Track | 0.30 wide, 90 mm pitch, top run h ~1.0 | |
| Fenders | h 1.105, front edge y 2.25 dropping to 0.96, rear section dropping from y -0.96 to 0.93 at y -2.24 | |

## Drawing vs data

There is no `data/tanks/germany/wespe.json` yet. The variants spec's `data_proposal` holds the model-measured numbers
(`tank.shape`, `turret.casemate` / `gun_arc_deg` 17, one stock configuration `lefh18` with gun `lefh18_105`, barrel
2.08) and a gun stub `guns.lefh18_105` (calibre 105, elevation -5 / +42, barrel 2.08); the builder uses it as the
stand-in and prints CHECK lines (all ok). **For the data task**: `shape.hull.height_m` = 1.42 is the compartment base
(the deck a turretless hull would have); the open compartment walls rise to 2.285. Whether the hit volume should
reach the wall tops (and with which front / rear insets: the walls start 0.6-0.9 m behind the hull ends) is a data
decision; the numbers are in the table above.

## Method as applied

1. Views cut from the drawing at 333 px/m with the origin on the ground under the midpoint of the 4.81 m
   (`/data/art/work/panzer_lanes/wespe/tools/views.py`, `views.json`); every coordinate read as pixel runs along rows and
   columns of the views (`tools/runs.py`, `tools/grid.py`) and the photos for the parts the drawing does not settle
   (the hood's three sides, the idler disc, the interior, the rear well).
2. Spec written by `tools/make_spec.py` (scratch) into `assets/source/tanks/specs/wespe.json` / `wespe_variants.json`.
3. `assets/source/tanks/build_wespe.py`: a module over `build_pz2.py` (Pz II running gear: swing arms, leaf springs,
   dished sprocket and idler) and `build_pz4g.py` (part types, track, gun lathe, markings, determinism), both unchanged.
   It adds the casemate checks, interior faces (`interior`, `inner_paint` / `inner_center`, `interior_shade` 0.78) and
   the one-gun variants glb. No shared builder file was changed.
4. Every round: build, ortho renders, overlay (`tools/round.sh`), pose clearance (`tools/clearance.py`).

Overlay (silhouette-edge distance to the nearest drawn line, after the polish round): **side p50 0.3 / p95 3.3 cm, top
0.0 / 6.3, front 0.3 / 3.0, rear 0.3 / 3.3** (max 10.8 / 11.1 / 6.0 / 4.8). The tails: the sprocket's track 2.4 cm ahead of
the drawn one, fender stowage drawn differently, the headlight and tow eyes. Interior parts (shields, racks) are not
covered by a silhouette; their feature edges over the drawing are in `09_edges_on_drawing_SCRATCH.png`.

## Designed parts

None: the Wespe is a real vehicle. Parts the drawing does not settle and that are **interpreted** (not invented):

- The **curved shields** flanking the gun: the drawing shows them in the side view (the front at the slot, y 0.08 at
  the deck to -0.13 at the top), the front view (fold at X ±0.74 / ±0.45, slot ±0.13) and as arcs centred y -0.69 in the
  top view; the Munster interior photo shows them curved. Built as one conical slab a side (r 0.76 at the deck, 0.55 at
  the top about the pivot) that traverses with the gun behind fixed front facets. The real mechanism (which parts are
  fixed and which traverse) is not shown on any reference; this split is the one that lets the gun traverse ±17° with
  the narrow slot of the drawing.
- **Trunnion** y -0.45 (leFH 18 cradle rear, est.), the top carriage and cheeks (hidden under the gun at the game camera).
- The **travel lock** is modelled folded forward on the glacis (the drawing shows it raised under the barrel; the game
  traverses and fires the gun).

## Variants / kits

One gun, no kits, no hull or turret variants. `wespe_variants.glb` holds `Gun_lefh18_105` (the base gun, extras `base`)
with `Muzzle_lefh18_105`, because `check_variants.gd` and the bake read `<id>.glb` and `<id>_variants.glb` together.

## Clearance

`tools/clearance.py` (BVH intersection of the transformed meshes, every degree of traverse -17..+17 at elevation -5,
-3, 0, 10, 20, 30, 42): **no intersection** of gun / mount / hull. Smallest vertical gap of the gun over the hull at -5°:
0.115 m (over the driver's hood). At +42° the breech swings down into the loaders' well (platform edge at y -0.72,
top-carriage plate kept forward of its path).

## Godot check

```
godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- wespe --proposal res://assets/source/tanks/specs/wespe_variants.json
COMBO lefh18/lefh18_105 no kits  hull base  turret base  tris 11426  muzzle 2.080 (data 2.080)  ok  casemate muzzle: height 1.915, lateral +0.000, pivot (x +0.000, h 1.420, fwd -0.680)
CHECK wespe: 1 combinations, 0 failures
```

Also run with a provisional data file (`/data/art/work/panzer_lanes/wespe/wespe_provisional.json`, `--data`): same
result. `check_textures.gd -- wespe`: 0 failures, 16.0 MB VRAM (21.3 MB with the camo albedo), 7 mesh surfaces (5 body
+ 2 tracks). `check_weathering.gd`: Hull alpha mean 0.705, Turret 0.909, Gun 0.946, tracks 0.35, wheels 0.34-0.35.
Node tree: `wespe > Hull > {Turret (0, 1.42, 0.68 Godot) > Gun > Muzzle, TrackL/R, WheelsL/R}`.

## Triangles

| Node | Built | Baked |
|---|---|---|
| Hull (chassis, walls, interior) | 3,632 | |
| Turret (gun mount, shields) | 396 | |
| Gun (incl. the two-baffle brake, cradle slide) | 944 | |
| TrackL / TrackR | 1,736 each | |
| WheelsL / WheelsR | 1,536 each | |
| **Total** | **11,516** | **11,426** (bake drops the marking decals) |

## Paint and readability

German scheme as the other German tanks (A35): Dunkelgelb with the palette `ger_late_patches`, plain running gear,
crosses on both side walls (in the wall plane, y -1.15 h 1.86) and on the left of the rear door; camo option = the pz4g
spray3 (off). Gun in Dunkelgelb x0.72 (rule 3, as pz4g), the gun mount x0.86, interior faces `base_plain` x0.78 plus
the baked AO so the open compartment reads as a well from above; breech, radio and shell noses in dark steel. Gun not
thickened (no game-camera exception): tube Ø 0.14-0.15 as drawn. Muzzle brake (polish round, both critics): the
two-baffle leFH 18/2 brake, body Ø 0.24 (1.7x the tube, Munster / Saumur photos; the drawing's outline 0.22), flared
collar, two chambers with open side windows over a dark core, front face in body colour with the dark Ø 0.105 bore;
a vertex value step (x0.75 round the brake) keeps it the dark end of the gun. At the default zoom the gun reads as a
line with a dark brake end, the open compartment and the walls carry the identity. Bake: `bake/wespe.json` (pz2's mud
band for the 1.42 m deck), 2048 atlas, 180 px/m, 1,504 islands.

## Team plate

Proposal for `data/view/models.json` (gun-mount `Turret` frame: x right, y up from the pivot, z = -forward):
`team_plate_position_m` [0.0, -0.293, 0.76], `team_plate_size_m` [0.86, 0.32]: on the loaders' well floor behind the
breech (h 1.127, y -1.28 .. -1.60; the floor is 1.43 m between the benches), clear of the benches and shell racks over
the whole ±17° arc (corners 2-3 cm), visible at every heading; at 180 the breech covers its middle and both ends show
(`team_plate_proposal.png`, headings 0 / 150 / 180 / 270). Widened from 0.50 x 0.36 in the polish round (critic-expert). The alternative, the top carriage, lies under the gun and is hidden from above.

Suggested `models.json` entry: `"wespe": {"scene": "res://assets/models/tanks/wespe.glb", "offset_m": [0, 0, 0],
"team_plate_position_m": [0.0, -0.293, 0.76], "team_plate_size_m": [0.86, 0.32]}`.

## Known gaps

- Drawing licence unknown: kept out of git (proposed BUGS row).
- Road wheels 10-sided as the approved pz2 (tier-3 critics asked for 18-22 visible segments; +~2k triangles).
- Bump stops with volute springs (production change) not modelled; the drawing draws them small.
- The drawing's cut-out idler is built as the dished disc of the Munster vehicle (photos win for details).
- Antenna not modelled (radio on the left wall is; its aerial position is not clear on the photos).
- Interior simplified: floor, benches, two upright shell racks (2 x 5), propellant rack, radio, ammunition box, a short
  cradle slide behind the breech (the full riveted trough of the Munster interior would dig into the well floor at
  +42°); no MG34, crew kit, handwheel detail; rear door closed.
- Shadow-filter speckle in the open well at headings 0 / 35 / 320 (critic-expert: the view's B121, not the model;
  geometry cannot fix it). Proposed: raise B121 to S3 for open-topped vehicles.
- Track loop 109.7 links vs published 108; road-wheel pitch 0.58 (drawing) vs 0.595 on the pz2 model.
- Trunnion position estimated; the drawing's outer top-view arc (r ~1.0) is read as a floor rail and not modelled.
- No Zimmerit (not used on the Wespe anyway).

## Rebuild

```bash
python3 /data/art/work/panzer_lanes/wespe/tools/make_spec.py      # scratch generator -> specs/wespe*.json (optional)
blender -b --factory-startup -P assets/source/tanks/build_wespe.py -- --spec assets/source/tanks/specs/wespe.json --out assets/models/tanks/wespe.glb
blender -b --factory-startup -P assets/source/tanks/build_wespe.py -- --spec assets/source/tanks/specs/wespe.json \
    --variants assets/source/tanks/specs/wespe_variants.json --out assets/models/tanks/wespe_variants.glb
flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank wespe
tools/tank_texture_imports.sh wespe && godot --headless --path . --import
```

Two builds are byte-identical (base `5c78fa71…`, variants `5cdd74b9…`, sha256). Scratch tools:
`/data/art/work/panzer_lanes/wespe/tools/` (`views.py`, `runs.py`, `grid.py`, `make_spec.py`, `round.sh`, `overlay.py`,
`edges_overlay.py`, `clearance.py`, `closeup.py`, `wespe_shots.gd` + `run_shots.gd` (Godot captures without a data
entry), `shots.sh`, `sheets.py`).

## Critique log

- Round 1 (modeller, 2026-12-09): first build, baked. Pack `/data/art/work/panzer_lanes/wespe/round1/INDEX.md`.
- **Critic round 1** (critic, `/data/art/work/panzer_lanes/wespe/critic_round1.md`): **ready for David**, no fix-now.
  Identity yes, style mostly → yes. Backlog: 10-sided wheels (B131), gun tube close to the hull value at far 90 / 150 /
  270, plain-cylinder brake, team plate at 0 / 180 / 320 unchecked, drawing licence. Taste: gun read or look, well
  speckle (attributed to the racks), plate position.
- **Critic round 2** (critic-expert, final gate, `/data/art/work/panzer_lanes/wespe/critic_round2_expert.md`): **ready
  for David**, no fix-now. Identity yes, style mostly (the shared 10-sided wheels). Reverses round 1 on the well
  speckle: it is the view's shadow filter (B121, shown with a hard-shadow test), not the racks: a question for David
  and the view task. Backlog: brake (also the one dark Ø 0.22 disc front), team plate at 180 (wider ~0.9 m), no cradle
  slide behind the breech. Taste: tube as drawn, darker well floor as a stop-gap, plate position, edge-chip strength.
- **Polish round** (modeller): (1) muzzle brake rebuilt as the two-baffle leFH 18/2 brake (Ø 0.24 body, flared collar,
  two chambers with open side windows, body-colour face with the Ø 0.105 bore, a value step round it); (2) team plate
  proposal 0.86 x 0.32 at [0, -0.293, 0.76]; (3) short cradle slide behind the breech. Overlay unchanged (side p50 0.0
  → 0.3), clearance clear, 11,516 triangles, re-baked, checks 0 failures. Pack `/data/art/work/panzer_lanes/wespe/round3/INDEX.md`;
  review folder `/data/panzer_lanes/review/spg_models_2026-12-09/wespe/`.

## BUGS rows

Filed as [B352](../../BUGS.md) (view, the B121 speckle in the well), B353 (art leftovers), B354 (drawing licence):

- view | S3 (raise B121 for open-topped vehicles) | shadow-filter speckle inside the Wespe's open well, headings 0 / 35 /
  320, default and far (critic-expert `/data/art/work/panzer_lanes/wespe/critic_expert/speckle_and_plate_x8.png`)
- art | S4 | wespe road wheels 10-sided (as pz2, B131)
- art | S4 | wespe gun tube close to the hull value at far zoom 90 / 270 (tube as drawn; the brake carries the read)
- art | S4 | wespe interior: only a short cradle slide behind the breech (full trough clips the well floor at +42°)
- art | S4 | wespe drawing (the-blueprints 79881) licence unknown: kept out of git (B133 pattern)

## Questions for David

Asked in [APPROVALS](../../APPROVALS.md) A56.

1. Speckle in the open well (critic-expert): the game's shadow filter (B121) draws black / cream dither on the well floor
   at headings 0 / 35 / 320. Fix B121 in the view before the Wespe goes in, or a stop-gap now: a darker well floor
   (interior x0.78 → ~x0.55, departs from the real Dunkelgelb interior)?
2. Gun tube: as drawn (Ø 0.14, like the pz2), ~1.3x thicker, or a value step darker, for far zoom from the side?
3. Team plate on the loaders' well floor (0.86 x 0.32, shows at every heading) or on the driver's hood (needs a
   Hull-frame plate the view does not support today)?
4. Edge chips on the wall tops (dark dashes, pale rim; same recipe as every bake): keep or soften?

> **Former `panther` model.** Since 2026-12-22 the game's Panther is [another model](../../panther/README.md); these files stay only as
> the Jagdpanther's chassis, renamed `jagdpanther*` (running gear, atlas, and the parts in the variants glb). The text below is as written then.

# panther
- Date: 2026-12-03 (round 3)
- Made by: modeller for tier3-tanks
- What: Pz.Kpfw. Panther Ausf. G (Sd.Kfz. 171, mid-late 1944; tier 3 German medium), reference-driven model (ADR 0017):
  `assets/models/tanks/jagdpanther.glb` (base: 7.5 cm KwK 42 L/70) and `assets/models/tanks/jagdpanther_variants.glb` (ADR 0025:
  `Turret_g` (base), `Gun_kwk42_l70` (base), `Kit_schuerzen_hull` = data kit `panther_schuerzen`)
- Source / licence: own work; references linked only, never committed
- Status: critic-expert round 2 (final): base ready for David; `panther_schuerzen` fix round (S3) done in round 3, the kit goes to the next critic with the Jagdpanther conversion (design/models/jagdpanther) built into the same variants glb

## Look at these first (model only)

1. `game_view_default.png` / `game_view_far.png`: Godot captures (tank surface shader via the `tank_palette` import mapping,
   duel light, Xvfb), follow camera pitch 55 deg, fov 40, 103 m / 154.5 m, headings 0 / 35 / 90 / 150 / 180 / 270 / 320
   (turret ahead), native pixels. The hull is ~93-114 px long at default zoom, ~62-76 px far.
2. `closeup_front34.png`, `closeup_rear34.png`, `closeup_side.png`, `closeup_top.png` (Blender approval light, weathering
   preview); `poses.png` (turret 90 left / +18 ... rear -8, see Clearance).
3. `compare_photos.png`: the model at the angles of four museum photos (the side-by-side with the photos stays local:
   `/data/art/work/panzer_lanes/panther/r1/compare_photos_sbs.jpg`).
4. `team_plate.png` (Godot, the proposed plate on the roof, default and far zoom).
5. `lineup.png` (Pz IV G, Panther, Tiger I, M4 at one scale, side and 3/4), `kits.png` (base / Schürzen), `blueprint_ortho.png`
   (model orthos; the overlay on the drawing stays out of git, its licence is unknown).

## Variant modelled and why

Ausf. G, as the data file (`historical.variant_choice`): one-piece tapered sponson side, no driver's visor, ball-mounted
hull MG, rounded (no-chin) cast mantlet, rubber-tyred steel road wheels, no Zimmerit. Followed vehicle: the Bovington
Ausf. G (rounded mantlet, straight exhaust pipes, rear boxes, spare links on both sponson rears, Schürzen rails kept);
Saumur "332" confirms the rounded mantlet and the wheels. The chin mantlet (late G from Sep 1944) is not built.

## References

All files in `/data/art/cache/panther/` (outside git), list with URLs, authors and licences in `sources.md`.
Proportions and shapes only; never traced mesh-for-mesh or shipped.

- **Primary drawing**: `blueprints/tb_sdkfz171-pzkpfwv-panther-ausfg-7.png`, the-blueprints.com 63808 "Sd.Kfz. 171
  Pz.Kpfw.V Panther Ausf.G" 4-view (888 x 1083 px), sent in by Dr Dan Saranga; author and licence: unknown, check. Cut
  into views by `/data/art/work/panzer_lanes/panther/tools/views.py` (`blueprints/views/views.json`, 94 px/m, x4 resample
  for the overlays). One native pixel is ~1.06 cm, readings +-2 cm. The sheet draws Flammenvernichter exhausts.
- **Second drawing**: `blueprints/tb_pzkpfwv-panther-ausfg.gif`, the-blueprints.com 14615 (Saranga), unknown, check:
  plain exhausts, roof fan cover size.
- **Photos** (Wikimedia Commons): Bovington Ausf. G: Morio front-left / front-right / rear-left (CC BY-SA 4.0), Simon Q x6
  (CC BY 2.0), Paul Hermans x2 (CC BY-SA 4.0); Saumur: Alan Wilson "332 red" (CC BY-SA 2.0), Uwe Brodrecht x3 (CC BY-SA
  2.0), Falcon Photography (CC BY-SA 2.0); Koblenz x2, Kubinka x2, USAOM, Overloon (CC0). Photos win for fittings (exhausts,
  boxes, links, wheel interleave), the drawing for proportions.

## Scale check

94 px/m on the side, front and rear views (isotropic): front view track outer faces 308 px = 3.27 m (published) -> 94.2,
track width 63 px = 0.66 m -> 95.5, tread 245 px = 2.61 m -> 93.9; rear view 308 px -> 94.2; side view wheel 1..8
centres 369 px = 3.93 m (published ground contact 3.92); gun overhang muzzle .. nose 184 px = 1.96 m (Jentz 8.86 - 6.88 =
1.98); ground .. cupola AA ring 289.5 px = 3.08 m (published 2.99 to the cupola; the drawn AA ring adds ~0.08). Top view
native 93.1 px/m (617 px nose .. rear deck vs 623 on the side; 318 px over the skirt rails = 3.42 m with skirts,
published). The drawn road wheels are 0.82-0.84 m: built at the published 0.86 m. Overall with exhausts and tow eyes the
model measures 6.93 m, close to the published 6.87 m "hull length" (which therefore includes those fittings).

## Measured dimensions (MODEL_GUIDE section 3)

Metres, y forward of the hull centre (origin = midpoint of track front y +3.32 .. rear plate top edge y -3.314), h above
the ground. Read off the drawing first, then off the built mesh (`TURRETBOX`, `HULLBOX`, `MEASURED` lines).

| Item | Value | Data key | Notes |
|---|---|---|---|
| Hull length overall (track front to rear plate top edge, no gun) | 6.64 | `shape.hull.length_m` | rear boxes (y -3.42) and exhaust tops (-3.53) 0.1-0.2 m outside; front tow eyes +3.40; with them 6.93 |
| Width: sponson lower edges over the track outer faces | 3.29 | `shape.hull.width_m` | front view 120 px; tracks 3.27; outer hub caps 3.34; skirts 3.42 (kit `shape_override`, data already) |
| Hull roof at the ring | 1.93 | `shape.hull.height_m` = `ring_height_m` | front 893 px, side 142 px (data 1.90 est.) |
| Front: lean starts / inset at the roof | 1.0 / 1.30 | `front_inset_from_m`, `front_top_inset_m` | nose h 1.04 at y 3.25, glacis 54 deg to the roof front y 2.02; the front mudguards (thin sheet, h 1.3-1.59) stay outside the lean |
| Rear | 0 / 0 | `rear_*` | the rear plate leans the other way (top edge rearmost, 30 deg undercut): not representable, left vertical |
| Ring centre y (= pivot) | -0.35 | `shape.turret.pivot_offset_m` | ring not drawn: middle of the turret base 0.856 .. -1.54 (top 420 / 643 px, side 433 / 655 px); data +0.15 est. |
| Ring lateral offset | 0 | none | |
| Turret box: length incl. mantlet / width / height above the ring (no cupola) | 2.78 / 2.38 / 0.815 | `shape.turret.length_m` / `width_m` / `height_m` | TURRETBOX; cupola top +1.025 |
| Turret box centre from the pivot | +0.21 | `shape.turret.box_offset_m` | mantlet front y 1.245 .. rear -1.54 (B148: mantlet included) |
| Gun axis height | 2.335 | `shape.muzzle.height_m` | side 103 px, front 855 px (data 2.26 afvdb Ausf. D) |
| Trunnion y; muzzle tip y | 0.42 (est.); 5.25 | spec `trunnion_y` | muzzle brake tip side 17 px |
| Ring -> muzzle | 5.60 | configuration `long_75` `shape.muzzle.barrel_length_m` | gun file has no barrel_length_m; data 5.07 est. |
| Elevation; depression by traverse | +18 / -8 (gun file) | gun file | clearance table below |
| Road wheels | 0.86 dia (r 0.43), centres h 0.535, y 2.122 / 1.559 / 1.006 / 0.441 / -0.112 / -0.676 / -1.239 / -1.803 | spec only | side 311..680 px; four disc rows x 1.57 / 1.44 / 1.18 / 1.05 |
| Sprocket / idler / return roller | (2.846, 0.888) / (-2.441, 0.785) / (2.41, 1.06) r 0.065 | spec only | side 243/239, 740/249, 284/222 px |
| Track | 0.66 wide (x 0.975..1.635), pitch 0.153, 85 links | spec only | top run rests on the wheels (h 1.07) |

## Drawing vs data

`data/tanks/germany/panther.json` shape is the historian's estimate; every key above differs. The proposal is in
`assets/source/tanks/specs/jagdpanther_variants.json` `data_proposal.tank` (`shape` + the configurations with `long_75`
`shape.muzzle`); `check_variants.gd -- panther --proposal res://assets/source/tanks/specs/jagdpanther_variants.json`: 2
combinations, 0 failures (without it: 2 failures, ring and barrel).

```json
"shape": {"hull": {"length_m": 6.64, "width_m": 3.29, "height_m": 1.93, "front_inset_from_m": 1.0, "front_top_inset_m": 1.3},
          "turret": {"length_m": 2.78, "width_m": 2.38, "height_m": 0.815, "pivot_offset_m": -0.35, "box_offset_m": 0.21, "ring_height_m": 1.93},
          "muzzle": {"barrel_length_m": 5.6, "height_m": 2.335}}
```
plus `configurations[long_75].shape = {"muzzle": {"barrel_length_m": 5.6, "height_m": 2.335}}`.

## Method as applied

Blueprint views (`views.py`) -> measurements above -> `specs/jagdpanther.json` (generated by the scratch
`/data/art/work/panzer_lanes/panther/tools/make_spec.py`; the JSON is the source of truth) -> `build_jagdpanther.py` (a thin
module over `build_luchs.py`: Luchs flow, pz4g part types; adds the eight-station four-row interleaved running gear, the
two-ring sprocket, the spoked double idler, the return roller and the ADR 0030 inset lines) -> overlay every round
(`round.sh`). Cast parts: mantlet as a lofted half cylinder (`loft_rings`), cupola as a lathe; rolled plates convex /
prism with 0.016-0.018 bevels. Conversions go into `panther_variants.json` `hulls` / `turrets` /
`mount_guns` and are built by `build_jagdpanther.build_variants` through `build_pz4g.build_conversions` (round 3: the
Jagdpanther, design/models/jagdpanther).

Overlay (model silhouette edge -> nearest drawn line, x4 views): side p50 0.0 / p95 5.1 cm, top 1.1 / 4.3, front 0.0 / 4.5,
rear 0.5 / 4.5 (round 2; max = the 16 cm cap). With a stricter line threshold (thin lines): side 0.5 / 5.3, top 1.3 / 4.5, front
0.3 / 5.1, rear 0.8 / 4.8. Parts beyond 5 cm: exhausts (the sheet draws flame dampers; Bovington's straight pipes are
built), the travel lock (drawn raised, built folded), the rear boxes (not in the sheet's side profile), the front mudguard
lip (~8 cm higher than drawn), the antenna.

## Designed parts

None. Every part is from the drawing or the photos. Game-camera exceptions (`_doc` in the spec): the last 1.2 m of tube at
r 0.064 (drawn 0.061, real ~0.057); the gun in plain dunkelgelb x0.45 (no camo); the travel lock folded.

## Variants / kits

- `Turret_g` = the base turret, `Gun_kwk42_l70` = the base gun (one gun, nothing to read apart).
- `Kit_schuerzen_hull` (data kit `panther_schuerzen`, model part `schuerzen_hull`): six 5 mm plates per side (round 3:
  y 2.48 .. -3.0) on hooks from the base rail, h 0.90..1.56, outer face |x| 1.71 = 3.42 m over the skirts (data
  `shape_override`), plate size as the single plate hung on the Bovington right side. +696 triangles. HITBOX x +-1.71,
  y -3.00 .. 2.48, h 0.90 .. 1.565.
- Conversion (ADR 0038): the Jagdpanther (`Hull_jagdpanther`, `Turret_jagdpanther`, `Gun_pak43_3_l71_jagdpanther`), see
  design/models/jagdpanther/README.md.

## Clearance (depression by traverse; `clearance.py`, gun vs hull, gap at the given depression)

| Turret yaw (+ = left) | -6 | -7 | -8 (gun file limit) | -9 | -10 | First touch |
|---|---|---|---|---|---|---|
| 0 | 0.13 | 0.12 | 0.10 | 0.08 | 0.07 | none to -10 |
| +-30 | 0.14 | 0.10 | 0.06 | 0.03 | -0.01 / -0.12 | -10 (roof front corner / headlight) |
| +-60, +-120 | 0.15 | 0.13 | 0.12 | 0.10 | 0.08 | none |
| +90 / -90 | 0.22 / 0.51 | | 0.19 / 0.48 | | 0.16 / 0.45 | none |
| +-150 | 0.12 | 0.09 | 0.06 | 0.03 | -0.01 | -10 (engine deck) |
| 180 | 0.06 | 0.04 | 0.03 | 0.01 | -0.02 | -10 (engine deck) |

Clear all round down to the data's -8 deg; contact only at -10 (no per-arc limit in the sim: B135).

## Godot check

`godot --headless --path . --import`; `check_variants.gd -- panther --proposal ...`: 2 combos, 0 failures (13,868 /
14,564 triangles); `check_weathering.gd -- panther panther_variants`: Hull mean alpha 0.772, Turret 0.883, Gun 0.952,
tracks 0.363 / 0.372, wheels 0.580 / 0.577 (running-gear factor 0.6, as tiger1 0.57), kit 0.691. The `.glb.import` files map `tank_palette` / `tank_track` to the
shared materials (as luchs); without that mapping Godot shows the glb's own material without the vertex colours.

## Triangles

Base 13,928 (Hull 3,392, Turret 1,228, Gun 576, TrackL/R 1,450, WheelsL/R 2,916); with the Schürzen 14,564 (round 3).
Within the 10-14.3k tank budget; the road wheels are the largest item (outer rows 20 / 18 segments, the hidden row c a
plain 8-segment tyred ring, row d and the axle stubs not built).

## Paint and readability

Dunkelgelb with `ger_late_patches`, turret `ger_late_turret` (shift 1.9); dark ring band x0.36 up to 0.18 m above the
ring; turret roof x0.93 (round 2); deck x0.8 under the turret roof; mantlet front x0.75; gun plain dunkelgelb x0.45; soot round the exhausts. Mud
heights scaled x1.11 to the 1.93 m roof (`mud_z` [0.5, 0.9], `mud_high` [0.45, 0.9, 1.45], rule 12); running gear
factor 0.6 so the tyres stay dark. Fan grilles dark steel with slat bars; the final-drive bay behind the nose web dark. Markings: a
Balkenkreuz and "424" on each turret side (the cross as on the Bovington turret), in the 25 deg side plane.

## Team plate

Flat turret roof right of the cupola, between the fan cover and the close-defence weapon: 0.50 x 0.45 at hull (0.40,
-0.40), 1.5 cm above the roof. Proposal for `data/view/models.json`:

```json
"panther": {"scene": "res://assets/models/tanks/jagdpanther.glb", "offset_m": [0.0, 0.0, 0.0],
            "team_plate_position_m": [0.40, 0.83, 0.05], "team_plate_size_m": [0.5, 0.45]}
```

## Known gaps

- Zimmerit not modelled (art_style "As built"); the chin mantlet not built; the cupola AA ring left off (reads as tape).
- Left / right road-wheel stations at the same y (the real torsion bars stagger the sides a few cm).
- Exhausts follow the Bovington straight pipes, not the sheet's flame dampers; spare links on both sponson rears (Bovington),
  not on the sheet.
- Trunnion position estimated (0.42), the gun breech inside the turret is not modelled.
- Rear hull insets not representable (undercut rear plate).

## Rebuild

```bash
blender -b --factory-startup -P assets/source/tanks/build_jagdpanther.py -- --spec assets/source/tanks/specs/jagdpanther.json \
    --out assets/models/tanks/jagdpanther.glb
blender -b --factory-startup -P assets/source/tanks/build_jagdpanther.py -- --spec assets/source/tanks/specs/jagdpanther.json \
    --variants assets/source/tanks/specs/jagdpanther_variants.json --out assets/models/tanks/jagdpanther_variants.glb
godot --headless --path . --import
godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- panther \
    --proposal res://assets/source/tanks/specs/jagdpanther_variants.json
godot --headless --path . --script res://assets/source/tanks/check_weathering.gd -- panther panther_variants
```

Two builds are byte-identical (base and variants SHA-256 compared every round).

## Critique log

- Round 1 (2026-12-02): built. Critic round 1 (`critic`, intermediate bar,
  `/data/art/work/panzer_lanes/panther/critic_round1.md`): ready for David on that bar, identity yes, style mostly,
  proportions no fault; four optional S4 fixes (black fan disks, 14-gon wheels, no dark tyre ring in the Blender preview,
  turret roof vs deck at heading 0 far) and backlog rows (see-through wedge beside the nose, plain sponson sides, kit
  value step, known gaps, B135).
- Round 2 (2026-12-03), changed: (1) fan grilles in `steel_dark` (was the near-black `grille`, about 55 % lighter) with
  five slat bars and a hub, rim without bevel; (2) outer road-wheel rows 20 (a) / 18 (b) segments, hidden rows c / d 8;
  (3) running-gear weathering factor 0.6 (as tiger1): the rubber tyre ring stays dark in the preview and in Godot (wheel
  mean alpha 0.36 -> 0.58, tiger1 0.57); (4) turret roof x0.93 (vertex shade above 0.74 m over the ring); (5) the nose
  wedge closed by a dark web (x 0.905..0.97, the final-drive bay) plus a final-drive housing behind each sprocket;
  (6) team plate render in Godot. Base 14,168 triangles (Hull 3,008, Turret 1,228, Gun 576, tracks 1,450, wheels 3,228),
  with the Schürzen 14,812 (check_variants count). Left for the backlog: plain sponson sides, kit value step (B158 class),
  the known gaps.
- Round 2 critic-expert (`/data/art/work/panzer_lanes/panther/critic_round2.md`, final bar): base ready for David;
  `panther_schuerzen` fix round, one S3: the skirt run stopped 1.6 m short of the front (the round-1 reading of the rail
  ended at y 0.96; the drawing has it to ~2.6 with six brackets). Backlog: flat spare-link tiles, the high-angle nose
  wedge, base + kit 14.8k, roof blocks taking camo as blocks (B167).
- Round 3 (2026-12-03), changed: (1) base rail y +2.55 .. -2.95 (the sponson front edge to the rear) with brackets on the
  drawn stations 2.40 / 1.73 / 0.58 / -0.62 / -1.78 / -2.44; kit = six 0.88 m plates y 2.48 .. -3.0 (behind the
  mudguard, Bovington front-right), one hook per plate, the front bracket at y 2.42; kit HITBOX x +-1.71, y -3.00 .. 2.48,
  h 0.90 .. 1.565 (data `shape_override` hull width 3.42 unchanged; the hull length is not changed by the kit); (2)
  sponson spare links as separate track-steel links with gaps and a raised guide-horn pair each; (3) trim: the innermost
  hidden wheel row (d) and the axle stubs dropped: base 13,928 (Hull 3,392, Turret 1,228, Gun 576, tracks 1,450, wheels
  2,916), with the kit 14,564 (check_variants); (4) `lineup_game.png` re-captured with the baked tiger1. The tool block
  sits above the rail (h 1.64-1.76), the rail passes under it as drawn.

## Texture (baked 2026-12-03, TEXTURE_GUIDE / ADR 0039)

- Config `assets/source/tanks/bake/jagdpanther.json` (one atlas for the whole family: Panther G, `Turret_g`, `Gun_kwk42_l70`,
  `Kit_schuerzen_hull` and the Jagdpanther conversion): the pz4g / tiger1 recipe (default albedo = the spec's dunkelgelb
  + `ger_late_patches` / `ger_late_turret`; camo option = pz4g `spray3`; German chip colour). Cast grain on the rounded
  mantlet (front 0.34 m of `Turret` and of `Turret_g`). Both guns are 14-segment (25.7 deg facets): the default
  `edge_angle_deg` 28 gives no facet wear along the tubes (checked close up; tiger1's 12-segment gun needed 31).
  Default weather heights.
- Input rebuilt from the round-3 builder (`--rebuild-input`, sha256 identical to the committed glbs). Bake: 3268
  islands, 96 px/m, Cycles 271 s + composite 145 s (434 s total). 6 markings (Balkenkreuz + "424" on both turret
  sides; the Jagdpanther's two casemate crosses).
- Maps `assets/textures/tanks/jagdpanther/jagdpanther_{albedo,albedo_camo,normal,orm}.png`, materials `jagdpanther_body.tres` /
  `jagdpanther_body_camo.tres`, both `.glb.import` files map `jagdpanther_body` as pz4g's.
- Checks: `check_textures -- jagdpanther` 0 failures (all 13 meshes incl. the Jagdpanther nodes), 7-8 draw calls, 16.0 MB
  VRAM (21.3 MB with camo); `check_variants` 2 / 0 failures, 13,868 / 14,564 tris (as before: it counts `Turret_g`,
  which has no decal geometry); `check_weathering` Hull 0.79, Turret 0.96, Gun 0.96, tracks 0.36 / 0.37, wheels 0.59,
  kit 0.65.
- Shots (Godot `look_shots` on Xvfb / llvmpipe: David was playing on the desktop, so no real-GPU run):
  `baked_close.png` (Panther with Schürzen, left side), `baked_game.png` (game camera x3 crop: Panther | Panther +
  Schürzen | Jagdpanther | Tiger I | Pz IV G). Rest in `/data/art/work/panzer_lanes/panther/bake/` (front close-ups,
  far, shaded heading 150, camo option).
- Seen: camo patch edges show the palette staircase close up (B166 class, as pz4g / tiger1); a few small glacis /
  roof fittings take a patch colour as a whole block (the small plate in front of the mantlet, B167 class), not
  visible at the game camera; markings whole. `Turret_g` (unmarked copy, not drawn: no configuration names it) takes
  its own atlas space.

## Taste for David

- Exhausts: Bovington straight pipes (built) or the drawing's flame dampers.
- Turret markings (cross + number on the turret sides, as Bovington) or crosses on the hull sponsons.

## Attached-details fix (2026-12-21)

Rule: MODEL_GUIDE 2 rule 19 / ADR 0072. Seats only, no change to the armour, gun or running gear; re-baked. Coordinates
are spec metres (x right, y forward, z up).

- `turret_hook` x3 per side: y 0.45 / -0.35 / -1.05 at z 2.30 -> y 0.52 / -0.27 / -1.10 at z 2.13 / 2.14 / 2.16, turned into
  the plate and sunk 5 mm. These are the lower row of the side view; the two upper hooks it draws stay unbuilt. The rear
  one hung free beside the rear side plate.
- Number "424" on both sides: y -0.62 -> -0.56 (same height, size and style): on the one flat side plate, ahead of the fold
  and above hook 2. Cross unchanged. Left: the two Jagdpanther crosses still fail the marking check (3.3 mm step, one misses 3.2 %).

`check_attached` panther: FAIL 72 -> 62, FREE 3 -> 1; markings FAIL 6 -> 2 (rest = fleet backlog, not touched). `check_textures`, `check_weathering`: 0 failures. `check_variants`: the failure on `kwk_105_pz4` (in `data/`, no mesh yet) is the same with the old glb.
Before / after close-ups (scratch): `/data/art/work/panzer_lanes/attached_details/fleet/panther/`. Waits for a fresh critic.

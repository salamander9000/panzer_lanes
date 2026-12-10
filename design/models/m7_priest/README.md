# m7_priest
- Date: 2026-12-09
- Made by: modeller for model-priest (round 1, polish round 2, fix round 3 after the critic-expert gate, 2026-12-10);
  modeller for sherman-nose (A58 round, 2026-12-10: deeper three-piece housing B363, canvas-cover bows with the
  tarpaulin stowed, rear-bin baskets)
- What: 105 mm Howitzer Motor Carriage M7 "Priest" (USA), reference-driven casemate model:
  `assets/models/tanks/m7_priest.glb` + `assets/models/tanks/m7_priest_variants.glb` (base parts only: one gun, no kits),
  own family atlas `assets/textures/tanks/m7_priest/` (baked, ADR 0039)
- Source / licence: own work; references linked only, never committed
- Status: critic round 1 "ready for David"; round 2 polish; critic-expert round 2 "fix round" (front right planes, M2A1 cradle); round 3 fixes done; critic round 3 (check) "ready for David"; pending David (APPROVALS A58); A58 changes built (sherman-nose round 1, awaiting its critic). No tank data, no sim, no game integration yet (proposal below)

## Look at these first (model only; the repo is public, so no third-party image is embedded)

Renders updated by the A58 round (2026-12-10; `poses.png` is still round 3: mount and gun unchanged, no bows on it).

1. `compare_photos.png`: the model at the angles of six views (Thun front right, rear left with the canvas-cover bows
   and front, Anet 1944 left side, Beit ha-Totchan rear, a rear close-up of the stowed tarpaulin and the baskets).
   Side by side with the photos: critic pack `/data/art/work/panzer_lanes/sherman_nose/round1/09_priest_vs_photos_SCRATCH.png`
   (scratch; round 3: `/data/art/work/panzer_lanes/priest/round3/`).
2. `game_view_default.png`, `game_view_far.png`: game camera (Godot, real GPU, game light, default `short` preset
   and far zoom), headings 0 / 35 / 90 / 150 / 180 / 270 / 320, m4_75 | M4A2 hull | m10 | m36 | m7_priest, x2
   (1805x1063 window: the desktop clamped the 2560x1440 request, so about 0.7x the usual pixel size).
3. `lineup.png`: left side and 3/4 beside m4_75, m10, pz4g at one scale.
4. `closeup_front34.png`, `closeup_rear34.png`, `from_above.png` (baked, Godot light), `poses.png` (traverse 15 left /
   30 right, elevation -5 / +35).

## Variant / mark modelled and why

**1943 ALCO production M7 as used in NW Europe 1944** (orchestrator decision; checked against the references):

- **M3 riveted lower hull** (the M7 is on the M3 chassis; not the M7B1 on the M4A3 hull).
- **Three-piece bolted differential housing** (M4 type, unnotched). Sherman Minutia: the 1943 production (Jan-Aug 1943,
  about 2,200 of the 3,314 ALCO M7s, the bulk of the vehicles in Europe in 1944) is "consistently seen with 3-piece
  housings"; the one-piece sharp nose came only with the 500 vehicles of Mar-Oct 1944. Photos: the Thun survivor
  (three-piece), the French M7s in Paris, Aug 1944 (IWM BU127, three-piece flanges visible). The US M7 at Carentan
  (June 1944) has the early one-piece rounded cover: both existed in 1944; the three-piece is the most common.
- **Heavy-duty VVSS** (M4 bogies with the trailing return roller, no roller spacer): replaced the M3 top-roller bogies
  from Dec 1942 and standard in 1943 production; the drawing, Thun, APG and every 1944 photo here show them.
  Welded **six-spoke idler** (all 1942-43 M7s), plain-plate 13-tooth sprocket, pressed-spoke road wheels (Thun).
- **Deep pulpit** (from Jan 1943) with the **.50 M2 HB on its ring mount** at the right front.
- **Raised sides: the folding ammunition protector plates** (FSMWO G128-W25, 16 Sep 1943, retrofitted to M7s overseas;
  factory from Mar 1944), shown raised. Wartime 1944 photos (Anet Aug 1944, Coutances, Morhet Jan 1945) show them up;
  no 1944 photo here shows the low sides, so the brief's "raised sides" is not a split that needs a second render.
- **105 mm Howitzer M2A1 in the M4 mount**, 0.19 m right of the centre line: ONE recoil cylinder above the tube and the
  flat-fronted box cradle under it (drawing right-side view, Thun, APG, Fort Lewis; round 3: round 1-2 had a wrong
  "inverted cradle" with two cylinders above). Gun id `m2a1_105` (new gun file, see the data proposal).
- **Front on three planes** (round 3): only the driver's (left) part is the full-height 45 deg plate; centre and right
  are a shallow shelf from the nose flange to a kink, then under the pulpit a steep wall up to the drum front, a
  gusset from its inner edge back to the gun recess, and a sloped cheek on the driver plate's inner edge.
- Top-hinged M3 Lee type **rear stowage bins** with the **expanded-metal baskets on their lids** (A58, David
  2026-12-10; late M7 / 1944: drawing side and rear views, Anet Aug 1944 photo); rear as the survivors show it
  (two lower engine doors, exhaust outlets under the upper rear plate, flat rear fenders); no external travel lock (the
  1943 lock is inside).
- **Canvas-cover bows up, tarpaulin stowed** (A58; FSMWO G128-W15 kit, 1944): three inverted-U bows on legs outside
  the side walls with eaves and top rails, after the Thun survivor (c034 / c040 / c041) and the drawing's right side
  (cover drawn on: eaves h ~2.55, y -1.05..+1.35). The tarpaulin is **folded and draped over the left rear basket and
  the deck behind the firewall**, the form the Anet photo (SC 193123, Aug 1944, crew firing) shows; chosen over a roll
  because it is the only stowed form in the 1944 references here, and it keeps the compartment open at the game
  camera. 1944 transit photos (Salisbury c110) show the cover on: not built (it would hide gun and crew area).

## References

All in `/data/art/cache/m7_priest/` (outside git, `sources.md`). Proportions only; never traced or shipped.

- **Primary drawing**: the-blueprints.com 75247 "M7 Priest 105mm Gun Motor Carriage" (2373x3087; sent in by Dr Dan
  Saranga; author and licence unknown, check), `blueprints/tb_75247.png`,
  <https://www.the-blueprints.com/blueprints/tanks/tanks-m/75247/view/m7_priest_105mm_gun_motor_carriage/>. Late M7
  (HD bogies, folding plates, deep pulpit, rear baskets). Cut views: `blueprints/views/` (`views.json`).
- Cross-checks: the-blueprints 72237 (same artwork), 79774 (early M7, 1 m scale bar), 69815 (M7 (M3) / M7B1), 60130 and
  61305 (early types); same site, authors and licences unknown, check.
- **Published data**: afvdatabase.com "105mm HMC M7" (Hunnicutt values: length with sandshields 602 cm, width 287, height
  over the AA MG 295, fire height 190, tread 211, ground clearance 43, track 42.06 cm, ground contact 373 cm, traverse
  15 L / 30 R, elevation +35 / -5), <https://www.afvdatabase.com/usa/m7priest.html>; licence unknown, check.
- **Production history**: Sherman Minutia "M7 Series Priest SPGs" (Buan, DeMarco, Hulbert),
  <http://the.shadock.free.fr/sherman_minutia/m7priest/m7priest.html>; Tank Encyclopedia, Tank Archives (summary).
- **Photos** (Wikimedia Commons, `photos/sources.json`):
  - Thun (Panzermuseum), Alf van Beem, **CC0**: `c034`-`c041`, e.g. <https://commons.wikimedia.org/wiki/File:M7_%27Priest%27_pic10.JPG>
  - APG, Yellowute, public domain: `c057`, <https://commons.wikimedia.org/wiki/File:M7_Priest_at_APG.jpg>
  - Greg Goebel, public domain: `c062`, <https://commons.wikimedia.org/wiki/File:M7_priest_self_propelled_105_millimeter_howitzer_tank.jpg>
  - Tank Museum Brussels, Jean-Pol Grandmont, CC BY 3.0: `c012`-`c014`; Aberdeen, BonesBrigade, CC BY-SA 3.0: `c011`;
    Fort Knox / Patton Museum, Chris Light, CC BY-SA 4.0: `c010`, `c045`; HGM Vienna, Austin Ring, CC BY-SA 4.0: `c058`;
    Beit ha-Totchan, Bukvoed, CC BY 2.5 / 3.0: `c081`-`c086` (interior racks; `c084` the rear: engine doors, pintle, flat
    rear fenders)
  - Wartime, public domain: US Signal Corps Salisbury May 1944 (`c110`), Coutances (`c111`), Anet Aug 1944 (`c112`),
    Morhet Jan 1945 (`c113`), 3rd AD Jan 1945 (`c122`), Carentan June 1944 (`c015`); IWM Normandy / NW Europe 1944
    (`c138`-`c154`, Crown copyright expired)

## Scale check

Each view of the sheet has its own scale; all were resampled to 255.5 px/m.

| View | Scale (px/m) | Evidence |
|---|---|---|
| side (upper, left side) | 255.5 | length 6.02 m (front fender tip .. rear fender 1537 px: 255.3), ground contact 3.73 m (first .. last hub 954 px: 255.8), fire height 1.90 m (tube axis 485.5 px: 255.5) |
| side (lower, right side; round 3) | 253.0 | registered on the left view: the mirrored running-gear band cross-correlated (scale 1.010, overlap 0.91), ground 1483 px; draws the canvas cover on |
| front | 260.7 | tread 2.11 m (track centres 550 px); then over the tracks 2.53 m and the 0.42 m track agree |
| rear | 262 | tread 2.11 m (553 px) |
| top | 253 | length 6.02 m (1523 px) |

At the side scale the pulpit top is 2.47 m and the MG top 2.88 m (published 2.54 "height" and 2.95 over the AA MG): the
drawing is ~3 % low there or the published figures count another MG mount; the model follows the drawing.

## Measured dimensions

x right, y forward of the hull centre (midpoint of the 6.02 m), h above ground; reading accuracy ~2 cm.

| Item | Value (m) | Data key | Notes |
|---|---|---|---|
| Length overall (front fender tip to rear fender) | 6.02 (+3.01 / -3.01; model 6.021) | `shape.hull.length_m` | published 6.02 |
| Width: side walls / sponsons | 2.60 (+-1.30) | `shape.hull.width_m` | tracks 2.53; pulpit overhangs to x +1.47, grip bars / side cable to -1.365 (not counted) |
| Casemate roof = top of side walls and front plate | h 2.13 | `shape.hull.height_m` | pulpit to 2.50, MG to 2.92 above it |
| Front insets | from 1.05, top 1.11 | `front_inset_from_m`, `front_top_inset_m` | measured on the mesh (round 3, the steep wall top at y 1.42 leads the 45 deg plate top) |
| Rear insets | from 1.25, top 0.64 | `rear_inset_from_m`, `rear_top_inset_m` | flat rear fenders to -3.01 at h 1.20 (round 2), rear plate -2.78, deck 1.49-1.67, bins 1.88 |
| Driver's plate (left) | 45 deg, (y 2.42, h 1.21) to (1.50, 2.13); x -1.30 to its inner edge (x -0.42 at the foot, -0.20 at the top: top view diagonal) | | left-side view; afvdatabase "30 deg" not on any sheet |
| Front shelf (centre, right) | from the nose flange (2.42, 1.21) to the kink (1.83, 1.41), ~19 deg from horizontal, x -0.17..+1.30 | | right-side view (registered, below), Thun c041, APG c057 |
| Steep wall under the pulpit | kink (1.83, 1.41) to (1.42, 2.13) at the drum front, ~60 deg; x from its inner edge (0.92 at the kink, 0.62 at the top) to 1.30 | | right-side view; top view diagonal (1.84, 0.89) -> (1.42, 0.65) |
| Gusset; cheek; recess | gusset (0.92, 1.83, 1.41) / (0.62, 1.42, 2.13) / (0.72, 1.60, 1.41); cheek (-0.42, 2.42, 1.21) / (-0.20, 1.50, 2.13) / (-0.17, 1.83, 1.41); ledge behind the kink to y 1.60, open behind | | drawing front view (its internal x reads +0.06..0.15 right of the top view; top view used), Thun c034 |
| Howitzer details | recoil cylinder dia 0.12, axis 0.175 above the bore (drawing 0.165), front cap at y 2.27-2.31 with three holes; cradle 0.22 wide, 0.25 below the bore, front face y 2.40; thicker rear tube r 0.10 to y 2.42 | | right-side view, photos |
| Side wall cutaway / folding plate | wall h 1.865 from y +0.38 to the firewall; plate y +0.36..-0.95, h 1.84..2.13, hinged at its foot | | drawing; FSMWO G128-W25 |
| Plates as built | 4.5 cm (side walls, front plate, firewall; real 1/2 in) | | round 2: the rim reads and the open compartment does not leak sun through thin walls in the game shadows |
| Firewall; engine deck | y -0.96; deck h 1.67 at -0.97 to 1.49 at -2.74 | | |
| Lower hull | belly h 0.43, x +-0.80; sponson band h 1.08-1.20 | | published ground clearance 0.43 |
| Pulpit | ring centre (x 0.97, y 0.92), r 0.48, h 1.75-2.43, ring to 2.50 | | .50 axis h 2.85, receiver y 0.90-1.52, muzzle y 2.43 |
| Gun traverse pivot (Turret origin) | x +0.19, y +1.15, h 1.20 | spec `ring_x`, `blueprint.ring_y/z` | vertical axis under the trunnion (top-view traverse arc); h free (sponson top) |
| Gun lateral offset | +0.19 right | none (README) | top view 0.18, front view 0.23; not simulated |
| Trunnion | y +1.15, h 1.90 | spec `trunnion_y` | |
| Gun axis height | 1.90 | `shape.muzzle.height_m` | published fire height 76 in |
| Hull centre -> muzzle | 3.00 | configuration `shape.muzzle.barrel_length_m` | side view 3.00 (top 3.06); published overhang 0 |
| Gun mount box (Turret + Gun at rest) | x -0.11..+0.435, y +0.39..+3.00, h 1.125..2.35 | (casemate: no `shape.turret`) | MOUNTBOX line |
| Elevation / traverse | -5 .. +35; 15 left / 30 right | gun file; `turret.gun_arc_deg` | afvdatabase |
| Differential housing (B363) | front y **2.89** at h 0.84 (was 2.61 at h 0.92); final-drive drums r 0.33 coaxial with the final drive (y 2.55, h 0.74), front 2.88, x 0.70..0.835; top joint (2.42, 1.22) and belly h 0.41 unchanged; joint flanges 2.2 cm proud | | top view: front edge y 2.90 (centre) / 2.93 (at the final drives); Thun c034 / c041, IWM BU129: the drums reach about the track front. Sprocket axis y 2.57; track front 3.016 (grouser tips) |
| Canvas-cover bows (A58) | legs x +-1.33 (outside the walls) at y -0.86 / +0.42 / +1.40 from h 1.95; eaves h 2.58 at x +-1.33, shoulders to x +-0.85, flat top h 2.68; rails y -0.98..+1.50 at the eaves, shoulder breaks and centre line; tube r 0.03 | | Thun c034 / c040 / c041 (three bows, legs outside, eaves + top rails); drawing right side: cover eaves h ~2.55, y -1.05..+1.35; front-right leg ahead of the pulpit ring, MG clear by 2.4 cm |
| Rear-bin baskets (A58) | on each bin lid: x +-0.835..+-1.275, y -2.355..-1.325, mesh walls h 1.885-2.07, top rail to 2.10, top bar h 2.17 | | drawing left side (basket over the bin, mesh band 1.89-2.05, rail 2.08, bar 2.17), rear view (x 0.82..1.28 at both corners) |
| Stowed tarpaulin (A58) | folded bundle on the deck behind the firewall x -1.25..-0.16, y -1.02..-1.40, to h 1.89; second fold over the left basket x -1.27..-0.86, y -1.33..-1.92, to h 2.23 | | Anet c112 (canvas on the deck and over the left basket); clear of the deck star |
| Road wheels | dia 0.508; bogie centres +1.60 / +0.15 / -1.30, wheels 0.83 apart: y +2.015, +1.185, +0.565, -0.265, -0.885, -1.715; h 0.374 | spec | drawing pairs 0.81-0.85 (m4_75 uses 0.76); h as m4_75 (drawn 0.32: the m4_75 track is thicker) |
| Return rollers / sprocket / idler | rollers y +1.16, -0.29, -1.74 h 0.885; sprocket y 2.57 h 0.73 (13 teeth); idler y -2.44 h 0.76 r 0.28 | spec | track 0.42 wide, 6 in pitch |

## Drawing vs data

No tank file yet. The spec's `data_fallback` (= the proposal) is compared in the build's CHECK lines (all ok):

```
CHECK gun_axis_z     blueprint/model 1.900 data 1.900 diff +0.000 ok
CHECK hull_centre_to_muzzle blueprint/model 3.000 data 3.000 diff +0.000 ok
CHECK hull_length    blueprint/model 6.020 data 6.020 diff +0.000 ok
CHECK hull_width     blueprint/model 2.600 data 2.600 diff +0.000 ok
CHECK hull_roof_z    blueprint/model 2.130 data 2.130 diff +0.000 ok
CHECK gun_lateral_offset drawing/model +0.190 (sim: muzzle on the hull centre line; casemate pivot x)
```

**Data proposal** (`assets/source/tanks/specs/m7_priest_variants.json` `data_proposal`; integration task):

- `data/tanks/allies/m7_priest.json` `shape`: hull length 6.02, width 2.60, height 2.13, front 1.05 / 1.11, rear 1.25 /
  0.64; muzzle `barrel_length_m` 3.00 (hull centre), `height_m` 1.90; no `shape.turret`; `turret` {`casemate`: true,
  `gun_arc_deg`: 15 (real 15 left / 30 right; the sim's arc is symmetric: the smaller side)}; stock configuration
  `shape.muzzle.barrel_length_m` 3.00.
- New gun file `data/guns/m2a1_105.json` (105 mm Howitzer M2A1, the field howitzer in the M4 mount; ballistics as
  `m4_105`), `min_elevation_deg` -5, `max_elevation_deg` 35.
- `data/view/models.json`:
  `"m7_priest": {"scene": "res://assets/models/tanks/m7_priest.glb", "offset_m": [0.0, 0.0, 0.0], "team_plate_position_m": [-0.09, -0.065, 1.45], "team_plate_size_m": [0.8, 0.55]}`.
- The provisional files used for the checks and shots (never committed): `/data/art/work/panzer_lanes/priest/data/`
  (`m7_priest.check.json` with `m2a1_105`, `m7_priest.json` with the `m4_105` stand-in for the look shots,
  `models_entry.json`).

## Method as applied

1. Views cut and resampled (`/data/art/work/panzer_lanes/priest/tools/views.py`), metric grid crops (`grid.py`) for every
   reading; photos for what the drawing doesn't show.
2. Coordinates in the generator `tools/make_spec.py` (scratch) -> `assets/source/tanks/specs/m7_priest.json`
   (+ `make_variants.py` -> `m7_priest_variants.json`). Plates as `convex` / `prism_x` slabs 4.5 cm thick (real 12.7 mm:
   the rims read, no shadow leaks) with `inner_paint` (faces looking into the compartment `olive_drab_dark`), floor `grille`; pulpit a
   lathe cup; running gear the m4_75 spec blocks moved to the drawing's positions.
3. `assets/source/tanks/build_m7_priest.py`: thin module over `build_m4_75.py` (imported unchanged): casemate data
   values / CHECK lines, `build_nodes` without the M4 cast-hull checks, the welded spoked idler (an inner rim may go
   without spokes), `inner_cap: null` on road wheels / return rollers (no hidden hull-side cap), `HULLBOX` /
   `MEASURED` / `MOUNTBOX` lines. No shared builder file was edited.
4. Overlay check every round (`render_ortho.py` + `overlay.py`, scratch tools copied from churchill). Round 3 adds the
   sheet's **right-side view** (`rside`: registered on the left view by cross-correlating the mirrored running-gear
   band, 253.0 px/m, overlap 0.91; edges above h 2.15 masked: the drawing has the canvas cover on). Round 3: **side
   p50 0.4 / p95 4.3 cm, right side 0.4 / 4.7, top 2.3 / 11.0, front 1.2 / 8.6, rear 1.2 / 8.2** (round 2: side 0.8 /
   4.3; round 1: side 0.4 / 4.3, top 2.3 / 11.4). The rounds 1-2 overlay only tested the left side, so the wrong right
   front passed it.
   Parts off by more than 5 cm: side: the rear fenders, flat at h 1.20 as both survivors show them (the drawing slopes
   them down to h 0.82: max 21 cm); top view (until the A58 round: the nose at y 2.61 against the drawn 2.90; now
   2.89, top-view nose box p50 0.5 / p95 6.5 cm, was 5.0 / 18.5), the grip bars and side cable (x 1.33-1.365, not drawn in the top view), the
   rear fenders (sloped to the ground line); front / rear: the travel lock of the late vehicle (not modelled),
   headlight guards. The metric is blind to missing parts: checked on the multiply overlays (`build/ov/mul_*.png`).
   **A58 round** (`/data/art/work/panzer_lanes/sherman_nose/round1/02b_*`; edges above h 2.15 masked in every view but
   the top, because the left / front / rear views draw no bows and the right view draws the cover): side 0.4 / 4.3,
   right side 0.4 / 5.1, top 2.3 / 10.2 (was 11.0: the nose), front 1.2 / 7.4, rear 1.2 / 7.4 (before, same mask:
   side 0.4 / 4.3, right 0.4 / 4.7, top 2.3 / 11.0, front 1.2 / 7.4, rear 1.2 / 7.4). Unmasked, the bows (h 2.55-2.71)
   have no drawn line in the left / front / rear views (p95 23.5 cm there): checked against Thun c034 / c040 / c041.
5. Two builds byte-identical (base and variants, sha256), then the bake.

## Designed parts

None: every part follows the drawing or a photo (A58: the bows after Thun and the drawing's cover outline, the
baskets after the drawing and Anet, the stowed tarpaulin after Anet; its folds are a simplified bundle, not a
reconstruction of one photo). Game-camera exceptions (`_doc` in the spec, not designs): plates
4.5 cm thick; tube ~12 % fuller than drawn (r 0.080 at the muzzle) and the whole gun `olive_drab_dark` x0.72 so the
zero-overhang tube reads over the front plate; compartment floor dark (`grille`, weathering x0.25; the bake weathers `grille` like the tyres: dust <= 30 %, no
wear); bow tubes r 0.03 (real ~0.02) so the frame is a 1 px line, not a broken sub-pixel one, at the default zoom.
Interior simplified on purpose: side racks with their tops at h 1.60 (0.53 m under the wall top, out of the
wall shadow's soft edge, which sparkled at the game camera at 1.81). Stand-ins for
interior parts (simplified, not reconstructions): side ammunition racks and the two firewall racks as dark boxes with a
light lattice, driver's seat and levers, gun-mount pedestal / top carriage / trunnion cheeks, M12 sight.

## Clearance (casemate mount, `tools/clearance.py`)

Turret (mount) + Gun posed against the Hull mesh (triangle overlaps) at traverse 15 / 10 left, 0, 10 / 15 / 20 / 30
right and elevation -5 / 0 / 10 / 20 / 35: **no overlaps anywhere** (round 3 geometry: shelf, steep wall, gusset,
cheek, ledge; cradle under the tube). Smallest gaps: 30 right / +35: 2.0 cm (pulpit ring), 30 right / -5: 3.3 cm,
15 left: 3.7-6.8 cm (driver's cheek / plate). The gusset angles the recess so the cradle swings 30 deg right; the
cheek keeps the 15 deg left clear (the cradle passes it with ~10 cm at h 1.7). Table: critic pack `round3/clearance.txt`.
A58 round (bows, baskets, tarpaulin, deeper housing in the Hull): the same 35 poses, **no overlaps**, the same smallest
gaps (2.0 cm at 30 right / +35, 3.3 cm at 30 right / -5, 3.7 cm at 15 left); the bows clear the pulpit ring and the .50
by 2.4 cm (part-group overlap check), the howitzer at +35 passes under the front bow (top h 2.68). Table:
`/data/art/work/panzer_lanes/sherman_nose/round1/clearance_m7.txt`.

## Godot check

`godot --headless --path . --import`, then (provisional data, not `data/`):

```
check_variants.gd -- m7_priest --data /data/art/work/panzer_lanes/priest/data/m7_priest.check.json \
    --proposal res://assets/source/tanks/specs/m7_priest_variants.json
CHECK m7_priest: casemate (Turret = gun mount, no ring check; muzzle measured from the hull centre)
COMBO how_105/m2a1_105 no kits  hull m7_priest turret m4_mount tris 15230  muzzle 3.000 (data 3.000)  ok   (A58 round; round 3: 14376)
      casemate muzzle: height 1.900, lateral +0.190 (right +), pivot (x +0.190, h 1.200, fwd 1.150)
CHECK m7_priest: 1 combinations, 0 failures
check_textures.gd -- m7_priest: 0 failures; 2048 atlas, 16.0 MB VRAM (21.3 MB with the camo albedo); body material
    m7_priest_body.tres on every body mesh, tracks tank_track.tres; 7 mesh surfaces per assembled tank
check_weathering.gd -- m7_priest m7_priest_variants: Hull mean alpha 0.788 (round 3 0.779), Turret 0.912, Gun 0.951,
    tracks 0.36, wheels 0.55
(A58 round: check_textures 0 failures, same VRAM; bake 2,679 islands, 125 px/m)
```

Node contract: `Hull` > `Turret` (gun mount, origin (0.19, 1.20, -1.15) in Godot) > `Gun` > `Muzzle`; `TrackL/R`,
`WheelsL/R` under `Hull`; variants glb `Hull_m7_priest`, `Turret_m4_mount`, `Gun_m2a1_105` + `Muzzle_m2a1_105` (extras
`base`). Hull extras `tank_id`, `track_link_pitch_m`, `casemate` true.

## Triangles

| Node | Round 1 | Round 2 | Round 3 | A58 |
|---|---|---|---|---|
| Hull | 5,092 | 4,484 | 4,630 | 5,484 |
| Turret (mount) | 416 | 336 | 336 | 336 |
| Gun | 684 | 668 | 640 | 640 |
| TrackL / TrackR | 1,520 each | 1,520 each | 1,520 each | 1,520 each |
| WheelsL / WheelsR | 3,384 each | 2,832 each | 2,880 each | 2,880 each |
| **Total** | **16,000** (Godot 15,994) | **14,192** (Godot 14,162) | **14,406** (Godot 14,376) | **15,260** (Godot 15,230) |

Round 2 (critic backlog): road wheels and idler 18 -> 14 segments (the tyre ring still reads round in the low
close-up), hidden hull-side caps of road wheels and return rollers off, inner idler rim without spokes, bogie pins
6-sided, pulpit 20 / ring 16 segments, fewer nose bolts, grip-bar feet and fender bevels off. Now in m4_75's 14.3k
class; the open compartment has inner faces the closed tanks don't. Round 3: the front on three planes + gusset /
cheek / ledge, filler cap, a fourth tray, the 18-sided idler rim (+214). A58 (+854): final-drive drums 104,
fuller housing profile and flanges ~+90, bows 280 (6-sided tubes, open ends where they meet, closed rail ends),
baskets 240 (mesh walls, rail, top bar), tarpaulin 182 (two convex folds, two straps). Over the ~12k aim (B362), inside
the "tank with kits" class (~17k).

## Paint and readability

- A58: canvas = palette cell `british_green` (SCC 15 olive drab, unused on the M7; the palette has no canvas swatch and
  a new cell would change every builder's palette PNG) with a Priest-only bake tone (112, 108, 74) in
  `bake/m7_priest.json` `paint.tones`: a faded olive canvas a step lighter and greyer than the olive drab paint; the
  canvas weathers like the tyres (`surface.rubber_names`: dust, no chips). Basket mesh `grille` (dark band as the
  drawing and Anet show it), frames and bows olive drab.

- m4_75 olive drab and weathering recipe (running-gear factor 0.65, stars light); bake `bake/m7_priest.json` = the US
  defaults with the welded-edge wear, camo option black-over-OD patches (off), plus (round 2) `grille` weathering like
  the tyres and 160 AO samples. Atlas 2,436 islands, 134 px/m (round 3).
- Grouser trays olive drab with a dark inside (round 3: they read as pale grey panels): two on the driver's plate, one
  on the steep wall, one at the shelf corner (APG c057, drawing front / top views).
- Rust only on the two exhaust outlets (round 2: the drawing's deflector grille read as a solid rust-red strip close to
  the red team hue).
- Stars (white): 0.40 m on each side plate ahead of the pulpit / folding plate (Anet 1944, Brussels; right star at y
  1.38 behind the steep edge since round 3), 0.62 m on the
  engine deck between the tools (readable from above; tools moved to the deck sides to keep it whole).
- Open compartment: inner walls `olive_drab_dark`, floor `grille`, rack tops `grille` with an `olive_drab_dark` lattice
  (one value step, round 2): a dark well from the game camera; the pulpit reads
  as a dark ring at the right front at every heading; the deck star and the plate mark the rear.
- Gun: dark tube + cylinders. At headings 0-90 / 270-320 a clear dark line; at 150 / 180 (gun toward the camera) only
  a short dark stroke over the front plate: the howitzer has zero overhang (muzzle level with the fenders), the same
  limit as the M4(105) (B056).

## Team plate

On the compartment floor behind the mount (the M7 has no roof): Turret frame [-0.09, -0.065, 1.45] (hull x 0.10, y
-0.30, h 1.135), **0.8 x 0.55 m** (round 2, was 0.6 x 0.45: about half the M4 roof plate on screen), 1.5 cm over the
floor; under the breech at every elevation, clear of the firewall racks (y -0.70) and of the side racks over the 15 deg
arc (3 cm at the extreme; it swings +-0.38 m). Visible at every heading at default and far zoom except where the
firewall hides part of it with the rear toward the camera (game sheets).

## Known gaps

- Nose depth (B363): fixed in the A58 round with the whole Sherman family (front 2.61 -> 2.89, see the critique log).
- Canvas cover (tarpaulin over the bows) not built on purpose: stowed, so the compartment stays open (A58).
- The bows are a 1 px frame at the default zoom (1805x1063 shots): they add light lines over the dark compartment at
  headings 35-180; a critic call whether that helps (open box under a frame) or clutters.
- The basket mesh is solid dark panels (no see-through); stowed contents of the baskets (the drawing's round items)
  are left off.
- Drawn but left off: late travel lock on the glacis, the front fenders' lower lip, the late exhaust deflector grille
  (round 2: the rear follows the survivors' photos instead).
- Interior is a stand-in (racks, seat, mount) kept dark and cheap; no crew.
- The M7's rear plate jog for the high exhaust is not modelled (flat upper rear plate, outlets under it).
- Road wheels 0.83 apart in a bogie (drawing) vs 0.76 on m4_75: the two VVSS models differ by 7 cm per pair.
- 15.3k triangles (A58; round 3 14.4k, round 1 16.0k).
- At far zoom the 4.5 cm wall rims alias to single pixels along the inner walls (geometry thinner than a pixel).

## Rebuild

```bash
python3 /data/art/work/panzer_lanes/priest/tools/make_spec.py      # (scratch) writes specs/m7_priest.json (round 1: make_spec_r1.py)
python3 /data/art/work/panzer_lanes/priest/tools/make_variants.py  # (scratch) writes specs/m7_priest_variants.json
python3 /data/art/work/panzer_lanes/sherman_nose/tools/nose_patch.py <worktree>  # (scratch, A58) housing, bows, tarp, baskets
#   (the committed JSON is the source of truth; the patch script is idempotent and records how the A58 parts were laid out)
blender -b --factory-startup -P assets/source/tanks/build_m7_priest.py -- --spec assets/source/tanks/specs/m7_priest.json \
    --out assets/models/tanks/m7_priest.glb
blender -b --factory-startup -P assets/source/tanks/build_m7_priest.py -- --spec assets/source/tanks/specs/m7_priest.json \
    --variants assets/source/tanks/specs/m7_priest_variants.json --out assets/models/tanks/m7_priest_variants.glb
flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank m7_priest
tools/tank_texture_imports.sh m7_priest && godot --headless --path . --import
```

## Critique log

- Round 1 (modeller, 2026-12-09): first build, baked. Pack: `/data/art/work/panzer_lanes/priest/round1/index.md`.
  **Critic** (`/data/art/work/panzer_lanes/priest/critic_round1.md`): **ready for David**, no fix-now; identity yes,
  style yes / mostly. Backlog (S4): rack lattice sparkle at the game camera, 16.0k triangles, rust-red exhaust strip and a
  plain rear, curled front fender ends and faint nose flanges, team plate half the M4's. Taste: canvas bows / bin
  baskets, nose type, tube darkness. Limit: the gun at 150 / 180 is a short stroke (zero overhang, B056 class).
- Round 2 (modeller, polish, 2026-12-10): all five backlog items done (pack `.../priest/round2/index.md`): lattice one
  value step and coarser, the sparkle traced to the game's soft-shadow edge (rack tops lowered to h 1.60, walls 4.5 cm,
  folding plates flush inside, no 6 mm plate on a box, `grille` weathered like tyres, AO 160 samples); 14,192 tris
  (14-segment wheels, hidden caps off, fewer bolts); rear after the survivors (engine doors, outlets with the only
  rust, cable clamps, flat rear fenders); straight sloped front fender ends, nose flanges 1.5 cm prouder; team plate
  0.8 x 0.55. Taste items untouched.
  **Critic-expert** (`/data/art/work/panzer_lanes/priest/critic_round2_expert.md`): **fix round**; identity mostly, style
  yes / mostly. Fix now: [S3] the front right half on the wrong planes (one 45 deg plate across instead of shelf +
  steep wall + gusset + cheek; reverses round 1), [S4] the howitzer not the M2A1 in its cradle (two cylinders above, no
  cradle below). Backlog: nose depth (family, to David, reversal), shadow-dither checker in open compartments
  (renderer, B121), idler spokes as a hexagon ring, the .50 a cleaner line than the howitzer at 0 / 320.
- Round 3 (modeller, fix round, 2026-12-10; pack `.../priest/round3/index.md`): re-measured on the drawing's left- and
  right-side views (the right view registered on the left one), the top and front views and the photos. Front rebuilt
  on its planes: driver's 45 deg plate with an inner-edge cheek, shelf to the kink (1.83, 1.41), steep wall under the
  pulpit to (1.42, 2.13), gusset, recess ledge, right side plate's front edge kinked; trays olive drab (two on the
  driver's plate, one on the steep wall, one at the shelf corner), headlight in a hoop at the steep wall foot, filler
  cap on the shelf. Howitzer: one recoil cylinder above (three-hole cap), box cradle under, thicker rear tube; the
  "inverted cradle" line fixed. Idler: six radial spokes to an 18-sided rim (the builder had laid the spoke boxes
  tangentially). Clearance re-run (no overlaps), overlay with the right-side view added. 14,406 tris.
  **Critic round 3** (fresh `critic`, `/data/art/work/panzer_lanes/priest/critic_round3.md`): **ready for David**; both
  fix-now items and the idler landed, identity yes, style yes, nothing new broken. Backlog: gun recess a little shallow
  at the Thun c034 angle (BUGS).
- A58 round (modeller, task sherman-nose, 2026-12-10; pack `/data/art/work/panzer_lanes/sherman_nose/round1/index.md`),
  David's decisions A58: three-piece housing and howitzer kept. (1) B363 nose depth: housing front 2.61 -> **2.89**
  (h 0.84), final-drive drums r 0.33 to 2.88, joint flanges 2.2 cm proud, bolts and tow shackles moved onto the new
  surface; top joint, belly and every other approved part unchanged (geometry diff: only the nose box and the new A58
  parts differ). Profile y at h 0.45 / 0.65 / 0.85 / 1.05 / 1.15: before 2.33 / 2.55 / 2.61 / 2.58 / 2.52, after 2.56 /
  2.83 / 2.89 / 2.81 / 2.69 (ray casts). Sprocket axis 2.57, track front 3.016: the housing now leads the sprocket axis by
  0.32 and trails the track by 0.13 (was 0.04 / 0.41). (2) Canvas-cover bows up, tarpaulin folded over the left basket
  and the deck (Anet 1944), rear-bin baskets (drawing, Anet). 15,230 tris (Godot). Re-baked; checks above.
  **Critic** (fresh, `/data/art/work/panzer_lanes/sherman_nose/critic_r1_priest.md`): **ready for David**, no fix-now.
  **Critic-expert** (final gate, `critic_expert_priest.md`): **ready for David**, no fix-now. Backlog (BUGS B362): rail
  ends overshoot the end bows (stubs / knuckles; end them on the bow centre lines and cap); basket walls near-black and
  empty (use an `olive_drab_dark` lattice, add the drawing's rolled stowage); bow legs: on Thun the posts stand on the
  wall top (front / rear) or run inside it (mid), the front-right one a stub on the pulpit ring, so the line "legs
  outside the side walls" above is not what Thun shows (critic-expert reversal of critic R1, invisible at the game
  camera); the bows make the well busier at headings 0 / 35 / 180 and at far zoom. Taste to David (A58 re-look): bows
  up or off (no wartime photo shows bare bows: cover on in transit, or no bows when firing), bows a step darker, tarp
  bundle vs roll.

## Taste for David

- Bows: up as built (Thun) vs off; the tarpaulin stowed as built vs rolled.
- One-piece rounded nose (Carentan 1944, APG) vs the three-piece built (David A58: three-piece stays).
- Tube darkness / thickness for the heading-150 read vs looking like the real OD tube.

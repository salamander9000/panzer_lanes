# stuart
- Date: 2026-12-01
- Made by: modeller for models-t0 (round 2 + touch-ups and realism opt-in; critic-expert R2: ready for David)
- What: M5A1 Stuart (late production), reference-driven model built with the blueprint-plane method:
  `assets/models/tanks/stuart.glb` (37 mm M6) + `stuart_variants.glb` (`Hull_m5a1`, `Turret_m5a1`, `Gun_m6_37`,
  `Gun_m2hb_twin`)
- Source / licence: own work; references linked only, never committed
- Status: pending critic, then David

**For David** (side-by-side sheets with the photos and the drawing, local only, not in git):
`/data/panzer_lanes/review/models_t0_2026-11-30/stuart_01_compare_photos.png` first, then `stuart_02` ... `stuart_09`,
`stuart_lineup.png` and the tier-0 lineup `01_lineup_with_pz4g_m4.png` in the same folder. Round renders:
`/data/art/work/panzer_lanes/stuart/r1f/` (round 1), `r2/` (round 2), `r3/` (touch-ups, realism opt-in).

## Look at these first (model only; the repo is public, so no third-party image is embedded)

1. `compare_photos.png`: the model at the photo angles (Hothead front 3/4 and rear 3/4, Holloway front-left).
2. `game_view_default.png` (103 m, hull ~73-84 px at 2560x1440) and `game_view_far.png` (155 m, ~49-56 px), recommended
   in-game light, native crops and 2x.
3. `closeup_front34.png`, `closeup_rear34.png`, `closeup_side.png`, `closeup_top.png` (approval light).
4. `variants.png`: 37 mm vs the designed twin .50 (3/4, side, mantlet, game camera 2x).
5. `poses.png` (turret / gun extremes), `lineup.png` (base 37 mm, with m4_75 and pz4g at the same scale, ~1 m apart),
   `blueprint_ortho.png` (orthographic views at the drawing scale; the overlay on the drawing is review-only),
   `weathering_preview.png` (Blender approximation of the baked dust / mud mask).

## Variant

**M5A1, late production (1944)**, as the museum survivors show it: M3A3-pattern turret with the radio bustle, no pistol
ports, AA .30 M1919A4 on the folding pintle mount on the turret's right wall, M44 combination mount (37 mm M6 + coax
.30), drivers' enlarged roof hatches and the ventilator between them, bow .30 in a ball mount (right).

- **No sandshields** (state choice): Bovington "Hothead", Saumur "Victory", Kubinka, Elvas, Taiwan and the Holloway
  survivor have none; only the drawings and the factory photos show them. Without them the bogies, return rollers and
  the track top run read from the side. Front mudguards stay (every photo).
- **Late triangular AA-mount shield on the turret right side: in** (drawn on 87840, late factory photo; orchestrator
  2026-12-01), kept modest.
- **No rear stowage box, no grousers on the turret sides.**

## References

All in `/data/art/cache/stuart/` (outside git); proportions only, never traced or shipped.

**Primary drawing**: `blueprints/tb_m5a1-stuart-vi-2.png`, 2477 x 2089 4-view (side from the left with the front to the
left, front, top, rear), the-blueprints.com id 87840 "M5A1 Stuart VI", sent in by Dr Dan Saranga; author and licence
unknown, check. <https://www.the-blueprints.com/blueprints/tanks/tanks-m/87840/view/m5a1_stuart_vi/>. Late M5A1 with
sandshields, rear stowage box, turret grousers and the AA shield. Other the-blueprints sheets: `blueprints/sources.txt`
(72224 late / 72223 early, same family; 60127 without sandshields and with a feet scale bar, used to cross-check).

**Published data**: Hunnicutt, *Stuart*, data sheet "Light Tank M5A1 (late production)"
(`docs/StuartDataSheets.pdf`, local reading only) and afvdatabase.com: length 190.5 in (4.839 m) with sandshields and
box, gun overhang 0, width over sandshields 90 in, height over the MG mount 101 in, tread 73.3 in, ground clearance
16.5 in, fire height 77.4 in, ring 46.75 in inside, tyres 20 x 6 in, idler 30 x 6 in, sprocket 13 teeth pitch dia
22.8 in, track 11.6 in / 5.5 in pitch / 66 shoes, ground contact 117 in, glacis 48 deg, upper rear 49 deg, lower rear
17 deg, turret front 10 deg; 37 mm M6 82.5 in muzzle to breech. M5 (same hull): 170.8 in without gun and sandshields,
88.3 in wide.

**Photos** (`photos/`, Wikimedia Commons, metadata in `photos/sources.json`): Bovington "Hothead" front 3/4
(`bov_hothead_wilson.jpg`, Alan Wilson, CC BY-SA 2.0) and rear 3/4 (`bov_rear_left_morio.jpg`, Morio, CC BY-SA 4.0);
Saumur "Victory" (`saumur_victory_wilson.jpg`, Alan Wilson, CC BY-SA 2.0); Kubinka (`kubinka_31_wilson.jpg`, Alan
Wilson, CC BY-SA 2.0); side 3/4 without sandshields (`holloway.jpg`, Mark Holloway, CC BY-SA 4.0); Elvas
(`elvas{1,2,3}_4throck.jpg`, CC0); Armor School Taiwan (`armorschool_{a,b}.jpg`, CC0); wartime late M5A1
(`m5a1_late.jpg`, PD) and side (`light_tank_m5a1_png.png`, PD); 20 more in the folder.

## Drawing scale (per axis)

87840 is not isotropic against the published data, so each view is resampled to 336 px/m
(`blueprints/views/{side,top,front,rear}.png` + `views.json`; tool `/data/art/work/panzer_lanes/stuart/tools/views.py`):

| Axis | px/m | From |
|---|---|---|
| longitudinal | 336 | overall length 4.839 m = 1626 px; bogie spacing 428.5 px = 1.275 m (60127 with its feet bar: 1.274 m) |
| vertical | 330 | fire height 1.966 m = 649 px; turret roof 2.33 m (60127; Tucson museum 7 ft 7 in over the hatch) = 765-769 px |
| transverse, front view | 335.6 | over the tracks 725 px = tread + track 2.157 m |
| transverse, rear / top view | 324.5 / 330.7 | rear 700 px over the tracks; top width = front view width |

Checks that disagree: height over the MG mount (2.565 m) gives 348 px/m (the drawn M20-style mount stands higher than
the late folding mount); the drawn road wheels are 0.49 m (20 in = 0.508) and the drawn idler 0.70 m (30 in = 0.762) at
0.48 m axle height, consistent with a 0.762 m idler whose tyre is not drawn; front wheel to idler 2.81 m (117 in =
2.97 m, 60127: 2.93 m).

Origin: y = midpoint between the track front at the sprocket and the hull rear plate (source x 787.5); z = grouser
tips; x = centreline (gun axis in the top view, track midpoint in front / rear).

## Measured dimensions

y forward of the origin, z above ground; reading accuracy about +-3 cm unless noted. Data column: `origin/main`
`data/tanks/allies/stuart.json` (estimates, `historical.model_dims_m`), for comparison only (data proposal).

| Item | Measured (m) | Data today |
|---|---|---|
| Hull length | 4.20 track front (+2.10) to hull rear plate (-2.10); 4.36 to the mudguard tip (+2.26) | 4.5 (nose +2.25) |
| Width | 2.24 over the upper hull (+-1.12; M5 88.3 in); 2.157 over the tracks | 2.24 |
| Hull roof (ring) | 1.72 fighting compartment; raised engine deck 1.775 (y -0.80 .. -1.70), sloped step y -0.40 .. -0.80 | 1.52 |
| Glacis | 48 deg from (y 1.10, z 1.72) to (1.86, 1.03); cheek plates to the vertical sides (front corners chamfered in plan) | 48 deg |
| Lower front / belly | cast nose to y ~1.95; belly 0.43 (16.5 in = 0.419) | - |
| Upper rear | 49 deg from the deck (y -1.70) to (-2.10, 1.43); lower rear 17 deg | - |
| Sponson floor | 1.24 (upper hull side lower edge; +-4 cm, sandshield rail on the drawing) | - |
| Turret ring | centre y +0.03 (+-5 cm: middle of the base band y 0.68 .. -0.62, ring not drawn), z 1.72 | pivot +0.10, ring 1.52 |
| Turret | shell y +0.72 .. -0.77, mantlet front +1.02 (box 1.78 long), 1.44 wide (+-0.72; AA shield to +0.87), roof 2.36 = 0.64 above the ring, bustle floor 1.86 | 2.4 x 1.9 x 0.8, box -0.25 |
| Gun | axis 1.966 (front view 1.955), muzzle y 2.18: ring to muzzle 2.15; trunnion y ~0.80; gun shield y 0.72-1.02, +-0.25 x 1.73-2.18 | 2.2 @ 1.97 |
| Twin .50 (designed) | tips y 2.00: ring to muzzle 1.97 (real 45 in M2HB barrel; data muzzle gets corrected in a follow-up) | 1.7 |
| Road wheels | dia 0.508 (published; drawn 0.49), y +1.320 / +0.650 / +0.049 / -0.629, z 0.344 (drawn 0.348) | 0.56 (est) |
| Return rollers | 3: y +0.957 / +0.177 / -0.460, z 0.91-0.94, dia ~0.16 (est) | 3 |
| Sprocket | 13 teeth, pitch dia 0.579, centre y 1.763 z 0.670 | 14 teeth (that is the M5; M5A1 13) |
| Idler | dia 0.762, y -1.652 (ground contact 2.972 published; drawn -1.487), z 0.471 (drawn 0.482) | - |
| Track | 0.295 wide, x 0.7835-1.0785, pitch 0.1397, 66 links | same |

## Method as applied (round 1)

1. `views.py` resampled the four views of 87840 per axis (above); `mgrid.py` / `grid.py` metric crops and
   `fitcircle.py` circle fits gave the coordinates; `make_spec.py` (scratch, `/data/art/work/panzer_lanes/stuart/tools/`)
   writes `specs/stuart.json` and `specs/stuart_variants.json` from them.
2. `build_stuart.py` builds the glbs headless (self-contained, imports only `build_tank.py`): upper hull as one side
   profile (flat roof, sloped step to the raised deck, 49 deg upper rear, vertical middle rear) plus the glacis / cheek
   plates and the lower glacis as convex plate groups, cast nose and lower rear as a profile, turret shell as the convex
   hull of its plan at the wall base, wall top and the hipped roof; VVSS running gear, spoked trailing idler, star-hub
   sprocket, rubber-block track with end connectors.
3. Overlay every round: orthographic Workbench renders at 336 px/m over the resampled views (`renders.py ortho`,
   `overlay.py`), distance from every model silhouette edge pixel to the nearest drawn line.

## Overlay

| View | R1 p50 / p95 / max | R2 p50 | R2 p90 | R2 p95 | R2 max (cm) |
|---|---|---|---|---|---|
| side | 0.6 / 11.0 / 18.8 | 0.6 | 7.1 | 13.1 | 23.8 |
| top | 1.5 / 13.5 / 20.8 | 2.1 | 6.2 | 7.4 | 20.8 |
| front | 0.9 / 6.2 / 10.4 | 1.2 | 4.8 | 5.4 | 9.8 |
| rear | 0.9 / 6.2 / 8.3 | 1.2 | 5.4 | 6.5 | 12.5 |

Round 2 adds parts the drawing places differently or not at all (the mudguard tools, the side cable, the jack, the
headlights on the mudguard corners), hence the higher side p95 / max; the real geometry did not move.

The p95 / max come from what the drawing shows differently: the idler (30 in at the published ground contact, 16 cm
behind the drawn smaller one), the sandshields, the rear stowage box and the turret grousers (drawn, not modelled; the
top view's p95 is mostly the box and the sandshield edges), the drawn M20-style AA mount and antenna, and the front
mudguards (photos). Not covered by the drawing at all: the twin .50 (designed).

## Godot check

`godot --headless --path . --import`, then
`godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- stuart --proposal res://assets/source/tanks/specs/stuart_variants.json`
(the worktree has no `data/tanks/allies/stuart.json`, so the proposal's `tank` block stands in for it: the measured
shape plus origin/main's configurations):

```
COMBO gun_37/m6_37 no kits      hull m5a1  turret m5a1  tris   9810  muzzle 2.150 (data 2.150)  ok
COMBO twin_50/m2hb_twin no kits hull m5a1  turret m5a1  tris   9774  muzzle 1.970 (data 1.970)  ok
CHECK stuart: 2 combinations, 0 failures
```

Without `--proposal` (data/tanks/allies/stuart.json and data/guns/m6_37.json / m2hb_twin.json exist since the rebase)
both combinations fail on the data estimates, a data follow-up: Turret origin (h 1.72, y +0.03) not on the data ring
(h 1.52, pivot +0.10); muzzle 2.150 m from the ring vs data `barrel_length_m` 2.2 (m6_37) and 1.970 vs 1.7 (m2hb_twin).
`check_weathering.gd -- stuart res://assets/models/tanks/stuart_variants.glb`: every mesh has vertex colours with the
mask in alpha (mean mask: hull 0.25, turret 0.08, gun 0.05, tracks 0.67, wheels 0.47).

The geometry follows the drawing (`data_fallback` = the measured values = the proposal); the build's CHECK lines now
compare it with the data file and WARN on ring_y (+0.03 vs +0.10), ring_z / hull roof (1.72 vs 1.52), turret height
(0.64 vs 0.8), muzzle (2.18 vs 2.30 from the hull centre) and the twin .50 barrel (1.97 vs 1.7); gun axis ok (1.966
vs 1.97). Two builds of each glb are byte-identical (sha256).

## Triangles

| Node | Round 1 | Round 2 |
|---|---|---|
| Hull | 2,026 | 2,586 |
| Turret | 780 | 812 |
| Gun (37 mm M6 + M44 shield) | 512 | 512 |
| Gun_m2hb_twin (designed) | 452 | 476 |
| TrackL / TrackR | 960 each | 960 each |
| WheelsL / WheelsR | 2,016 each | 2,064 each |
| **Total (base)** | **9,270** | **9,958** (twin .50 loadout 9,922); after the touch-ups and the bevel rule **9,810** (twin 9,774; hull 2,438) |

Round 2 paid for the added parts by trimming segments where the game camera cannot see them (driver hatches 14 -> 10,
final drives 14 -> 10, return rollers 8 -> 6, headlights 10 -> 8).

## Paint and readability

**Realism pass (ADR 0035)**: opted in as m4_75: `paint.weathering` on the palette.json defaults with the m4's overrides
(running gear factor 0.65, white floor 0.08), `weather_paint_scale` white 0.4 (stars take 40 % of the mask), the shared
`tank_surface` shader through the same import mapping as m4_75 (identical `.glb.import` settings), the 64 px/link track
texture (shared). Bevel rule: normals before every bevel (since round 1), `edge_wear: false` on parts thinner than
~5 cm (mudguards and their lip, deck grille frames, engine doors, lower rear doors, cable eyes, tow clevises, AA shield
plates), no bevel on fittings under 8 cm.

Olive drab (`olive_drab`, as m4_75) with the shared edge wear (`edge_break` 0.15), value shading by face slope (tops
lighter than sides), dark turret base band, running gear x0.84, gun x0.92. Stars: hull sides (engine compartment),
turret left side, engine deck (0.5 m, between the grilles); none on the turret right (the AA shield covers it). Deck
grilles: dark openings with olive slats and a raised frame. The 37 mm tube is ~+20 % thicker than real (r 0.037-0.043),
the twin .50 barrels +40 % with lighter flash hiders: both read as lines at the game camera. Road wheels: dark rubber
tyres (`rubber`) and a raised dark hub cap.

## Designed parts

- **`Gun_m2hb_twin`** (fictional fit): two M2HB .50 in a wider, flatter cast shield in the M44's place (same trunnion
  y 0.80 and opening in the turret front plate, so the turret is unchanged: no `Turret_` variant). Barrels 0.35 m apart
  (inside the M33 / M45 envelope), +40 % thicker than real for the game camera, cone flash hiders one value step lighter
  than the tube (`track_steel`; M45 / M16 pattern), a shield 0.62 m wide over its whole depth (M44: 0.50 tapering to
  0.34 at the face, so the top view differs), side-fed
  ammo chests and chutes on the shield flanks (M45 Maxson), inside the turret silhouette from above. `Muzzle_m2hb_twin`
  on the centreline between the two tips. Borrowed from: M2HB (barrel 45 in), M45 Maxson quad mount, M33 twin mount
  (M13 MGMC), the M44 shield outline. Not covered by any overlay.

## Decisions (orchestrator, 2026-12-01)

- AA shield: added (modest). Twin .50: real M2HB length, tips y 2.00 (1.97 from the ring); data 1.7 is corrected in a
  follow-up. Data: the measured values stand; the orchestrator reports the gaps. Helpers copied, no import of
  `build_m4_75.py`. Base boxes bevelled from the start (B053 fix).

## Known gaps (round 1)

- Lower nose is a simple profile with a bolt flange (the real cast transmission cover is rounder); no tow cable, tools
  or spare track blocks on the hull; tail lights are blocks.
- Road wheels: openings are dark flats on the dished disc; the bogie volute springs are simple stacks.
- Jack position on the right sponson is estimated (not on the drawing).
- Turret: hatches are lathes without hinges; no grouser rails.
- The AA shield is two flat plates with one bend (the real fairing is curved).
- Turret to the rear at more than about -5 deg depression would put the 37 mm into the raised deck (the real tank was
  limited there; the sim has no such limit).
- Not in the game yet: no `data/view/models.json` entry (game-side task).

## Critique log

- **Round 1** (modeller, 2026-12-01): built from the spec draft; self-checks against the photos fixed the sponson
  floor line (one side profile instead of two overlapping convex pieces: no seam, the side's lower edge stays level to
  the cheek), the front mudguards (broad, slightly sloping, short lip), the M44 shield (rounded sections), the deck
  grilles (slats instead of black bars), the 37 mm tube thickness, the twin .50 spacing (0.32 m) and the turret star
  under the AA shield. **Critic** (`/data/art/work/panzer_lanes/critic/stuart_r1/critic_round1.md`): fix round
  (small). Identity yes, proportions good, style mostly; fix: twin .50 read at the game camera (S3), paper-thin
  curled mudguards (S3), hull detail below the M4 bar (S3), white-ball headlights on the nose (S4). Taste for David:
  continuous edge lines, no sandshields, busy AA corner.
- **Round 2** (modeller, 2026-12-01): twin .50 barrels +40 % (r 0.031), 0.35 m apart, flash hiders `track_steel`, shield
  0.62 m wide front to back, larger chests; mudguards level (under 3 deg) with a 3.4 cm rolled front lip, square corner
  and a turned-down outer edge; added clevises on the tow shackles, shovel (left) and axe (right) on the mudguards in
  clamps, tow cable with eyes and clips along the left side, crowbar and jack on the right sponson; headlights moved
  to posts at the mudguard / glacis corners with bar guards and dark lenses; backlog items done too: darker tyres and
  a raised hub cap on the road wheels, AA shield in two plates with a bend. 9,958 tris. Barrels not lengthened.

- **Touch-ups after critic-expert round 2** (`/data/art/work/panzer_lanes/critic/stuart_r2/critic_round2.md`, verdict
  ready for David): lineup sheets re-rendered with the base 37 mm and ~1 m gaps (`lineup.png`, `stuart_lineup.png`);
  crowbar moved under the hull-side star (z 1.29) in `steel_dark`; axe head `steel_dark`; shovel blade narrower with a
  tapered, rounded point in `steel_dark`. Realism opt-in (above). Not done: the mudguard roll-down (a reversal, to David).

- **Final tier-0 lineup** (2026-12-01): `01_lineup_with_pz4g_m4.png` re-rendered with the final pz2 / stuart and pz4g /
  m4_75, base guns, ~1 m apart (3/4 approval light, game camera in-game light).

## Team plate (proposal for `data/view/models.json`)

The roof between the ventilator (y +0.27) and the gunner's hatch (y -0.30), left of the commander's hatch, is clear:
`team_plate_position_m` **[-0.10, 0.65, 0.03]** (Godot Turret frame: x, up from the ring, z; = Blender x -0.10, hull
y 0.0, z 2.37, 1 cm above the hipped roof). Clear area about 0.6 x 0.35 m: the default plate (0.8 x 0.7) would cover
the ventilator and the hatch rims there; a Stuart size of [0.5, 0.35] (if `size_m` becomes per model) fits, otherwise
[-0.10, 0.73, 0.03] floats the default plate just above the ventilator.

## Open questions

- Data: the gaps in the dims table (ring height, ring position, turret box, muzzle; twin .50 1.7 -> 1.97) go to the
  data task through the orchestrator; `stuart.glb` follows the drawing.

## Texture bake (2026-12-02, texture-rollout)

Baked, painted, weathered textures as pz4g / m4_75 ([ADR 0039](../../decisions/0039-baked-tank-textures.md), recipe
[TEXTURE_GUIDE](../../process/TEXTURE_GUIDE.md)), base and every variant part in one 2048² atlas
(`assets/textures/tanks/stuart/`, `assets/source/tanks/bake/stuart.json`). m4_75 olive drab, stars painted in; camo option = m4_75's black-over-OD patches (off). Welded hull / turret: m4_75's thin olive edge wear. Mud band slightly lower (`mud_z` [0.45, 1.15], `splash_z` 1.5, `film.z` [0.45, 1.5]). 199 px/m. On screen (lit) (100,96,67), hue 54. Tris 9810 / 9774 -> 9770 / 9734. check_textures 0 failures (16.0 MB VRAM,
21.3 with the camo albedo; 7-9 draw calls), check_variants unchanged. Review: `review/texture_rollout_2026-12-02/` `11_stuart_closeup.png`, `51_stuart_camo.png`.

## Attached-details fix (2026-12-21)

Rule: MODEL_GUIDE 2 rule 19 / ADR 0072. Seats only, no change to the armour, gun or running gear; re-baked. Coordinates
are spec metres (x right, y forward, z up).

- `turret_lifting_eye`: (0.62, 0.50, 2.25) in the air -> (0.436, 0.627, 2.152) on the front cheek plate, as drawn (87840).
- `axe_head` z 1.281 -> 1.228; axe / shovel handles, shovel blade and `tool_clamp` 2-5 cm down onto the sloping mudguard.
- Also: `fender_side_lip` and `rear_lower_doors` were tilted the wrong way (the doors stood 6 cm off at the bottom and were
  inside the plate at the top): now parallel to their plates, so the whole door plate shows. `lifting_eye` 13 mm down;
  `deck_lifting_ring` 3.5 cm forward onto the flat deck.

`check_attached` stuart: FAIL 30 -> 16, FREE 10 -> 0 (rest = fleet backlog, not touched). `check_textures`, `check_weathering`: 0 failures. `check_variants`: 0 failures.
Before / after close-ups (scratch): `/data/art/work/panzer_lanes/attached_details/fleet/stuart/`. Waits for a fresh critic.

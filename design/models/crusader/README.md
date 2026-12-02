# crusader
- Date: 2026-12-01
- Made by: modeller (D) for models-t1
- What: Crusader III (A15, Cruiser Tank Mk VI) with the QF 6-pdr Mk III, reference-driven model built with the
  blueprint-plane method: `assets/models/tanks/crusader.glb`; variants `crusader_variants.glb` (6-pdr, designed 3-inch CS fit)
- Source / licence: own work; references linked only, never committed
- Status: round 2 done (critic round 1: base ready for David, CS small fix round); critic-expert next

**For David**: `/data/panzer_lanes/review/models_t1_2026-12-01/40_crusader_vs_photos.png`,
`41_crusader_game_view.png`, `42_crusader_variants.png`, `43_crusader_overlay.png` (round 2); questions under
[Taste for David](#taste-for-david). Rounds: `/data/art/work/panzer_lanes/models_t1/crusader/round1/`, `round2/`.

## Look at these first (model only; the repo is public, so no third-party image is embedded)

1. `game_view_default.png`: follow camera pitch 55 deg, fov 40, 103 m, 2560x1440 native pixels (hull 95-114 px),
   recommended in-game light with the weathering preview, 4 headings; crusader beside matilda2, pz4g and m4_75 at the
   same scale.
2. `game_view_far.png`: 155 m (~200 m across), hull 64-76 px.
3. `closeup_front34.png`, `closeup_rear34.png` (approval light).
4. `variants_closeup.png`, `variants_game_view.png`: 6-pdr vs the designed 3-inch CS.
5. `blueprint_overlay.png`: orthographic side / front / rear / top with the measured heights and stations (the
   version over the drawing: `43_crusader_overlay.png`, scratch / review only).

Style target: [design/concepts/tank_style](../../concepts/tank_style/README.md); sister models: [matilda2](../matilda2/README.md),
[pz4g](../pz4g/README.md), [m4_75](../m4_75/README.md).

## Mark modelled

**Crusader III** (the data's `crusader`, 6-pdr, May 1942 on): the Mk III turret (flat vertical hexagonal front plate
with the internal mantlet, lower and upper side plates meeting at a waist, rear bin), no hull MG sub-turret (its round
blanking plate on the left front deck), driver's raised hood front right, Christie suspension with five big twin road
wheels per side and no return rollers (the track's top run lies on the wheels), front idler, rear sprocket. The
primary drawing is titled Crusader Mk III and draws the 6-pdr with the Mk III's muzzle counterweight; the 2-pdr Mk I /
II sheets (the-blueprints 71896 and others) were not used.

Modelled: lower hull with the lower nose plate sloping back under the nose, the near-vertical upper nose plate with
headlamps, lifting eyes and tow hooks, the low front deck; outer side plates (vertical, 0.99..1.30 m) with the long
stowage bins on top (sloped outer face, ridge); front track guards (the "pointed" nose of the side view, front face
leaning forward) with spare links (right) and a box (left); rear guards with their long boxes; fighting-compartment roof,
engine deck with hatch and side lids, radiator louvres on the sloped rear deck, the louvred top of the rear plate,
exhaust pipes from the deck outlets curling rearward along the rear guards (`exhaust_rust`), rear tow eyes and access plate; turret with the front-plate
opening, searchlight on the front right corner, two periscopes, small domed hatch, two-piece rear roof hatch, vent,
lifting eyes, rear bin, aerial; Allied white stars (a flat 0.52 m star on the round deck plate, upper nose plate, both
outer side plates, both turret upper side plates).

**Deviations / choices**:
- **No sand shields** (the long plates over the track's top run): the Bovington Crusader III and the primary drawing
  have none, so the five big wheels and the top run on them stay visible; the-blueprints 71898 (same proportions) draws
  them. Question for David: leave off (identity: the wheels), or add as a kit later.
- **Rear auxiliary fuel tank dropped** (as on the matilda2): both drawings show the jettisonable drum on brackets behind
  the hull (published length 6.31 m with it, 5.98 without); the Bovington tank has none. Round 1 geometry if wanted:
  drum centre y -3.20 h 1.28, r 0.25, x +-0.50.
- **Gun on the centre line**: both top views put the 6-pdr on the centre line (1-2 cm), both front views 15-18 cm to the
  tank's right. The top views, the photos and the sim (no lateral muzzle offset, B067) agree on the centre, so the gun is
  at x 0 and the front-plate opening is drawn about the gun as in the front view (coax and sight to its left).
- Plain SCC 2 brown from `specs/uk_scheme.json` (the museum tank wears a desert disruptive scheme; David picks the British
  scheme once for both British tanks).
- Rivets and bolt rows left out (style rule).

## References

All files in `/data/art/cache/crusader/` (outside git). Proportions only; never traced mesh-for-mesh or shipped.

**Primary drawing**: `blueprints/tb_81589.png`, 2222x2722 4-view (left side, top, front, rear) with a 2 m scale bar,
the-blueprints.com id 81589 "A15 Crusader Mk.III Cruiser Tank Mk.IV" (Russian magazine sheet); author and licence:
unknown, check. <https://www.the-blueprints.com/blueprints/tanks/tanks-a/81589/view/a15_crusader_mkiii_cruiser_tank_mkiv/>

- Cross-check: `blueprints/tb_71898.png` (2246x3071, id 71898 "A15 Crusader Mk.III Cruiser Tank Mk.VI 6pdr", same
  proportions, sand shields fitted; unknown, check),
  <https://www.the-blueprints.com/blueprints/tanks/tanks-a/71898/view/a15_crusader_mkiii_cruiser_tank_mkvi_6pdr/>;
  Mk II sheet `tb_71896.png` (2-pdr turret, for the earlier turret only) and smaller sheets `tb_*.png` (unknown, check).
- Published (Wikipedia "Crusader tank", wwiivehicles / AFV 8 via `data/tanks/allies/crusader.json`): length 5.98 m
  without the auxiliary fuel tank (6.31 with it), width 2.77 m, height 2.24 m, ground clearance 0.41 m, road wheels
  32 in (0.81 m).
- 3-inch howitzer (borrowed piece of the CS fit): the matilda2 CS references, `/data/art/cache/matilda2/blueprints/tb_74991.png`
  and the Kubinka Matilda Mk III CS photos (`/data/art/cache/matilda2/photos/kub_cs_wilson*.jpg`, Alan Wilson,
  CC BY-SA 2.0); `data/guns/qf3in_how.json` (barrel 1.9 m, 25 calibres).

**Drawing scale**: the sheet's own bar reads 342.5 px/m, but three published dimensions agree on 331.4-333 px/m: the
hull (front mudguard tip x 58 .. hull rear x 2040 = 1982 px) = 5.98 m gives 331.4; at that scale the road-wheel tyre
is 0.815 m (published 0.81) and the front view over the outer side plates 2.75 m (published 2.77). The views were used at
**331.4 px/m** (`blueprints/views/{side,top,front,rear}.png`, `views.json`; tool
`/data/art/work/panzer_lanes/models_t1/crusader/tools/views.py`); the top view is 2 % narrower than the front view and
was resampled across to it (326.3 px/m). Height: ground .. turret roof 2.12 m, over the hatches 2.16 m, against the
published 2.24 m (-8 cm; the published figure may include the open hatch or periscopes). The front and side views
agree on every height to 1-2 cm.

**Photos** (`photos/`, Wikimedia Commons, `photos/sources.json` with page URL, author, licence for each):

- Bovington Crusader III T126272: `bov_fr_2017.jpg`, `bov_fl_2017.jpg`, `bov_fl2_2017.jpg`, `bov_rotatrailer_2017.jpg`
  (Morio, CC BY-SA 4.0), `bov_cruiser_vi.jpg` (Makizox, CC BY-SA 4.0), `bov_tm.jpg` (Rodw, CC BY-SA 4.0),
  `bov_4535976889.jpg`, `bov_4536603938.jpg` (Simon Q, CC BY 2.0), `bov_54434392383.jpg`, `bov_54434514845.jpg`
  (Michael Gaylard, CC BY 2.0), `bov_t126272.jpg` (Alan Wilson, CC BY-SA 2.0), `bov_11626588335.jpg`,
  `bov_11626601715.jpg` (Roland Turner, CC BY-SA 2.0), `bov_23669362011.jpg` (Hugh Llewelyn, CC BY-SA 2.0),
  `bov_davehighbury.jpg` (David Holt, CC BY-SA 2.0), `bov_geograph.jpg` (Michael Garlick, CC BY-SA 2.0).
- Wartime (IWM, public domain): `iwm_na323.jpg`, `iwm_h30925.jpg`, `iwm_e20823.jpg`, `iwm_kid744.jpg`,
  `iwm_cleaning6pdr.jpg`, `crusader_iii.jpg`.

## Measured dimensions

From the primary drawing at 331.4 px/m (side view unless noted). y = metres forward of the hull centre (midpoint of
the 5.98 m), h = height above ground. Reading accuracy about +-3 cm; "est." = not drawn directly.

| Item | Value (m) |
|---|---|
| Hull (front mudguard tip .. hull rear) | 5.98 (y +2.99 / -2.99); over the tracks 6.05 as built; with the dropped fuel drum 6.25 drawn (published 6.31) |
| Width | 2.75 over the outer side plates (front view; published 2.77); top view 2.69 before resampling |
| Lower hull | between the tracks x +-1.02 (front view), belly h 0.42 (published ground clearance 0.41) |
| Nose | lower nose plate h 0.42..0.80 sloping back under the nose (est. from the front view + photos), upper nose plate front edge y 2.84 (top view), h 0.80..1.14, leaning back ~13 deg (photos); deck behind it h 1.24 at y 2.40 rising to 1.30 (side view line just above the guards) |
| Outer side plate | x 1.38, h 0.99..1.30, y +1.40 .. -1.65 (side view); bins on top to the ridge h 1.51 at x 1.14 (front / rear views), outer face to h 1.45 |
| Front guard | top 1.30 at y 1.40 -> 1.19 at y 2.40 -> 1.13 at y 2.81, front face to the tip y 2.99 h 0.80, lower edge 0.72 at y 2.87 rising to y 1.40 (side view); x 1.02..1.38 (top view) |
| Rear guard | top 1.30 at y -1.65 -> 1.06 at y -2.98, lower edge 0.99 at y -2.40 -> 0.84 (side view) |
| Hull roof / engine deck | h 1.47 from y 1.55 to -1.65 (front view roof line 1.47-1.50), rear deck sloping to h 1.13 at y -2.88 |
| Driver's hood | x 0.12..0.86, front y 1.85, top h 1.52 (top / front / side views) |
| Turret ring | centre y **+0.30** (est.: midpoint of the turret base, front plate y 1.30 .. rear base -0.72; no ring drawn), h **1.48** (turret base on the roof) |
| Turret | front plate y 1.30 (side / top views), vertical, hexagonal: +-0.62 at the base h 1.48, +-0.84 at the waist h 1.635, +-0.55 at its top h 1.92 (front view); widest +-1.07 at the waist at y 0.52 (top / front views); rear at the waist y -0.84 (top view); roof edge h 1.97, roof h 2.005; rear bin y -0.66..-1.15, h 1.58..1.98 |
| Gun axis | h **1.67** (side view muzzle ring 1.60..1.74; front view 1.66) |
| 6-pdr | tube d 0.105 (side view; top view 0.12), muzzle counterweight y 2.71..2.90 d 0.14; muzzle y **+2.90** -> ring-to-muzzle **2.60**; recoil sleeve y 1.30..1.53 |
| Trunnion | y 1.18 (est.: 0.12 behind the front plate, internal mantlet) |
| Road wheels | d 0.81 (tyre r 0.405; circle fit 0.338 on the thick tyre line), centres h 0.48, y +1.617, +0.715, -0.163, -1.020, -1.910 (circle fits on the side view) |
| Idler / sprocket | idler y +2.58 h 0.63 r 0.25; sprocket y -2.72 h 0.63, tips r 0.31 (circle fits) |
| Track | 0.26 wide (front view x 1.11..1.37), drawn link teeth every 0.124 |

## Modelling method (as applied)

1. The 4-view was cut into side / top / front / rear views at 331.4 px/m with origin = hull centre on the ground
   (`views.py`); metric grid crops of every region (`grid.py`) and circle fits for the wheel centres were used to read
   coordinates.
2. Parts placed top view first, then side, then front / rear, written by the scratch generator
   `/data/art/work/panzer_lanes/models_t1/crusader/tools/make_spec.py` into `assets/source/tanks/specs/crusader.json`
   (side profiles extruded across X, convex hulls of explicit points for the side body, guards and the turret shell,
   boxes on sloped plates, lathes) and `crusader_variants.json`.
3. `assets/source/tanks/build_crusader.py` runs the British build path (`build_matilda2.py` steps + `uk_common.py`)
   headless and deterministically; nothing in those two modules changed, so `matilda2.glb` / `matilda2_variants.glb`
   rebuild byte-identical.
4. Overlay check every round: orthographic Workbench renders at the view scale over the drawing, distance from every
   silhouette-edge pixel to the nearest drawn line (`render_ortho.py`, `overlay.py`). Round 1: **side p50 0.9 / p95
   10.0 cm, top 0.6 / 7.2, front 0.6 / 7.2, rear 0.6 / 5.7**. Side p95 = the drawn fuel drum and its brackets (not
   modelled), the track's front run (the model's runs straight from the first wheel to the idler, the drawing's sags),
   aerial and fittings drawn differently (round 2: side 0.9 / 10.3, top 0.6 / 7.2, front 0.6 / 7.5, rear 0.6 / 5.7 cm);
   top p95 = the drum outline and the rear-deck corner plates (the model's rear
   deck is square). Not covered by the drawing: the lower nose plate's slope (photos) and the CS fit (designed).

## Drawing vs data (the drawing wins; data follow-up for the orchestrator)

`data/tanks/allies/crusader.json` shape values are estimates (B108). CHECK lines of the build:

| Value | Measured (drawing / model) | Data | Diff |
|---|---|---|---|
| hull length_m | 5.98 (over the tracks 6.05) | 5.98 | 0 |
| hull width_m | **2.75** (outer side plates; tracks 2.74) | 2.60 | +0.15 |
| hull height_m (roof) | **1.47** (bins 1.51) | 1.55 | -0.08 |
| turret ring_height_m | **1.48** | 1.45 | +0.03 |
| turret pivot_offset_m | **0.30** | 0.25 | +0.05 |
| turret length_m | **2.48** (y -1.17 .. +1.31 incl. the rear bin; shell 2.14) | 2.40 | +0.08 |
| turret width_m | **2.12** | 1.95 | +0.17 |
| turret height_m (roof above the ring) | **0.525** (hatches 0.58) | 0.79 | -0.27 |
| turret box_offset_m | **-0.23** | -0.10 | -0.13 |
| muzzle height_m | **1.67** | 1.75 | -0.08 |
| barrel_length_m 6-pdr (ring-to-muzzle) | **2.60** | 2.90 (`qf6_57.json` and the tank) | -0.30 |
| barrel_length_m 3-inch CS (designed) | **2.12** | 2.10 (cs_3in configuration shape) | +0.02 |

Notes: `check_variants.gd` reads the CS barrel from the gun / tank (2.9), not from the `cs_3in` configuration's
`shape.muzzle` (2.1), so the CS combination fails on the data run even where the configuration agrees (check_variants
follow-up, not a model fault). The data's turret height 0.79 is the published 2.24 m minus the ring; the drawing's roof
is 2.005 m.

## Godot check

`godot --headless --path . --import`, then `check_variants.gd -- crusader`:

- with `data/tanks/allies/crusader.json`: 2 combinations, **2 FAIL**, only on the data ring (h 1.45, pivot 0.25 vs
  model 1.48 / 0.30) and barrel (2.90 vs 2.60 / 2.12);
- with the measured values (`--data /data/art/work/panzer_lanes/models_t1/crusader/crusader_measured_data.json`, a
  scratch copy of the data file with the table above, `--proposal res://assets/source/tanks/specs/crusader_variants.json`):
  **2 / 2 ok** (node contract, ring, muzzle 2.600 / 2.120).
- `check_weathering.gd -- crusader crusader_variants`: Hull alpha mean 0.74, Turret 0.87, Gun 0.94, tracks 0.34, wheels
  0.42 (matilda2: Hull 0.63, Turret 0.90, tracks 0.35).

Node contract: Hull > Turret (1.48, ring y 0.30 -> Godot z -0.30) > Gun (trunnion y 1.18, h 1.67) > Muzzle;
TrackL / TrackR (`tank_track`), WheelsL / WheelsR under Hull; `.glb.import` files map `tank_palette` / `tank_track`
to the shared materials. Two builds are byte-identical (base and variants).

## Triangles

| Node | Round 1 | Round 2 |
|---|---|---|
| Hull | 2,374 | 2,496 (curled exhausts, deck star) |
| Turret | 672 | 672 |
| Gun (6-pdr, base) / Gun_qf3in_how | 356 / 364 | 356 / 414 (rounded CS mantlet) |
| TrackL / TrackR | 1,512 each | 1,512 each |
| WheelsL / WheelsR | 2,316 each (5 twin road wheels of 16 segments, idler, sprocket) | 2,400 each (idler bolt ring) |
| **Total** 6-pdr (gun_57) / 3-inch CS (cs_3in) | **11,058** / **11,066** | **11,348** / **11,406** |

The big road wheels are the identity (and the budget): every wheel is a lathe with a hub cap, a dished disc, a dark
inner ring and the two rubber tyres with the guide-horn gap between them.

## Paint and readability

- **British scheme from `specs/uk_scheme.json`** (shared with the matilda2): plain SCC 2 Service Colour Brown,
  `uk:dark` hatches / periscopes / searchlight / hood flap, tubes in `uk:light` (the 6-pdr; the CS tube is `uk:dark` since round 2), edge wear on the bevels (15 % broken),
  Allied white stars. No palette change.
- Vertex-colour value steps as the matilda2: dark ring band and turret collar, turret walls x0.86 vs roof, hull sides
  x0.84 vs tops, roof / deck x0.9, engine deck a further x0.9, running gear x0.8; dark lower hull side between the
  wheels (`suspension_recess`).
- **Realism pass**: `paint.weathering` opted in (base and variants; the high mud band ends at 1.05 m as on the matilda2,
  because the side plates start at 0.99 m); exhaust elbows in `exhaust_rust`; no edge wear under 5 cm (`uk_common`
  thin-part rule); renders with the Blender weathering preview (a hint: it turns the rubber tyres mud-brown).
- Game camera (`game_view_default.png`): the long low hull with the wide, flat hexagonal turret, the louvred rear deck,
  the five big wheels from the side; the slim light 6-pdr with its pale counterweight reads as a line at every heading
  except straight at the camera. Against the matilda2 (same paint) it reads by shape: long and flat vs short, tall and
  skirted with the round cast turret.

## Designed parts (game fits)

- **3-inch CS in the Mk III turret** (`Gun_qf3in_how`, configuration `cs_3in`; orchestrator decision: a gun swap, no
  turret swap, because the data configuration has no `model.turret`). The real Crusader I CS / II CS carried the
  3-inch howitzer in the earlier Mk I / II turret with an external mantlet.
  - Borrowed real pieces: the QF 3-inch howitzer tube (plain tube with a muzzle swell, as drawn on the Matilda CS:
    the-blueprints 74991 and the Kubinka Matilda Mk III CS photos; `data/guns/qf3in_how.json`: 1.9 m barrel); the coax
    Besa; the idea of a bolted-on external mantlet from the Crusader I / II CS turret.
  - Designed: one rounded cast external mantlet (round 2) curved about the trunnion (front face r 0.25, rounded towards
    both ends), backed flush on the front plate over the opening (x -0.40..+0.25, h 1.56..1.83, inside the opening's
    outline), so it clears the plate at every elevation; a big gun boss; the tube 1.0 m
    out of the mantlet face, muzzle y 2.42 (ring-to-muzzle 2.12 = the data's 2.1; the breech then sits ~0.7 m behind
    the trunnion for the 1.9 m barrel, inside the 2.1 m turret). The Matilda CS tube is 1.35 m out of its smaller
    mantlet; the shorter tube here also makes the CS read shorter than the 6-pdr from above.
  - Game-camera exceptions (in the spec `_doc`): tube r 0.10 (~2x the real tube) in `uk:dark`, muzzle swell r 0.15
    (0.18 m long) in `steel_dark` and a wide dark bore (round 2): a short fat dark stub against the long thin pale 6-pdr,
    also at far zoom.
  - Not covered by the overlay check (no drawing of this fit).
- **Question for David**: the alternative is a real **Crusader II CS turret** as a `Turret_` variant (the Mk II turret
  with its boxy external mantlet; the-blueprints 71896 draws the Mk II turret), which needs a data `model.turret` key on
  the `cs_3in` configuration.

## Variants (ADR 0025)

`crusader_variants.glb`: `Gun_qf6_57` (+ `Muzzle_qf6_57`, extras slot gun, variant qf6_57, attach Turret, turret base,
base true; same build step as the base `Gun`) and `Gun_qf3in_how` (+ `Muzzle_qf3in_how`). No Turret_ / Hull_ nodes.
Each Gun_ node carries its own mantlet and coax Besa (they elevate together).

- **6-pdr** (gun_57, base): internal mantlet block curved about the trunnion inside the dark front-plate opening, recoil
  sleeve, slim `uk:light` tube (r 0.056-0.052, ~+5-10 % over the drawn tube), pale `metal_worn` muzzle counterweight
  ring, dark bore; muzzle 2.60 from the ring.
- **3-inch CS** (cs_3in): see Designed parts; muzzle 2.12 from the ring.
- At default and far zoom the CS reads as a short fat dark stub, the 6-pdr as a long thin pale line with a pale tip
  (`variants_game_view.png`; round 2: far zoom side-on the 6-pdr's pale line passes the hull, the CS shows no light line).

Gun ids are mapped once in `specs/crusader.json` `gun_ids` (`base` -> `qf6_57`, `cs` -> `qf3in_how`).

## Gun clearance over the hull (`tools/clearance.py`: vertical gap from every gun vertex to the hull top)

| Gun | Turret 180 (straight back) | Turret 160 | Turret 90-140 |
|---|---|---|---|
| 6-pdr | touches the rear deck from **-9** | touches the exhaust curl from **-5** | clears -10 (5-8 cm) |
| 3-inch CS (round 2, swell r 0.15) | touches the engine deck from **-3** | from **-2** | 140: from -3; 90-120: 0-1 cm at -9..-10 |

Data / game follow-up (as B019 / the matilda2): over the rear arc (turret beyond ~140 deg) depression should stop at
about -4 deg for the 6-pdr and -1 deg for the CS (data: -10 for both guns). Model not changed.
Front arc (critic-expert round 2, surface-sampled sweep; this vertex-only tool misses mid-tube contacts): both guns dip
into the driver's hood with the turret 5-35 deg right: 6-pdr from -7..-9 deg (4.7 cm at -10), CS from -4..-5 deg
(9.6 cm at -10); the CS also grazes the bin ridge at +-60-90 deg from -6..-9. Not drawn today (the view never
depresses the gun); the 6 deg wreck droop shows 2-3 cm with the CS. Same data follow-up as the rear arc.

## Known gaps (round 1)

- Rear-deck corner plates (the top view's angled rear corners), the drum brackets, tools on the guards, tow cable, the
  headlamps' brush guards, handrails and census numbers not modelled; the long box on each rear guard may really be
  the silencer (side view: a cylinder with end brackets), left as a box.
- The track's top run lies just under the side plates and shows little; the drawn guide teeth are not modelled (the
  grouser bars stand in).
- Wheel faces are lathes (no bolt ring); the idler has a dark bolt-ring band (round 2) but no spokes.
- The bins' long slots and the louvres of the rear guard boxes are not modelled.
- One flat brown apart from tone steps (taste: a desert scheme would raise the density).
- Drawing licence "unknown, check": sheet 43 (overlay on the drawing) stays in scratch / review.

## Rebuild

```bash
python3 /data/art/work/panzer_lanes/models_t1/crusader/tools/make_spec.py      # scratch generator -> specs
blender -b --factory-startup -P assets/source/tanks/build_crusader.py -- --spec assets/source/tanks/specs/crusader.json \
    --out assets/models/tanks/crusader.glb [--blend x.blend] [--strict] [--data <tank data json>]
blender -b --factory-startup -P assets/source/tanks/build_crusader.py -- --spec assets/source/tanks/specs/crusader.json \
    --variants assets/source/tanks/specs/crusader_variants.json --out assets/models/tanks/crusader_variants.glb
godot --headless --path . --import
godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- crusader \
    [--data <measured data json> --proposal res://assets/source/tanks/specs/crusader_variants.json]
godot --headless --path . --script res://assets/source/tanks/check_weathering.gd -- crusader crusader_variants
```

Review renders and sheets: `/data/art/work/panzer_lanes/models_t1/crusader/tools/` (`views.py`, `grid.py`,
`pxcrop.py`, `render_ortho.py`, `overlay.py`, `round.sh`, `lineup.py`, `rvw.py`, `sheet_photos.py`, `sheets.py`,
`clearance.py`, `fetch_commons.py`); work dir, not in git.

## Critique log

- **Round 1** (modeller, 2026-12-01): first build from the drawing (Crusader III, 6-pdr; designed 3-inch CS gun swap).
  Overlay side 0.9 / 10.0, top 0.6 / 7.2, front 0.6 / 7.2, rear 0.6 / 5.7 cm; check_variants: data 2 FAIL (ring /
  barrel only), measured 2 / 2 ok; check_weathering ok; two builds byte-identical, matilda2 glbs unchanged; 11,058 /
  11,066 triangles. **Critic**: base `crusader` ready for David (identity yes, proportions close to the drawing, style
  mostly-to-yes, game-camera read good); CS small fix round. Fix now: CS-1 the CS and 6-pdr the same silhouette at far
  zoom side-on; CS-2 the external mantlet's left-lower part reads as a loose box on the deck; C-1 (S3) the team stars
  only on sloped / side faces, weak from above. Backlog: gun over the rear deck, height vs published, short exhaust
  stubs, plain idler / no guide teeth, rear decks alike with the matilda2 from behind.
- **Round 2** (modeller): CS tube in `uk:dark` with a `steel_dark` swell r 0.15 and wide bore (ring-to-muzzle kept 2.12 =
  data): at far zoom the 6-pdr is a long pale line, the CS a short dark stub; the CS mantlet rebuilt as one rounded
  casting flush on the front plate, inside the opening's outline (h 1.56..1.83); a flat 0.52 m Allied star on the round
  deck plate (spec `paint.markings.stars`, no code change: matilda2 glbs byte-identical); exhausts curl from the deck
  outlets rearward along the rear guards (top view); idler bolt-ring band. Overlay side 0.9 / 10.3, top 0.6 / 7.2,
  front 0.6 / 7.5, rear 0.6 / 5.7 cm; check_variants data 2 FAIL (ring / barrel only), measured 2 / 2 ok;
  check_weathering ok; two builds byte-identical; 11,348 / 11,406 triangles. Review sheets 40-43 in the review folder.
  Next: critic-expert (final round).
- **Round 2 critic-expert** (final, `/data/art/work/panzer_lanes/models_t1/crusader/critic_round2.md`): **ready for
  David** (base: identity yes, style mostly; CS: identity yes as "Crusader III with a howitzer", plausible designed
  mantlet, clear of roof and plate through -10..+35 deg). No fix-now. New: front-arc hood contact (above). Decision for
  David: one look for the 3-inch howitzer on both British tanks (Matilda CS pale fat tube vs Crusader CS dark tube);
  swell 0.30 m reads big in close-up. Backlog rows filed in design/BUGS.md.

## Backlog (proposed `design/BUGS.md` rows, after round 2)

- `art | S3 | Crusader gun touches the rear deck / exhaust curl with the turret beyond ~140 deg: 6-pdr below -4..-5, CS below -2..-3 deg; limit depression over the rear arc in data/game (design/models/crusader/README.md gun clearance, same pattern as matilda2 / B019)`
- `data | S4 | Crusader shape from the drawing: hull 5.98 x 2.75 x 1.47, ring 1.48 @ +0.30, turret 2.48 x 2.12 x 0.525 box -0.23, muzzle 1.67, barrel qf6_57 2.60 (data 2.9) (README "Drawing vs data"); height 2.12 m drawn vs 2.24 published`
- `tools | S4 | check_variants.gd reads the CS barrel from the gun / tank (2.9), not from the configuration's shape.muzzle (crusader cs_3in 2.1): data run fails although configuration and model agree`
- `art | S4 | Crusader road wheels have no bolt ring, idler no spokes, track guide teeth missing (top run reads as a smooth band close up)`
- `art | S4 | Crusader rear-deck corner plates (angled in the top view) and the rear-guard silencer cylinder (modelled as a box) not modelled`
- `art | S4 | Crusader and matilda2 rear decks look alike from behind at default zoom (outline tells them apart; no action unless a bot-read test complains)`

## Taste for David

- **Sand shields** off (Bovington tank, wheels visible) or on (most wartime desert photos); the critic would keep them
  off (they would hide the five-wheel identity from the game camera).
- **Rear auxiliary fuel drum**: off (as the matilda2), or later as an optional kit.
- **3-inch CS**: gun swap in the Mk III turret with a designed curved mantlet (built), or the real Crusader II CS
  turret as a `Turret_` variant (needs a data `model.turret` key).
- **Light "dusty" 6-pdr barrel** and the **fat dark CS tube** (twice the real diameter, wide swell): game-camera
  exceptions so the two guns read apart; the matilda2 shares the light barrels and the fat CS tube.
- **Allied white star** on a Crusader (1942-43 tank) and where; set in `specs/uk_scheme.json` `mark`.
- **Paint**: plain SCC 2 brown (shared British scheme) vs a desert scheme (Light Stone / Caunter) for this desert tank.

## Texture bake (2026-12-02, texture-rollout)

Baked, painted, weathered textures as pz4g / m4_75 ([ADR 0039](../../decisions/0039-baked-tank-textures.md), recipe
[TEXTURE_GUIDE](../../process/TEXTURE_GUIDE.md)), base and every variant part in one 2048² atlas
(`assets/textures/tanks/crusader/`, `assets/source/tanks/bake/crusader.json`). British SCC 2 block as matilda2 (tones, SCC 14 camo option off, thin tan edge wear), stars painted in; no `cast`. Mud band as matilda2. 168 px/m. On screen (145,122,94), hue 33. Tris 11348 -> 11228 (CS 11406 -> 11286). check_textures 0 failures (16.0 MB VRAM,
21.3 with the camo albedo; 7-9 draw calls), check_variants unchanged. Review: `review/texture_rollout_2026-12-02/` `23_crusader_closeup.png`, `63_crusader_camo.png`.

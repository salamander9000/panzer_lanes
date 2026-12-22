# pershing
- Date: 2026-12-03 (round 3, final)
- Made by: modeller for tier3-tanks
- What: Heavy Tank M26 Pershing (T26E3 / M26 as fielded in Europe 1945; tier 3 US heavy), reference-driven model
  (ADR 0017): `assets/models/tanks/pershing.glb` (90 mm Gun M3, data gun `m3_90`, configuration `gun_90`) and
  `assets/models/tanks/pershing_variants.glb` (ADR 0025: `Hull_pershing`, `Turret_pershing`, `Gun_m3_90`, all `base`:
  one gun, no kits)
- Source / licence: own work; references linked only, never committed
- Status: ready for David (critic round 1 intermediate and critic-expert round 2 final: ready, S4 polish only); round 3
  applied the final S4 items. Pack `/data/art/work/panzer_lanes/pershing/round3/pack.md`; baked 2026-12-03 (section Texture)

## Look at these first (model only)

1. `game_view_default.png` / `game_view_far.png`: Godot captures (shared tank shader through the `tank_palette` /
   `tank_track` import mapping, duel light, Xvfb), follow camera pitch 55 deg, fov 40, 103 m / 154.5 m, headings
   0 / 35 / 90 / 150 / 180 / 270 / 320 (turret ahead), native pixels.
2. `closeup_front34.png`, `closeup_rear34.png`, `closeup_side.png`, `closeup_top.png` (Blender approval light, weathering
   preview); `poses.png` (turret / gun extremes).
3. `compare_photos.png`: the model at the angles of six reference photos (Bovington x4, Saumur rear, a 1945 T26E3
   side); the side-by-side with the photos stays local (`/data/art/work/panzer_lanes/pershing/round1/compare_photos_sbs.jpg`).
4. `lineup.png`: m4_75 | m24 | pershing | tiger1 | pz4g at one scale (side, 3/4, game camera); `lineup_game.png`: m4_75 |
   m24 | pershing | m36 | tiger1 | pz4g in Godot at the game camera; `team_plate.png`.
5. `blueprint_ortho.png`: model orthos at the drawing scale (the overlay on the drawing stays out of git: licence unknown).

## Variant modelled and why

**T26E3 / M26 as fielded in the ETO in 1945**, as the Bovington vehicle (USA 30119087; its preservation stencil is
dated Nov 1944 / Jan 1945) and the Saumur tank: cast turret with the large cast M67 gun shield, 90 mm Gun M3 with the
**T33 double-baffle muzzle brake** (the M3A1's single-baffle brake and bore evacuator are post-war, M26A1), welded hull
with the cast upper front (46 deg glacis, the exhaust-blower bulge between the drivers, bow .30 ball mount right),
full-length fenders with the deep sandshields and three stowage boxes per side, six dual road wheels on torsion bars,
five dual return rollers, the 13-tooth **rear** sprocket and the dual compensating **front** idler (afvdatabase), T80E1
double-pin track, .50 M2HB on a roof pintle behind the cupola (Bovington, Saumur; not on the drawing).

- The data file says T26E3 / M26 1945 (`historical.variant`): this is the same standard.
- **Turret side stowage**: photos win for details (MODEL_GUIDE 1.1). Bovington has an empty horizontal spare-track
  tray on the **left** wall under the star; the drawing shows a tray on the right wall and a vertical rack on the left
  (later or other vehicles). Built: the Bovington left tray and, round 2, one thin stowage box on the right wall
  front half where the drawing has its tray (0.15 deep instead of the drawn ~0.3, so it does not widen the turret).
- No crew, no sandbags, no field-added track blocks (the "Fireball" photo shows some ETO tanks with spare track on
  the turret; not standard).

## References

All in `/data/art/cache/pershing/` (`sources.md`: URL, author, licence per file); proportions only, never traced or shipped.

- **Primary drawing**: the-blueprints.com 87775 "M26 Pershing" (1936 x 2311, 4-view; sent in by Dr Dan Saranga;
  author and licence unknown, check): `blueprints/tb_87775_m26-pershing-2-4.png`, views `blueprints/views/`.
- Cross-checks: 87774 "M26 Pershing (1946)" (same artwork family, with a 0-20 ft scale bar), 72176 (turret racks, gun
  length); eight more sheets listed in `blueprints/sources.txt`, not used.
- **Photos** (Wikimedia Commons): Bovington (Morio CC BY-SA 4.0; Simon Q CC BY 2.0; David Holt CC BY-SA 2.0; Nilfanion
  CC BY-SA 4.0; Makizox CC BY-SA 4.0), Saumur (Alf van Beem CC0; Shonagon CC0; Uwe Brodrecht CC BY-SA 2.0), Bastogne,
  Texas, Patton Museum, Fort Jackson, Fort Dix, Beijing; wartime (US Army / Signal Corps, public domain): Vettweiss
  1945, Cologne, Remagen, "Fireball", T26E3 side (AD1116719).
- **Published data**: afvdatabase.com "M26 Pershing" (after Hunnicutt, *Pershing*, and TM 9-735), as in the data file.

## Scale check

87775 is isotropic on the side and top views, the front and rear views are drawn ~5 % larger; every view is
resampled to 207 px/m (x2 = 414 px/m in `views/`; tool `/data/art/work/panzer_lanes/pershing/tools/views.py`).

| View | px/m | From |
|---|---|---|
| side | 207 | road wheels 1 .. 6 centres 794 px = 3.838 m (ground contact 151.5 in = 3.848) -> 206.2; fire height 78 in: 416 px -> 208; ground .. cupola top 572 px / 2.779 m -> 205.8 |
| top | 207 | over the sandshields 724 px = 3.513 m -> 206; length 1308 px (side 1303) |
| front | 218.5 | over the sandshields 767 px -> 218.3; track centres 615 px = tread 2.79 -> 220.4; track 128 px = 23 in -> 219 |
| rear | 217.8 | over the sandshields 765 px |

Checks that disagree: the **gun**. The drawing (and 87774 / 72176, the same artwork family) puts the muzzle-brake
front 2.57 m ahead of the front fender tip; the published "gun overhang forward 91.4 in" (2.32 m) and "length with
gun 8.65 m" agree with each other. **Round 2: the published length is chosen** (orchestrator, MODEL_GUIDE 1.1 "sheets
lie"): the tube is 0.24 m shorter than drawn, the brake keeps its drawn length (0.71 m) and, since round 3, its drawn
size (body 0.29 x 0.29, flanges +-0.198), muzzle tip y 5.47
(fender tip 3.145 + 2.32), total 8.61 m from the fender end / 8.66 m from the pintle. Round 1 followed the drawing (5.71).
Road wheels drawn 0.68 dia against 26 in (0.66; modelled 0.66).

Origin: y = midpoint of the hull length (front fender tip .. rear fender end, side x 607 .. 1910); z = ground (top of
the drawn ground line); x = centre line (gun axis in the top view = middle of the sandshields).

## Measured dimensions (MODEL_GUIDE section 3)

y forward of the origin, z above ground; reading accuracy about +-2 cm unless noted. Data column:
`data/tanks/allies/pershing.json` (estimates from published numbers).

| Item | Measured (m) | Data key | Data today |
|---|---|---|---|
| Hull length (front fender tip +3.145 .. rear fender end -3.145; the exhaust deflector / pintle reach -3.19, HULLBOX 6.334 = published 6.327 "with sandshields and pintle") | **6.29** | `shape.hull.length_m` | 6.3 |
| Width over the sandshields (x +-1.75; tracks +-1.70, hull upper +-1.20, lower +-1.0) | **3.50** | `shape.hull.width_m` | 3.51 |
| Hull roof at the ring (front view glacis top edge 1.60-1.63) | **1.62** | `shape.hull.height_m` = `ring_height_m` | 1.75 |
| Front: lean-back height / inset at the roof (built mesh incl. tracks, `MEASURED hull-end insets`: the fender tip at 0.97-1.05, the curved fender front and the 46 deg glacis behind it) | **1.05 / 0.43** | `front_inset_from_m` / `front_top_inset_m` | 0.85 / 0.93 |
| Rear: the same pair (rear plate vertical to the deck edge 1.42, deck sloping 8 deg; inset from the fender end -3.145) | **1.40 / 0.35** | `rear_inset_from_m` / `rear_top_inset_m` | - |
| Ring centre y (ring not drawn: middle of the turret base where it meets the roof, side view y ~1.30 .. -0.55; +-5 cm) | **+0.38** | `shape.turret.pivot_offset_m` | 0.25 |
| Ring lateral offset x | 0 | none | |
| Turret box: shield collar y 2.10 .. rounded rear y -1.18, width +-1.10 (shell; the left tray / right box reach +-1.19), roof crown 2.525 | **3.28 x 2.20 x 0.90** | `length_m` / `width_m` / `height_m` | 3.4 x 2.7 x 0.8 |
| Turret box centre from the pivot (shield included, B148) | **+0.08** | `box_offset_m` | -0.15 |
| Gun axis height (fire height 78 in; side view 1.993) | **2.00** | `shape.muzzle.height_m` | 2.0 |
| Trunnion y (side view circle of the shield drum) | 1.576 | spec `trunnion_y` | |
| Muzzle tip (published overhang; the drawing has 5.717) | y 5.47 | | |
| Ring -> muzzle | **5.09** (round 1: 5.33 from the drawing) | configuration `gun_90` `shape.muzzle.barrel_length_m` | 5.22 (tank shape; gun file has none) |
| Elevation | +20 / -10 (gun file) | gun file | clearance below |
| Road wheels | 6 dual per side, dia 0.66, centres y +1.994 / +1.195 / +0.44 / -0.32 / -1.075 / -1.844, z 0.40; tyres x 1.20-1.34 and 1.50-1.645 | spec | |
| Return rollers | 5 dual, y +1.48 / +0.76 / +0.01 / -0.75 / -1.53, z 1.04, dia 0.33 | spec | |
| Sprocket | rear, 13 teeth, y -2.645, z 0.71, tip r 0.355 (pitch dia 0.637 for 6 in) | spec | |
| Idler | front, dual, y 2.55, z 0.88, r 0.30 | spec | |
| Track | x 1.12-1.70 (0.58), pitch 0.1524, thickness 0.055 + grousers | spec | |

## Drawing vs data

- **Ring / roof 1.62 vs 1.75 and pivot 0.38 vs 0.25**: the data values were estimates ("overall 2.78 less the turret").
- **Barrel 5.09 vs 5.22**: both use the published overhang (muzzle y 5.47); the difference is the ring position
  (0.38 measured vs 0.25 estimated). The drawing's 5.71 is not used (round 2).
- **Insets**: the data's front 0.85 / 0.93 was an estimate of the glacis alone; the built mesh with the fenders and
  tracks gives 1.05 / 0.43. The rear had none; measured 1.40 / 0.35.
- **Turret box**: 3.28 x 2.20 x 0.90 (data 3.4 x 2.7 x 0.8): the turret is 1.75 m ring + bustle, its widest point
  +-1.10.

## Method as applied

1. `views.py` cut 87775 into four views at 207 px/m (x2); `grid.py` / `mruns.py` (metric crops and dark-run scans),
   `sil.py` (silhouettes), the turret-only overlay (`ONLY=Turret,Gun render_ortho.py`) for the turret plan, which is
   inside the hull silhouette from above.
2. `make_spec.py` (scratch) writes `specs/pershing.json` and `pershing_variants.json` from the measured values; the
   committed JSON is the source of truth.
3. `build_pershing.py` is a thin wrapper of `build_m24.py` (torsion-bar dual road wheels, dual rollers, toothed dual
   sprocket, compensating idler: all spec values, so the rear sprocket / front idler need no code) and the part
   types of `build_stuart.py`; it adds only the measurement printout (`HULLBOX`, `MEASURED hull-end insets`,
   `TURRETBOX`) and treats the shared gun file without `barrel_length_m` as absent (same precedence, B105).
4. Cast parts (rule 5): the turret is the convex hull of a smooth (Catmull-Rom) asymmetric plan offset along a cast
   wall profile (slight bulge at mid-height, ~0.2 m shoulder, crowned roof); the gun shield is a drum about the
   trunnion axis with rounded ends; rolled plates (glacis, hull sides, fenders) are `convex` / `prism_x` / `strip_x`.
5. Overlay every iteration (`round.sh`: build x2 + SHA, ortho renders, overlay).

## Overlay (round 3; `deviation.json`, `deviation_no_aa.json` in the pack)

| View | p50 | p90 | p95 | max (cm) | without the .50 and the brake (both deliberately off the drawing) p50 / p95 / max |
|---|---|---|---|---|---|
| side | 0.2 | 4.3 | 8.9 | 30.9 | 0.0 / 4.1 / 12.8 |
| top | 0.0 | 3.6 | 5.6 | 14.3 | 0.0 / 4.8 / 14.3 |
| front | 1.0 | 6.0 | 14.7 | 36.2 | 0.7 / 5.8 / 11.6 |
| rear | 1.0 | 6.5 | 15.0 | 36.2 | 0.7 / 6.3 / 11.8 |

Almost every edge over 10 cm is the .50 M2HB on its pintle (photos, not on 87775); the muzzle brake sits 0.24 m behind the drawn one (published length, round 2). The rest over 5 cm: the turret
side trays (drawing right tray / left rack vs the Bovington left tray), the turret's lower corners at the cheeks
(the drawn turret tucks in 3-6 cm more above the roof), the front fender headlight clusters, the drawn track end
connectors in the front / rear views, the top view's front fender braces. The drawing covers every part except the
.50, the tow cable, the fender-box hasps and hinges.

## Designed parts

Only three small supports (2026-12-21 / 22): the conical seat under the cupola ring, `tail_light_back` (front plate of the tail-light box guard) and `grab_rail_foot` (stubs of
the bustle hand rail). None of them can be read off the drawing. Every other part follows the drawing or the photos.

## Variants / kits

One gun (`gun_90` / `m3_90`), no kits, no turret or hull variants. `pershing_variants.glb` holds the base parts
(`Hull_pershing`, `Turret_pershing`, `Gun_m3_90` with `Muzzle_m3_90`) for the family. The planned fictional
engineer conversion (data `engineer`, planned) is not built.

## Clearance (depression by traverse; `clearance.py`, Gun mesh incl. the shield vs the hull, gap 0 .. -12 deg)

| Turret yaw (deg) | 0 | +-30 | +-60 | +-90 | +-120 | 150 / -150 | 180 |
|---|---|---|---|---|---|---|---|
| min gap (m) | 0.024 | 0.040 | 0.040 | 0.088 | 0.018 / 0.027 | 0.037 / 0.040 | 0.018 |
| first touch | none | none | none | none | none | none | none |

The smallest gaps are the shield drum's underside over the driver hatches (yaw 0) and the engine-deck grille frames
(yaw 120-180); the drum keeps its gap at every elevation (it turns about its own axis). The tube clears the rear deck
at -10 deg (muzzle 1.60 m above the 1.42 m rear plate). Real mount +20 / -10 (the gun file's limits).

## Godot check

`godot --headless --path . --import`, then
`godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- pershing --proposal res://assets/source/tanks/specs/pershing_variants.json`:

```
COMBO gun_90/m3_90 no kits                     hull pershing turret pershing tris  14520  muzzle 5.090 (data 5.090)  ok
CHECK pershing: 1 combinations, 0 failures, 0 configurations skipped (no model yet)
```

`check_weathering.gd -- pershing pershing_variants`: mean mask alpha Hull 0.77, Turret 0.94, Gun 0.95, tracks 0.35,
wheels 0.70 (factor 0.6, tyres at 50 % of the mask; m24: 0.71 / 0.93 / 0.94 / 0.34 / 0.55). Build CHECK lines against
today's data: gun axis ok, muzzle y ok (5.47); WARN ring y 0.38 vs 0.25, ring / roof 1.62 vs 1.75, turret height 0.90
vs 0.80 (the data proposal). Two
builds of each glb are byte-identical (sha256 in `build.log`). The `.glb.import` files map `tank_palette` /
`tank_track` to the shared materials as m24's; no extracted palette / track PNGs.

## Triangles

| Node | Round 1 | Round 2 |
|---|---|---|
| Hull | 3,046 | 2,950 (7 slats per grille) |
| Turret | 1,776 | 2,002 (rounded bustle, right stowage box; plan sampled 2 per segment) |
| Gun (90 mm M3 + T33 brake + M67 shield) | 856 | 816 (shield drum 9 samples); round 3: 968 (brake to size) |
| TrackL / TrackR | 1,272 each | 1,272 each |
| WheelsL / WheelsR | 3,276 each | 2,968 each (inner disc / roller faces between the discs and the inner sprocket ring dropped: hidden) |
| Turret, round 3 | | 2,122 (left star subdivided twice so it follows the casting) |
| **Total** | **14,774** | **14,248**; round 3 **14,520** (m4_75 14,332) |

First build 17.5k; trimmed by dropping bevels on the thin fender / sandshield plates and small fittings, lighter
wheel / roller / idler profiles (outer road-wheel discs keep 18 segments), flush deck grilles.

## Paint and readability

US scheme as m24 / stuart: olive drab, `edge_break` 0.15, `paint.weathering` defaults with running-gear factor 0.6
(round 2, as tiger1 / panther), stars at 40 % and tyres at 50 % of the mask (round 2: the rubber ring, r 0.245 .. 0.33,
stays near-black; hubs and discs olive). Turret casting without pale bevel stripes (round 2, rule 5). Vertex shading: dark ring band (x0.38), turret tops lighter than walls, hull deck x0.80 below
the turret roof (rule 13), running gear x0.84, gun x0.82 (dark tube over the hull at heading 150). Stars: left turret
side above the tray (Bovington), right turret side, engine-deck centre plate (Saumur; the one seen from above).
Tyres `rubber`; engine-deck grilles louvred plates (dark olive base, olive slats; round 2, no longer near-black holes); tail lights red lenses; exhaust outlet `exhaust_rust`.

**The 90 at the game camera**: tube r 0.078 -> 0.066 (real ~0.07 -> 0.06; no thickening needed), T33 brake as drawn
(round 3): squarish body 0.29 x 0.29 m with dark ports flush on its flat sides and two flared baffle flanges out to
x +-0.198 (0.40 across, the drawing's top view; bov_morio_fl.jpg): ~3 px wide at default zoom, a dark line with a knob at heading 150 (`game_view_default.png`),
longer and with a fatter end than the m24 / m4 75s (`lineup.png`).

## Team plate (proposal for `data/view/models.json`)

Roof: cupola (x 0.50, y 0.20, r 0.42), loader hatch (x -0.48, y 0.11, r 0.30), periscopes (0.68, 0.95) / (-0.74, 0.58),
.50 pintle (-0.10, -0.45, barrel to y 0.32 at 2.89 m), ventilator (0.23, -0.98), roof port (-0.61, -0.39), antenna
(-0.72, -0.78). Clear flat crown ahead of the hatches: x -0.33 .. +0.27, y 0.60 .. 1.00 at z 2.525 (the crown ends at
y 1.0; round 2's plate reached 1.04 and its front edge saw-toothed into the falling roof). Final proposal (round 3):

```json
"pershing": {"scene": "res://assets/models/tanks/pershing.glb", "offset_m": [0.0, 0.0, 0.0],
             "team_plate_position_m": [-0.03, 0.94, -0.42], "team_plate_size_m": [0.60, 0.40]}
```

Godot Turret frame (x, up from the ring, z = -(hull y - ring y)) = Blender x -0.03, hull y 0.80, plate centre z 2.56:
with the default plate thickness 0.03 its underside is 2 cm over the crown (`team_plate.png`).

## Known gaps

- Turret right wall: one thin box (round 2); Bovington's vertical bracket at the right rear not built; grab rails only
  at the rear.
- Proposed BUGS rows (critic-expert round 2 backlog):
  - `art | S4 | pershing: thin dark slivers on the ground at the track ends in the Godot close-up captures (track bottom faces at z -0.001 / -0.007, as m24 / m4_75); probably z-fight with the capture ground; check on real terrain`
  - `art | S4 | pershing / m24 (unbaked) darker, browner olive than the baked m4_75 / m36 beside them (lineup_game.png); settle with the bake`
  - `art | S4 | pershing drawings (the-blueprints 87775 / 87774 / 72176) licence unknown: proportions only, kept in /data/art/cache, never in git`
  - `art | S4 | pershing: Bovington's vertical bracket at the right turret rear and the turret grab rails not built (compare_photos.png)`
  - `art | S4 | pershing: road wheels plain dished discs, no bolt circle (B131 class); L / R wheel stations not staggered (3.848 / 3.950 m)`
- Road wheels are plain dished discs (no bolt circle), rollers and idler simplified; no hub studs (B131).
- Torsion bars are staggered side to side on the real tank (ground contact 3.848 left / 3.950 right); both sides
  are built as the drawn left side.
- No headlight brush guards' fine detail, no siren, no pioneer tools (the fender boxes carry them), no antenna mast.
- Gun length: published overhang chosen over the drawing (24 cm), see Scale check.
- Baked (section Texture); hull mean mask alpha 0.78, at the clean end of the
  healthy range because the hull is taller (1.62 m) than the Pz IV the mud band was tuned on (P6, taste).

## Texture (bake 2026-12-03, TEXTURE_GUIDE / ADR 0039)

- Own atlas `assets/textures/tanks/pershing/` (albedo, albedo_camo, normal, ORM; materials `pershing_body.tres` /
  `pershing_body_camo.tres`, mapped in both `.glb.import` files as m4_75's). Config `assets/source/tanks/bake/pershing.json`:
  m4_75's US scheme (plain olive drab default, black-over-OD `patches` camo option, thin olive edge wear); cast grain on
  the turret and on the cast upper hull front (Hull nodes, z > 1.29 and within 1.1 m of the hull front: above the
  glacis weld seam). The M67 shield is in the Gun node with the tube: no grain (as the Tiger's mantlet). 16-segment
  tube (22.5 deg between facets): default `edge_angle_deg`, no dashed chips along the tube.
- `texture_bake.py -- --tank pershing --rebuild-input`: 1796 islands, **135 px/m** (one tank per atlas), Cycles 127 s;
  the first composite failed reading `palette.png` while another builder rewrote it (same content), rerun with
  `--reuse-bake` (composite 142 s, 151 s total). 3 markings (two turret stars, deck star).
- Checks: `check_textures -- pershing` 0 failures, 7 draw calls, 16.0 MB VRAM (21.3 with camo); `check_variants`
  1 / 0 failures (with and without the proposal), 14,328 tris (14,520 before: decal geometry dropped), muzzle 5.09;
  `check_weathering` Hull 0.78, Turret 0.94, Gun 0.95, tracks 0.35, wheels 0.70.
- Lit tone (`measure_screen.py`, game camera, `--clean`, real GPU): pershing (108,103,76) hue 51 sat 0.30; m36
  (105,100,72) hue 51 sat 0.31; m4_75 (104,99,72) hue 51 sat 0.31. Same olive-drab family; the darker browner
  unbaked tone is gone.
- `baked_close.png` (3/4 front close-up), `baked_game.png` (m36 | pershing | m4_75 at the game camera, team plates on).
  Scratch shots (far, rear 3/4, heading 150, camo lineup, clean frames): `/data/art/work/panzer_lanes/pershing/bake/`.
- Close-up limits: the T33 brake's front face reads grainy / speckled (as the M36's); the right turret star sits
  partly behind the stowage box seen from the front (model, round 2 placement).

## Rebuild

```bash
blender -b --factory-startup -P assets/source/tanks/build_pershing.py -- --spec assets/source/tanks/specs/pershing.json \
    --out assets/models/tanks/pershing.glb
blender -b --factory-startup -P assets/source/tanks/build_pershing.py -- --spec assets/source/tanks/specs/pershing.json \
    --variants assets/source/tanks/specs/pershing_variants.json --out assets/models/tanks/pershing_variants.glb
godot --headless --path . --import
godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- pershing \
    --proposal res://assets/source/tanks/specs/pershing_variants.json
godot --headless --path . --script res://assets/source/tanks/check_weathering.gd -- pershing pershing_variants
```

Scratch tools (round script, overlay, clearance, captures): `/data/art/work/panzer_lanes/pershing/tools/`
(`round.sh <outdir> [<glb dir>]` regenerates the spec from `make_spec.py` first: after hand edits to the JSON, run
the builder directly).

## Critique log

- **Round 1** (modeller, 2026-12-03): first build from the measured spec; iterations against the overlays and photos:
  gun shield rebuilt as a drum about the trunnion (the side view circle), asymmetric turret plan from a turret-only
  overlay, cast turret from a smooth plan and wall profile instead of five flat levels, bump stops above the wheels,
  wheels raised to the ground line, headlights / lifting rings / bow MG housing / blower bulge / tail lights moved to
  the drawing, deck grilles flush (shield clearance), tri budget 17.5k -> 14.8k. Pack:
  `/data/art/work/panzer_lanes/pershing/round1/pack.md`.

- **Critic round 1** (`/data/art/work/panzer_lanes/pershing/critic_round1.md`, critic, intermediate): ready for David,
  no fault above S4. S4 polish: grilles near-black holes from above, flat turret rear with pale edge stripes, bare
  right turret wall; taste: gun length, mud band, the .50, plain olive tyres.
- **Round 2** (modeller, 2026-12-03): engine-deck grilles as louvred plates (olive_drab_dark base, olive slats);
  turret bustle rounded in plan and at its lower rear edge (Bovington bov_tm_2066.jpg), no pale bevel stripes on the
  casting (`edge_wear` off on the shell); one thin stowage box with lid and straps on the right wall front half,
  right star moved behind it along the tapering wall; gun shortened 0.24 m to the published overhang / length with gun
  (orchestrator's call; data_proposal `gun_90` barrel 5.09); tyres with an 8.5 cm black rubber ring, olive hubs,
  running-gear factor 0.6, tyres at 50 % of the mask; hidden faces trimmed (inner disc / roller faces, inner sprocket
  ring), 7 slats per grille: 14,774 -> 14,248 tris. Pack `/data/art/work/panzer_lanes/pershing/round2/pack.md`.

- **Critic-expert round 2** (`/data/art/work/panzer_lanes/pershing/critic_round2.md`, final bar): ready for David, no
  fault above S4. S4 polish: muzzle brake undersized against the drawing / photos (0.255 x 0.24 vs ~0.40 across the
  flanges and 0.29 high), left turret star distorted over the shoulder with a pinhole; backlog: team plate front edge
  in the roof, track-end slivers in the Godot close-ups, olive tone vs the baked tanks, drawing licence, right-rear
  bracket; the pack's `round2/pershing.glb` was a stale copy.
- **Round 3** (modeller, 2026-12-03, last): T33 brake to the drawing (squarish 0.29 m body, dark ports flush on the flat
  sides, two flared flanges to x +-0.198; length and muzzle y 5.47 unchanged); left star 6 cm lower and smaller (centre z 2.20,
  0.30 m), its lower arms on the tray lip as on Bovington (overlapping the 12 cm lip step stretched the arms, so it
  stops at the lip), projected with two subdivisions (five equal arms, no pinhole, clear of the shoulder and the
  lifting eye); team plate moved onto the flat crown and lifted (Turret [-0.03, 0.94, -0.42],
  0.60 x 0.40, underside 2 cm over the roof); stale glb copies removed from the earlier packs (the round-3 pack holds
  only the second-build copies, same SHA as the worktree). 14,520 tris. Pack `/data/art/work/panzer_lanes/pershing/round3/pack.md`.

## Taste for David

- The .50 on its pintle (photos; not on the drawing) kept short and thin as on the m24.
- Mud band height on the 1.62 m hull (default `mud_high` tuned on the Pz IV).
- Olive tone: the unbaked Pershing sits close to the ground value at far zoom beside the brighter baked m36 (with the bake).

## Attached-details fix (2026-12-21)

Rule: MODEL_GUIDE 2 rule 19 / ADR 0072. Seats only, no change to the armour, gun or running gear; re-baked. Coordinates
are spec metres (x right, y forward, z up).

- `tail_light`: position unchanged; the box guard now carries it. Guard side plates run down to the fender (they ended 4-17 cm
  above it) and a new 15 mm front plate `tail_light_back` holds the lamp.
- Also: `deck_centre_plate` closed down to the sloping deck (stood up to 6 cm off; same top and outline); `rear_fender_x` split
  into one bar per flat of the bent fender; rear `turret_lifting_eye`s seated on the shoulder; two `grab_rail_foot` stubs under
  the hand rail; `aa_ammo_box` 12 mm in, touching the receiver.
- +112 triangles (14,328 -> 14,440, baked glb). Spec only: `build_m24.py` / `build_stuart.py` were not edited.

`check_attached` pershing: FAIL 66 -> 40, FREE 8 -> 0 (rest = fleet backlog, not touched). `check_textures`, `check_weathering`: 0 failures. `check_variants`: the failure on `m1a1_76` and `m4_105` (in `data/`, no mesh yet) is the same with the old glb.
Before / after close-ups (scratch): `/data/art/work/panzer_lanes/attached_details/fleet/pershing/`. Waits for a fresh critic.

### Round 2 (2026-12-22, after the fleet critic)

- `antenna_base`: (-0.72, -0.78) in the air -> (-0.61, -0.39) on the round `roof_port`, which 87775 draws as its flange (side, top and rear view). The flange is tilted onto the falling roof.
- `ventilator`: tilted 28 deg, sunk 2 cm and moved 6 cm forward: the casting is rounder there than the drawn flat roof.
- Scan finds, also seated: `loader_hatch` ring carried down to the crowned roof (edges up to 4 cm off); `cupola` conical seat under the ring's outer edge (designed).
- Turret stars: the marking planes were vertical and up to 13 cm off the casting, so the bake left half of each builder star as a plate 8 mm off the wall and painted the rest incompletely (broken left star). The planes now follow the casting; both stars are whole and only paint. `check_attached` still fails them on normals (21-22 deg: a curved casting, no flat facet that size).
- Scan: every cyl / lathe base rim and every loose mesh island of the glb against the rest of the mesh (`check_attached` does not measure cyl / lathe). No other hover. Left (critic, backlog): the front right `turret_lifting_eye` is buried in the casting.
- `check_attached` totals unchanged (FAIL 40, FREE 0).

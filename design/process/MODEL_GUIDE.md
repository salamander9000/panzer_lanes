# Model guide

How to build a tank, wave vehicle or structure model for panzer_lanes so it passes in one or two rounds: the
pipeline with exact commands, the faults critics found again and again, the measurements the data needs, budgets,
what to reuse. Distilled from the 13 tank families, 8 wave units and 4 structures built by 2026-12-02. Why and who
decided: [ADR 0010](../decisions/0010-stylised-low-poly-own-builder.md), [0017](../decisions/0017-reference-driven-tank-models.md),
[0024](../decisions/0024-upgrades-change-the-model.md), [0025](../decisions/0025-model-variants-parts-glb.md),
[0030](../decisions/0030-sloped-hull-hit-volume.md), [0037](../decisions/0037-casemate-model-gun-mount-as-turret.md),
[0038](../decisions/0038-conversion-models-as-family-variants.md), [0039](../decisions/0039-baked-tank-textures.md).
Builder keys and part types: [tanks/README](../../assets/source/tanks/README.md). What is built:
[art_style "As built"](../specs/art_style.md#as-built). Textures: [TEXTURE_GUIDE](TEXTURE_GUIDE.md). Critic rounds:
[CRITIC_GUIDE](CRITIC_GUIDE.md). Briefs: [MODEL_BRIEF_TEMPLATE](MODEL_BRIEF_TEMPLATE.md). Where files go:
[ASSETS](ASSETS.md).

Commands run from the worktree root. Every command below was run once for this guide (2026-12-02, output to scratch)
unless marked **(not run)**.

## 1. Pipeline

### 1.1 References and licences

- One 4-view scale drawing (side, top, front, rear) + museum / wartime photos into `/data/art/cache/<id>/`, each with
  URL, author, licence (`unknown, check` when unknown). Used so far: the-blueprints.com, drawingdatabase, findblueprints,
  tank-afv, Bradford 4-views; photos from Wikimedia Commons (Bovington, Saumur, Munster, Kubinka).
- **Scale check** against at least three published dimensions (length, width over tracks, track width, height, wheel
  pitch). Sheets lie: the Crusader sheet's own bar said 342.5 px/m, three dimensions agreed on 331.4; the M4 sheet
  needed a scale per axis (137 / 129 / 133 px/m); front / rear views are often 1-4 % off the side view. Resample
  every view to one px/m.
- **Variant check**: the sheet must show the variant in the brief (the Pz IV G sheet drew the L/43, not the L/48).
  If no sheet shows it, take the nearest sheet plus photos for the differing parts and write which parts come from
  where. Photos of a surviving vehicle win for details, the sheet for proportions; write down which.
- **Never in git**: drawings, photos, other people's models, and any render **with the drawing in it** (the pz2
  `blueprint_overlay.png` had to be redone model-only, pz2 R2). Overlays on the drawing go to the review folder or
  scratch. Proportion references ship nothing, so they get no `CREDITS.md` row; shipped CC0 / CC BY files do (e.g. the
  bake's ambientCG grime). Most drawing licences are unknown: file them as "kept out of git" BUGS rows.

### 1.2 Blueprint views (scratch tool today)

Cut the sheet into `side/top/front/rear.png` at **one px/m** with the origin on the ground under the hull centre
(midpoint of the overall length), plus `views.json` (`px_per_m`, per view `origin_px`, `right`, `up` in Blender axes,
crop, rotation, note). **Scratch tools**: copy the whole `/data/art/work/panzer_lanes/models_t2/churchill/tools/` folder
to `/data/art/work/panzer_lanes/<id>/tools/` and edit: `views.py` `SRC` / `OUT` / `P` and the crop dict `V` (its
docstring is the scale evidence); `render_ortho.py` and `overlay.py` `V` (the views dir); `clearance.py` `WT` (hard-coded
to a deleted worktree) plus the glb names and gun ids (Churchill's); `round.sh` `T`, `WT`, builder and spec names (it
runs one round: build, ortho renders, overlay). Blender reference planes: units have a committed one,
`assets/source/units/reference_planes.py` **(not run)**.

### 1.3 Measure, then spec

Fill the measured-dimension table (section 3) in `design/models/<id>/README.md` **before** writing coordinates. Then
write `assets/source/tanks/specs/<id>.json` (+ `<id>_variants.json`): explicit metres, Blender X right / Y forward /
Z up, top view first, then side, then front / rear. Several tanks generate the spec from a scratch `make_spec.py` in
the tools folder; the committed JSON is the source of truth and must stay editable by hand. Put a `_doc` on every game-camera exception and every designed part.

### 1.4 Build (headless, ~2 s per glb)

```bash
blender -b --factory-startup -P assets/source/tanks/build_luchs.py -- --spec assets/source/tanks/specs/luchs.json \
    --out /data/art/work/panzer_lanes/<topic>/luchs.glb [--strict] [--blend <scratch.blend>]
blender -b --factory-startup -P assets/source/tanks/build_luchs.py -- --spec assets/source/tanks/specs/luchs.json \
    --variants assets/source/tanks/specs/luchs_variants.json --out /data/art/work/panzer_lanes/<topic>/luchs_variants.glb
sha256sum <glb of build 1> <glb of build 2>      # must be byte-identical (B047)
```

Bare `blender -b --factory-startup` and `/data/hotf/tools/blender.sh -b` both work for headless runs; the live MCP
Blender is shared with hotf, don't use it for builds. Read the log: `CHECK <key> blueprint/model .. data .. diff .. ok|WARN` (2 cm; `--strict` fails), `TRIS <id> total=..
{per node}`, `GUN <id> barrel_length_m .. (source)`, and the measurement lines some builders print (`TURRETBOX`,
`HULLBOX`, `HITBOX` in `build_luchs.py`; `MEASURED hull-end insets` in `build_churchill.py`). Every build rewrites
`assets/textures/tanks/palette.png` / `track.png` with the same bytes (git shows no change). Iterate into scratch; the
final build writes `assets/models/tanks/<id>.glb` / `<id>_variants.glb`. Other builders: [tanks/README](../../assets/source/tanks/README.md).

### 1.5 Overlay check (every round)

Ortho Workbench renders at the sheet's px/m; distance from each silhouette-edge pixel to the nearest drawn line, p50 /
p90 / p95 / max in cm per view. With the copied tools (1.2; shown for churchill):

```bash
T=/data/art/work/panzer_lanes/models_t2/churchill/tools
blender -b --factory-startup -P $T/render_ortho.py -- $PWD/assets/models/tanks/churchill.glb <outdir>
python3 $T/overlay.py <outdir>     # -> overlay_<view>.png, blueprint_overlay.png, deviation.json
```

Passing tanks: **p50 0.6-2.3 cm, p95 5-10 cm** per view (churchill side 0.8 / 5.6, top 1.6 / 5.2). Name every part
off by more than ~5 cm and say whether the drawing or the model is wrong (antenna, parts the drawing lacks). Units:
`assets/source/units/overlay.py` **(not run)**.

### 1.6 Variants, conversions, casemates

- `<id>.glb` = the base combination, never changed by a variant build. `<id>_variants.glb` holds `Gun_<gun id>` (+
  `Muzzle_<gun id>`), `Turret_<variant>`, `Hull_<variant>`, `Kit_<model part>` with extras `slot` / `variant` /
  `attach` / `for` / `turret` / `base` (ADR 0025). The data names them: configuration `model.turret` / `model.hull`,
  kit `model_parts`.
- **Conversion** (Jagdpanzer IV, Brummbär, M10; ADR 0038): `Hull_<config>` + `Turret_<config>` + `Gun_<gun>_<turret
  variant>` in the **parent's** variants glb (spec keys `hulls`, `turrets`, `mount_guns`), its own tank file, and a
  `models.json` entry whose `scene` is the parent's glb. Extras `no_kit_parts` for kit parts it has no mesh for.
- **One gun and no kits**: no `_variants.glb` (or a variants spec with `guns` only); `check_variants` passes on the
  base. A configuration that only changes an ability needs a visible kit only if the brief names one.
- **Casemate** (StuG, ADR 0037): superstructure in `Hull`; `Turret` = gun mount, origin on the real traverse pivot
  (StuG 0.11 m right); each `Gun_` carries its mantlet. Data `turret.casemate` + `gun_arc_deg`, no `shape.turret`;
  `shape.muzzle.barrel_length_m` from the **hull centre**.

### 1.7 Weathering mask (opt-in; the bake reads it too)

`"paint": {"weathering": {}}` in the spec (palette.json defaults), overrides per tank (section 2, rule 12). Check:

```bash
godot --headless --path . --import
godot --headless --path . --script res://assets/source/tanks/check_weathering.gd -- luchs luchs_variants
```

Healthy mean alpha (1 = clean): Hull 0.66-0.77, Turret ~0.89, Gun ~0.95, tracks 0.33-0.36, wheels 0.30-0.37.

### 1.8 Texture bake (short; the recipe is [TEXTURE_GUIDE](TEXTURE_GUIDE.md))

Builder first (it writes unbaked glbs), then `texture_bake.py -- --tank <id>` (GPU, 5-8 min, one 2048 atlas per
family), `tools/tank_texture_imports.sh <id>`, `godot --headless --path . --import`, the `<id>_body*.tres` mapping in
both `.glb.import` files, `check_textures.gd -- <id>`. New tanks get the bake (A25 approved for rollout, David 2026-12-02; camo / tone questions
still open, defaults kept). **Bake and imports script not run here** (GPU busy). A builder change to a baked tank needs a re-bake. Markings come from `paint.markings`; the bake deletes the builder's decal faces.

### 1.9 Godot wiring

- `godot --headless --path . --import` after new glbs (~12 s).
- `data/view/models.json` `models.<id>`: `scene`, `offset_m` [0, 0, 0], `team_plate_position_m` / `team_plate_size_m`
  (rule 11), optional `configurations.<config>` plate overrides and `"camo": true` (baked camo albedo). Only listed
  tanks draw a model. `data/` is not the modeller's: hand the entry over as a proposal.
- Tank data: `shape` (section 3) and the configuration `model` keys; the view assembles loadouts in
  `game/view/variant_assembly.gd` for `TankView` (`game/view/tank_view.gd`).

### 1.10 Checks

```bash
godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- luchs           # against data/
godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- pz2 \
    --proposal res://assets/source/tanks/specs/pz2_variants.json                                 # data_proposal in memory
godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- luchs --data /abs/tank.json  # provisional file
godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- stug3           # casemate mode (automatic)
godot --headless --path . --script res://assets/source/tanks/check_textures.gd -- pz4g            # baked tanks only
tools/perf_tanks.sh --ids=pz4g,m4_75                                                               # (not run) real GPU, ~25 s
blender -b --factory-startup -P assets/source/tanks/check_attached.py -- pz4g [--focus] [--render DIR]  # details on the armour (rule 19); --all = fleet, ~3 min
```

`check_attached` (section 2, rule 19; [details](../../assets/source/tanks/README.md#check_attached-details-sit-on-the-armour-markings-on-one-plate))
samples the whole contact face of every `obox` / `box` part and every marking footprint against the exported glb: FAIL on
air > 6 mm behind a part over >= 2 cm2 or a >= 2 cm run of its outline, an overhang >= 25 % of the contact face, a free
part, or a marking that does not lie on one flat plate (normals > 5 deg apart, depth spread > 3 mm, a part in front);
WARN from 3 mm. Declare intentional stand-offs with the spec key `"standoff": "<reason and support>"`. New and changed
models pass it on their touched parts before the critic round; the fleet backlog is in [BUGS](../BUGS.md).

`check_bake_uv` catches a baked glb whose UVs belong to another unwrap (valid 0..1, wrong faces; the other checks pass):
`blender -b --factory-startup -P assets/source/tanks/check_bake_uv.py -- <id> --bake <work>/<id>/bake_2048` (`--self-test`
needs no cache). Run it **right after the bake**: it needs the scratch `pos.npy` / `cov.npy` of that `--work` folder, which
are not in git. The unwrap differs between machines, so **bake and export on the same machine**.

**Mandatory before every bake, per id:** `check_loose_parts` on the freshly built glb (`--glb PATH` when it isn't in
`assets/models/tanks/`), exit 0:
`blender -b --factory-startup -P assets/source/tanks/check_loose_parts.py -- <id>` (`--self-test`, `--allow FILE` with a
reason per entry). The 6 mm tolerance only screens: anything held by a 0.3-6 mm gap (`NEAR`) fails too
(surface marks without thickness are only counted, `MARK`; `--screen` is for old art). It finds pieces of any shape that hang in the air, and per belt every cleat, connector and horn that
is off it. **The shared track code seats cleats on the ideal curve, not on the belt's chords, so they stand off at the
bends: a new model uses a seated variant in its own module** (e.g. `build_track` in `build_gx_t5_allied_medium.py`); the
shared builders stay unchanged. Not faults: wheels, hubs and rollers standing free inside the track box (no
modelled axles; an arm, pad or bracket that touches nothing does fail), a part sealed inside a solid (`BURIED`), free-ended rods such as antennas and barrels (`END`); `RIM` (a ring lifted on one side) is a
warning to look at. Details in the script's docstring.

`check_variants` assembles every configuration x gun x kit like the view and checks node contract, ring (2 cm), ring
-> muzzle against the sim's barrel (section 3) and triangles; exit 1 on a failure; a configuration whose model parts
don't exist yet is `SKIP`. `check_textures` prints draw calls per loadout (7-9) and VRAM (pz4g 16.0 / 21.3 MB with camo).

### 1.11 Renders and in-game shots

```bash
blender -b --factory-startup -P assets/source/tanks/render_views.py -- --glb <glb> --out <dir> \
    --views game,front34,rear34,side,wire,poses --data data/tanks/<side>/<id>.json [--weathering preview] [--samples 48]
blender -b --factory-startup -P assets/source/tanks/render_variants.py -- --id luchs --out <dir> \
    --combos "2cm=kwk38_l55_20;5cm=kwk39_l60" --views game,front34,ortho,poses
tools/godot.sh --path . --resolution 1280x720 res://assets/source/tanks/look_shots.tscn -- \
    --tanks=luchs:0,pz2:0 --view=game --out=/abs/out.png --frames=10       # Xvfb, software: framing only
PL_DISPLAY=desktop tools/godot.sh --path . --resolution 1920x1080 --windowed res://assets/source/tanks/look_shots.tscn -- \
    --tanks=luchs:0 --view=close|game|far --out=/abs/out.png [--clean]      # (not run) real GPU: the look
python3 assets/source/tanks/measure_screen.py <frame.png>     # lit on-screen colour of a --clean game frame
```

The game views print the camera (`GAMECAM`: distance, rectangle) and the hull length in px. The distance is fitted like
the game's follow camera from `data/view/camera.json` and `data/rules/ranges.json` (default preset `short`: default
zoom rectangle from the 50 m sight, 153.6 x 104 m, **147.7 m** at 16:9; `--zoom 0..1` for close / far; B328, it was a
fixed 103 m before, ~40 % too big). At 2560x1440 that is **~60-83 px at default zoom, ~40-55 px far** for a 5-7 m
tank (pz4g 70 / 47 px). Judge at that native size: crop, never shrink. `render_views` game view ~35 s on the CPU,
`render_variants` game view ~10 s.

### 1.12 Critic rounds

Hand over the critic pack of [CRITIC_GUIDE](CRITIC_GUIDE.md#2-sheets-a-critic-needs): game views default and far at
3-4 headings incl. 150 (gun toward the camera), 3/4 front and rear, side, top, poses at the traverse / elevation
extremes, overlays, photo comparison, a lineup with an approved tank at the same scale, variants side by side. Before
handing it over: hide parked variant parts (`render_variants` parks them at z -100, visible in ground-less ortho views:
the Brummbär "nose tow pin") and check the sheet labels (m24 R1 footer said "M5A1 Stuart"). Log every round in the
README critique log. What "ready for David" means: [CRITIC_GUIDE §5](CRITIC_GUIDE.md#5-verdict-and-report).

### 1.13 Docs

- `design/models/<id>/README.md` in this order (pz2, luchs, churchill are good templates): Look at these first; Variant
  / mark modelled and why; References (URL, author, licence, cache path); Scale check; Measured dimensions; Drawing vs
  data; Method as applied; Designed parts; Variants / kits; Clearance (depression by traverse); Godot check; Triangles;
  Paint and readability; Team plate; Known gaps; Rebuild (exact commands); Critique log; Taste for David.
- `design/models/<id>/*.png`: model-only renders (git LFS). David's copies: `/data/panzer_lanes/review/<topic>_<date>/`,
  numbered, a row in its README ([ASSETS](ASSETS.md#where-things-go)). Leftovers as proposed `design/BUGS.md` rows.

## 2. Get it right in round 1

Faults critics found again and again, most costly first, with the rule and the numbers that passed.

1. **Identity from the drawing, shape before paint.** The parametric Pz IV H was rejected outright: skirts hid wheels,
   sprocket and rollers, no stepped front, invented turret (pz4h, ADR 0017). Wheel count and size, bogies, sprocket, the
   stepped or sloped front, turret position and outline, gun length and brake must show in the silhouette. Skirts and
   sand shields go in a kit or stay off (crusader: no sand shields, the five wheels must show).
2. **Measure the data in round 1.** Twelve families shipped with estimated `shape`; every tier failed `check_variants`
   on ring / barrel and needed a separate data-fit task; the ADR 0030 insets were copied, not measured. Fill section 3
   completely, put it in the variants spec's `data_proposal` (or a `--data` file) and pass `check_variants` with it
   before the critic sees the model.
3. **The gun reads at the game camera**: >= 2 px wide at default zoom and a value step against the hull it lies over at
   heading 150 (gun toward the camera). Failed in R1 on pz2, matilda2, churchill, jagdpanzer_iv; open on m4_75 / stuart
   (B049, B132). **Formula**: px/m = hull px / hull m from the game-view printout (~16 px/m at default zoom, 2560x1440:
   95 px for a 6 m hull at the old fixed 103 m render camera; the fitted game distance of the default `short` preset gives
   ~13 px/m, ~80 px, since B328; recompute if the camera preset changes, ADR 0043), so 2 px needs a tube diameter >= 2 / 16 =
   0.125 m, radius >= ~0.06 m. The 2 px rule is a **guideline**: David (2026-12-08, B331) looked at the real default zoom
   and accepted the current radii below as they are (barrels read fine in play), so no gun is thickened for the smaller
   px/m; keep the radii that passed as the reference for new guns. Check the muzzle half of long guns at heading 150 (the taper loses it first). Thickening
   over the real tube is a `_doc`ed exception; radii that passed (m): pz2 20 mm 0.056 + flash hider 0.07 (real
   0.0225); Churchill 95 mm 0.109 / collar 0.137; Luchs 5 cm 0.058 + brake 0.092 (real 0.045); Jagdpanzer IV L/48 +12 %.
   For the 88 L/56: start from the real taper, thicken only below the minimum, double-baffle brake as on pz4g so it
   reads apart from the 75s. Value, default recipe (the test is the heading-150 value step, not the colour): dark tube
   over a light hull (dunkelgelb: gun x0.72-0.85 or `steel_dark`; Churchill dark 75, A23 Q5); pale tubes only over a
   darker hull (`uk_scc2_light` on Matilda / Crusader).
4. **Variants read apart at default and far zoom**, from above, at heading 150. Guns differ in at least two of
   length, thickness, value and an end feature (brake, swell, flash hider): Crusader 6-pdr = long pale line, CS = short
   dark stub with a swell r 0.15. Known limits: kit plates one value step darker (x0.78) still don't read (pz4g cheek
   plates B055); a short casemate gun hides behind its mantlet (stug3 `short_75`, B138, seen at 140). Say so in
   round 1 and leave it to David.
5. **Cast is a different build from welded.** The M4 took rounds 2-4 to stop looking slab-sided: cast hulls and turrets
   are `loft_y` / `loft_rings` sections with 18-34 cm rounded shoulders, a slight side bulge, crowned roofs, convex
   blisters for hoods; cast mantlets rounded-rectangle sections (m24 R2: corner r 0.08 -> 0.15, face inset 0.09), no
   pale edge line on them. Rolled plates are `convex` / `obox` with small bevels (0.010-0.022). Don't round what photos
   show flat (Matilda turret flanks: R1 asked round, R2 said flat, went to David).
6. **No invented parts on real vehicles.** Every part needs a drawing or photo: Pz III R2 engine-deck grille on no
   drawing or photo (F2), pistol port on the wrong wall (m24 R2), Notek floating 14-17 cm (stug3 R2). A part drawn but
   absent from every museum photo is a call, not an invention: leave it off, list it under "Known gaps", raise a
   question for David (Pz II bin, A21 Q3; Matilda rear fuel tank, A22 Q7). Doubtful parts stay off.
7. **Designed parts: small, plausible, labelled** (ADR 0017 amendment). Only what the brief names; the real gun from its
   own references on the real host; the nation's way of building that year (Luchs 5 cm turret after the VK 16.02 /
   Puma; Crusader CS mantlet as one rounded casting flush inside the opening outline, R1's version read as a loose box);
   clear of hull and roof at -10 deg .. max elevation; `_doc` in the spec and a "Designed parts" list in the README.
8. **Clipping checked by script, not by eye.** Gun vs hull per traverse and elevation (every tier dips into its own deck
   at -10 deg over the rear: B019, B130), track vs guards (Churchill R2: track 5.2 cm through the rear guards), kits vs
   fittings (pz4g realism R2 `overlap.py`), skirts vs antenna. Use `clearance.py` from the scratch tools (1.2: edit
   `WT` and the gun ids) and put the depression-by-traverse table in the README (no per-arc limit in the sim yet: B135).
9. **Ring, pivot and heights from the drawing**, CHECKed at 2 cm: ring y / z, gun axis, trunnion, turret roof heights
   (Pz II R1 turret 6-10 cm low; Pz III L/60 muzzle maybe 5-10 cm short, B140). A lateral ring / gun offset (pz4g 6.65 cm
   left, StuG 0.11 m right, Jagdpanzer IV 0.19 m) is modelled but not simulated: note it in the README.
10. **Small parts follow the realism recipe.** Parts under ~5 cm `edge_wear: false` (thin rims read as tape: m4 realism
    R1); no bevel on round castings whose facet edges draw pale dashes (Jagdpanzer Saukopf R3); no pyramid bolts or hub
    studs (B131); fender tools as 3-6 px blocks; running gear in fixed colours, never camo (B037); `exhaust_rust` only
    on outlets (m24 R1: an all-rust muffler read pinkish-grey). Zimmerit: not modelled (art_style "As built"); list it
    in Known gaps.
11. **Team plate fits the roof.** The default 0.8 x 0.7 at [0, 0.64, -0.3] fits only a Pz IV roof. Find a flat clear
    area (>= 0.4 x 0.3, no hatch rim under it), plate 1.5-2 cm above the roof, in the Turret frame (x right, y up from
    the ring, z = -(hull y - ring y)). Turret variants get a `configurations` block (luchs `gun_50`); casemates hang it
    on the gun mount, clear of the roof over the whole gun arc (Brummbär swings +-0.23 m). Proposal in the README.
12. **Mud band per hull height.** Defaults, not a bar (taste: David decides, A21 Q5); the fault is camo washing out.
    Defaults (`mud_high` [0.45, 0.8, 1.3]) were tuned on the 1.74 m Pz IV; lower hulls drown (Pz II hull mean alpha 0.66
    vs pz4g 0.77). British tanks end the band at 1.05 m (`"weathering": {"mud_high": [0.45, 0.8, 1.05]}`: matilda2,
    crusader, churchill); US tanks use running-gear factor 0.65 so dark tyres keep contrast (stuart, m24). Hull mean
    alpha 0.66-0.77 worked.
13. **Turret separates from the hull from above.** The fault is turret and hull merging at far zoom (pz4g R3-R4, B036).
    These values are the recipe that worked on pz4g; a different tone that separates is fine, the tone itself is taste:
    dark ring band (x0.34-0.40 up to 0.16-0.18 m), hull deck x0.76-0.82 against the turret roof, turret camo smaller
    and softer (`ger_late_turret`), gun and mantlet darker.
14. **Markings read and stay whole**: on faces near the marking plane (the bake skips faces > ~21 deg off), fully on the
    plate (Matilda skirt stars hung off the edge), not under the muffler (pz2 rear cross), not clipped by a cheek plate
    (pz3 turret number), one visible from above (Crusader deck star; the StuG has none, B141).
15. **Build hygiene** (fixed in the per-tank modules; keep using their helpers): normals before bevelling or box bevels
    silently vanish (B053); sorted bevel edges, canonical convex hulls, sorted verts / faces for byte-identical builds
    (B047); slope sign: positive = leans in toward the tank centre, and `obox` rotations on a sloped plate must follow it
    (B054: links stood 72 deg off a 54 deg glacis). Look at a side section of every sloped plate.
16. **Critic reversals go to David, not into another round.** M4 edge wear went 5 rounds (too strong, invisible,
    pinstripes, tape). Stop at the brief's round count; list taste.
17. **Detail density.** Before round 1 put the model beside pz4g / stug3 at one scale. Jagdpanzer IV R1 and Stuart R1
    failed on detail density below the bar; add visors, ports, tool boxes, lifting eyes, tow cable, spare links up front.
18. **Ground, scale, budget.** Sits on the ground; lineup with pz4g / m4_75 for scale; within the section 4 budget.
    Ground contrast at far zoom (B049, B132): the marks carry it. Rules criterion (no humans, palette only, references
    with author and licence): 1.1, [ASSETS](ASSETS.md).
19. **Attached details: nothing hovers** ([ADR 0072](../decisions/0072-attached-details-rule.md)). David saw Pz IV G
    turret escape doors standing up to 10 cm off the armour where the side plate turns in to the rear plate, and a
    Panther turret number like a plate in front of the armour (2026-12-21).
    - **Markings** (numbers, crosses, stars) are paint: in the game asset they are in the baked texture, never a
      hovering plate, and each lies fully on one flat plate (not across a fold, bevel, kit edge or the plate's end).
      Pre-bake preview decals hug the surface (<= 1.5 mm).
    - **Doors, hatches, ports, visors, hinges, handles** sit on or in the armour along their whole outline, not just at
      their centre or one end. If the plate folds or ends under a part, move or resize the part to fit, or fix the
      shell when the drawing says the plate is longer. No air visible behind any edge.
    - **Stowage and external gear** have visible supports (brackets, straps, rails). Intentional stand-offs (Schuerzen,
      rails, handles, cables, guards) are fine but declared on the spec part: `"standoff": "<why and what holds it>"`.
    - **Check**: `check_attached.py` (1.10) passes before the critic sees the model; the critic pack has grazing-angle
      close-ups of both turret sides, the turret rear and both hull sides ([CRITIC_GUIDE 2](CRITIC_GUIDE.md#2-sheets-a-critic-needs)).
      A visible hover on a main surface is a fix-now fault.

## 3. Measurements for the data

Template for the model README (from pz4g; metres, y forward of the hull centre, h above ground; give the reading
accuracy and mark `est.` what is not drawn):

| Item | Value | Data key | Notes |
|---|---|---|---|
| Hull length overall (fender / mud-flap tip to tail, no gun) | | `shape.hull.length_m` | origin = its midpoint |
| Width: widest hit-relevant body = max(track outer faces, panniers / guards / upper hull) as drawn, no skirts | | `shape.hull.width_m` | name the choice (Churchill 2.80 over panniers, not 3.40 over intakes); skirts: kit `shape_override` |
| Hull roof at the ring | | `shape.hull.height_m` = `shape.turret.ring_height_m` | casemate: casemate roof |
| Front: height where the end starts leaning back; inset at the roof | | `front_inset_from_m`, `front_top_inset_m` | ADR 0030, side profile incl. tracks |
| Rear: the same pair (0 / 0 = vertical) | | `rear_inset_from_m`, `rear_top_inset_m` | |
| Ring centre y (= pivot) | | `shape.turret.pivot_offset_m` | ring not drawn: midpoint of the turret base |
| Ring lateral offset x | | none (README) | |
| Turret box: length incl. bustle / bin, width, height above the ring (no cupola) | | `shape.turret.length_m` / `width_m` / `height_m` | |
| Turret box centre from the pivot | | `shape.turret.box_offset_m` | include a mantlet that should be hit (B148) |
| Gun axis height | | `shape.muzzle.height_m` | |
| Trunnion y (turret-local); muzzle tip y | | spec `trunnion_y` | tip = ring y + barrel |
| Ring -> muzzle per gun (casemate: hull centre -> muzzle) | | configuration `shape.muzzle.barrel_length_m` | |
| Elevation limits; depression by traverse arc | | gun file elevation (per mount: B145) | clearance table |
| Per turret / hull variant: the turret / hull rows again | | configuration `shape` overrides | |
| Road wheels Ø and centres; sprocket, idler, rollers; track width, top-run h | | spec only | |

- The spec's `blueprint` block (`ring_y`, `ring_z`, `gun_axis_z`, `hull_length`, `hull_roof_z`, ...) drives the
  geometry; the data file is only compared (`CHECK` lines). The variants spec's `data_proposal` (`tank` replaces
  top-level keys incl. `shape` and `configurations`; `guns`; `kits`) is what `check_variants --proposal` applies in
  memory: hand the same block to the data owner. Read hull / turret boxes off the built mesh (`TURRETBOX` / `HULLBOX`,
  `MEASURED hull-end insets`) rather than by hand.
- **Barrel precedence** (B105, `TankDef.compose`, [data/README](../../data/README.md)): configuration
  `shape.muzzle.barrel_length_m` > gun file `barrel_length_m` > tank `shape.muzzle`. Gun files are shared (`kwk40_l48`
  is 4.12 on the Pz IV, 3.99 on the StuG, 5.0 on the Jagdpanzer IV): put a tank's length in its **configuration**,
  never change the shared gun file for one tank. The builders (`gun_barrel_length`, `barrel_for`) and `check_variants`
  use the same order.
- A conversion with its own ring (M10 h 1.80 vs M4 1.92) gives its turret variant its own `ring` and its gun its own
  `axis_z` plus `data_proposal.guns.<id>.barrel_length_m`.

## 4. Budgets

| Class | Triangles (built) | Materials / draw calls | Textures |
|---|---|---|---|
| Tank, base | 10-14.3k (pz2 9,972; luchs 11,276; churchill 12,114; pz4g 12,786; m4_75 14,332); aim ~12k where the running gear needs it | baked: `<id>_body` + `tank_track`; 7-9 mesh surfaces per assembled tank | one 2048² atlas per family (albedo, normal, ORM, + camo albedo): 16 MB VRAM, 21 MB with camo; 1024 looks the same at the game camera |
| Tank with kits | up to ~17k (m4 T23 + M4A2 + side kit 16,880; pz4g L/48 all kits 15.5k) | same | same atlas |
| Wave unit | 5.9-7.9k live + 0.8-2.6k wreck | shared `tank_palette` / `tank_track` | shared 512² palette (not baked yet) |
| Structure | 1.3-5.6k live (sandbag wall 5.6k) + 0.4-1.4k wreck | shared palette + `palette_additions.json` atlas | 512² palette |

Scene check (ADR 0039): 10 tanks + 4 units at 2560x1440 on the GTX 1080 Ti: GPU 4.65 ms, 414 draw calls default /
322 far (`tools/perf_tanks.sh`). Cut what the game camera can't see (hull floor, inner hub faces `inner_cap: null`,
hidden bevels) before adding detail.

## 5. Reuse

**New tank**: import the helpers of `build_pz4g` / `build_pz2` (as `build_luchs.py` does) and write only the running
gear and special parts in `build_<id>.py`; never copy the determinism / part-type code. Thin-wrapper example:
`build_pz3.py`.

### Helpers (all in `assets/source/tanks/`)

| Need | File: function |
|---|---|
| Primitives, palette, camo, edge-wear twins, weather mask, finalize, export | `build_tank.py`: `Node`, `Palette`, `weather_mask`, `finalize` |
| Part types (`prism_x`, `strip_x`, `loft_y`, `loft_rings`, `convex`, `obox`, `cyl`, `lathe`), track loop, gun, data checks | `build_pz4g.py`: `build_part`, `track_loop`, `build_track`, `build_gun`, `vertex_shade`, `check` |
| Determinism (canonical hulls, sorted bevels and verts / faces) | `build_pz4g.py`: `deterministic`; copies in `pz3_common.py`, `uk_common.py`, `build_m4_75.py`, `build_stuart.py` |
| Variants glb, conversions (`hulls`, `turrets`, `mount_guns`) | `build_pz4g.py`: `build_variants`, `build_conversions` |
| Bogie pairs (Pz IV); swing arms + leaf springs (Pz II) | `build_pz4g.py`: `build_wheels`; `build_pz2.py`: `build_wheels_pz2` |
| Interleaved two-row wheels, spoked sprocket / idler, no return rollers; hit-box lines | `build_luchs.py`: `build_wheels_luchs`, `_spoked_ring`, `turret_box` |
| Torsion bars, arms, dampers; a shared chassis spec via `include` | `pz3_common.py`: `build_wheels_torsion`, `load_spec` (`specs/pz3_chassis.json`) |
| Casemate data checks | `build_stug3.py`: `casemate_data_checks` |
| VVSS bogies, cast lofts, `edge_paint` / `worn_bands`, mesh stars, swappable gun (`gun_ref`) | `build_m4_75.py`: `build_wheels_vvss`, `star_mesh`, `build_gun` |
| VVSS singles (M3 / M5), star decals, `data_fallback`, track end connectors | `build_stuart.py`: `build_wheels_stuart`, `star`, `track_connectors`, `markings` |
| Torsion-bar dual road wheels, dual return rollers, rear sprocket | `build_m24.py`: `build_wheels_m24` |
| British scheme (`uk:` paints, star `mark`), `loop_circles` track, measured vs data | `uk_common.py` + `specs/uk_scheme.json`; `build_matilda2.py`: `build_wheels`, `checks` |
| Many small bogies, track over panniers, ADR 0030 insets from the mesh | `build_churchill.py`: `build_wheels`, `hull_insets` |
| Christie running gear as pure spec data | `build_crusader.py` (24 lines) |
| Open turret with a dark interior | part key `inner_paint` (M10 in `specs/m4_75_variants.json`) |

### Starting points for the tier 3-4 tanks (`data/rosters/*.json`)

Tier 3 first round **built** 2026-12-03 ([lessons](#9-lessons-from-tier-3-2026-12-03)); the rows say how.

| Tank | Start from | New work |
|---|---|---|
| Tiger I (**built**, [tiger1](../models/tiger1/README.md)) | `build_luchs.py` two-row running gear; `build_tiger1.py` adds the A / B station rows (rubber-tyred, three overlapping rows) | horseshoe turret, 88 brake, wide track |
| Panther (**built**, [panther](../models/panther/README.md); the designed `howitzer_105` is not) | `build_panther.py` over `build_luchs.py` | one-piece sloped glacis, Panther turret and mantlet, Schürzen kit |
| Jagdpanther (**built**, [jagdpanther](../models/jagdpanther/README.md)), Bergepanther (planned) | conversion in `panther_variants.glb` like the Jagdpanzer IV (`build_conversions`) | casemate `Hull_` + gun-mount `Turret_`; Bergepanther open superstructure (`inner_paint`) |
| Pershing (**built**, [pershing](../models/pershing/README.md); engineer planned) | `build_pershing.py` over `build_m24.py` | 6 wheels + 5 rollers, cast turret, 90 mm with brake |
| M36 Jackson (**built** as a conversion in `m4_75_variants.glb`, [m36](../models/m36/README.md)) | the M10 `Hull_` in `m4_75_variants.glb` (ADR 0038), `models.json` scene `m4_75.glb` | open 90 mm turret: own `ring`, `inner_paint`, own `axis_z` / barrel; new gun keys `gun`, `barrel_length_m`, `data_check` |
| M18 Hellcat | `build_m24.py` running gear | open turret (`inner_paint` as the M10), welded hull |
| Comet (**built**, [comet](../models/comet/README.md)), Avenger, Centurion | `build_comet.py` / `build_crusader.py` / `uk_common.py` (Comet: Christie + return rollers in `loop_circles`) | welded turrets with cast fronts; 77 mm / 17-pdr |
| Tiger II, Jagdtiger, E-series, T29 ... | the Tiger I / Panther builders | paper designs = designed parts (rule 7) |

## 6. Timings observed

- **Rounds**: pz4h rejected after 1; pz4g 4 rounds + polish + 2 realism rounds; m4_75 5 + 2 realism. From tier 0 on
  (method and recipe known) 2-3 modeller rounds with 1-2 critic rounds each tank; seven of the twelve later tanks
  (pz3, stug3, m24, churchill, luchs, jagdpanzer_iv, brummbaer) were "ready for David" at critic round 1 with backlog.
- **Machine time is small**: build ~2 s, `check_variants` seconds, Godot import ~12 s, Blender game view ~35 s (CPU),
  overlay ~1 min, texture bake 5-8 min (GPU), `perf_tanks` ~25 s.
- **Where the time went, beyond the rules of section 2**: references and scale (1.1); coordinates written by hand per
  tank; per-tank scratch tools (`views.py`, `overlay.py`, `clearance.py`, sheet scripts) rewritten for every tank (P1).

## 7. Wave units and structures

- **One builder per category**, all specs in one run: `assets/source/units/build_units.py` + `specs/<id>.json`;
  `assets/source/structures/build_structures.py` + `specs/structures.json` (both take `--out <dir>`, **not run here**).
  They import the tank helpers read-only and never run a tank build. Commands and contracts:
  [units README](../../assets/source/units/README.md), [structures README](../../assets/source/structures/README.md).
- **Contract**: a root with siblings `Body`, `TeamMarker` and a hidden `Wreck` (its own collapsed mesh, not a tint);
  armoured cars `Body > Turret > Gun > Muzzle`, half-tracks `Body > Gun > Muzzle`, trucks no gun; extras `footprint_m`,
  `front_axis`, `origin`, `units`, `unit_id` / `structure_id`. The `.glb.import` must use `import_units.gd` /
  `import_structures.gd` (hides `Wreck`, drops the wrapper node).
- **Checks**: `godot --headless --path . --script res://assets/source/units/check_units.gd` (8 assets, 0 failures) and
  `godot --headless --path . --script res://assets/source/structures/check_structures.gd` (4, 0 failures); determinism by
  SHA in `assets/source/units/round<N>_manifest.json`.
- **Lessons**: references are often preview-quality: call them art-scale and register one landmark honestly (T48). The
  game-camera rules are the same and were the R1 faults: AT barrels lost against the bonnet (fixed by a value step, no
  extra length); truck team marks 5x5 px -> 16x13 px after enlarging the patch to 0.74 x 0.70 m; team markers dominate
  low structures (B063). Sibling vehicles may share one wreck (B096).

- **World props (map-assets, 2026-12-03)**: contract in [world kit README](../../assets/source/world/README.md). Build to a
  nominal footprint box with nothing outside it (no overhangs, chimneys or stairs out of the box): the view stretches
  stretch props per axis to the obstacle box, so design for ±40 % (aspect variants instead of round details). Tile
  props (walls, hedges, rails) are seamless segments with a `segment_m` extra and matching end normals. The look must
  match the blocking class: the critic's faults were an open-legged tower and an empty workshop apron inside fully
  blocking boxes, a 3 m "high" rock no taller than a hull, and a ruin mostly under 2.5 m that blocks as 5.5 m. Obstacle
  heights are sim data (houses 5-6 m), so roofs are flatter (27-37°) than real Normandy roofs. Coplanar wall ends inside
  gables bake black. One atlas per kit part keeps every instance on one material (MultiMesh). TeamMarker materials must
  be neutral white so the runtime tint gives the true team colour (units / structures got `assets/textures/team_marker.tres`).

## 8. Proposals (code that would save the most time next)

Not decided; for the architect.

| # | Change | Estimate | Removes |
|---|---|---|---|
| P1 | **Commit the scratch tools** as `assets/source/tanks/tools/`: `views.py` (cut + `views.json` from a small crop / origin JSON), `render_ortho.py` + `overlay.py` (args: glb, views dir), `clearance.py` (args: id, guns, yaw / elevation steps; depression-by-traverse table, min gap), `lineup.py`. Ten differing copies exist today | 0.5 session | rewriting the same tools per tank; overlay numbers nobody can reproduce |
| P2 | **`measure_glb.py`** (Blender, any builder's glbs): prints the data `shape` per configuration (hull L / W / H, the four ADR 0030 insets, turret box + `box_offset_m`, pivot, ring height, muzzle height, ring -> muzzle per gun) as a ready `data_proposal.tank` | 0.5 session | hand-measured boxes, unmeasured insets (B146), the data-fit follow-up (B108 / B129 / B134) |
| P3 | **Depression clip check**: P1's `clearance.py` with exit 1 above a threshold, called from P4; plus a data key for depression by traverse arc (data / sim task) | 0.5 session art (+ a sim task) | clipping found by critics in every tier (B135 / B145) |
| P4 | **One-command round** `assets/source/tanks/round.sh <id> <outdir>`: build base + variants twice (SHA compare), overlay, `--import`, `check_variants` (+ `--proposal`), `check_weathering`, game / far / 3/4 renders, one summary file. Seed: Churchill's scratch `round.sh` | 0.5 session | ~10 manual commands per round, forgotten checks |
| P5 | **Shared tank module** (`tank_common.py`): part types, determinism, data checks, variants / conversions and gun builder (copied in five modules today); per-tank modules keep running gear and special parts. ADR 0017 waited for David's look approval (A4 done). All 13 tanks must rebuild byte-identical or be re-baked | 2-3 sessions + ADR amendment | five diverging copies; fixes like B047 / B053 made five times |
| P6 | **Mud band relative to the hull roof** (`mud_high` as fractions of `hull_roof_z`, opt-in key) | 1-2 h | per-tank mud overrides (rule 12) |
| P7 | **`tools/new_tank.sh <id> <nation> [--from <builder>]`** scaffold (below) | 1-2 h | blank-page setup, missing README sections, forgotten `data_proposal` |

**`new_tank.sh` is a small script** (~80 lines of bash with heredocs, no geometry, never edits `data/`). It creates:

- `assets/source/tanks/build_<id>.py`: a thin module that imports the `--from` builder (default by nation: German
  `build_luchs.py`, US `build_m24.py`, British `build_crusader.py`) and calls its `main`; docstring with the commands.
- `assets/source/tanks/specs/<id>.json`: `id`, `data`, `palette`, a `blueprint` block with every section 3 key `null`,
  the nation's `paint` scheme with `weathering: {}`, empty part lists with `_doc` placeholders; `specs/<id>_variants.json`:
  one `guns` entry per configuration gun in the tank file, empty `kits`, a `data_proposal.tank.shape` skeleton.
- `design/models/<id>/README.md` with the section list of 1.13 and the table of section 3.
- `/data/art/cache/<id>/sources.md` (URL / author / licence table) and `/data/art/work/panzer_lanes/<id>/views.json`
  (template for P1's `views.py`).
- It prints the `models.json` entry and the build / check commands; `bake/<id>.json` stays optional
  ([TEXTURE_GUIDE](TEXTURE_GUIDE.md)).

Order if only some are done: P1 + P4 (every round), P2 (the data), P7, P3, then P5 (largest, needs re-bakes).

## 9. Lessons from tier 3 (2026-12-03)

- Published dimensions win over the sheet when two published figures agree; check against the sibling model (Jagdpanther +1.01 m over the Panther).
- A new tank's `.glb.import` must map `tank_palette` / `tank_track` like `luchs.glb.import` (an early `--import` extracts `*_palette.png`; Godot then ignores vertex colours).
- An unbaked variants glb inside a baked family shows stray marks: keep the committed baked glb until the family re-bake, build into scratch.
- Every round 1 critic asked for near-black tyre rings, 18-22 segment visible wheels and running-gear weathering ~0.6: do it in round 1.
- Bake: tube facet angle vs `edge_angle_deg` (12 segments need 31; 14-16 are fine); a cast mantlet in the Gun node gets no cast grain.
- `check_textures` can't take a conversion id with a shared scene (check the parent id); `check_variants` for a conversion needs the `models.json` entry (else a scratch copy): add it early.
- Builders rewrite `palette.png` on every build; a concurrent bake read failed once (retry with `--reuse-bake`).
- Rounds: all six "ready" at critic round 1, 2-3 modeller rounds each (first tanks 4-5): the guide worked.

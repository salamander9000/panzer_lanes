# opus56_panther: Panther Ausf. G, September / October 1944

- Status: chosen by David out of three Panthers (2026-12-21) to replace the one in the game. Round 2 geometry (fixes, trim, game
  frame) done, waits for a critic. Not in the game yet: no bake, no skirts kit, no wreck, no data change.
- Model: `assets/models/tanks/opus56_panther.glb`. Everything that makes it: `assets/source/tanks/opus56_panther/`. The same build
  writes `assets/source/tanks/specs/opus56_panther.json` for the shared tools (generated, never edit it by hand).
- Built from the raw drawing and photos only. What the builder saw of other Panther work: [Independence](#independence).

## Look at these first

| File | What |
|---|---|
| `closeup_front34.png`, `closeup_rear34.png`, `closeup_side.png`, `closeup_side_right.png`, `closeup_top.png` | the model, approval light |
| `game_view_default.png`, `game_view_far.png` | game camera at native pixels, 7 headings, beside the Tiger I and Pz IV G (unbaked builds) |
| `lineup.png` | one scale, left to right: Tiger I, this model, Pz IV G (unbaked builds) |
| `poses.png` | traverse / elevation extremes |
| `blueprint_ortho.png` | the four drawing views, model only |

Overlays on the drawing and the photo comparison hold third-party material, so they stay out of git:
`/data/art/work/panzer_lanes/opus56_panther/r2_pack/` (round 2, numbered, with before / after pairs).

## Variant modelled and why

The sheet itself shows a late-1944 vehicle, and its features belong together: **chin mantlet** (from September 1944), the
**raised crew-heater tower** on the left engine fan, **flame-damper exhausts** (from October 1944). Zimmerit was dropped in
September 1944, so its absence is right for this tank. Steel wheels, the infrared gear and the 1945 changes are not modelled.
No side skirts (brief): the guard ledge and the empty skirt hooks show.

## References

All in `/data/art/cache/panther/` (sources, authors and licences in its `sources.md`). Proportion references only: nothing traced
into the mesh, imported or shipped.

| Reference | Licence | Used for |
|---|---|---|
| the-blueprints.com 63808, 4-view, 888 x 1083 px (author unknown, check) | unknown, check | every main dimension |
| the-blueprints.com 14615 (Dr Dan Saranga; unknown, check) | unknown, check | cross-check of the layout by eye |
| Bovington: Morio (CC BY-SA 4.0), Paul Hermans (CC BY-SA 4.0), Simon Q (CC BY 2.0) | as named | mantlet cheeks, bins, wheels, idler, sprocket, link stowage, side plate ears |
| Saumur 332: Alan Wilson (CC BY-SA 2.0) | as named | right-side gear (cable, jack block, loop bracket), MG blister, rain sheet |

The cache also holds cut views derived by an earlier Panther task (`blueprints/views/`). They were **not** opened:
`views.py` cuts the raw sheet again with its own scale.

## Scale check (raw sheet, 94.3 px/m)

| Dimension | px | m | Published | Diff |
|---|---|---|---|---|
| 7 wheel pitches (ground contact) | 369.75 | 3.92 | 3.92 | 0.00 |
| Road wheel diameter | 81.5 | 0.864 | 0.860 | +0.004 |
| Width over the fenders | 309.5 | 3.28 | 3.27 | +0.01 |
| Track width | 62.5 | 0.663 | 0.66 | +0.003 |
| Tread | 245 | 2.60 | 2.61 | -0.01 |
| Height to the cupola hoods | 279 | 2.96 | 2.99 | -0.03 |
| Muzzle to stowage bins | 823.5 | 8.73 | 8.66 | +0.07 (0.8 %) |
| Hull, front track to bins | 641.75 | 6.81 | 6.87 | -0.06 (0.9 %) |

One scale fits all four views. One sheet pixel is 1.06 cm, so no reading is better than about +-1 cm.

## Measured dimensions

Metres, y forward of the hull centre **as drawn**, h above ground. Source of truth: `spec.json` `measured`. In the glb every y is
0.13 lower: [Frame origin](#frame-origin).

| Item | Value | Notes |
|---|---|---|
| Hull length (front towing eye to bins) | 6.77 | y 3.385 to -3.384; without the exhausts (rear end -3.81) |
| Width (fenders) | 3.28 | |
| Hull roof = ring height | 1.88 | |
| Front: leans back from h, inset at the roof | 1.055 / 1.19 | glacis 55 deg from vertical |
| Rear: leans from h, inset at the roof | 1.65 / 0.23 | the bins are the rearmost body |
| Ring centre y | -0.22, **est. +-0.05** | not drawn; see below |
| Turret box: length, width, height over the ring | 2.33 / 2.43 / 0.82 | shell without mantlet; centre -0.02 from the ring |
| Gun axis h; trunnion y; muzzle y | 2.308 / 0.925 / 5.339 | ring to muzzle **5.56** |
| Road wheels | r 0.432, h 0.525, y 2.219 ... -1.701 | pitch 0.56; axles 2, 4, 6, 8 outside |
| Sprocket; idler (y, h) | 2.953, 0.875; -2.322, 0.764 | |
| Side plate | 28.4 deg from vertical | published 29-30; read from front and rear view |

**Ring position.** Midpoint of the turret base. Cross-check: turned from there, the front corners pass y 1.36, just clear of the
crew hatches (rear edge y 1.38).

## Frame origin

The game's data has the ring at y -0.35 from its hull centre, this drawing's hull centre puts it at -0.22. `spec.json`
`origin_shift_y` = -0.13 moves the finished tank as one piece, after paint and shading. It is an origin choice, not a shape
difference:

| y, metres | This model, drawing frame | This model, exported | Panther in the game (`panther.glb`, same sheet) | Difference |
|---|---|---|---|---|
| Nose edge | 3.355 | 3.225 | 3.250 | -0.025 |
| Turret ring | -0.220 | -0.350 | -0.350 | 0.000 |
| Rear plate, top edge | -3.157 | -3.287 | -3.314 | +0.027 |

Built with and without the shift, all vertices of all nodes differ by exactly (0, -0.13, 0); vertex colours and UVs are the same.
`render_ortho.py`, `closeups.py` and `clearance.py` read the shift from the glb, so old and new builds share the same cameras.
Not covered by the shift: this hull roof and ring stand 1.88 m high, the data says 1.93; gun axis 2.308 against 2.335; ring to
muzzle 5.56 against 5.60.

## Method

Plates sit on their true planes (side, glacis, rear, turret sides) and fittings on frames in those planes, so they follow the
slopes. Generic code only: `build_tank.py` (primitives, palette, camo, finalize) and `build_pz4g.py` (lofts, determinism, decals,
export). New here:

- **One rigid plate per track link** (87 a side, the published count), a cleat with cut-back ends, guide horns where they show;
  the top run follows the drawn sag and rests on the wheels.
- **Camo projection per part** (`proj`): fittings and castings carry on the pattern of the plate they sit on, instead of breaking
  up where a curved face changes its main axis.
- **Value per plate** (`plate_shade`): roof, deck and glacis darker than turret and gun.
- Palette and track images go to a temp folder: the shared textures are not rewritten.

## Checks (round 2 build)

| Check | Result |
|---|---|
| Silhouette to nearest drawn line, p50 / p95 / max (cm) | side 0.0 / 2.0 / 6.5; top 0.0 / 1.0 / 3.0; front 0.0 / 2.0 / 6.5; rear 0.0 / 2.5 / 7.0 (round 1: the same, top p95 1.5) |
| Overlap of the filled outlines (IoU) | side 0.93, top 0.96, front 0.97, rear 0.97 |
| Node contract (Godot 4.7 runtime load) | ok: parents, origins (ring y -0.35), materials, vertex colours; turret + = left, gun + = up |
| Two builds, glb and generated spec | byte-identical |
| Clearance, 72 yaws at 5 deg | turret 0.6 cm or more over the hull; gun at 0 deg 6.3 cm or more |
| Attached details | no part and no marking hovers: [below](#attached-details) |

How to read the overlay numbers: the drawn lines are themselves 1-2 cm thick and a pixel on a line counts as 0, so p50 0.0 means
"on the line", not "exact". The measure also uses the nearest line of any part, so it can miss an edge that lands on a wrong
line; the overlays were looked at for that. The side IoU is low because the raised travel lock on the sheet closes off the empty
space under the gun.

### Gun depression over the rear

First contact of gun and hull surfaces, every 1 deg of yaw, elevation 0, -2, -4, -6, -8 (the antenna rod is left out). At 0 deg
nothing touches at any yaw. Same result in round 1 (critic) and on this build:

| Turret yaw | First contact at | Part hit |
|---|---|---|
| +-174 to 175 | -2 deg | flame dampers |
| +-172 to 173, +-176 to 177 | -4 deg | flame dampers |
| +-171 | -6 deg | flame dampers |
| +148 to +162 | -6 deg | heater tower |
| +145 to +147, +163 to +170 | -8 deg | heater tower |

All other yaws are clear down to -8 deg. If depression is ever simulated, this tank needs about 0 deg over the dampers and -4 deg
over the tower.

### Wreck pose

`wreck_pose.py` puts gun and turret where the game's wreck does (`data/view/models.json` `wreck`: shift 0.12 / 0.08 m, tilt 3 / 8 /
4 deg, gun droop 6 deg), every 1 deg of relative turret yaw:

- **Gun**: only grazes the left or right flame damper, at +164 and +175 to +176, by 0.4 cm at most. The 3 deg of turret pitch take back half
  of the 6 deg droop. It never touches the tower or the deck.
- **Turret**: its low side sinks into the hull roof at every yaw, 7 to 11 cm. That is the tilt itself on a turret that stands 2 cm over
  the roof. (The same pose sinks the Panther now in the game by up to 20 cm.)

### Attached details

Two tools on the build with hidden faces kept (`build.py --full`), because the shipped glb has no faces where parts touch:

| Tool | Parts | Result |
|---|---|---|
| `check_attached.py` (shared, not merged into this branch yet) | 133 boxes, 5 markings, 2 decal sets | OK 99, WARN 4, STANDOFF 30, FAIL 0, NOT FOUND 0; markings and decals OK (1.2 mm off the plate) |
| `seat_check.py` (this folder): rays from the outline of round, cast and bent parts | 80 | OK 78, STANDOFF 2, FAIL 0 |

- **WARN**: jack block straps (2; they wrap the block, so their ends stand past it) and the track guard ledge (2; the front 5 cm2 run
  out over the glacis edge, under the mudguard).
- **On the shipped glb** `check_attached.py` gives OK 89, WARN 5, STANDOFF 30, FAIL 0, NOT FOUND 9 (exit 2). The 9 are parts that lost
  their hidden faces: 4 intake wells, 2 bin lids, 2 jack brackets, 1 hatch hinge; all 9 are found and OK in the full build. The fifth
  WARN is the jack's foot bracket, OK in the full build.
- **`seat_check.py` covers** (no box shape): hatches, cover plates, caps, cupola with hoods and lid, fan rings, heater tower, vents,
  bins, exhaust boxes, periscope ring, bow MG blister, collar, sight and MG apertures, handles and lifting eyes, tools, cable.
- **Declared stand-offs**: spare links and their rail, skirt hooks, tool heads, tow cable and eye, folded travel lock, jack head and
  lever, cupola lid arm, rain sheet, headlight cable. The reason stands with each part in the generated spec.
- **Not tested**: wheels, tracks, and the plain painted patches (glass, grille slats, fan ribs), which lie on their parts.

## Triangles

13,672 (round 1: 15,742). The 276 of the preview decals go when the texture is baked.

| Node | Round 1 | Round 2 |
|---|---|---|
| Hull | 4,846 | 4,540 |
| Turret | 1,436 | 1,316 |
| Gun | 956 | 902 |
| TrackL / TrackR | 1,274 each | 1,172 / 1,170 |
| WheelsL / WheelsR | 2,978 each | 2,288 / 2,284 |

| Cut (whole tank) | Saved |
|---|---|
| Faces nobody sees (`cull_hidden`): hull 288, wheels 344, tracks 70, turret 68, gun 12 | 782 |
| Wheels: separate hub cone, two rings less in the dish | 928 |
| Three of four hidden inner discs a side (the last one shows past the idler and stays) | 192 |
| Track: smooth faces of the flat ground run in steps of four links | 144 |
| Guide horns behind the sprocket's outer ring | 80 |
| Spare link horns as wedges | 64 |
| Cupola ring, gun rings, bow MG opening, ring collar, guide roller | 150 |
| Spent on the fixes: sprocket 104, mudguard ribs 30 | -134 |
| Spent on closing round 1 gaps: hull-side ends of the track cleats 88, undersides of guard ledge and skirt hooks 28, backs of spare links and rail 20 | -136 |

`cull_hidden` sends rays from each face in 500 directions, down to 12 deg below the horizon, and treats surfaces seen from
behind as open, as the game draws them. The turret and the gun hide nothing, so a turned or tilted turret opens no hole. Checked
against the build with all faces kept: 96 unlit back-face-culled views (8 deg below the horizon to 85 above, turret at 0, and turned
and tilted) differ by at most 87 pixels of 5 mm, 22 cm2 spread over the whole tank.

**Why not 12k**: what is left shows. The next cuts would be the hub bolts (256), track cleats, fewer sides on the wheels or fewer
deck fittings, all visible in close views.

## Differences from the drawing (on purpose)

- **Travel lock folded down** (raised on the sheet): the turret has to turn.
- **Heater tower duct** cut back up to 10 cm at its front corner, and the engine hatch and grille frames 1-2 cm lower: the turret
  and the mantlet's chin sweep over them.
- **Gun collar** 1 to 3 cm thicker behind its front ring than drawn; it runs into the mantlet like the sheet's.
- **Left tools** simplified to shovel, axe and crowbar. **Right side** after the Saumur photo.
- **Spare links** as plates in two rows on the drawn rails; the sheet shows the rails empty, Bovington has links on them.

## Designed parts

None. The guide's game-camera exceptions used: gun tube 5 % over the drawn muzzle radius (0.0655 against 0.0623 m) and the plate
values above. Turret number 431 and the crosses are invented markings in the family's style.

## Known gaps

- Track links are simplified: no open link windows, one horn instead of two (left out again in round 2: they cost triangles on 174
  links). The rear chamber of the muzzle brake keeps painted ports; the front chamber is open.
- No rim bolts on the wheels (style rule), hub bolts are flat squares.
- Interlocking plate joints on glacis, nose and turret front are not modelled (skipped in round 2 for the triangle budget).
- No separate wheel spin (one mesh per side, as the other tanks). No wreck, no variants, no bake.
- Not seen in the game itself: only Blender's copy of the game camera and light.

## Rebuild

```bash
D=assets/source/tanks/opus56_panther
python3 $D/views.py                                      # cut the raw sheet (scratch)
blender -b --factory-startup -P $D/build.py              # -> assets/models/tanks/opus56_panther.glb + assets/source/tanks/specs/opus56_panther.json
for t in tiger1 pz4g; do blender -b --factory-startup -P assets/source/tanks/build_$t.py -- \
    --spec assets/source/tanks/specs/$t.json --out /data/art/work/panzer_lanes/opus56_panther/ref/$t.glb; done
CHECK_ATTACHED=<path of check_attached.py> $D/pack.sh /data/art/work/panzer_lanes/opus56_panther/r2_work/final   # build + all checks + renders
```

## Independence

Not opened: any Panther / Jagdpanther builder, spec, GLB, render, review or model README, the cached `blueprints/views/`, git
history, or the other experiment's folders. Seen in passing:

- `MODEL_GUIDE.md` (required reading): its Panther rows say which builder was used and that the Jagdpanther is 1.01 m longer.
- `sources.md` of the cache: names the earlier task's scale (94 px/m) and which sheet it used as primary. The scale here was
  measured from the raw sheet (table above) and came out at 94.3.
- File names in directory listings and one search for "panther", and the index row of the blind A/B review in
  `/data/panzer_lanes/review/README.md` (text only, no images opened).

## Critique log

- **Round 1, self-check (builder).** Found and fixed: triangles 28.4k -> 15.7k; camo breaking up on castings; black hub rings;
  floating muzzle-brake port; an invented cable loop; gun lost over the glacis at heading 150; turret corners and mantlet chin
  cutting through deck parts; a seam across the glacis.
- **Round 1, critic**: ready for David, nothing over S4. Fix: collar open behind its top edge, split mudguard ribs, sprocket like a saw
  blade, README depression table too optimistic. Backlog: triangles, track links, brake ports, plate joints.
- **Round 2 (builder)**:
  - **Collar**: its rear edge follows the curved mantlet 1.2 cm under the surface all round; the front half is unchanged.
  - **Mudguard ribs**: one strip each, cross-sections shared at the bends.
  - **Sprocket**: 17 short blunt teeth on a ring that runs through, six rounded openings, same diameter.
  - **Studs round the turret number**: they are the loops for branches (camouflage) that the sheet draws, five a side. Kept, now
    15 mm proud instead of 27 and sunk 5 mm into the plate. The Bovington tank has none.
  - **Found by the new checks and seated**: turret side plate was bent by 1 mm (now flat), splash guard of the loader's hatch up to
    11 mm off the roof, bin lids past the bins' edge, engine hatch vents 2 cm and handle 2 cm in the air, tool racks, jack block,
    sledge head and jack foot 0.6 to 1.5 cm off, left fan ring past the tower's edge.
  - **Brake**: front chamber open.
  - Trim, frame origin, generated spec: sections above.

## Taste for David

- Light gun over a darker deck (here) or the family's darker gun.
- Flame dampers: right for October 1944 and drawn on the sheet, but earlier 1944 tanks had plain pipes.

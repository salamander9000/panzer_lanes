# panther: Panther Ausf. G, September / October 1944

- Status: **the game's Panther, pending David's OK.** He chose the shape out of three Panthers (2026-12-21); since 2026-12-22 it has
  the id `panther`, with skirts kit and baked textures. Critic round 3 (2026-12-22): ready for David, no fix-now items. Wired
  in the game on branch `task/opus56-panther` (team plate in `data/view/models.json`); the data proposal is not applied (B448).
- Model: `assets/models/tanks/panther.glb` (base) and `panther_variants.glb` (`Gun_kwk42_l70` = the base gun, `Kit_schuerzen_hull`).
  Textures: `assets/textures/tanks/panther/`. Everything that makes them: `assets/source/tanks/panther/` and
  `assets/source/tanks/bake/panther.json`. The build also writes `specs/panther.json` and `specs/panther_variants.json` for the
  shared tools (generated: never edit them by hand).
- **The former Panther** (rounded mantlet, December 2026) was not deleted: it is the chassis of the Jagdpanther, renamed
  `jagdpanther*` with its textures, specs and builder. Its story: [chassis_former_panther](../jagdpanther/chassis_former_panther/README.md).
- Built from the raw drawing and photos. What the builder saw of other Panther work: [Independence](#independence).

## Look at these first

| File | What |
|---|---|
| `closeup_front34.png`, `closeup_rear34.png`, `closeup_side.png`, `closeup_side_right.png`, `closeup_top.png` | the baked model, approval light |
| `skirts.png` | the baked model with the hull skirts |
| `chosen_vs_baked.png` | the version David chose (unbaked, left) and the baked model (right), same cameras |
| `markings.png` | each number and cross straight on, baked |
| `camo_option.png` | the second camo (`panther_body_camo.tres`, off by default) |
| `game_view_default.png`, `game_view_far.png` | game camera at native pixels, 7 headings: chosen version, baked, baked with skirts |
| `lineup.png`, `poses.png`, `blueprint_ortho.png` | round 2 build, unbaked: beside the Tiger I and Pz IV G; traverse / elevation extremes; the four drawing views |

Overlays on the drawing and the photo comparison hold third-party material, so they stay out of git:
`/data/art/work/panzer_lanes/opus56_panther/r2_pack/`. The pack of this round: `r3_pack/` beside it.

## Variant modelled and why

The sheet itself shows a late-1944 vehicle, and its features belong together: **chin mantlet** (from September 1944), the
**raised crew-heater tower** on the left engine fan, **flame-damper exhausts** (from October 1944). Zimmerit was dropped in
September 1944, so its absence is right for this tank. Steel wheels, the infrared gear and the 1945 changes are not modelled.
Without the kit the guard ledge and the empty skirt hooks show.

## References

All in `/data/art/cache/panther/` (sources, authors and licences in its `sources.md`). Proportion references only: nothing traced
into the mesh, imported or shipped.

| Reference | Licence | Used for |
|---|---|---|
| the-blueprints.com 63808, 4-view, 888 x 1083 px (author unknown, check) | unknown, check | every main dimension |
| the-blueprints.com 14615 (Dr Dan Saranga; unknown, check) | unknown, check | cross-check of the layout by eye |
| Bovington: Morio (CC BY-SA 4.0), Paul Hermans (CC BY-SA 4.0), Simon Q (CC BY 2.0) | as named | mantlet cheeks, bins, wheels, idler, sprocket, link stowage, side plate ears |
| Saumur 332: Alan Wilson (CC BY-SA 2.0) | as named | right-side gear (cable, jack block, loop bracket), MG blister, rain sheet |
| Overloon Ausf. G: AlfvanBeem (CC0) | as named | skirt plate at the start of the mudguard, its hooks |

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

| y, metres | This model, drawing frame | This model, exported | Former Panther (same sheet) | Difference |
|---|---|---|---|---|
| Nose edge | 3.355 | 3.225 | 3.250 | -0.025 |
| Turret ring | -0.220 | -0.350 | -0.350 | 0.000 |
| Rear plate, top edge | -3.157 | -3.287 | -3.314 | +0.027 |

Built with and without the shift, all vertices of all nodes differ by exactly (0, -0.13, 0); vertex colours and UVs are the same.
`render_ortho.py`, `closeups.py` and `clearance.py` read the shift from the glb, so old and new builds share the same cameras.
The heights are not covered by the shift: [Data proposal](#data-proposal).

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

## Skirts kit

`Kit_schuerzen_hull` is the data's `model_parts` entry of hull step 3. Six 5 mm Schuerzen a side:

- **From the sheet**: front and rear view give the flare, from the guard ledge's outer edge at h 1.53 to |x| 1.70-1.71 at h 0.91, no two
  plates quite alike; top view the rear end (y -2.88 as drawn). Width over the skirts 3.42 m, as published and as in the data.
- **From photos**: hook tongues through slots near the top corners (Bovington plate, Simon Q); front end at the start of the
  mudguard, so the sprocket stays in view (Overloon).
- **How it hangs**: on the guard ledge by the tongues, held off below by brackets on the base hull's skirt hooks. Gaps of 2-3 cm and up to
  0.3 deg of roll per plate. Drawn 8 mm thick, so the edge shows close up. The camo runs on from the hull side.
- **Clearance**: 3.6 cm to the track, 10 cm to the wheels; top edge h 1.55, 36 cm under the turret and 46 cm under the level gun.

## Texture bake

`texture_bake.py` with `bake/panther.json`: one 2048 atlas, 124 px/m, 16.0 MB VRAM (21.3 MB with the camo option). What differs from
the defaults, and why, stands in that file. In short: German chips, the spray camo option of the other German tanks, narrower edge
wear (12-sided parts and small fittings got pale stripes and halos), cast grain on gun and mantlet (one node) and on the cupola,
duller exhausts.

**The values David chose survive** (`plate_values.py`: mean brightness of what the game camera sees, camo included, against the gun
tube):

| Plate | Chosen version | Baked |
|---|---|---|
| Hull deck | 0.49 | 0.54 |
| Hull roof, front | 0.55 | 0.59 |
| Glacis | 0.55 | 0.56 |
| Turret roof | 0.92 | 0.88 |
| Mantlet | 0.87 | 0.74 |
| Turret sides | 0.68 | 0.52 |
| Hull sides | 0.66 | 0.48 |

The gun itself: 0.375 before, 0.356 baked. Turret and hull sides come out darker: the bake adds contact shadow and dirt, and paints the
turret's soft camo patches in the full camo colours, as on every German tank.

**Markings** (`check_baked_markings.py`): 276 decal triangles before the bake, none left in either glb, triangle counts down by
exactly 276; `check_attached.py` finds no leftover plate either. All five markings lie on one plate, fill and outline are complete
in both albedos (`markings.png`).

## Checks (final build, 2026-12-22)

| Check | Result |
|---|---|
| Silhouette to nearest drawn line, p50 / p95 / max (cm) | side 0.0 / 2.0 / 6.5; top 0.0 / 1.0 / 3.0; front 0.0 / 2.0 / 6.5; rear 0.0 / 2.5 / 7.0 |
| Overlap of the filled outlines (IoU) | side 0.93, top 0.96, front 0.97, rear 0.97 |
| Two builds, both glbs and both generated specs | byte-identical |
| `check_contract.gd` | ok: parents, origins (ring y -0.35), materials, vertex colours; turret + = left, gun + = up |
| `check_textures.gd` | 0 failures; 7 draw calls per tank |
| `check_variants.gd` with this model's data proposal | base loadout ok; one failure: no model for the 10.5 cm gun ([Known gaps](#known-gaps)) |
| `check_variants.gd` without it | also ring height 1.880 against 1.930 and barrel 5.559 against 5.600 |
| Skirts loadout, assembled by the game's own code | kit attached, 8 draw calls, width 3.42 (`check_variants.gd` no longer combines hull steps) |
| `check_weathering.gd`, mean alpha | Hull 0.82, Turret 0.96, Gun 0.95, wheels 0.60, tracks 0.38, skirts 0.81 |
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
  the roof. (The same pose sinks the former Panther by up to 20 cm.)

### Attached details

Two shape tools on the build with hidden faces kept (`build.py --full`), because the shipped glb has no faces where parts touch:

| Tool | Parts | Result |
|---|---|---|
| `check_attached.py` (shared) | 181 boxes, 5 markings, 2 decal sets | OK 135, WARN 4, STANDOFF 42, FAIL 0, NOT FOUND 0; markings and decals OK (1.2 mm off the plate) |
| `seat_check.py` (this folder, on `--full closed`): is there armour under the outline of round, cast and bent parts? | 92 | OK 89, STANDOFF 3, FAIL 0 |

- **WARN**: jack block straps (2; they wrap the block, so their ends stand past it) and the track guard ledge (2; the front 5 cm2 run
  out over the glacis edge, under the mudguard).
- **On the shipped, baked glbs** `check_attached.py` gives OK 125, WARN 5, STANDOFF 42, FAIL 0, NOT FOUND 9 (exit 2). The 9 are parts that
  lost their hidden faces: 4 intake wells, 2 bin lids, 2 jack brackets, 1 hatch hinge; all 9 are found and OK in the full build. The
  fifth WARN is the jack's foot bracket, OK in the full build.
- **`seat_check.py` covers** (no box shape): hatches, cover plates, caps, cupola with hoods and lid, fan rings, heater tower, vents,
  bins, exhaust boxes and pipes, periscope ring and hood, bow MG, collar, sight and MG apertures, handles and lifting eyes, tools,
  rod tube, jack, headlight, antenna, cable. The kit has boxes only. Until round 3 this script was blind for parts with a closed
  foot; it now counts solids exactly, and a control build with the old feet fails on the three parts named in the critique log.
- **Declared stand-offs**: skirt plates, spare links and their rail, skirt hooks, tool heads, tow cable and eye, folded travel lock, jack head and
  lever, cupola lid arm, rain sheet, headlight cable. The reason stands with each part in the generated spec.
- **Not tested**: wheels, tracks, and the plain painted patches (glass, grille slats, fan ribs, skirt slots), which lie on their parts.

## Triangles

| Loadout | Unbaked | Baked (276 decal triangles gone) |
|---|---|---|
| Base | 13,978 | **13,702** |
| With skirts (+576) | 14,554 | **14,278** |

| Node | Round 1 | Round 2 | Final, baked |
|---|---|---|---|
| Hull | 4,846 | 4,540 | 4,496 |
| Turret | 1,436 | 1,316 | 1,094 |
| Gun | 956 | 902 | 902 |
| TrackL / TrackR | 1,274 each | 1,172 / 1,170 | 1,142 each |
| WheelsL / WheelsR | 2,978 each | 2,288 / 2,284 | 2,466 / 2,460 |

Round 2 cut 2,070: faces nobody sees (`cull_hidden`, 782), a simpler wheel dish and hub (928), hidden wheel discs, track, horns and
small rings. The final build spends 354 on the wheels: their backs and the sprocket ring's back were open since round 1 and showed
under the hull from low angles.

`cull_hidden` sends rays from each face in 500 directions, down to 12 deg below the horizon, and treats surfaces seen from
behind as open, as the game draws them. The turret and the gun hide nothing, so a turned or tilted turret opens no hole.

**Why not 12k**: what is left shows. The next cuts would be the hub bolts (256), track cleats, fewer sides on the wheels or fewer
deck fittings, all visible in close views.

## Data proposal

For the owner of `data/tanks/germany/panther.json`; the block is `data_proposal` in `specs/panther_variants.json`. Metres:

| Key | Data now | This model |
|---|---|---|
| `hull` length / width / height | 6.64 / 3.29 / 1.93 | 6.52 / 3.28 / 1.88 |
| `front_inset_from_m` / `front_top_inset_m` | 1.0 / 1.3 | 1.055 / 1.185 |
| `turret` length / width / height | 2.78 / 2.38 / 0.815 | 2.73 / 2.43 / 0.82 |
| `box_offset_m` | 0.21 | 0.18 |
| `pivot_offset_m` | -0.35 | -0.35 |
| `ring_height_m` | 1.93 | 1.88 |
| `muzzle` barrel / height (tank and configuration) | 5.60 / 2.335 | 5.559 / 2.308 |

Same drawing, read by two builders: both numbers lie within its accuracy of a few cm, except the roof height (5 cm).

**Team plate** (`data/view/models.json`): `team_plate_position_m` [0.30, 0.84, 0.33], `team_plate_size_m` [0.34, 0.60]. The flat roof
is 0.824 over the ring and starts to fall 0.28 m ahead of it. Free of fittings is only a strip between the cupola, the loader's
hatch and the close-defence weapon (`roof_plate.py`); the former model's 0.5 x 0.45 does not fit. Area 0.20 m2 against 0.23.

## Differences from the drawing (on purpose)

- **Travel lock folded down** (raised on the sheet): the turret has to turn.
- **Heater tower duct** cut back up to 10 cm at its front corner, and the engine hatch and grille frames 1-2 cm lower: the turret
  and the mantlet's chin sweep over them.
- **Gun collar** 1 to 3 cm thicker behind its front ring than drawn; it runs into the mantlet like the sheet's.
- **Driver's periscope hood** reaches 4 cm further down in front than drawn, so it stands on the glacis.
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
- No separate wheel spin (one mesh per side, as the other tanks). The wreck is this model with the game's wreck pose and tint.
- **10.5 cm gun** (`kwk_105_pz4`, an option in the data): no model, the game draws the long barrel. The data puts every Panther gun's
  muzzle at 5.6 m, so a true short howitzer would contradict the sim.
- **Jagdpanther** still stands on the former Panther. To bring it over: a casemate `Hull_` (superstructure with rear wall and engine
  deck sides), the bolted mantlet collar, mount ring, pot mantlet and the 8.8 cm gun, plus about 15 kinds of fittings (three roof
  hatches, periscopes, sight hood, vent, driver's slot, rear door and port, MG ball, headlight, rails, rod tube, cable, spare links).
  Its present conversion adds 38 hull parts, 1 mount part and 6 gun parts and drops 25 of the hull's; about as many here. The running
  gear, tracks, lower hull, rear plate and engine deck of this model could be used as they are. It would also need its own
  overlay on the Jagdpanther sheet, data checks (this roof is 5 cm lower), its own bake and a critic.
- Thin red-brown fringes between green and yellow camo close up, and small steps along patch edges: from the shared bake script and
  palette, the same on all German tanks.
- Not seen in the game itself: only Blender's copy of the game camera and light.

## Rebuild

```bash
D=assets/source/tanks/panther; S=/data/art/work/panzer_lanes/<scratch>
python3 $D/views.py                                      # cut the raw sheet (scratch)
blender -b --factory-startup -P $D/build.py              # both glbs (UNBAKED, over the baked ones) + both generated specs
# check the geometry before baking; writes to scratch only. "renders" adds the approval-light sheets
$D/pack.sh $S [renders]
# bake: needs the unbaked glbs of the step above; without them it calls build.py itself (bake/panther.json `builder`)
flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank panther
#   only paint or wear changed in bake/panther.json: the same with --reuse-bake (while the cached passes exist)
tools/tank_texture_imports.sh panther && godot --headless --path . --import
# check the baked model
blender -b --factory-startup -P $D/check_baked_markings.py
blender -b --factory-startup -P assets/source/tanks/check_attached.py -- panther
blender -b --factory-startup -P $D/plate_values.py -- /data/art/work/panzer_lanes/opus56_panther/final/opus56_panther.glb
for c in check_textures check_variants; do godot --headless --path . --script res://assets/source/tanks/$c.gd -- panther; done
blender -b --factory-startup -P $D/baked_shots.py -- $S front34,rear34 [--kit] [--camo]    # views: shots.py
```

The reference glbs for `pack.sh ... renders` (unbaked `tiger1.glb`, `pz4g.glb`, folder `$REF`) come from their builders with `--out`.
The id stands only in `spec.json` and `bake/panther.json`.

## Independence

Rounds 1 and 2 (shape). Not opened: any Panther / Jagdpanther builder, spec, GLB, render, review or model README, the cached `blueprints/views/`, git
history, or the other experiment's folders. Seen in passing:

- `MODEL_GUIDE.md` (required reading): its Panther rows say which builder was used and that the Jagdpanther is 1.01 m longer.
- `sources.md` of the cache: names the earlier task's scale (94 px/m) and which sheet it used as primary. The scale here was
  measured from the raw sheet (table above) and came out at 94.3.
- File names in directory listings and one search for "panther", and the index row of the blind A/B review in
  `/data/panzer_lanes/review/README.md` (text only, no images opened).

From the change into the game's frame on, the former Panther's files were read: its glb and spec for the ring, nose and rear plate,
its variants spec and bake config for the formats and the camo option. Its skirts' coordinates were seen there; the skirts here were
measured on the sheet anew.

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
- **Round 2, critic**: ready for David, ready for bake and wiring, nothing to fix now. Backlog: open wheel backs from low angles, headlight
  cable 1 cm off the glacis, wavy edge line on the heater tower, painted rear ports of the muzzle brake.
- **Round 3 (builder)**: wheel and sprocket backs closed (open since round 1), fan ring concentric with the tower, skirts kit, bake,
  renamed to `panther`. Round parts looked at from low angles and seated: pivot post of the cupola lid (hung 5 cm over the rounded
  shoulder), exhaust pipes (began 5 cm above their armour boxes), driver's periscope hood (6 cm clear of the glacis in front), both
  ends of the headlight cable, cupola hoods 2 cm deeper. Not reviewed yet.
- **Round 3 (critic, 2026-12-22)**: ready for David, no fix-now items; round parts checked by eye, skirts and bake pass. Backlog B449-B451, B454.

## Taste for David

- Light gun over a darker deck (here) or the family's darker gun.
- Flame dampers: right for October 1944 and drawn on the sheet, but earlier 1944 tanks had plain pipes.
- Turret number: David saw 431 in block digits; the bake paints the rounded digits all German tanks have.
- Camo on the turret: stronger than in the version he saw, for the same reason (see Texture bake).

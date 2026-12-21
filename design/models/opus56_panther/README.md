# opus56_panther: Panther Ausf. G, September / October 1944

- Status: **experiment** (independent Claude Opus 5.6 build, 2026-12-21). Not in the game, no data entry, no bake. Round 1,
  self-checked; waits for an independent critic.
- Model: `assets/models/tanks/opus56_panther.glb`. Everything that makes it: `assets/source/tanks/opus56_panther/`.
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
`/data/art/work/panzer_lanes/opus56_panther/final/` (`overlay_*.png`, `compare_photos.png`).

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

Metres, y forward of the hull centre, h above ground. Source of truth: `spec.json` `measured`.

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

## Checks (final build)

| Check | Result |
|---|---|
| Silhouette to nearest drawn line, p50 / p95 / max (cm) | side 0.0 / 2.0 / 6.5; top 0.0 / 1.5 / 3.0; front 0.0 / 2.0 / 6.5; rear 0.0 / 2.5 / 7.0 |
| Overlap of the filled outlines (IoU) | side 0.93, top 0.96, front 0.96, rear 0.97 |
| Node contract (Godot 4.7 runtime load) | ok: parents, origins, materials, vertex colours; turret + = left, gun + = up |
| Two builds | byte-identical |
| Clearance, 72 yaws at 5 deg | turret 0.6 cm or more over the hull; gun at 0 deg 6.3 cm or more; clear to -8 deg except the rear arc below |

How to read the overlay numbers: the drawn lines are themselves 1-2 cm thick and a pixel on a line counts as 0, so p50 0.0 means
"on the line", not "exact". The measure also uses the nearest line of any part, so it can miss an edge that lands on a wrong
line; the overlays were looked at for that. The side IoU is low because the raised travel lock on the sheet closes off the empty
space under the gun.

**Depression over the rear:** 0 deg at yaw +-175 (flame dampers), -4 to -6 deg at yaw +150 to +165 (heater tower), -8 deg
elsewhere. The antenna rod is left out of the check.

## Triangles

15,742: Hull 4,846, Turret 1,436, Gun 956, tracks 2 x 1,274, wheels 2 x 2,978. That is about 1.4k over the heaviest
base tank in MODEL_GUIDE section 4 (14,332). The hull carries it (Tiger I hull: 3,158). First cuts if wanted: hub bolts (256), rear
covers, deck caps, spare-link horns.

## Differences from the drawing (on purpose)

- **Travel lock folded down** (raised on the sheet): the turret has to turn.
- **Heater tower duct** cut back up to 10 cm at its front corner, and the engine hatch and grille frames 1-2 cm lower: the turret
  and the mantlet's chin sweep over them.
- **Left tools** simplified to shovel, axe and crowbar. **Right side** after the Saumur photo.
- **Spare links** as plates in two rows on the drawn rails; the sheet shows the rails empty, Bovington has links on them.

## Designed parts

None. The guide's game-camera exceptions used: gun tube 5 % over the drawn muzzle radius (0.0655 against 0.0623 m) and the plate
values above. Turret number 431 and the crosses are invented markings in the family's style.

## Known gaps

- Track links are simplified: no open link windows, one horn instead of two.
- No rim bolts on the wheels (style rule), hub bolts are flat squares.
- Interlocking plate joints on glacis, nose and turret front are not modelled.
- No separate wheel spin (one mesh per side, as the other tanks). No wreck, no variants, no bake.
- Not seen in the game itself: only Blender's copy of the game camera and light.

## Rebuild

```bash
D=assets/source/tanks/opus56_panther
python3 $D/views.py                                      # cut the raw sheet (scratch)
blender -b --factory-startup -P $D/build.py              # -> assets/models/tanks/opus56_panther.glb
for t in tiger1 pz4g; do blender -b --factory-startup -P assets/source/tanks/build_$t.py -- \
    --spec assets/source/tanks/specs/$t.json --out /data/art/work/panzer_lanes/opus56_panther/ref/$t.glb; done
$D/pack.sh /data/art/work/panzer_lanes/opus56_panther/final   # build + all checks + critic pack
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

## Taste for David

- Light gun over a darker deck (here) or the family's darker gun.
- Flame dampers: right for October 1944 and drawn on the sheet, but earlier 1944 tanks had plain pipes.

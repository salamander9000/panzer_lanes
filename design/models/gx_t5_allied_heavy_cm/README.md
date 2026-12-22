# gx_t5_allied_heavy_cm: Allied heavy casemate T5 garage piece ("Rampart casemate (game design)")

- Date: 2026-12-22
- Made by: modeller group `gx_t5_allied_heavy_cm`, task garage-t5 (round 1, one critic fix round)
- What: one garage-only cosmetic model for the tier 5 Allied heavy **casemate** slot of the [modular garage](../../specs/modular_garage.md)
  ([ADR 0067](../../decisions/0067-garage-only-game-design-models.md), [ADR 0071](../../decisions/0071-garage-t4-game-design-models.md)):
  original scripted game art (own builder and spec), selection 10 A. No sim, data, roster or match change; no existing model file changed.
- Inspiration: the T28 / T95 super-heavy prototype of 1945. Proportions were measured on two public-domain photos (below); the photos are
  eyes-only references, kept out of git. No external mesh, no traced or projected photo, no image generator.
- Status: final critic passed (2026-12-22), four parts seated afterwards and confirmed by a focused critic; live in the garage, David's look pending (A72).

| Id / part | Garage slot (Allies) | Replaces | File |
|---|---|---|---|
| `gx_al_heavy5_cm` (`Hull` = twin-belt hull + tracks / wheels, `Turret` = fixed crew casting with the mantlet bulb, `Gun` = the mount) | casemate heavy T5 | wedge proxy | `assets/models/tanks/gx_al_heavy5_cm.glb` |

`data/view/garage_playground.json` entry: casemate heavy[5] `{"art_id": "gx_al_heavy5_cm", "name": "Rampart casemate
(game design)", "hull": {"model": "gx_al_heavy5_cm"}, "turret": {"model": "gx_al_heavy5_cm"}}`. Not in `allied_paint.ids` (baked directly in the olive).
Name of the gun in the base glb (no slot uses it): "Rampart long gun (game design)".

## References and how far they carry

| Photo | View | Author / licence |
|---|---|---|
| A: [T28 Aberdeen 1946](https://commons.wikimedia.org/wiki/File:T28_Aberdeen_1946.jpg) | front, vehicle's left side | US Army Signal Corps (watermark), public domain |
| B: [AD1116719-188-T28](https://commons.wikimedia.org/wiki/File:AD1116719-188-T28.jpg) | low front, vehicle's right side, gun raised, muzzle covered | US Army, public domain |

No scale drawing was available, so there is no overlay on a drawing. Instead the **camera of each photo was solved** (position, direction, roll, focal
length) from the corners of the track units, with the published 7.50 m length and 4.52 m width as the scale; sizes were then read off in metres and the
model was rendered through the same cameras.

**Reliability, plainly:**

- Photo A: 16 of 17 points fit; most corners within 1.5 px, wheel centres up to 4.5 px (1 px is about 0.6 cm at the vehicle). One corner (top front corner of
  the near unit) was misread by 52 px and is ignored. Two checks that were not used in the solution agree: muzzle y 7.31 m (published 7.35), top of the machine gun about 2.83 m (published 2.84; this one includes the offset below).
- Heights carry an offset of +0.06 m, my estimate of how deep the tracks sit in the gravel. It was not measured.
- Photo B reuses the heights read from A, so it is **not** an independent check of them. Its corners fit within 5.5 px.
- Points seen in both photos: the .50 ring (r 0.57 at x 0.73, y -0.33) falls on its outline in both; the bulb's top reads 2.12 m in A and 2.33 m in B. Built: 2.12, as in A, where the gun is level; in B the gun is raised and the bulb turns with it.
- The lifting jibs could not be located by the solution. They are **placed by eye**: the rear cranes swung outboard fit both photos; the front jibs fit the
  near side in both, but each photo shows a front jib on its near side only, so a jib on both sides (lying fore and aft) follows the brief and the chosen illustration.
- The commander's cupola lid reads about 2.6 m high in A, against a published 2.39 m "over the cupola": the cupola body is built to 2.39, its domed lid to 2.60.

Where the photos and the chosen illustration disagree, the photos won: unit tops z 1.32 (illustration 1.55), wheels almost fully visible under a 0.77 m skirt, the
bulb 0.8 m behind the unit fronts, the front plates leaning (lower edge 0.21 m ahead), triangular front facets on the flanks, the commander's cupola with the .50 *behind* the driver's, not beside it.

## Sizes (metres; model, hull centre on the ground)

| Item | Model |
|---|---|
| Hull 7.50 plate to plate (7.61 over tow pins and tail fittings), width 4.53, cupola body 2.39, MG 2.85, gun forward 11.10 | published 7.50 / 4.52 / 2.39 / 2.84 / 11.1 |
| Track unit: 1.25 wide (x 1.01 .. 2.26), top z 1.32, front plate z 1.32 -> 0.97, skirt lower edge z 0.55 | measured |
| Belts: x 1.10 .. 1.585 and 1.675 .. 2.16 (9 cm gap), 8 wheel stations in 4 pairs, y 2.70 .. -2.61, r 0.24 | measured; the inner belts' wheels, idler and sprocket centres are estimates |
| Bulb: 1.20 wide, z 0.80 .. 2.12, roof running on from it to z 2.18 at the driver's cupola; flat seat face y 2.975; gun axis z 1.60; trunnion y 2.87 | measured; the flat face is designed |

Photo-vs-model ratio table: `round2/ratio_table.md` in the scratch folder. Exaggeration for the game camera: gun tube and muzzle piece about 12-15 % thicker than measured.

## Designed parts (not visible on any photo, labelled `DESIGNED` in the spec)

- The whole tail: rear plate, engine door, two flanged exhausts under the deck edge, towing pintle and eyes, unit rear plates with mud flaps, tail lamps, telephone box.
- Engine deck fittings: grilles, access doors and plates, lifting eyes (the deck's outline is measured). Roof: loader's hatch, ventilator, small periscope.
- Unit-top access plates, spare track links and the tow cable on the right flank; belly.
- The flat face of the bulb: every garage gun needs a real seat; a shallow dome runs round it so the bulb still reads as round.
- Kept from the photos, but as interpretation: contents of the flank stowage (net, bin, tools), sizes of the skirt's hole pattern.

## Builder

`build_gx_t5_allied_heavy_cm.py` is a thin module over `build_m24.py` / `build_stuart.py` (unchanged). It adds the twin belts (`running_gear.track.belts`, both
in one `TrackL` / `TrackR` node, V-shaped grousers and end connectors only where a camera can see them), the bogie wheel pairs, and the part types `tube`
(lamp guards, cables) and `dots` (drilled holes), and a gun tube with a real `bore`. Grousers and connectors are seated on the built belt polygon, bends included
(own code; the shared track code seats them on the ideal curve). The spec is generated by `gx_t5_allied_heavy_cm_spec.py` (change that, not the JSON).

```bash
python3 assets/source/tanks/gx_t5_allied_heavy_cm_spec.py
blender -b --factory-startup -P assets/source/tanks/build_gx_t5_allied_heavy_cm.py -- --spec assets/source/tanks/specs/gx_al_heavy5_cm.json --out assets/models/tanks/gx_al_heavy5_cm.glb
blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank gx_al_heavy5_cm --device CUDA --gpu-lock --work <scratch dir>
tools/tank_texture_imports.sh gx_al_heavy5_cm && godot --headless --path . --import
```

Build it while no other tank builder runs: all builders rewrite the shared `palette.png`, and a build that hits that moment comes out without the embedded
palette image (same geometry, different bytes; seen once here).

## Checks (round 2)

| Check | Result |
|---|---|
| Builder CHECK lines (ring, gun axis, muzzle, roof, casting height) | all `ok` (the expected `WARN data file ... missing` for a garage-only id) |
| Two builds, `cmp` | byte-identical; the bake's input is the same file |
| Triangles (baked glb) | **16,500**: Hull 6,176, Turret 3,228, Gun 524, tracks 2 x 1,224, wheels 2 x 2,062. Over the ~15k target, under the 17k ceiling: four belts and 32 wheels; round 2 added about 860 (skirt holes, cut-outs, round cable, bore) |
| Bake (2048, guarded tool, `texture_bake.py` sha256 `65aa1935...`) | exit 0, no memory line in the log, `bake_health.py`: `ok`; `check_bake_uv.py` exit 0; 2,883 islands, 100 px/m |
| Olive, atlas median (sRGB) | (75, 70, 38) hue 52; `m4_75` (77, 71, 40) hue 50: 1-5 % darker |
| `check_textures.gd` / `check_weathering.gd` | 0 failures, 16.0 MB VRAM (21.3 with the camo albedo) / Hull 0.83, Turret 0.88, Gun 0.91, tracks 0.28, wheels 0.61 mean alpha |
| `check_loose_parts.py` (final bake) | exit 0: 0 hanging groups, 0 hanging track parts, 0 loose gear pieces, 0 NEAR (no gap of 0.3-6 mm left), 248 surface marks 1.5 mm off their plate (skirt holes, cut-out fields); 2 END warnings, the antenna and the machine-gun barrel (free tips by nature) |
| Rod-like fittings (own script) | 76, every supported end >= 1 cm in its support |
| Cupola feet, 72 directions round the outline (own script) | commander's 18.8-38.3 cm, driver's 5.8-28.3 cm below the casting's surface: no air anywhere |
| Roof, centre line | bulb 2.12, casting behind it 2.12 rising to 2.18 at the driver's cupola; only step down: 1.2 cm behind the raised rim of the bulb's seam |
| `check_attached.py` | parts: 0 FAIL, 0 FREE, 9 declared stand-offs, 34 WARN (small lips and plate edges, no gap over the 6 mm limit). Markings: **1 FAIL, a false positive**: the flat black disc of the sight opening in the bulb (32.7 cm2, part of a closed lathe) is taken for a leftover decal; the black bore gives a WARN for the same reason. No decal is left over |
| Garage assembly (`GarageBuilder.build_parts` + `GarageFit`, the seam test's measures) | **22 builds, 0 failures**, before and after the bake: all 17 casemate-compatible Allied guns T0-T4, its own gun, the T5 light / medium / heavy guns and howitzer. Nothing capped, largest mesh distance 2.0 cm (T4 howitzer, on the limit); mantlets narrowed to the bulb: Comet 0.62, 76 mm 0.73, Pershing 0.74, T4 heavy 0.74, T4 howitzer 0.81, T5 medium 0.67, T5 heavy 0.66, T5 howitzer 0.72 (floor 0.50) |
| Guns at 0 deg against the hull in front of the bulb | own gun 36 cm clear, T5 heavy 21 cm, T4 heavy 30 cm, howitzers 32-35 cm |
| Difference from the T4 slot (`gx_al_heavy4_cm`) | hull width / length 0.59 against 0.51, hull triangles 6,176 against 3,124 (the test asks for > 3 %) |

Track pieces against their own belt, the four belts measured separately (own script; *gap* = nearest distance piece to belt, *seat* = worst corner of the piece's
foot; no horns on this model). Round 1 -> round 2; left and right are identical:

| Belt | Pieces | Count | Gap > 5 mm | Largest gap | Seat > 5 mm | Worst seat |
|---|---|---|---|---|---|---|
| left inner | grouser bars | 36 | 0 -> 0 | 1.4 -> 0.0 mm (rear bend, y -3.59, z 0.78) | 10 -> 0 | 13.6 -> 4.0 mm |
| left inner | end connectors | 42 | 42 -> 0 | 12.0 -> 0.0 mm (all alike, e.g. y 3.31, z 0.45) | 42 -> 0 | 12.6 -> 3.0 mm |
| left outer | grouser bars | 36 | 0 -> 0 | 1.4 -> 0.0 mm (rear bend) | 10 -> 0 | 13.6 -> 4.0 mm |
| left outer | end connectors | 72 | 72 -> 0 | 12.0 -> 0.0 mm (all alike) | 72 -> 0 | 12.6 -> 3.0 mm |
| right inner | grouser bars | 36 | 0 -> 0 | 1.4 -> 0.0 mm (rear bend) | 10 -> 0 | 13.6 -> 4.0 mm |
| right inner | end connectors | 42 | 42 -> 0 | 12.0 -> 0.0 mm (all alike) | 42 -> 0 | 12.6 -> 3.0 mm |
| right outer | grouser bars | 36 | 0 -> 0 | 1.4 -> 0.0 mm (rear bend) | 10 -> 0 | 13.6 -> 4.0 mm |
| right outer | end connectors | 72 | 72 -> 0 | 12.0 -> 0.0 mm (all alike) | 72 -> 0 | 12.6 -> 3.0 mm |

The remaining 3-4 mm are the depth of the feet *inside* the belt.

## Known gaps / limits

- Left from the critic's backlog (S4): the rear left flank is sparser than photo A (net and tool bundle in front of the crane); the jib booms are slimmer than the deep wedges on the photos.
- Also S4 in critic round 2, not changed (one bake): the flank openings and skirt holes read charcoal grey, not black; the exhausts are darker but still reddish; a faint
  horizontal line and a dustier tone show where the casting meets the nose below it (z 1.3; the cast grain is baked on the `Turret` node only); the commander's cupola collar meets
  the casting in a slightly jagged low-poly line.
- For David (taste): driver's hatch open (as photo A) or closed; front jibs on both sides (as the illustration) or on one only.
- Tail and roof are designed; a photo of the rear would settle them.
- The garage never elevates guns: no clearance table. The bulb is fixed (in reality it moves with the gun).
- A wide mantlet (T3 / T4 / T5 heavy guns, the T1-T2 medium ones) covers part of the bulb and is narrowed by `GarageFit` to the bulb's width.

## Critique log

- Round 1 (modeller, 2026-12-22): built, baked, checked. Faults found and fixed before handing over: casting roof and bulb 15 cm too high at the front, hard step line on the
  skirt, front jibs first modelled swung outboard, .50 on the wrong side of its ring, coplanar unit faces that baked black, pale wear lines inside the
  casting (three more shoulder rings, wear angle 33 deg), a slit under the driver's cupola, tan instead of dark openings (hatch, grilles, bore, flank slots).
- Critic round 1 (2026-12-22): identity yes, style yes, **fix round** with five findings. Round 2 (one bake) changed:
  1. bulb above the roof with a dip behind it: bulb top 2.23 -> 2.12, the roof runs on from it, rising to 2.18 at the driver's cupola;
  2. commander's cupola foot in the air: its foot is a cast collar running down into the casting all round (at least 18.8 cm); three ring struts stand on that collar, three in the roof;
  3. open step under the casting: the nose has the casting's own front contour and goes on down between the units, no underside left;
  4. plugged muzzle: olive front face with a real hole, r 0.058 (0.3 of the muzzle piece), 12 cm deep, black;
  5. flank fittings: openings are dark fields flush with the plate (1.5 mm) in a thin rim, the front one oval; the tow cable is a round, smooth curve with an eye at each end on the plate.
  - From its backlog: one lamp and one darker, square fitting per unit; denser, darker skirt holes; plain shallow boss at the gun root without the black gap; darker exhausts.
  - Also: every grouser and end connector seated on its own belt (table above), jib falls end inside pulley and hook block, everything listed as unbaked after round 1.
- Critic round 2 (2026-12-22): **ready for David**, all five fixes landed, nothing to fix now; S4 rows under "Known gaps".
- Last attachment batch (2026-12-22, one more bake): the critic's loose pad above the first inner bogie (x +-1.16, y 2.28) hung 1.3 mm above its two arms; it sits 1.25 cm lower now,
  1.1 cm deep on them. The access plates on the unit fronts (x +-1.80, y 2.80) hung 1 mm above the unit top; they are 1 cm thicker downwards, 9 mm deep in it, upper face unchanged.
  Every other triangle has the same position, normal and palette cell as in the cleared build; only the atlas was repacked.

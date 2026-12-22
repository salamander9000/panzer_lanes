# gx_t5_axis_medium: Axis medium tier-5 garage pieces (Adler medium, Adler casemate)

- Date: 2026-12-22 (round 2)
- Made by: modeller group `gx_t5_axis_medium`, task garage-t5
- What: two garage-only cosmetic models for the [modular garage](../../specs/modular_garage.md), **designed by the game**
  ([ADR 0017](../../decisions/0017-reference-driven-tank-models.md) designed parts, [ADR 0067](../../decisions/0067-garage-only-game-design-models.md),
  [ADR 0071](../../decisions/0071-garage-t4-game-design-models.md)). No sim, data, roster or match change; no existing model file changed.
- Source / licence: own work (CC BY 4.0 like the other tank models), scripted parts only. The photos below were looked at, not used as material.
- Status: final critic passed for both (2026-12-22), last attachment batch confirmed by a focused critic; live in the garage, David's look pending (A72).

| Id | Garage slot (Axis T5) | Look David picked | File |
|---|---|---|---|
| `gx_ax_medium5` | hull medium, turret medium, gun medium (its base `Gun`) | sheet 02 B "Adler, transition" | `assets/models/tanks/gx_ax_medium5.glb` |
| `gx_ax_medium5_cm` | casemate medium (`Hull` + fixed `Turret` superstructure) | sheet 07 A "the line" | `assets/models/tanks/gx_ax_medium5_cm.glb` |

Display names: "Adler medium (game design)", "Adler casemate (game design)"; gun "Adler long gun (game design)".

No renders are committed. The compare sheets with photos stay outside git (critic pack in the group's scratch folder).

## Inspiration and references (looked at only)

The Adler looks ahead to the early Leopard 1 and keeps late-war German fittings; the casemate follows the Jagdpanther line. Both are fiction.

| Photo | Author, licence | Used for |
|---|---|---|
| [Italian Leopard 1](https://commons.wikimedia.org/wiki/File:Italian_Leopard_1_tank.JPEG) | SSgt Steven D. Boyer, public domain | running gear, turret undercut, basket, dischargers, flank tools |
| [Leopard 1, REFORGER 77](https://commons.wikimedia.org/wiki/File:Leopard_1_Tank_REFORGER_77_(CC_109969).jpg) | SP5 Erian H. Pedersen, US Army, public domain | nose, mudguards, mantlet, driver front right |
| [Leopard 1 in action, 1968](https://commons.wikimedia.org/wiki/File:Leopard_1_tank_in_actie,_Bestanddeelnr_921-5838.jpg) | Anefo, CC0 | nose plates, lamps |
| [Brazilian Leopard 1](https://commons.wikimedia.org/wiki/File:Brazilian_Leopard_1_tank.jpg) | Jorge Andrade, CC BY 2.0 | horizontal side louvres |
| Jagdpanther, Bovington: [1](https://commons.wikimedia.org/wiki/File:Sd_Kfz_173_Jagdpanther_(4535856059).jpg), [2](https://commons.wikimedia.org/wiki/File:Sd_Kfz_173_Jagdpanther_(4535857785).jpg), [3](https://commons.wikimedia.org/wiki/File:Sd_Kfz_173_Jagdpanther_(4535859163).jpg), [4](https://commons.wikimedia.org/wiki/File:Sd_Kfz_173_Jagdpanther_(4535889377).jpg) | Simon Q, CC BY 2.0 | front plane, collar, flanks, wheel order |
| [Jagdpanther, IWM](https://commons.wikimedia.org/wiki/File:IWM_Jagdpanther_front.jpg) | ReiAbreu, CC BY 3.0 | front plate fittings |

Where photo and illustration disagree the photo won: driver's hatch front **right**, **horizontal** louvre bars, the casemate's front wheel station
is an **inner** one.

## What tells them apart

| | `gx_ax_medium4` (T4) | `gx_ax_medium5` |
|---|---|---|
| hull | roof 1.90 m, long glacis, 3.80 m wide over skirts | **low: roof 1.66 m**, sharp pointed nose, shallow glacis, 3.4 m, no skirts |
| running gear | six wheels on bogies behind skirts | **seven evenly spaced dished wheels** in one row, four return rollers, shock absorbers in view |
| turret | faceted, small bell mantlet | **low rounded casting, sharp lower edge rising to a long undercut bustle**, broad cone mantlet, round rangefinder bumps, bin and three-rail basket |
| gun | short dark swell, ported brake | **bare tube, long thick fume extractor, no brake**, 0.23 m longer from the trunnion |

| | T3 Jagdpanther | T4 `gx_ax_medium4_cm` | `gx_ax_medium5_cm` |
|---|---|---|---|
| shape | front plane + sides, 6.87 x 3.27 m | low box at the rear, open front deck | **front plane from the nose to the roof** (55 deg), 7.4 x 3.6 m, longer roof |
| gear | eight interleaved, track 0.66 m | six on bogies, skirts | eight interleaved, bigger (0.92 m), **track 0.78 m**, shallow side plates |
| mount | narrow bolted pot | ball | **raised rounded collar with seven bolts, big pot (1.0 x 0.86 m)** |
| roof, stowage | hatches | rangefinder bar, low cupola | flat low hatches, **remote machine gun**; bins, links, rod tube, cable on the flanks, bins and twin exhausts at the rear |

## Measured shape (metres; the variants spec's stand-in `data_proposal`)

| Item | `gx_ax_medium5` | `gx_ax_medium5_cm` |
|---|---|---|
| hull plates nose to tail / with mudguards, hooks, exhausts | 7.36 / 7.83 | 7.40 / 7.88 |
| width | 3.38 (3.47 over the mudguards) | 3.60 (3.78 over the side plates) |
| roof / turret or casemate roof | 1.66 / 2.56 (cupola 2.80) | deck 1.90 / 2.50 |
| ring point y, z | 0.10, 1.66 | node origin 0.40, 1.90 |
| gun axis z / trunnion y / muzzle y | 2.12 / 1.35 / 6.55 | 1.95 (x +0.10) / 2.92 / 7.35 |
| wheels | 7 x 0.70, pitch 0.745 | 8 x 0.92, pitch 0.615 |
| track | 0.55 | 0.78 |

Game-camera exaggerations: gun tube r 0.12 -> 0.09, extractor r 0.168; casemate gun r 0.165 -> 0.108; machine gun barrels r 0.022.

## Designed parts

Everything is designed (`_doc` "DESIGNED" on the main pieces in the specs). Notable:

- **Flat wall facet** on the cast turret (y 0.12 to -1.30): the number and the spare links lie on one plane.
- **Mantlets belong to the turret nodes**; a gun brings only its sleeve. Noses are blunt (half width >= 0.4 m 10 cm behind the nose), so foreign mantlets
  sit on them. Trunnion to nose: 0.55 m (turret), 0.10 m (pot; its plain boss, r 0.145, 0.27 m). The pot's nose is closed: the ring and
  the dark bore round the gun belong to the casemate's own gun, so they never show behind another gun's narrow mantlet (Pz III).
- **Casemate split**: `Turret` holds the whole casemate shell (front plane, flanks, roof, rear wall), open below and at the joint with the tail
  (y -1.35), so neither the front plane nor the flank shows a worn seam; the tail's side plate continues it in one plane.
- Late-war fittings on the Adler: drum cupola, spare links, fuel cans, upright mufflers, convoy lamp, jack and tools.
- Unseen in any reference and simply plausible: Adler engine deck and rear plate, casemate roof layout and tail deck.

## Camo

No folds: the pattern is sized so the whole vehicle fits the palette's slot (the build stops when it doesn't). Patches are about 10 % larger across and
20 % larger along the hull than on `panther` / `tiger1` (UV per metre 0.072 / 0.065 against 0.078), along / across 0.91. `camo_wrap` unrolls the walls
from the roof outwards, so one pattern runs on over the flanks, the front corners, the mudguards, the turret's cheeks and the mantlet; left and right
differ (B433). Rear plates, tub sides and fittings on the roof keep the box projection.

The shared pattern `ger_late_patches` itself has straight checkerboard cuts along the hull (up to about 1 m, X-shaped corners). On the casemate
`camo_warp` bends the projection in gentle waves and `camo_reverse` turns the pattern end for end, so the long cuts are gone from its flanks, front plane
and roof (one crossing with an edge of about 30 cm is left, see Known limits); its big plates carry a 0.52 m grid of vertices for that (`grid`).

## Track

`build_track` in this module: the belt's corners lie midway between two links, so every cleat stands on a straight segment with its whole foot
(the shared builder cuts the belt coarser than the links; up to 5 cm of air at the bends). Links, UVs and spec keys as before.

## Edge wear

Part key `no_wear` (small blocks) and all wheel bolts: their facets lie 0.15 mm apart, so the bake finds no sharp edge there and paints no pale squares
or dashes. The bake configs also ask for thinner, softer wear than the default.

## Build and bake

```bash
python3 assets/source/tanks/gen_gx_t5_axis_medium.py        # writes specs/gx_ax_medium5{,_cm}{,_variants}.json
for id in gx_ax_medium5 gx_ax_medium5_cm; do
  blender -b --factory-startup -P assets/source/tanks/build_gx_t5_axis_medium.py -- --spec assets/source/tanks/specs/$id.json --out assets/models/tanks/$id.glb
  blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank $id --device CUDA --gpu-lock --gpu-min-free-mib 4096 --work <scratch> --rebuild-input
done
tools/tank_texture_imports.sh gx_ax_medium5 gx_ax_medium5_cm && godot --headless --path . --import
```

## Checks (last bake, 2026-12-22 evening)

| Check | `gx_ax_medium5` | `gx_ax_medium5_cm` |
|---|---|---|
| Rebuild twice, `cmp` | byte-identical | byte-identical |
| Triangles, baked glb (ceiling 17k, target ~15k) | 16,280: Hull 3706, Turret 3294, Gun 540, tracks 2x1240, wheels 2x3130 | 16,350: 3456 / 3566 / 708 / 2x802 / 2x3508 |
| `check_attached.py` | FAIL 0, FREE 0, markings 0 FAIL, WARN 16, 24 stand-offs | FAIL 0, FREE 0, markings 0 FAIL, WARN 29, 26 stand-offs (2 and 7 of them only declare parts let into a plate) |
| `check_loose_parts.py` | exit 0, nothing hanging, no part held only by a gap | exit 0, the same |
| Track cleats to belt, largest gap | 0.0 cm (round 1: 4.8) | 0.1 cm (round 1: 2.7) |
| Bake (2026-12-22, `texture_bake.py` at 8f068a2) | no out-of-memory line, `bake_health.py` ok, `check_bake_uv.py` exit 0 | the same |
| Islands, density, albedo median (panther 116,99,62) | 2778, 116 px/m, 112,97,61 | 2532, 119 px/m, 115,99,58 (medians: bake of round 2) |
| `check_textures.gd` | 0 failures | 0 failures |
| `check_weathering.gd`, mean alpha hull / turret / gun | 0.81 / 0.94 / 0.94 | 0.75 / 0.92 / 0.92 |
| Shortest muzzle margin (pz2 gun); tiger1 mantlet k | 0.42 m; 0.85 | 0.70 m; 0.87 |

`GarageBuilder` + `GarageFit`, limits of `test_garage_seams.gd`: 82 combinations, 0 failures, no slide (our hull x every Axis turret, our turret and our
casemate x every allowed gun, our gun x every allowed turret and seven casemates; T0-T4 pieces). Every allowed Axis gun T0-T5 was also looked at on
the casemate from the front and the side: no pot rim or bore shows, no slit of air.

## Known limits

- Camo changes at the edge between deck and rear plate (box projection there).
- Own turret and hull share the same patches; the turret separates from the hull by the dark undercut and the darker deck.
- Adler: two patches meet in an X-shaped corner on the left turret cheek and at the left front corner (the shared pattern, see Camo).
- Casemate, left flank ahead of the number: four patches meet at one point, with an edge of about 30 cm that is only slightly curved.
- The casemate has no cast grain (a `front_m` band would cover the rolled front plate as well).

## Critique log

- Round 1: built, baked, checked; critic pending. Own look at the first bakes, fixed before the critic: a worn seam along the roof (edge of the hidden
  body just under it), a heart-shaped camo fold on the glacis, chipped rims on the mantlet ports and pale facet lines on the casemate's collar and pot,
  small roof blocks in camo (now plain), edge wear narrower than the default.
- Critic round 1, `gx_ax_medium5`: identity yes, style yes, fix round. Fixed: mirrored camo figures on the front corners and the camo break beside the
  mantlet (new projection), track cleats off the belt (4.8 cm -> 0), ragged wheel bolts and dashes on bin, sight and deck step, two empty rails on the
  right mudguard. With them: swing arms of wheels 4 and 5 (1.7 cm off the hull), mantlet ports, basket rails, lamp guards, tow hooks.
  Left (backlog): paper-thin rear mudguards, shallow sprocket teeth. Taste for David: fume extractor in gun colour or dark.
- Critic round 1, `gx_ax_medium5_cm`: identity yes, style mostly, fix round. Fixed: straight camo cut on the right flank and the roof, pot nose showing
  through the Pz III mantlets, flat road wheels (deep dish, dark rim step, 16 flat rim bolts), closed muzzle and proud brake ports, pale exhaust ends,
  angular tow cable. Not fixed: clean casemate corners (tried, no wear came out of the bake, see Known limits). With them: cleats, camo folds, side plates hung
  from the hull tub, exhaust pipes and straps, rear shackles. Taste for David: large pale collar bolts, tall exhaust pipes.
- Critic round 2: both cleared (backlog: `BUGS.md`).
- Last attachment batch (no gap left, also below 6 mm): casemate swing arms 1.4 cm into the hull and joined to their wheels by axle stubs, spare links on
  the front plate 7-9 mm into it; tank tail lamps 8 mm and access plate 10 cm into the rear plate (visible faces unchanged). The casemate's shell and
  tail have their bevel with the thin pale line again.

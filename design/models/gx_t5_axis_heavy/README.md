# gx_t5_axis_heavy: Axis super-heavy garage pieces, tier 5 (super-heavy tank, twin heavy gun, howitzer, super-heavy casemate)

- Date: 2026-12-22 (round 2)
- Made by: modeller group `gx_t5_axis_heavy`, task garage-t5
- What: garage-only cosmetic models for the [modular garage](../../specs/modular_garage.md) tier 5, **all DESIGNED by the game**
  ([ADR 0017](../../decisions/0017-reference-driven-tank-models.md) designed parts, [ADR 0067](../../decisions/0067-garage-only-game-design-models.md),
  [ADR 0071](../../decisions/0071-garage-t4-game-design-models.md)). Looks picked by David on 2026-12-22: sheet 03 **B** and sheet 08 **A**.
  No sim, data, roster or match change; no existing model file changed.
- Inspiration (named once, not in ids, data or specs): the Panzer VIII Maus; the casemate on its hull is fiction (a fixed
  casemate was only discussed in 1944, no drawing survives).
- Licence: own work (CC BY 4.0 like the other tank models, the `gx_*` row in `CREDITS.md`).
- Status: final critic passed for tank, howitzer and casemate (2026-12-22); live in the garage, David's look pending (A72).

| Id / part | Garage slot (Axis) | Display name |
|---|---|---|
| `gx_ax_heavy5` `Hull`, `Turret` | hull heavy T5, turret heavy T5 | Behemoth heavy (game design) |
| `gx_ax_heavy5` `Gun` | gun heavy T5 | Behemoth great gun (game design) |
| `gx_ax_heavy5_variants.glb` `Gun_gx_how_ax5` (+ `Muzzle_gx_how_ax5`) | gun howitzer T5 | Behemoth howitzer (game design) |
| `gx_ax_heavy5_cm` | casemate heavy T5 | Behemoth casemate (game design) |

Files: `assets/models/tanks/<id>.glb` (+ `.import`), `assets/textures/tanks/<id>/`, specs `assets/source/tanks/specs/<id>.json` and
`<id>_variants.json` (**generated** by `make_gx_t5_axis_heavy_specs.py`: edit that file), bake `assets/source/tanks/bake/<id>.json`, builder
`assets/source/tanks/build_gx_t5_axis_heavy.py`.

## References (eyes only, never in the repo)

| Photo | Author, licence | Used for |
|---|---|---|
| [Maus 2025.jpg](https://commons.wikimedia.org/wiki/File:Maus_2025.jpg) | DokiDotto, CC0 | nose, wall chamfers, turret front, mantlet, second gun |
| [Pz.Kpfw VIII Maus in the Kubinka Museum](https://commons.wikimedia.org/wiki/File:Pz.Kpfw_VIII_Maus_in_the_Kubinka_Museum.JPG) | Alf van Beem, public domain | tail, tracks, turret rear, hull / turret proportions |

Overall sizes from the task's checked facts (hull 9.03 x 3.70 m, height 3.63 m). There is no scale drawing, so no overlay check. The
split of the height and the turret widths come from a camera fit on the rear photo (scratch `photo_solve.py`; reading error up to about
20 px, so roughly +-6 cm after scaling to the known total height). They differ from the chosen illustration (hull roof 2.30, turret
1.73 / 1.14 m half width): the photo wins.

## Sizes (m)

| | T4 `gx_ax_heavy4` | **T5 `gx_ax_heavy5`** |
|---|---|---|
| hull length / width / roof | 7.0 / 3.80 / 2.02 | **9.03 / 3.70 / 2.14** (with the drop tank 9.6 long) |
| turret ring | y +0.35 | **y -1.45** (rear) |
| turret above the ring | 0.86 | **1.49** (total 3.63 without cupola) |
| turret half width foot / roof | 1.30 / 0.97 | 1.60 / 0.96, rear leaning 30 deg |
| wheels | 9 big overlapping | **12 axles of small wheels a side in two rows (6 bogies), lower half visible** |
| track | 0.80 wide | **1.10 wide**, tub 1.20 between |
| casemate roof / gun tip | 2.97 / 6.9 | **3.56 / 6.90** |

Small exaggerations for the game camera: the long tube is about 20 % thicker than life and ends 0.15 m further out (overall 10.35
against 10.1-10.2 m); spare links, cables and the cupola gun are drawn a little heavy.

## Designed parts and deviations

- Tank, from 03 B: cupola with roof machine gun, spare links (nose, turret sides), stowage bin, drop tank, heavy tow cables, travel lock.
  - The **travel lock is folded** on the glacis: a standing one would hit the lower guns of other tiers.
  - The **stowage bin is lower** than in 03 B so that the round port plug (a must-have of the brief) stays visible above it.
- Casemate, from 08 A: position and slopes of the chosen sheet, bolted collar plate, cast mantlet, two-leaf rear door, rear roof hatch, no muzzle
  brake (only a plain narrow band). Its foot follows the deck edge (half width 1.70), flush with the wall chamfer. The travel lock is folded on the
  glacis as on the tank (08 A: upright): an upright one stood in the way of its own turning gun.
- **Mantlet mouth (both models):** a stepped, slightly domed cast cover in the base colour with a dark hole of r 0.10. Small guns show a thin dark
  gap there; large guns hide the cover.
- **Gun root of the tank (photo):** a cast chin runs from the mouth ring's lower edge back into the rolled turret front; ring and chin are plain base colour
  like the gun.
- **Nose (both, photo):** the centre plate starts at the crease and leans back further than the lower plates, so the recess around the towing eye is
  open up to the glacis edge.
- Other differences from the chosen sheets (03 B, 08 A), all small:
  - camo: the house pattern `ger_late_patches` (winding green bands, brown patches) as on every Axis garage tank, in its muted tones; 03 B has wide
    regular vertical stripes of all three colours in brighter tones. 08 A's loose patches are close to ours;
  - guns: narrower, spaced bands, a darker base and a dark plain muzzle band (03 B: bands of equal width, pale muzzle; 08 A: camo patches);
  - turret narrower and higher over a lower hull (photo, see References); overall length 10.35 m against 10.1-10.2 m;
  - hull walls: two vertical weld joints in place of the horizontal seam, no row of small bolts along the top edge (spent on the gun bands);
  - no shackles on the tank's tail (the casemate has them).
- **Second gun: part of `Gun`, not of `Turret`.** In the turret it would stand in the way of every other gun's mantlet and count as the
  turret's front, in which short howitzers disappear. In the gun it travels with the pair in one cast saddle.
- The long tube runs 0.9 m back into the turret. Reason: GarageFit narrows everything wide in the rear 0.9 m of a gun; with the stub the second
  gun lies in front of that zone and is never squeezed (without it: k 0.50-0.77 on five mounts and a crushed second barrel).
- Howitzer: cast ball r 0.46, stepped tube r 0.335 -> 0.265 with three rings r 0.40, plain muzzle ring, 1.82 m. T4: 2.72 m with a two-chamber brake.
- Designed (no photo): deck and roof layout, engine deck plates, everything under the walls, casemate superstructure.

## Camo without mirrors

Pattern `ger_late_patches`, `camo_scale` 1.3 as T4. The T4 recipe folds the pattern at the slot edge, which leaves mirror motifs on long flanks
(B433). Here each big plate has its own place in the camo slot (`camo_map`); the 9 m walls are three segments that meet at the two vertical
weld joints (y -1.85 / +1.65), at places searched so that the colours match along the joint (5.8 % of the joint length differs, both joints
together). Left and right walls use different places. The chamfers round the walls are unfolded into the wall's plane (`wrap`), so the pattern runs over
the edge. The casemate's front plate, its two canted corner plates and the collar plate share one place (`hinge`, `zone`). Places also avoid the
pattern's own straight kinks (`Pattern.kinks`), which look like cuts. The rolled turret front, the mantlet on it and the roof edge up to the weld seam share one place and use the
arc length at the nearest point of the roll, so patches run on over the casting's edges. Undersides are plain.

**Guns:** the hull pattern stays off them, because at the game camera (heading 150) it broke the gun up over the glacis. The two long guns carry
three pairs of narrow brown and green bands as on the chosen sheets, cut into the tube as palette faces (`bands` in the spec, `paint_bands` in
the builder). Base colour covers more than half of the tube, everything on the gun is a value step darker than the hull (vertex shade 0.58),
and the muzzle ends in a plain dark band with a real bore. The howitzer and the second gun are plain.

## Checks (round 2)

| | `gx_ax_heavy5` | `gx_ax_heavy5_variants` | `gx_ax_heavy5_cm` |
|---|---|---|---|
| triangles (final glb; the builder's own count is about 200 higher, its markings are painted in by the bake) | 15,833 (Hull 5,797, Turret 4,058, Gun 1,230, each track 934, each wheel set 1,440) | 1,452 | 13,237 (Hull 4,861, Turret 2,732, Gun 896, tracks / wheels same) |
| bake | GPU, no memory line, health `ok`, peak 1,212 MiB | with the tank | CPU, no memory line, health `ok` |
| `check_bake_uv.py` | OK, 0 faces off | OK, 0 faces off | OK, 0 faces off |

- Builder output is byte-identical when built twice.
- `check_loose_parts.py`: 0 hanging on all; `END` lines only for the antennas and the roof machine gun's barrel. `near.sh` (contacts of 0.3-6 mm): 0 on both. Both ends of every rod (lock, cables, rails, lamp guard, MG post) overlap their support by at least 1 cm.
- Tracks: 170 of 170 cleats seated, largest gap 0.0 cm.
- Folded travel lock and deck against the guns: the casemate's own gun clears the hull by at least 20.6 cm over +-12 deg and -3 to +5 deg; 24
  compatible guns at 0 deg clear both hulls (smallest 8.4 cm: the T5 howitzer over a hatch handle of the casemate).
- Side views of 66 gun mounts on the final models: no see-through gap.
- `check_attached.py --focus`: 0 FAIL, 0 FREE. The four wall access plates are declared stand-offs although they are sunk 6 mm into the wall over their
  whole area: the wall has no inner face, so the check's ray finds the hull tub 1.2 m further in. `check_textures.gd`: 0 failures on both ids. Camo along / across ratio 1.00 on both.
- Garage check through `GarageBuilder` + `GarageFit`, 105 combinations (hull x T0-T4 turrets, turret on older hulls, 24 guns on turret and
  casemate, both T5 guns on older turrets and casemates): **0 failures**, largest distance 2.0 cm. Mantlets scaled down: Tiger I gun 0.92 on
  the turret and 0.50 in the casemate, Pz III gun 0.56 and the T3 autocannon 0.50 in the casemate.

## Rebuild

```bash
python3 assets/source/tanks/make_gx_t5_axis_heavy_specs.py
B="blender -b --factory-startup -P assets/source/tanks/build_gx_t5_axis_heavy.py --"
$B --spec assets/source/tanks/specs/gx_ax_heavy5.json --out assets/models/tanks/gx_ax_heavy5.glb
$B --spec assets/source/tanks/specs/gx_ax_heavy5.json --variants assets/source/tanks/specs/gx_ax_heavy5_variants.json --out assets/models/tanks/gx_ax_heavy5_variants.glb
$B --spec assets/source/tanks/specs/gx_ax_heavy5_cm.json --out assets/models/tanks/gx_ax_heavy5_cm.glb
# then bake each id (one GPU job at a time) and import:
blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank gx_ax_heavy5 --device CUDA
blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank gx_ax_heavy5_cm --device CPU
tools/tank_texture_imports.sh gx_ax_heavy5 gx_ax_heavy5_cm && godot --headless --path . --import
```

After a bake the log must hold no "out of memory" line: the GPU version of the casemate bake ran out of memory twice and still printed DONE,
with damaged maps. The casemate's final maps are therefore a CPU bake, made on the offload server. **Bake and export on the same machine:** the UV
unwrap came out differently on the server and here, so a glb exported here from the server's passes had about 2,000 faces on wrong texels, although
the maps looked the same. The final glb was exported on the server and tested against the passes.

Both final bakes used `texture_bake.py` with the GPU memory guard (sha256 `65aa1935cb6f9df1...`).

When other builders run at the same time set `GX_TEX_DIR` to a private folder: every builder rewrites the shared `palette.png`, and a
half-written one was embedded once in a draft.

## Critique log

- Round 1, casemate (critic: identity yes, style mostly, fix round). Fixed: camo cut beside the collar plate; block strip on the wall chamfers; travel
  lock in the way of the turning gun, its struts ending in the air; flat black mantlet mouth behind small guns; straight cuts on the rear plate; nose
  recess. Left: the Tiger I gun's flat mantlet on the round mouth; camo edges stepped at close range (palette resolution, as T4). Taste for David:
  flank and gun camo character.
- Round 1, tank: not shown to a critic; the same faults (chamfer strip, mantlet mouth, nose) fixed first, plus cuts on the drop tank and one wear
  mark on the turret casting.
- Both, from the orchestrator's check: 86 of 162 track cleats stood up to 4.4 cm off the belt at the bends. The belt now bends between the links, so
  every cleat lies on a flat piece (170 of 170 seated).
- Tank, critic round 1 (identity yes, style mostly, fix round; howitzer ready). Fixed: air behind the gun mouth ring (chin); patchwork on the turret front and
  along the mantlet's top edge; stiff rod instead of the rear port's chain (now links from the plug's hub down to a lug); hinge pins on the folded travel lock (casemate too).
  Left (S4): straight camo cuts in the middle of the glacis (unchanged: the stricter place search returned the same place; the casemate's glacis place looks clean and would do), gap
  under the turret a little high, straight cuts on the bin side, stepped camo edges. Taste for David: camo and gun band character, folded lock, plain howitzer.
- Casemate, critic round 2: passed, nothing to fix. Left (S4): a few straight camo edges, glacis edge not cut back, Tiger I gun's flat mantlet.
- Last attachment batch (both): wall access plates and the angled tail bracket sunk into their plates; tank: cupola vision blocks sunk into their housings.

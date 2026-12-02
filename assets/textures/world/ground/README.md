# World ground textures (task map-assets)

Tiling 1024² PNGs for the terrain shader: `<name>_albedo.png` (sRGB), `<name>_normal.png` (OpenGL / +Y green, as
Godot wants), `<name>_rough.png` (grey). Built from the raw CC0 downloads in `/data/art/cache/` by
`assets/source/world/ground/grade_ground.py` (deterministic; rerun it after changing a grade). Credits: one row
per source in `CREDITS.md`.

## Grading (all materials)

Rule: muted, slightly desaturated, mid-dark values, low contrast, so the ground never competes with the tanks;
realistic Normandy summer 1944, a little darker / cooler than the units. Every step keeps the tiling (FFT blur
with wrap-around):

1. **Flatten** the low frequencies (albedo and normal slopes, blur σ = 1/10 of the tile, amount `flatten`): big
   blotches and bumps are what makes tiling visible from the game camera; large-scale variation comes from
   `macro_noise.png` in the shader instead.
2. **Desaturate** the detail around its luminance (`sat`).
3. **Move the mean** to a target sRGB colour (multiplicative per channel).
4. **Compress the detail contrast** around that mean (`contrast`; albedo std ends at ~0.02-0.04).
5. Normal xy scaled by `normal` and renormalised; roughness re-centred on a target with a spread factor.

| Name | Source (CC0) | Original | Target mean sRGB | contrast / sat / flatten / normal | Rough | Tile (m) |
|---|---|---|---|---|---|---|
| `grass` (meadow, base ground) | [Grass 004](https://ambientcg.com/view?id=Grass004), Lennart Demes (ambientCG) | 1K PNG, 1.4 m | 0.29 0.345 0.21 | 0.42 / 0.6 / 0.85 / 0.45 | 0.92 | 3 |
| `field` (tilled soil) | [Farm Soil](https://polyhaven.com/a/farm_soil), Amal Kumar (Poly Haven) | 1k PNG, 2 m | 0.335 0.275 0.205 | 0.6 / 0.6 / 0.85 / 0.7 | 0.9 | 4 |
| `dirt` (worn track) | [Dirt](https://polyhaven.com/a/dirt), Charlotte Baglioni (Poly Haven) | 1k PNG, 2 m | 0.41 0.355 0.275 | 0.6 / 0.6 / 0.8 / 0.6 | 0.88 | 3 |
| `mud` (wet, fords, banks) | [Brown Mud 02](https://polyhaven.com/a/brown_mud_02), Rob Tuytel (Poly Haven) | 1k PNG, 1.3 m | 0.255 0.22 0.16 | 0.55 / 0.6 / 0.8 / 0.6 | 0.55 (wet) | 3 |
| `road` (dirt road with stones) | [Rocky Trail](https://polyhaven.com/a/rocky_trail), Amal Kumar (Poly Haven) | 1k PNG, 2 m | 0.48 0.45 0.37 | 0.5 / 0.55 / 0.8 / 0.55 | 0.85 | 4 |
| `forest_floor` (leaves, twigs) | [Forest Leaves 02](https://polyhaven.com/a/forest_leaves_02), Rob Tuytel (Poly Haven) | 1k PNG, 3 m | 0.235 0.225 0.155 | 0.5 / 0.6 / 0.8 / 0.5 | 0.9 | 4 |
| `rock` (cliff faces, triplanar) | [Rock 023](https://ambientcg.com/view?id=Rock023), Lennart Demes (ambientCG) | 1K PNG | 0.44 0.43 0.39 (grey limestone) | 0.5 / 0.5 / 0.9 / 0.45 | 0.85 | 10 |
| `yard` (village packed earth / gravel) | [Gravel Ground 01](https://polyhaven.com/a/gravel_ground_01), Rob Tuytel (Poly Haven) | 1k PNG, 3 m | 0.43 0.405 0.35 | 0.45 / 0.55 / 0.95 / 0.35 | 0.85 | 5 |

Tile = suggested metres per texture repeat. At the default zoom (2560x1440) the ground is ~16 px/m, at the close zoom
~44 px/m, so 1k is ample (64-340 texels/m); 2k is not needed.

## Own work

- `macro_noise.png` (512², grey, mean 0.5, ±~0.25): tiling low-frequency noise (2-12 cycles per tile, 1/f^1.2), for
  breaking up repetition; suggested one repeat per ~150-250 m, used as a brightness / blend modulation
  (e.g. `albedo *= mix(0.85, 1.15, n)` and to vary blend edges). Its second use: sample it at a second scale.
- `../water/water_noise.png` (512², grey) + `../water/water_normal.png` (512², OpenGL): tiling small wind ripples
  (6-48 cycles per tile, slightly stretched along one axis), suggested 8-12 m per repeat, two layers scrolling in
  different directions.

All built by `grade_ground.py` (numpy FFT-filtered seeded noise).

## Known limits

- `rock` has recognisable crack shapes that repeat when seen flat from above; it is meant for vertical cliff faces
  (triplanar); vary it with `macro_noise` and avoid using it as flat ground.
- `yard` shows a faint repeat at 5 m when tiled over a large area; fine for village patches, use macro noise.
- `field` is plain tilled soil (Poly Haven's `farm_furrows` was tried: its furrow blocks make a hard grid when
  tiled). Rows / furrows, if wanted, are better done in the shader (a stripe along the field's long axis).
- `grass` is close in value to the US olive drab; the M4 still separates by its shape, outline and shadow, but
  check it in game.

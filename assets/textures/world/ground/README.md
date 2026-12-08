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

## hd set (the default ground since 2026-12-08)

Approved by David 2026-12-08 (cliffs A + ground C, A53): `data/view/world.json` uses this set; the 1K set above stays for the `today` look preset.

David's feedback: roads / ground "really low texture", cliffs not natural enough. A second, switchable set of the same
materials, `<name>_hd_albedo.png` / `<name>_hd_normal.png` (2048², same conventions as above, no `_rough.png`:
roughness comes from the data as before), built by the same `grade_ground.py` (`python3 assets/source/world/ground/grade_ground.py hd`;
`--rough` also writes the unused rough maps). The 1K set is untouched and rebuilds byte-identical.

**What the study found:** at the game camera the ground is minified hard (3 m tile = 48 px at 16 px/m, 132 px at
44 px/m; the 1K files already hold 340 texels/m), so 2K alone adds almost nothing visible; the mipmaps average the
fine grain away. What makes ground "read as textured" is contrast in the 5-30 cm band and a lighter flatten. The hd grade
therefore (changes against the table above, applied in this order, all tiling-safe):

1. flatten 0.45-0.6 (was 0.8-0.95);
2. `eq` 0.7 (rock2 0.9): local-contrast evening (detail divided by its local std, blurred 1/8 tile, ^0.7, clamp 0.5-2.5x): hides the blotches that make the repeat visible once the flatten is lighter;
3. `mid` 1.2-2.5: extra gain on the band between σ = tile/64 and tile/10 (≈ 5-30 cm for a 3 m tile): the part that survives mipmapping;
4. sat 0.55-0.65, mean moved to the **same target colours as the 1K set** (road2 0.47 0.44 0.36, rock2 0.44 0.425 0.375);
5. `soft` 2.2: soft-clip (tanh) of outliers at 2.2σ (a single bright stone is what shows the tiling);
6. contrast 0.5-0.8 (was 0.4-0.6), plus `detail` 0.3-0.5 unsharp (visible only at the close zoom);
7. normals: flatten as above, same `mid` / `eq`, strength 0.65-1.0 (was 0.35-0.7), mean slope removed (no tilted ground).

Measured luminance std of the tile as seen on screen (16 px/m / 44 px/m, light from the NW), today -> hd: grass .007 / .015 -> .016 / .025;
field .017 / .025 -> .023 / .032; dirt .007 / .011 -> .018 / .022; mud .018 / .024 -> .029 / .034; road .024 / .040 -> .035 / .053;
forest_floor .015 / .024 -> .023 / .031; yard .012 / .017 -> .021 / .025; rock .035 / .044 -> .056 / .066.
Albedo std per tile 0.03-0.065 (1K: 0.02-0.04): still muted, nowhere near the tanks' contrast.

| Name | Source (CC0) | Target mean sRGB | contrast / sat / flatten / normal | Tile (m) | PNG MB (alb + nrm) |
|---|---|---|---|---|---|
| `grass_hd` | Grass 004, 2K | 0.29 0.345 0.21 | 0.6 / 0.65 / 0.5 / 0.75 (mid 2.5) | 3 | 7.2 + 10.6 |
| `field_hd` | Farm Soil, 2k | 0.335 0.275 0.205 | 0.65 / 0.65 / 0.5 / 1.0 (mid 1.2) | 4 | 5.6 + 10.6 |
| `dirt_hd` | Dirt, 2k | 0.41 0.355 0.275 | 0.8 / 0.65 / 0.45 / 0.9 (mid 2.0) | 3 | 6.8 + 9.1 |
| `mud_hd` | Brown Mud 02, 2k | 0.255 0.22 0.16 | 0.55 / 0.65 / 0.45 / 0.9 (mid 1.2) | 3 | 5.2 + 8.8 |
| `road_hd` | Rocky Trail, 2k | 0.48 0.45 0.37 | 0.55 / 0.6 / 0.45 / 0.85 (mid 1.2) | 4 | 7.2 + 10.1 |
| `forest_floor_hd` | Forest Leaves 02, 2k | 0.235 0.225 0.155 | 0.55 / 0.65 / 0.45 / 0.8 (mid 1.2) | 4 | 6.8 + 10.5 |
| `yard_hd` | Gravel Ground 01, 2k | 0.43 0.405 0.35 | 0.5 / 0.6 / 0.6 / 0.65 (mid 1.8) | 5 | 8.2 + 8.7 |
| `rock_hd` | Rock 023, 2K | 0.44 0.43 0.39 | 0.6 / 0.55 / 0.6 / 0.8 (mid 1.2) | 10 | 6.3 + 7.8 |
| `road2_hd` (alternative road) | [Park Dirt](https://polyhaven.com/a/park_dirt), Christopher Melani (Poly Haven), 2k, 3 m real size | 0.47 0.44 0.36 | 0.55 / 0.55 / 0.5 / 1.0 (mid 2.0) | 3 | 9.0 + 10.0 |
| `rock2_hd` (second cliff rock) | [Cliff Side](https://polyhaven.com/a/cliff_side), James Ray Cock / Dario Barresi / Jenelle van Heerden (Poly Haven), 2k, 1.8 m | 0.44 0.425 0.375 | 0.45 / 0.45 / 0.6 / 0.8 (mid 1.2, eq 0.9) | 10-12 | 5.7 + 7.0 |

- `road2_hd`: packed earth with a fine stone speckle at its true size (3 m tile = 3 m of ground, no magnification).
  `road_hd` (Rocky Trail) keeps the larger visible stones and is the "stonier" track; tyre ruts are not in either, they
  want a shader stripe or decals. Tried and dropped: Grass Path 3 (1 m source, goes blobby at 3-4 m and shows diagonal
  streak repeats), Dirt Aerial 02 / 03 (20 / 25 m sources, a 4 m tile cuts out a patterned crop), Dirt Floor (too sandy).
- `rock2_hd`: horizontally layered limestone with ochre staining, no long crack lines (Rock 023's repeat is the
  crack shapes). Meant triplanar on vertical faces (strata stay horizontal); at 8-10 m per repeat a grid is still visible
  from far, so use 12 m or vary with `macro_noise`. Tried and dropped: Rock Face 03 (one big Y crack that repeats), Worn
  Rock Natural 01 (too smooth).
- `detail_normal.png` (1024², own seeded noise, OpenGL, mean slope 0): grain, medium lumps and ~600 pebble domes,
  meant at ~0.7-1 m per repeat on top of any layer. Honest limit: at 44 px/m that repeat is 35 px and the bumps are
  below a pixel, so it only shows when the camera is closer (> ~100 px/m), at grazing light or in specular; use it
  with an extra-fine layer or at 2-3 m per repeat if it should show at the close zoom.
- Import: `tools/ground_texture_imports.sh` covers `*_hd_*` and `detail_normal.png` (albedo BC7, normal BC5, mipmaps).
  VRAM, compressed + mips: 5.33 MB per 2048² map, 10.7 MB per material (1K: 2.67 MB); the whole hd set (8 + road2 + rock2)
  ~107 MB against ~21 MB today; `detail_normal` 1.33 MB. Repo size of the hd PNGs: ~154 MB (LFS) against 29 MB today.
  If the terrain shader packs the layers into one `Texture2DArray`, all layers must share one size.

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

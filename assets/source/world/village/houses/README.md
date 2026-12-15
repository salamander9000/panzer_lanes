# Village kit r2: houses (part `village_houses`)

Task `village-kit-r2`. Four new Normandy village houses and their broken states, built by our own headless Blender
builder. Binding contract (ids, sizes, axes, broken conventions): `/data/art/work/panzer_lanes/village_r2/kit_contract.md`
(v1); the world-kit rules: [../../README.md](../../README.md); palette: [../palette.md](../palette.md).

| id | what | W x D x H (m) | rd / rh | tris intact / broken |
|---|---|---|---|---|
| `vk_house_stone_cottage` | 1.5-storey granite cottage, raised stone gable parapets with an apex chimney each, slate roof 44 deg, two gabled stone dormers, sage shutters, bench | 11.0 x 7.5 x 7.0 | 3.0 / 3.5 | see `manifest_part.json` |
| `vk_house_plaster_farm` | 2-storey ochre lime-plastered farmhouse, 5 bays, hipped terracotta roof 30 deg, two ridge chimneys, two hipped dormers, quoins / surrounds, louvred grey-blue shutters, door hood | 13.0 x 8.5 x 8.5 | 3.2 / 4.0 | |
| `vk_house_halftimber` | colombage house turned gable-to-street (ridge along Z, the only one), brick ground floor, jettied close-studded gable, mossy tile roof 45 deg, brick chimney through the west slope, tarred-board lean-to | 11.0 x 8.0 x 8.0 | 3.0 / 3.5 | |
| `vk_inn_landmark` | "Café · Hôtel de la Poste" (generic lettering of our own): pale limestone, slate mansard with dormers, end-wall parapets with wide chimney stacks, oxblood shopfront, sign band, striped awning, French windows with balconettes | 14.0 x 10.0 x 11.0 | 3.4 / 4.5 | |

Each house ships `<id>.glb`, `<id>_broken_xn.glb` (remnant strip at the -X gable end) and `<id>_broken_xp.glb` (its
mirror, remnant at +X, same UV islands). Silhouettes differ by roof type (parapet gable / hip / gable-to-street /
mansard), height, chimney placement (apex stacks / ridge pair / slope stack / end-wall stacks) and dormer type
(stone gabled / hipped / none / pedimented).

## Files

| File | What |
|---|---|
| `specs/houses.json` | source of truth: atlas, bake grade, roles, surfaces (the palette entries copied unchanged + `_ours` extras: awning stripes, sign board, window-box flowers, louvred shutters), one entry per house (key dimensions, facade items, `ruin` layout of the broken state, `_doc`) |
| `vk_parts.py` | parts: windows (surround, panes, curtains, shutters, window box, balconette), doors, chimneys, gabled / hipped dormers, timber-frame members, broken walls with holes (`ruin_wall`), jagged profiles, X mirror |
| `houses.py` | the four builders + the shared broken-state builder `ruin` |
| `build_houses.py` | Blender entry: builds, CHECK / TRIS / ATLAS lines, writes the 12 glbs and `manifest_part.json` (runs without Blender with `--no-export` for the checks) |
| `bake_houses.py` | Cycles bake of the one atlas (copy of the buildings bake + patterns louvre / stripes / flowers / sign) |
| `make_sign.py`, `sign_inn.png` | the sign-band lettering mask (PIL, DejaVu Serif Bold) |
| `write_imports.py` | `.glb.import` (material -> shared `.tres`, tangents, LODs) and the atlas `.png.import` files |
| `check_houses.gd` | Godot check of the imported scenes |
| `render_houses.py`, `compose_houses.py` | review renders (Cycles, approval / in-game light, data game camera) and sheets |
| `preview_houses.py` | quick Workbench preview with flat tints (geometry rounds, scratch output) |

Geometry helpers `geom.py`, `parts.py`, `atlas.py` are imported read-only from `../../buildings/`.

## Rebuild (from the worktree root)

```bash
python3 assets/source/world/village/houses/make_sign.py            # only when the lettering changes
blender -b --factory-startup -P assets/source/world/village/houses/build_houses.py           # glbs + manifest, CHECK lines
flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/world/village/houses/bake_houses.py
python3 assets/source/world/village/houses/write_imports.py                                   # only when an asset is added
flock /tmp/opencode/pl-village-godot.lock godot --headless --path . --import
flock /tmp/opencode/pl-village-godot.lock godot --headless --path . --script res://assets/source/world/village/houses/check_houses.gd
flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/world/village/houses/render_houses.py -- --out <dir>
python3 assets/source/world/village/houses/compose_houses.py <dir> <review dir>
```

Any geometry change moves the atlas UVs: rebuild AND rebake. Two builds give byte-identical glbs (sha256 printed).

## Contract as built

- Root node `<id>` with extras `prop_id`, `fit: stretch`, `footprint_m`, `height_m`, `blocks: high`, `tris`, `kit:
  village_r2`, `part`, `front_axis: +Z`, `origin: footprint_center_ground`, `units`; intact: `broken {xn, xp}`,
  `remnant_box {xn, xp}`; broken: `variant: broken`, `broken_of`, `remnant_side`, `remnant_box {center [x, z], size
  [rd, D - 0.3], height_m: rh}`, `blocks: remnant`. Children: `Body` and, on the intact glbs, the animation nodes (`roof_*`, `beam_*`, see [../README.md](../README.md)), all
  with material `world_village_houses`.
- Intact: every vertex inside the footprint box and under `height_m` (walls 0.3 m inside the box on the eave sides,
  0.15 m on the parapet / end-wall gables). Broken: same footprint / height extras; the ruin stays under `rh`, its
  standing parts (> 0.35 m) only inside the remnant box; elsewhere a dusty floor with burnt patches, broken footings
  (<= 0.32 m) with breaches, flat debris and charred beams (all <= 0.35 m, builder CHECK and Godot check).
- Front (door, shopfront) faces Blender -Y = Godot +Z.

## Deviations from the palette

The roof and ridge tints were darkened in `specs/houses.json` (the palette value is kept as `_palette_tint`):
slate x0.86, slate_dark x0.88, tile_mossy x0.90; terracotta_a (farm) re-toned to (90, 40, 22) at saturation 1.0. Baked
in the in-game light, the palette roofs came out as L 91-109 at the game camera, as light as the walls, and the
terracotta dusty pink. They are now L 77-90 against ground L 126. vk_rubble_dust x0.90 (ruin floor L 130 -> 122). Own surfaces (`_ours`): `vk_awning`, `vk_sign_board`, `vk_flowers`, `vk_shutter_louvre_*`.

## Texture sources

Poly Haven, CC0 (bake inputs only, raw files in `/data/art/cache/polyhaven/<id>/`; authors in `../palette.md`):
old_stone_wall, castle_wall_varriation, white_rough_plaster, worn_mossy_plasterwall, red_brick_03, clay_roof_tiles_03,
roof_07, roof_slates_02, grey_roof_tiles, concrete_wall_003, weathered_planks, dark_planks, blue_painted_planks,
green_rough_planks, hessian_230, rubble, concrete_debris. Lettering: DejaVu Serif Bold (free font licence) rasterised.

## Critique log

- **Round 1 critic** (`/data/art/work/panzer_lanes/village_r2/houses/critic_round1.md`): halftimber ready; cottage, farm
  and inn to a fix round. The four ruins shared one floor (a pale pad, evenly dashed footings, the same two ash ovals,
  cube debris). The farm dormers reached the ridge and showed as slabs from the rear, and the cottage / inn dormers
  showed as nubs. The farm roof read dusty pink. The inn remnant stopped 0.85 m short of the remnant box front.
- **Round 2 changes**: the shared `ruin` floor was rewritten.
  - Floor and debris: a per-house debris recipe from the spec (`ruin.debris`: granite blocks + slate for the cottage;
    ochre plaster lumps + tile shards + quoin stones for the farm; charred beams + daub + brick for the halftimber;
    limestone + slate + oxblood boards + an awning scrap for the inn), bevelled and tilted chunks in clusters.
  - Footings: uneven runs of 0.5-3 m with irregular breaches.
  - Ash: irregular patches placed per house.
  - Mounds: low mounds against the cross-wall and spilling over the outline.
  - Floor surface: rubble_stone or a darkened rubble_dust, L 117-123 at the game camera.
  - Remnants: a chimney stack in the gable remnant (cottage, farm, inn; under rh); a rubble bank with a shopfront
    board and an awning strip fills the inn remnant to the box front.
  - Dormers: farm dormers lowered and shortened (ridge 0.86 m under the main ridge, nothing above the roof plane);
    cottage dormers lowered 0.15 m; inn dormers lowered under the mansard break so the rear ones no longer show over
    the deck.
  - Farm roof: tint (90, 40, 22) at saturation 1.0, now (106, 72, 65), L 81 at the game camera.
  - Renders: a rear game-camera view (heading 180) was added.
- **Left for David** (taste) and for the backlog: shaded facades vs roof value, the inn's touching shutters, timbering
  only in the halftimber's gable, the halftimber chimney reading as a roof hole, and the halftimber broken_xp mirror
  (brick shell where the intact house has the lean-to).

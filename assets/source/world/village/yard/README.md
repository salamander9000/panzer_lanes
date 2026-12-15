# Village kit r2: yard (part `village_yard`)

Task `village-kit-r2`. Garden walls, fences, broken wall tiles and the yard details that make a Normandy farmyard look
lived-in, built by our own headless Blender builder. Binding contract (ids, sizes, axes, broken conventions):
`/data/art/work/panzer_lanes/village_r2/kit_contract.md` (v1); world-kit rules: [../../README.md](../../README.md);
palette: [../palette.md](../palette.md). Review renders: `review/island_villages_2026-12-14/kit/yard/`.

| id | what | fit | W x D x H (m) | blocks | tris |
|---|---|---|---|---|---|
| `vk_wall_stone_high` | rubble limestone garden wall: grass / soil bank at both feet, damp battered base, limestone coping slabs + mossy mortar saddle, ivy mantles painted on the front (+Z) face | tile 2.0 | 2.0 x 1.0 x 2.5 | high | 358 |
| `vk_wall_brick_high` | brick wall on a granite plinth, half a brick pier at each segment end (full pier at every joint), terracotta saddle coping + ridge roll, stone pier caps | tile 3.0 | 3.0 x 1.0 x 2.5 | high | 220 |
| `vk_wall_stone_low` | low dry-stone granite wall, battered, a row of flat rounded mossy cope stones | tile 2.0 | 2.0 x 1.0 x 1.0 | low | 302 |
| `vk_fence_rail` | post-and-rail paddock fence: half a post at each segment end, three sagging split rails on the front face | tile 2.5 | 2.5 x 0.3 x 1.2 | low | 200 |
| `vk_fence_paling` | paling garden fence: half posts, two rails, 13 pointed silver-grey palings of varying height | tile 2.0 | 2.0 x 0.2 x 1.2 | low | 252 |
| `vk_wall_stone_high_broken` | breach of the stone wall: two ragged sooty stump pieces off-centre (~38 % of the tile, <= 0.39 m), low debris heaps <= 0.12 m and loose stones with ground between them, a tilted fallen coping slab + a broken half slab; nothing touches the joint | tile 2.0 | 2.0 x 1.0 x (2.5) | none | 334 |
| `vk_wall_brick_high_broken` | breach of the brick wall: pier stubs <= 0.42 m at the joints (the only tall pieces), one ragged granite plinth stump ~0.3 m, brick-red debris heaps <= 0.12 m, brick lumps, three fallen coping tiles | tile 3.0 | 3.0 x 1.0 x (2.5) | none | 348 |
| `vk_gateposts_stone` | two dressed-limestone gate piers on granite plinths, cap slabs, ball finials, 4.0 m clear between the shafts, iron pintles on the west pier | scatter | 5.2 x 0.7 x 2.6 | none | 736 |
| `vk_gate_wood` | five-bar gate, brace, iron straps, swung open 5 deg from its hanging post (local -X) against a stop post | scatter | 3.5 x 0.4 x 1.3 | none | 228 |
| `vk_well` | round stone well head (damp granite, limestone coping, dark water), oak uprights + lintel, terracotta gable roof, winch drum + iron crank, rope, bucket on the rim | scatter | 1.8 x 1.8 x 2.6 | none | 624 |
| `vk_trough` | damp stone trough on two granite blocks, dark water | scatter | 2.2 x 0.8 x 0.6 | none | 262 |
| `vk_woodpile` | free-standing firewood stack between four stakes (sawn log ends painted as discs), loose logs on top, chopping block + axe + split pieces at +X | scatter | 2.5 x 1.0 x 1.3 | none | 487 |
| `vk_cart_farm` | intact two-wheel cart resting on its shafts (frame tipped 18.5 deg about the axle), hay-rack sides, spoked wheels with iron tyres, a lumpy hay heap squared to the rack with straw tufts, a sack | scatter | 4.0 x 1.8 x 1.6 | none | 1028 |
| `vk_laundry_line` | two posts with crossbars, sagging line on a clothes prop, two sheets, a blue smock with sleeves, ochre towel, red kerchief, small white cloth | scatter | 6.0 x 0.4 x 2.2 | none | 325 |

Broken tiles keep the intact tile's nominal box (height_m 2.5 in the extras, so the view stretches them with the same
obstacle box); their mesh stays under `rubble_max_m` 0.45 (extras). Intact high walls carry `broken` = the broken
tile id; the broken tiles carry `broken_of`, `variant: broken`, `rubble_max_m`.

## Files

| File | What |
|---|---|
| `specs/yard.json` | source of truth: atlas / bake settings, one entry per prop (type, fit, blocks, footprint, height, segment, seed, atlas density, broken / broken_of, `_doc`), the bake surfaces: palette entries copied unchanged + `yd_*` yard entries (grass bank, water, mossy coping / cope stones / caps, ivy wall face, log ends) |
| `yard_lib.py` | mesh builder + hash noise + primitives (copy of `../../nature/nature_lib.py`; seamless normals pair each end vertex with its closest-normal twin so separate strips keep crisp corners) |
| `build_yard.py` | builders per type, scene, smart-project atlas (one 2048 atlas for the part), CHECK lines (box, height / rubble limit, tris vs budget 400 / 1500), glb export, `manifest_part.json` |
| `bake_yard.py` | Cycles bake of `assets/textures/world/village/yard/world_village_yard_{albedo,normal,orm}.png`: buildings-kit colour model (texture re-toned to the palette tint, weathering by kind, AO / cavity / edge composite) + nature-kit tile handling (texture size divides the segment, noise on a circle of the segment length, AO sees the neighbour segments); own box projection with wood grain (`|x`, `|y`, `|z` suffix of a surface name) |
| `write_imports.py` | `.glb.import` (material `world_village_yard` -> shared `.tres`, tangents, LODs), atlas `.png.import`, `world_village_yard.tres` (ORMMaterial3D) |
| `check_yard.gd` | Godot check of the imported scenes (extras, Body, box, height / rubble limit, tris, shared material, UVs 0..1, winding, tile seams) |
| `render_yard.py`, `compose_yard.py` | review renders (Cycles; approval light / in-game light at the data game camera; footprint; intact vs broken; yard vignette; lineup) and the numbered sheets |

## Rebuild (from the worktree root)

```bash
blender -b --factory-startup -P assets/source/world/village/yard/build_yard.py          # glbs + manifest_part.json, CHECK lines
flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/world/village/yard/bake_yard.py   # atlas, GPU, ~80 s
python3 assets/source/world/village/yard/write_imports.py                                # only when a prop is added
flock /tmp/opencode/pl-village-godot.lock godot --headless --path . --import
flock /tmp/opencode/pl-village-godot.lock godot --headless --path . --script res://assets/source/world/village/yard/check_yard.gd
blender -b --factory-startup -P assets/source/world/village/yard/render_yard.py -- --out <dir>
python3 assets/source/world/village/yard/compose_yard.py --renders <dir> --out <review dir> --round r1
```

Any geometry change moves the atlas UVs: rebuild AND rebake (the bake rebuilds the same meshes in memory). Two builds
give byte-identical glbs (sha256).

## How it is built

- Axes: Blender X = along the prop (tile direction), -Y = front = Godot +Z, Z up; origin = centre of the nominal
  footprint on the ground. Every vertex inside the box (2 cm) and under `height_m` (broken tiles: under 0.45 m).
- Tiles: profiles swept along X with noise periodic over the segment, so the cross-section at -L/2 equals +L/2;
  pieces that would cross the joint are halves at both ends (piers, posts, pier stubs) and add up to one piece at
  every joint; rails / coping / ridge rolls run through the joint. Smooth normals are wrapped over the joint.
- High walls are designed for a stretched thickness of 0.8-1.6 m: the soil bank and the coping overhang take the
  stretch, the wall body stays ~0.5-0.6 of the box. Fences keep their visible part (posts, rails, palings) in the middle
  ~0.17-0.19 m of the box and the rest empty; stretched beyond ~0.45 m deep their posts start to read as planks.
- Decor props are at the contract's nominal sizes; `blocks: none`. Well, gateposts and laundry are taller than the
  old kit's 1.2 m decor rule (the contract sizes them; the check follows the contract).

## Yard-only bake surfaces (`yd_*`, not in the shared palette)

For the artist to fold into `../palette.md` (critic r1, S4) and for the credits. All are re-tones of palette entries
or of one extra CC0 texture; `base` = the palette entry they start from.

| id | base / texture | what |
|---|---|---|
| `yd_grass_bank` | ambientCG Grass004 (CC0), tint 88,94,60 | grass / soil bank at the foot of the high walls |
| `yd_water` | procedural, 36,42,44, rough 0.12 | still water in the well and the trough |
| `yd_coping` | `vk_mortar` + moss 0.55, weather wall | mortar saddle on the stone wall coping |
| `yd_granite_moss` | `vk_granite` + moss 0.6 | cope stones of the low dry-stone wall |
| `yd_quoin_moss` | `vk_quoin` + moss 0.45 | gatepost caps / balls, brick-wall pier caps, well coping |
| `yd_limestone_ivy` | `vk_limestone` + painted ivy mantles (hang / climb masks, leaf colours 38,50,32 / 74,90,52) | front face of `vk_wall_stone_high` |
| `yd_log_ends` | `vk_logs` + Voronoi log-end pattern, tint 132,106,74 | sawn ends of the woodpile, chopping-block top |
| `yd_rubble_sooty` | `vk_rubble_stone`, tint 84,78,70, weather burnt | debris heaps of the stone wall breach (a value step darker than the low wall) |
| `yd_limestone_sooty` | `vk_limestone`, tint 104,96,82, weather burnt | stump faces and fallen slabs of the stone wall breach |
| `yd_brick_rubble` | `vk_rubble_brick`, tint 100,66,54, weather burnt | debris heaps of the brick wall breach |

## Texture sources

Poly Haven, CC0 (raw 1k files in `/data/art/cache/polyhaven/<id>/`, authors in `../palette.md`): old_stone_wall,
castle_wall_varriation, concrete_wall_003, red_brick_03, clay_roof_tiles_03, roof_09, weathered_planks,
weathered_brown_planks, dark_planks, thatch_roof_angled, hessian_230, rubble, concrete_debris. ambientCG, CC0:
Grass004 (soil / grass bank; `/data/art/cache/ambientcg/Grass004/`). Bake inputs only; the baked atlas ships.

## Known limits (round 1)

- Everything on a tile repeats with the segment: the ivy patches and coping slabs of `vk_wall_stone_high` show a 2 m
  rhythm on long runs (a second tile variant for the view to alternate would hide it).
- `vk_laundry_line` is thin and vertical: from the game camera it reads as a light dashed strip, not as sheets.

## Critique log

| Round | Critic said | Changed | Left |
|---|---|---|---|
| r1 | Part: fix round. S3 on both broken tiles: the rubble band read as a kerb / low wall (straight edges on the box line, square ends, flat top, a dotted line of pale slabs every 2 m, value close to `vk_wall_stone_low`), not as a passable breach. 12 props ready for David; S4 backlog: cart hay a smooth loaf, ivy 2 m rhythm, brick-panel streaks, low-wall cope-stone zipper, `yd_*` not in the palette, fence depth at integration. Taste: gate opening angle, pale coping, true-scale laundry / woodpile | Broken tiles rebuilt: the continuous band became separate low debris heaps (<= 0.12 m) with ground showing between them, one or two ragged stump pieces off-centre (stone: ~38 % of the tile <= 0.39 m; brick: pier stubs <= 0.42 m the only tall pieces + one granite plinth stump ~0.3 m), ends sloping down, no square ends or flat tops; fallen coping slab off-centre and tilted + a smaller broken piece; darker sooty surfaces (`yd_rubble_sooty`, `yd_limestone_sooty`, `vk_stone_burnt`; brick: `yd_brick_rubble`, red brick lumps, three coping tiles). Cart hay: a lumpy heap squared to the rack with straw tufts. `yd_*` surfaces listed above | S4 backlog rows (ivy rhythm, brick streaks, low-wall zipper, fold `yd_*` into the palette, fence depth in the view); the three taste questions for David |
| r2 | (pending, if any) | | |

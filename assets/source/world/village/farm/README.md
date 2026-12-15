# Village kit r2: farm part (barns, lean-to, bakehouse)

Task `village-kit-r2`, part `village_farm`. Contract (ids, nominal sizes, +Z front, remnant boxes, broken states):
`/data/art/work/panzer_lanes/village_r2/kit_contract.md` (v1); kit conventions: [../../README.md](../../README.md);
palette: [../palette.md](../palette.md). Our own geometry (no third-party models), CC0 textures (Poly Haven, below).

## Assets

| id | what | W x D x H (m) | tris | broken (remnant rd / rh) |
|---|---|---|---|---|
| `vk_barn_stone` | long limestone barn: two segmental-arch cart doors (one leaf open), dressed jambs and voussoirs, two buttresses, slit vents, quoins, damp footing, pitching door in the +X gable, dark brown lichen pantile roof with a ridge sag and irregular moss patches, pale stone gable copings | 16 x 10 x 8 | 1715 | `_broken_xn` / `_broken_xp` 1661 (3.0 / 3.5) |
| `vk_barn_timber` | grey vertical boarding on a granite plinth, wall-dormer hay gable breaking the front eave (open loft door, straw, hoist beam, pulley and rope under its hood), half-open sliding door on an iron rail (dark bay with straw), dark slate-tile roof with a sagging ridge patched with ribbed corrugated-iron sheets (two rust tones, lifted, dark lower edge, one patch skewed) | 14 x 9 x 7.5 | 1022 | 1478 (3.0 / 3.0) |
| `vk_barn_halftimber` | Pays d'Auge press-house / cart barn: oak colombage (studs, mid rail, braces) with pale daub on a damp stone plinth, an open cart bay (dark interior: cart, cider barrels, straw), plank door and a sage hatch, steep mossy-tile roof hipped at -X and half-hipped at +X | 15 x 8.5 x 7 | 1512 | 2372 (3.0 / 3.0) |
| `vk_lean_to` | open-front lean-to: brown boarded back / end walls, four posts, rusty corrugated mono roof with sheet laps; sacks, wheelbarrow, cart wheel, log stack, ladder, tools inside the box | 8 x 4 x 3.5 | 1572 | not breakable |
| `vk_outbuilding` | small pale-limestone bakehouse: old dark thatch with rolled eaves and verges and a dark ridge roll, sooty 0.6 m brick chimney, the bread-oven bulge under a tile cap on the +X gable (main block 4.45 m), grey-blue plank door, sage hatch, quoins | 6 x 5 x 4.5 | 824 | not breakable |

Broken states (houses / barns rule of the contract; builders in `farm_ruins.py`): same footprint and height as the
intact glb; the remnant strip at the -X (`_broken_xn`) or +X (`_broken_xp`, the mirror of xn, sharing its UVs) gable end,
inset 0.15 m, `rd` deep, is a closed solid ruin up to `rh`: the end wall, both corner stubs, a broken cross-wall / bank
1.6-2.5 m high along the inner face toward the drive strip and a pale rubble mound 1.5-2.1 m behind it with charred
rafters on top. Each barn has its own recipe: stone = limestone gable and cross-wall, limestone / dressed blocks and
pantile heaps; timber = granite plinth, scorched grey board screens, granite / board heaps, grey boards, corrugated
sheets, plinth stones; half-timber = charred posts and braces over partly fallen daub panels, a daub / rubble bank,
mossy-tile heap, daub lumps, dark oak beams, the burnt cart wheel and barrel hoops. The rest of the footprint (the free
drive strip, front to back) is a rubble-dust floor with a ragged edge (~L 105-120 at the game camera, the houses' ruin
floor range), 2-3 ash patches (< 20 %), foundation stubs 0.1-0.33 m with ~35 % gaps (some tumbled outward), everything
<= 0.33 m (builder check: <= 0.35 m outside the remnant box, edges sampled; <= rh inside). Free drive width
W - rd - 0.3: 12.7 / 10.7 / 11.7 m.

## Files

| File | What |
|---|---|
| `specs/farm.json` | source of truth: atlas, role -> surface defaults, the bake surfaces (copied unchanged from `../palette.json` + farm additions marked in their `_doc`: `vk_door_oak_v`, `vk_roof_iron`, `vk_roof_iron_rust`, `vk_floor_earth`, `vk_rubble_floor`, `vk_roof_pantile_lichen`, `vk_ridge_pantile_lichen`, `vk_roof_pantile_moss`, `vk_roof_thatch_old`, `vk_thatch_ridge`), one entry per prop (builder, footprint, height, `breakable {rd, rh}`, key dimensions, `_doc`) |
| `farm_geo.py` | helpers on the buildings kit's `geom.Mesh` (oriented faces, extrusions, beams, walls with holes, interior niches, sagging gable roof with dormer gap and patches, segmental arch cart door, slit vent, plank door, ash floor, debris, foundation stubs, spill, mirror) |
| `farm_props.py` | the intact builders (three barns, lean-to, outbuilding) and the builder table |
| `farm_ruins.py` | the three `_broken` builders (one recipe per barn) |
| `build_farm.py` | Blender entry: builds, CHECK / TRIS, atlas UVs (buildings `atlas.py`), glbs, `manifest_part.json` |
| `bake_farm.py` | Cycles bake of the shared atlas (shader and pass code imported from `../../buildings/bake_buildings.py`) |
| `write_imports.py` | `.glb.import` (material -> shared `.tres`, tangents, LODs) and the three texture `.import` files |
| `check_farm.gd` | Godot check of the imported scenes (one Body + the intact barns' `roof_*` / `beam_*` animation nodes ([../README.md](../README.md)), extras, bounds, tris over all nodes, single material, UVs) |
| `render_farm.py`, `compose_farm.py` | review renders (3/4, rear, game camera crop with screen-space footprint / remnant / drive polygons, ortho silhouettes, lineup) and sheets |
| `manifest_part.json` | this part's assets for `data/view/village_kit.json` (`../build_manifest.py` merges) |

Reused read-only: `assets/source/world/buildings/{geom,parts,atlas,bake_buildings}.py`,
`assets/source/tanks/{render_views,export_clean}.py`.

## Rebuild (from the worktree root)

```bash
blender -b --factory-startup -P assets/source/world/village/farm/build_farm.py         # glbs + manifest_part.json, CHECK / TRIS / ATLAS
flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/world/village/farm/bake_farm.py   # atlas (GPU, ~2 min)
python3 assets/source/world/village/farm/write_imports.py                                # when an id is added
flock /tmp/opencode/pl-village-godot.lock godot --headless --path . --import
flock /tmp/opencode/pl-village-godot.lock godot --headless --path . --script res://assets/source/world/village/farm/check_farm.gd
flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/world/village/farm/render_farm.py -- --out <dir>
python3 assets/source/world/village/farm/compose_farm.py <dir> <review dir>
```

Any geometry change moves the atlas UVs: rebuild AND rebake. Two builds give byte-identical glbs.

## Atlas and material

One 2048 atlas for the part (`assets/textures/world/village/farm/world_village_farm_{albedo,normal,orm}.png`), one
`ORMMaterial3D` `world_village_farm.tres` for every surface of every farm glb (MultiMesh batching). Texel density
~34 px/m (broken states x0.7; at the default game camera a metre is ~13 px).

## Texture sources (bake inputs only, not in git; all CC0, https://polyhaven.com/license)

old_stone_wall (Charlotte Baglioni), castle_wall_varriation, roof_09, roof_07, roof_slates_02, grey_roof_tiles,
red_brick_03, dark_planks, green_rough_planks, blue_painted_planks, thatch_roof_angled (Rob Tuytel; thatch with
Dimitrios Savva), clay_roof_tiles_03, rubble, concrete_debris, worn_mossy_plasterwall (Amal Kumar),
weathered_planks (Dario Barresi, Dimitrios Savva), weathered_brown_planks, concrete_wall_003 (Dimitrios Savva, Rico
Cilliers), white_rough_plaster (Rob Tuytel); raw files in `/data/art/cache/polyhaven/<id>/`.

## Designed, not drawn

These are generic Normandy farm buildings, not one real building: proportions follow the type (long stone barns with
segmental cart doors, boarded barns on stone plinths, Pays d'Auge colombage press-houses, bakehouses with an oven
bulge), sized to the contract boxes. Roofs are steeper than the houses' so the barns read as big plain roofs.

## Critique log

- **Round 1 (critic, 2026-12-14):** lean-to ready; barns and outbuilding to a fix round. Fix-now: overlays in the broken
  sheets drawn 1.28x too large (projection used the previous render's frame size); ruins hollow and open toward the drive
  strip; black floor pad with a dashed foundation row; one debris recipe for all three ruins; stone barn roof too close to
  the plaster farmhouse's salmon roof, square moss patches; flat corrugated patches; plain white plaster end wall on the
  half-timber ruin; bakehouse oven unseen at the back, thin chimney, black hole at the -X gable apex, thin "carpet" thatch
  the same value as the half-timber roof. **Round 2 (this fix round):** projection fixed (full 2560 x 1440 frame set before
  projecting: overlays sit on the meshes); ruins rebuilt in `farm_ruins.py` (closed inner face, pale mound, per-barn debris,
  rubble-dust floor with ragged edge, few ash patches, irregular stubs; floor tuned to the houses' L 105-125); stone barn
  roof `vk_roof_pantile_lichen` (game camera L ~93 vs 103 in r1, browner) with irregular moss blobs on the same texture;
  ribbed corrugated sheets (0.5 m pitch, two rust tones, 4 cm lift, dark lower edge, one skewed); charred colombage frame
  over partly fallen daub panels on the half-timber ruin; bakehouse rebuilt (oven bulge on the +X gable, main block
  4.45 m, 0.6 x 0.6 m chimney with soot band, gable walls up into the roof, old thatch with 0.45 m rolled eaves / verges
  and a dark ridge roll, game camera L ~100 vs the half-timber roof ~112). **Left for David (taste):** the stone barn's pale
  gable copings, the timber barn's single blue-grey, soot strength. **Backlog:** half-timber colombage reduces to a
  dotted line at native game camera; timber barn hoist beam invisible at the game camera; the oven bulge sits partly in
  the roof's shadow at the game camera.

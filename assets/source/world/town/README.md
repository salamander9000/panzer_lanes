# Town kit (vt_, lanes_03 central town)

Task `island-town-crushing` (round 3 of the island map, [ADR 0070](../../../../design/decisions/0070-crushing-forest-trees-town-lanes03.md),
contract in [destructible_scenery, Round 3](../../../../design/specs/destructible_scenery.md)). Original, game-designed
Normandy small-town buildings (no specific real building) in the style, palette and pipeline of the village kit r2
([ADR 0069](../../../../design/decisions/0069-village-kit-r2-broken-state-convention.md), [../village/README.md](../village/README.md)).
Renders and critique log: [design/models/town/README.md](../../../../design/models/town/README.md).

## Assets

| id | part | W x D x H (m) | blocks | rd / rh (xn; xp) | free strip | tris intact / broken |
|---|---|---|---|---|---|---|
| `vt_church` | church | 30 x 13 x 28 (nave ridge 13, tower 7 x 7 at -X, spire top 28) | high | 8 / 20 (tower end); 5 / 8 (apse end) | 21.7 / 24.7 | see `manifest_part.json` |
| `vt_town_hall` | buildings | 18 x 11 x 12 | high | 3.5 / 5.0 | 14.2 | |
| `vt_shop_a`, `vt_shop_b` | buildings | 9 x 8 x 9.5 (party walls at +-4.5: they join side by side) | high | 2.2 / 4.5 | 6.5 | |
| `vt_workshop` | buildings | 12 x 9 x 6.5 | high | 3.0 / 3.5 | 8.7 | |
| `vt_market_stall` | props | 4 x 2.5 x 2.8 | none | - | - | |
| `vt_fountain` | props | 3 x 3 x 2.5 | none | - | - | |
| `vt_bench` | props | 1.9 x 0.6 x 0.85 | none | - | - | |
| `vt_lamp` | props | 0.5 x 0.5 x 4.2 | none | - | - | |
| `vt_dozer_blade` | props | blade 3.4 x 0.9 x 1.1, arms 1.3 m behind (origin = blade back centre on the ground, forward +Z) | none | - | - | |

The shops' free strip (9 - 2.2 - 0.3 = 6.5 m) is under the village kit's 7.7 m but over the sim's 6.2 m rule: a 9 m wide
house cannot keep a 3 m remnant and a 7.7 m strip.

## Contract (same as the village kit, plus animation nodes)

- One glb per asset, `res://assets/models/world/town/<id>.glb`; metres, origin = footprint centre on the ground (the dozer
  blade: see above), X = width, main facade on **+Z**; every intact mesh inside `footprint_m` x `height_m` (what you see
  is what blocks), no colliders. Root extras as the village kit (`prop_id`, `fit`, `footprint_m`, `height_m`, `blocks`,
  `tris`, `front_axis`, `origin`, `kit: town`, `part`), breakable: `broken {xn, xp}`, `remnant_box {xn, xp}`,
  `anim_nodes`; broken glbs: `variant`, `broken_of`, `remnant_side`, `remnant_box`, `blocks: remnant`.
- Broken states follow ADR 0069 exactly: `<id>_broken_xn` / `_xp`, same footprint and height, a roofless gable-end
  ruin inside the remnant box (inset 0.15, length D - 0.3, up to rh), everything else <= 0.35 m. The church's two
  ruins are its own (tower end / apse end); the other buildings use the village houses' `houses.ruin` (the xp glb is
  the mirror of xn, sharing its UVs).
- One material per part: `world_town_church`, `world_town_buildings`, `world_town_props` (the import maps them to
  `assets/textures/world/town/<part>/world_town_<part>.tres`), so MultiMesh batches per part.
- **Animation nodes** (intact breakable glbs only; broken glbs and decor have just `Body`). Every node is a mesh
  sibling of `Body` under the root, same material, its **origin at its hinge**; node extras `anim` (`roof` | `beam`),
  `hinge_axis` (Godot `x`, `z` or `none` = drop / tilt freely) and `inward` (Godot direction toward the building's
  middle for a slope). The manifest's `anim_nodes` repeats them with the pivot in Godot local metres and the node's tris.

| node | what | origin (hinge) |
|---|---|---|
| `roof_front`, `roof_back` | gable / hip slopes facing +Z / -Z (dormers included) | the slope's eave line, centred along it |
| `roof_left`, `roof_right` | hip ends (town hall) | the hip's eave line |
| `roof_pavilion` | the town hall's cross roof over the pediment (the pediment's stone front stays in `Body`) | the pediment's front foot at eave height (`hinge_axis x`) |
| `roof_nave_front/back`, `roof_chancel_front/back` | the church's two roofs | eave lines |
| `roof_apse` | the church apse's three-sided roof | its apex foot (centre of the chancel end, eave height) |
| `roof_spire` | the church spire with its broaches and cross | base centre on the tower top (18 m) |
| `roof_lantern` | the town hall's bell lantern | base centre (in the ridge) |
| `roof_lean` | the workshop lean-to roof | its top edge on the main wall (`hinge_axis z`) |
| `beam_<n>` | attic trusses (tie beam, two rafters, king post) | front end of the tie beam (`hinge_axis x`) |
| `beam_post_<n>`, `beam_lean` | workshop lean-to posts and front beam | post foot / wall end |

  `Body` carries what stays standing while the roof caves in: walls, chimneys (stacks run down to the ground), fire
  walls, the pediment, and an inner shell (inner wall faces, wall tops, a dark floor; low texel density) so a building
  whose roof nodes are hidden or moved shows a gutted shell, not a see-through box.

## Files

| File | What |
|---|---|
| `specs/church.json`, `specs/buildings.json`, `specs/props.json` | source of truth per part: atlas, bake grade, roles, surfaces (the village palette entries copied unchanged from `../village/houses/specs/houses.json` + `vk_roof_iron_rust`, `vk_floor_earth` from the farm spec + the town's own `vt_*` entries marked `_ours`), one entry per asset (key dimensions, facade items, ruin recipe, budget, `_doc`) |
| `town_lib.py` | `TMesh` (geom.Mesh with a node tag per face), slope taggers, hinge rules, arched (lancet / round) windows and doors, clock, buttresses, trusses, inner shell, flags |
| `town_buildings.py` | the four builders (church, town hall, shop, workshop) |
| `town_ruins.py` | the church's two ruins (+ shared ground: floors, footings, debris); `rect_ruin` = the village `houses.ruin` |
| `town_props.py` | market stall, fountain, bench, lamp, dozer blade |
| `build_town.py` | Blender entry: builds, CHECK / TRIS / ATLAS lines, glbs (one node per tag), `manifest_part.json` |
| `bake_town.py` | Cycles bake of one part's atlas (shader / passes / composite imported from `../village/houses/bake_houses.py`) |
| `make_signs.py`, `sign_*.png` | lettering masks: MAIRIE, BOULANGERIE, ÉPICERIE, GARAGE · FORGE (PIL, DejaVu) |
| `write_imports.py` | `.glb.import` (material -> part `.tres`, tangents, LODs), texture `.import` files, the part `.tres` |
| `check_town.gd` | Godot check of the imported scenes (nodes, node extras, root extras, bounds, remnant rule, tris, material, UVs) |
| `render_town.py`, `compose_town.py` | review renders (3/4, roofless, game camera, pairs with remnant / drive overlays, silhouettes, lineup with the village kit, a market-square vignette) and sheets |
| `preview_town.py` | quick Workbench preview with flat tints (`--hide roof` shows the shell) |
| `manifest_part.json` | every town asset in the village kit's manifest format (`part`, `glb`, `fit`, `footprint_m`, `height_m`, `blocks`, `breakable`, `broken`, `remnant_box`, `free_drive_width_m`, `anim_nodes`, `look_suggested`, `kit_props_entry`, `notes`); the map coder merges it |

Reused read-only: `../buildings/{geom,parts,atlas}.py`, `../village/houses/{houses,vk_parts,bake_houses,render_houses,write_imports}.py`,
`../../tanks/{render_views,export_clean}.py`.

## Rebuild (from the worktree root)

```bash
python3 assets/source/world/town/make_signs.py                                             # only when a lettering changes
blender -b --factory-startup -P assets/source/world/town/build_town.py                     # glbs + manifest, CHECK lines
for p in church buildings props; do
  flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/world/town/bake_town.py -- --part $p
done                                                                                       # ~1.5 min each (GPU)
python3 assets/source/world/town/write_imports.py                                          # only when an asset is added
flock /tmp/opencode/pl-village-godot.lock godot --headless --path . --import
flock /tmp/opencode/pl-village-godot.lock godot --headless --path . --script res://assets/source/world/town/check_town.gd
flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/world/town/render_town.py -- --out <dir>
python3 assets/source/world/town/compose_town.py <dir> <review dir>
```

Any geometry change moves the atlas UVs of its part: rebuild AND rebake that part. Two builds give byte-identical glbs
(sha256 printed). The bake caches its passes (~1.2 GB per 2048 part) in `--work`; delete them after a bake when the disk
is tight.

## Texture sources

Poly Haven, CC0 (bake inputs only, raw files in `/data/art/cache/polyhaven/<id>/`; authors in `../village/palette.md`
and `CREDITS.md`): the village kit's set. Lettering: DejaVu Serif Bold / Sans Bold (free font licence) rasterised.

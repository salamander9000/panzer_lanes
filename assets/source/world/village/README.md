# Village kit r2 (Normandy village props, task `village-kit-r2`)

Own, original village assets for the lanes_03 villages, replacing the generic houses of the first prototype
(David 2026-12-14). Decision: ADR 0069 (`design/decisions/0069-village-kit-r2-broken-state-convention.md`).
Not wired into the game yet: a layout / view team uses the manifest below. Review renders for David:
`/data/panzer_lanes/review/island_villages_2026-12-14/kit/` (git-ignored).

## Files

| Path | What |
|---|---|
| `palette.json`, `palette.md` | shared material palette (61 `vk_` bake surfaces, Poly Haven CC0, tints), combination and roof value rules |
| `houses/` | 4 houses + 8 broken glbs: specs, builder, baker, Godot check, renders ([README](houses/README.md)) |
| `farm/` | 3 barns + 6 broken glbs, lean-to, outbuilding ([README](farm/README.md)) |
| `yard/` | walls, fences, broken wall tiles, gateposts, gate, well, trough, woodpile, cart, laundry ([README](yard/README.md)) |
| `anim_nodes.py` | animation-node marks, hidden extras (shell, trusses), node split / pivots / extras, export helper (houses + farm) |
| `build_manifest.py` | merges `<part>/manifest_part.json` into `data/view/village_kit.json` (view-only manifest) |
| `../../../models/world/village/` | the glbs (`vk_*.glb`, LFS) |
| `../../../textures/world/village/<part>/` | one baked atlas (albedo / normal / ORM) + one material `world_village_<part>.tres` per part |

Rebuild one part: see its README (headless `blender -b`, bake under `flock /tmp/opencode/pl-bake.lock`, Godot check).
Then `python3 assets/source/world/village/build_manifest.py`. Builds are deterministic (two builds = identical glbs).

## Contract (for the layout and view teams)

- One glb per prop, `res://assets/models/world/village/<id>.glb`. Metres, origin = centre of the nominal footprint on
  the ground. X = width (long axis of houses / barns, length of wall segments), Z = depth. **Main facade faces +Z**
  (south at heading 0, toward the north-up camera).
- **What you see is what blocks.** Every intact mesh is inside `footprint_m` x `height_m`. Glbs carry no colliders:
  the sim box (and the remnant boxes) are the colliders, shell stoppers and sight blockers. Keep map boxes within about
  ±15 % of the nominal size per axis and `height_m` within ±10 %. `stretch` props scale per axis to the box; `tile`
  props repeat `segment_m` along X and stretch thickness and height. Decorative props (`blocks: none`) are placed off
  streets, through lines and drive strips.
- glb root extras: `prop_id`, `fit`, `footprint_m`, `height_m`, `blocks`, `tris`, `front_axis`, `origin`, `kit`,
  plus `segment_m` (tile), `broken`, `remnant_box` (broken glbs).
- One material per part (`world_village_houses`, `world_village_farm`, `world_village_yard`), so MultiMesh batches.
- **Animation nodes** (the seven breakable houses and barns, intact glbs only; task `island-town-crushing`): besides
  `Body` they carry the town kit's named mesh nodes (`roof_front/_back/_left/_right`, `roof_lean`, `roof_chimney_<n>`
  for ridge / slope stacks, `beam_<n>` attic trusses, `beam_post_<n>`), same material and atlas, each with its origin
  at its hinge and extras `{anim, hinge_axis, inward}`; root extras `anim_nodes`, manifest `anim_nodes` (pivot in Godot
  axes, tris). Convention: [../town/README.md](../town/README.md#contract-same-as-the-village-kit-plus-animation-nodes).
  Built by [anim_nodes.py](anim_nodes.py): the builders only mark which faces belong to which node (no geometry
  change), and the hidden extras (inner shell, trusses) are cut off before the atlas layout and get UVs borrowed from
  existing islands, so the atlases were not rebaked and the intact look is unchanged (before / after game-camera
  renders: max difference 4 / 255 on a single pixel, 1-2 pixels > 1 per building, the rest within the 1 / 255 noise
  of two renders of the same glb). Broken glbs, the lean-to and the bakehouse keep one `Body`.

### Broken houses and barns (`breakable: {kind: "house", remnant: [...]}`)

- The remnant is a strip along one **gable end**: depth `rd`, inset 0.15 m, length D - 0.3, height `rh`.
  `<id>_broken_xn` has it at -X, `<id>_broken_xp` at +X. The manifest gives `remnant_box.xn` / `.xp` = `{center: [x, z],
  size: [rd, D - 0.3], height_m: rh}` in local nominal metres.
- Map remnant = that centre (scaled with the box), rotated by `heading_deg` and added to the house centre; same
  heading; `height_m` = rh x (map height / nominal height). The free strip front to back is `free_drive_width_m`
  (7.7-12.7 m; the sim rule needs >= 6.2).
- The broken glb has the same footprint and height as the intact one: draw it with the house's transform when the
  house breaks. Inside the remnant box a roofless ruin (gable wall, chimney stack, closed rubble face toward the strip)
  stands up to rh; the rest is low debris (<= 0.35 m) that reads as passable ground.

| id | W x D x H | rd / rh | free strip |
|---|---|---|---|
| `vk_house_stone_cottage` | 11.0 x 7.5 x 7.0 | 3.0 / 3.5 | 7.7 |
| `vk_house_plaster_farm` | 13.0 x 8.5 x 8.5 | 3.2 / 4.0 | 9.5 |
| `vk_house_halftimber` | 11.0 x 8.0 x 8.0 | 3.0 / 3.5 | 7.7 |
| `vk_inn_landmark` | 14.0 x 10.0 x 11.0 | 3.4 / 4.5 | 10.3 |
| `vk_barn_stone` | 16.0 x 10.0 x 8.0 | 3.0 / 3.5 | 12.7 |
| `vk_barn_timber` | 14.0 x 9.0 x 7.5 | 3.0 / 3.0 | 10.7 |
| `vk_barn_halftimber` | 15.0 x 8.5 x 7.0 | 3.0 / 3.0 | 11.7 |

Not breakable: `vk_lean_to` 8.0 x 4.0 x 3.5, `vk_outbuilding` 6.0 x 5.0 x 4.5 (solid `high` boxes).

### Walls, fences, decor

| id | fit | nominal (W x D x H) | blocks | broken |
|---|---|---|---|---|
| `vk_wall_stone_high` | tile 2.0 | 2.0 x 1.0 x 2.5 (thickness 0.8-1.6) | high | `vk_wall_stone_high_broken` |
| `vk_wall_brick_high` | tile 3.0 | 3.0 x 1.0 x 2.5 | high | `vk_wall_brick_high_broken` |
| `vk_wall_stone_low` | tile 2.0 | 2.0 x 1.0 x 1.0 | low | - |
| `vk_fence_rail` | tile 2.5 | 2.5 x 0.3 x 1.2 (keep the box <= 0.45 m deep) | low | - |
| `vk_fence_paling` | tile 2.0 | 2.0 x 0.2 x 1.2 (keep the box <= 0.45 m deep) | low | - |
| `vk_gateposts_stone` | scatter | 5.2 x 0.7 x 2.6 (4.0 m gap) | none | - |
| `vk_gate_wood`, `vk_well`, `vk_trough`, `vk_woodpile`, `vk_cart_farm`, `vk_laundry_line` | scatter | see the manifest | none | - |

A breakable wall span (`breakable: {kind: "wall"}`, >= 6.2 m) disappears whole; draw its `broken` tile (low rubble,
<= 0.45 m, non-blocking) on the span's box.

### Wiring (layout / view team; this kit changes no game code, `world.json` or map)

1. Add the manifest's `kit_props_entry` per id to `world.json` `map.kit.props` (dir `res://assets/models/world/village/`),
   or let `WorldKitView` read `data/view/village_kit.json`.
2. Looks / variants: see `look_suggested` (houses as `house` variants, the inn forced by `prop` on one obstacle per
   village, barns as `barn` variants), or set `prop` per obstacle.
3. Break: hide the intact instance and show the `broken.xn` / `.xp` glb (house) or `broken.tile` (wall) with the same
   transform; the current `SceneryView` dressing stays the fallback for the old kit.

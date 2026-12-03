# World kit: buildings (houses, ruin, barn, shed, HQ, depot)

Task `map-assets`. The kit contract (footprint, fit, nodes, extras, one atlas per part) is
[../README.md](../README.md); the look and the models: [design/models/world_buildings](../../../../design/models/world_buildings/README.md).

## Files

| File | What |
|---|---|
| `specs/buildings.json` | the source of truth: atlas settings, role -> surface defaults, the bake surfaces (CC0 texture, tile size, tint, roughness, pattern, weathering kind, texel density), one entry per prop (`builder`, `footprint_m`, `height_m`, key dimensions, window / door lists, `_doc`) |
| `geom.py` | pure-Python mesh soup (faces + surface names), boxes with chamfers, prisms, cylinders, sheets, rubble mounds, transforms; drops straight-down faces |
| `parts.py` | gable / hip / lean-to blocks, roofs (underside only on the overhang), windows with shutters, doors, door hoods, quoins, chimneys, ruined walls, sandbags, crates |
| `props.py` | the props: `house_gable` (house_a, house_b), `house_l` (house_c), `house_ruin`, `barn`, `barn_shed`, `hq` (+ wreck), `depot` (+ wreck) |
| `atlas.py` | deterministic UV islands (grown over shared edges within 46 deg, small faces 62 deg) + shelf packing of every prop into one 2048 atlas, per-surface / per-node texel weights; the `tile` UV (metres in the face plane) for the bake |
| `build_buildings.py` | Blender entry: builds, CHECKs, lays out the atlas, writes `assets/models/world/<id>.glb` |
| `bake_buildings.py` | Blender / Cycles entry: same geometry, bakes `assets/textures/world/buildings/world_buildings_{albedo,normal,orm}.png` |
| `write_imports.py` | writes the `.glb.import` files (import script, tangents, LODs, materials -> shared `.tres`) |
| `import_buildings.gd` | post-import script: hides `Wreck` (hq, depot) |
| `check_buildings.gd` | Godot check: nodes, extras, bounds inside the footprint box, triangles, shared materials, UVs |
| `render_buildings.py`, `compose_sheet.py` | review renders (Cycles, tank approval / in-game light) and sheets (3/4, game camera at native px, footprint overlay) |

## Rebuild (from the worktree root)

```bash
blender -b --factory-startup -P assets/source/world/buildings/build_buildings.py        # glbs, CHECK / TRIS / ATLAS lines
flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/world/buildings/bake_buildings.py  # atlas (GPU)
python3 assets/source/world/buildings/write_imports.py                                   # only when a prop is added
godot --headless --path . --import
godot --headless --path . --script res://assets/source/world/buildings/check_buildings.gd
blender -b --factory-startup -P assets/source/world/buildings/render_buildings.py -- --out <dir>
python3 assets/source/world/buildings/compose_sheet.py <dir> <dir> r1
```

**Any geometry change moves the atlas UVs: rebuild AND rebake** (the bake rebuilds the same meshes in-process, so the
two always agree when run on the same files). `--reuse` on the bake re-composites from the cached passes
(`/data/art/work/panzer_lanes/map_assets/buildings/bake/4096/*.npy`) without the GPU; valid only while the geometry is
unchanged. Two builds give byte-identical glbs.

## Contract as built

- Root node `<id>` with glTF extras `prop_id`, `fit: stretch`, `footprint_m`, `height_m`, `blocks: high`, `tris`
  (Body + TeamMarker), `kit`, `front_axis: -Z`, `origin: footprint_center_ground`, `units`; hq / depot add
  `tris_wreck`, `wreck_policy`. Children `Body` (+ `TeamMarker`, `Wreck` with extras `variant: wreck`,
  `default_visible: false`).
- Every vertex inside the nominal footprint box and between the ground and `height_m` (builder CHECK, 2 cm; the
  Godot check again on the imported scene). Roof overhangs end at the box: the walls stand 0.3 m inside it.
- Materials `world_buildings` (every Body and Wreck) and `world_buildings_team` (TeamMarker: light neutral cloth,
  tint `albedo_color` at runtime), both `ORMMaterial3D` in `assets/textures/world/buildings/` on the same three
  textures (albedo sRGB BC7, normal BC5 OpenGL, ORM: R AO 0.6-1, G roughness, B 0).
- The street facade faces Blender -Y = Godot +Z, toward the default follow camera. `barn_shed` is long along
  footprint z (4 x 14) and open toward +X.

## Texture sources

Poly Haven, CC0, 1k diffuse + OpenGL normal, raw downloads `/data/art/cache/polyhaven/<id>/`, list with authors in
`/data/art/cache/polyhaven/sources_buildings.md`. They are bake inputs only (not in git); the baked atlas ships.

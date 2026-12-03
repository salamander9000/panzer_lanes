# World kit: nature / linear / clutter

Part of the world kit ([contract](../README.md)): walls, fence, bocage hedge, three trees, three rock outcrops, the
bridge rail and deck, and road-side clutter. Own deterministic headless Blender builder, one shared baked atlas.
Model README with renders and the critique log: [design/models/world_nature](../../../../design/models/world_nature/README.md).

## Files

| File | What |
|---|---|
| `build_nature.py` | builder: all props of `specs/nature.json` -> `assets/models/world/<id>.glb` (one shared atlas UV) |
| `nature_lib.py` | mesh builder, periodic hash noise, primitives (hull, loft, lathe, blob), seamless tile normals |
| `specs/nature.json` | contract numbers per prop (fit, footprint, height, segment, blocks, seed, atlas density) and the surface kinds the bake paints |
| `bake_nature.py` | Cycles bake of the atlas: `assets/textures/world/nature/world_nature_{albedo,normal,orm}.png` |
| `prep_sources.py` | copies the CC0 tiling sources from `/data/art/cache` to `assets/textures/world/nature/source/` (512 px, bake input only, `.gdignore`) |
| `write_imports.py` | Godot import settings of the PNGs and glbs, shared materials `world_nature.tres` / `world_nature_canopy.tres` |
| `check_nature.gd` | Godot contract check (nodes, extras, footprint / height / canopy circle, tris, shared materials, tile seams, atlas import) |
| `render_nature.py`, `compose_nature.py` | kit sheet renders (3/4 approval light, game camera with pz4g, footprint overlays, a map scene) |

## Rebuild (from the worktree root)

```bash
python3 assets/source/world/nature/prep_sources.py            # only after new downloads (cache -> repo, 512 px)
blender -b --factory-startup -P assets/source/world/nature/build_nature.py -- --out assets/models/world   # ~6 s, deterministic
flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/world/nature/bake_nature.py   # GPU, see README timing
python3 assets/source/world/nature/write_imports.py
godot --headless --path . --import
godot --headless --path . --script res://assets/source/world/nature/check_nature.gd
blender -b --factory-startup -P assets/source/world/nature/render_nature.py -- --out <dir> --views close,game,footprint,scene
python3 assets/source/world/nature/compose_nature.py --renders <dir> --out <dir>/sheet.png --footprint <dir>/footprint.png
```

Any change of the builder or the spec's props changes the atlas layout: rebuild the glbs **and** rebake (the bake
rebuilds the same geometry in memory, so it always matches the builder code it runs with).

## How it is built

- **Axes**: Blender X = along the prop (tile direction), Y = Blender forward (Godot -Z), Z up; origin = centre of the
  nominal footprint on the ground. `footprint_m` = [x, depth] = Godot [x, z].
- **Tiles** (`wall_stone_low`, `wall_stone_high`, `fence_wood_low`, `hedge_bocage`, `bridge_rail_stone`): the profile is
  swept along X with noise that is periodic over the segment (`noise1/noise2(..., period)`), so the cross-section at
  x = -L/2 equals the one at +L/2; pieces that do not cross the joint (coping stones, posts, clumps, pilasters) stay
  inside the segment; smooth normals wrap over the joint (`seamless_normals`, custom split normals); in the bake the
  textures repeat a whole number of times per segment, the procedural noise runs on a circle of circumference L and the
  AO sees copies of the segment at +-L and +-2L. Survives the view's +-20 % length scale (nothing assumes a length).
- **Trees**: `Trunk` (+ branch stubs) and `Canopy` (lumpy icosphere clumps, smooth) as separate meshes, canopy
  vertices clamped to r <= 2.73 m and z <= 9.97 m; materials `world_nature` / `world_nature_canopy` (same atlas).
- **Rocks**: convex hulls of 3-7 jittered point clouds (flat bottoms, flattened tops for bedding planes), flat shaded,
  then scaled to exactly the nominal box.
- **Bridge deck** (`stretch`, `blocks: none`): road setts at 0.06 m (ramped to 0 over the last metre), kerbs 0.25 m,
  footways 0.20 m under the rails, spandrel faces, two segmental arch soffits and a pier, all below 0 except the top
  0.2 m (`below_ground_m` 3.2 in the extras). Nominal 28 x 18 m = front_01 decal (28 x 16) + both rail strips.
- **Atlas**: smart-project per mesh, texel density equalised over all props, then weighted by the prop's `density`
  (trees / rocks / the deck lower, walls / clutter higher), one pack into 0..1.
- **Bake** (`bake_nature.py`): every surface kind of `specs/nature.json` is a Cycles shader: CC0 source box-projected
  in object space (`tile_m`), graded (saturation, value, tint mix), large-scale value variation, procedural layers
  (moss on top faces, lichen speckles, dirt band at the ground, vertical streaks, worn edges from a bevel mask), cavity
  from the height map, sky-facing shading on foliage, ray-traced AO (partly into the albedo, fully into ORM.r, floored
  at 0.5). Normal map from the box-projected height maps (bump), OpenGL Y+. Fixed seed.

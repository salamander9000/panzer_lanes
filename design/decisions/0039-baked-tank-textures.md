# 0039: Baked per-tank textures (texture bake post-process)

- Status: Accepted (look pending David, see APPROVALS)
- Date: 2026-12-01
- Decided by: orchestrator (tank-texture-look task, ROADMAP 5.1 / 5.4), after David's ADR 0010 amendment 2026-12-01
- Amends: [0035](0035-shared-tank-surface-shader.md) (the procedural surface stays for tracks, wave units, structures
  and tanks not yet baked)

## Context

David (2026-12-01) found the realism pass (palette colours + the procedural shader of ADR 0035) still "plain colour"
and asked for a *Steel Division*-level surface: weathering, realistic colours, AO, edge wear, dust / mud, streaks,
markings, an optional camouflage. Our models carry only a palette UV (every face collapsed onto a colour cell), so
they cannot hold painted detail. A parallel task builds new tanks with the same builders, so the builders must stay
untouched, and every later tank and wave unit must get the look mechanically.

## Decision

- **A separate, generic post-process** `assets/source/tanks/texture_bake.py` (headless Blender, Cycles on the GPU,
  fixed seed) runs on a builder's finished glbs (`<id>.glb` + `<id>_variants.glb` together): unique UV unwrap into
  **one 2048² atlas per family** (base, variants, kits, conversion parts), bakes paint (palette x vertex colour), AO,
  curvature / edge, cavity and height masks, then composites own procedural weathering plus three CC0 ambientCG grime
  layers into `<id>_albedo.png` (+ `<id>_albedo_camo.png`), `<id>_normal.png`, `<id>_orm.png`
  (`assets/textures/tanks/<id>/`). Settings in `assets/source/tanks/bake/defaults.json` + `bake/<id>.json`; builders
  and specs are not edited. Markings are painted crisp from the spec's `paint.markings`.
- **glb contract**: body meshes get TEXCOORD_0 = atlas (Godot's tangents follow the normal map), TEXCOORD_1 = old
  palette UV, material `<id>_body`; tracks keep `tank_track` and their scroll UV. Node names, hierarchy, extras and
  muzzles are unchanged (check_variants results identical). The bake is idempotent: an unbaked builder glb is cached as
  its input (`/data/art/work/panzer_lanes/tank_texture/<id>/input/`); two runs give byte-identical output.
- **Godot side**: own shader `assets/textures/tanks/tank_baked.gdshader` (albedo / normal / ORM + a close-up detail
  grain fading by 40 m; 4 texture reads) with the ADR 0035 game contract (`albedo_tint`, `uv_offset`, `roughness`,
  `metallic`, `specular`), per-tank materials `<id>_body.tres` / `<id>_body_camo.tres` mapped in the glb `.import`.
  Camouflage per model: `"camo": true` in `data/view/models.json` (validator key `camo?`), or `PL_TANK_CAMO=1` for
  screenshots. Textures VRAM-compressed with mipmaps (BC7 albedo / ORM, BC5 normal; `tools/tank_texture_imports.sh`).
- **Checks**: `assets/source/tanks/check_textures.gd` (materials, UVs, tangents, compression, VRAM, draw calls per
  loadout); `tools/perf_tanks.sh` (fps with 10 tanks + 4 units on the real GPU).

## Consequences

- Cost per family: 16 MB VRAM (21 MB with the camo albedo loaded), same draw calls (7-9 per tank), no measurable
  GPU time (GTX 1080 Ti, 2560x1440, 10 tanks + 4 units: 4.65 ms vs 4.60 ms GPU).
- Rollout per tank: run the bake (5-8 min GPU) + an optional `bake/<id>.json` (paint tones / camo / markings),
  import, check, shots; a rebuilt builder glb is picked up automatically.
- A builder change to a baked tank needs a re-bake (the atlas follows the geometry); the bake drops zero-area
  triangles (check_variants triangle counts a few lower).
- The vertex-alpha weathering mask (ADR 0035) is unused on baked bodies; `check_weathering.gd` stays for tracks,
  units and unbaked tanks.

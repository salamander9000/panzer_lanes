# 0035: Shared tank surface shader and a baked weathering mask

- Status: Accepted (look pending David, see APPROVALS)
- Date: 2026-12-01
- Decided by: orchestrator (model-realism task, ROADMAP 5.1)

## Context

David (2026-11-30) asked for the approved Pz IV G and M4 to look "a little bit more realistic ... and probably make
textures more real". The models had one shared palette StandardMaterial3D (flat colour per palette cell, vertex-colour
grime), so plates looked like plastic. The look must stay the stylised family (ADR 0010 / 0017), read at the game
camera, cost little with ~10 tanks plus waves on screen, and every later tank must get it without extra work.

## Decision

- `tank_palette.tres` / `tank_track.tres` become ShaderMaterials on one shared shader
  `assets/textures/tanks/tank_surface.gdshader`. Contract the game code relies on: `albedo_texture`, `albedo_tint`
  (wreck tint), `uv_offset` (track scroll), `roughness`, `metallic`, `specular`; `ViewUtil.set_tint` /
  `set_scroll_v` handle both material kinds. ALBEDO stays palette x vertex RGB x tint; `realism = 0` gives the old look.
- The realism layer is procedural on top: object-space triplanar steel grain + mottle from one own 512 px detail
  texture (`tank_detail.png`, built from CC0 ambientCG Metal029 by `assets/source/textures/build_tank_detail.py`),
  cast grain from surface curvature (no mesh data), dust / mud driven by height and a **weathering mask baked by the
  builder into vertex-colour alpha** (alpha 1 = clean), tread on the track material that moves with the scroll.
  Detail normals fade out by 70 m, so the game camera sees value and colour only.
- The mask is opt-in per spec (`paint.weathering`, defaults in `palette.json` `weathering`); models without it keep
  alpha 1 and get only the light grain / low automatic dust. Wave vehicles and structures share the material.

## Consequences

- Every new tank gets the same surface for free by using the shared material and adding `paint.weathering: {}`.
- Blender approval renders don't show the shader (only a mask preview, `render_views.py --weathering preview`);
  material evidence must be in-game shots.
- One extra 1.4 MB texture and ~9 texture reads per pixel on tank pixels; negligible at the game camera.
- Tuning values live in the two `.tres` files (art, not gameplay data).

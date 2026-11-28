# Art style and the tank builder

- Status: draft (Phase 4; greybox until then)
- Decisions: [ADR 0010](../decisions/0010-stylised-low-poly-own-builder.md)

## Look

Stylised low-poly, **not too low**: a tabletop diorama of WW2 tanks. Clean, slightly chunky shapes; real proportions
and silhouettes (a Tiger reads as a Tiger, a T-34 as a T-34 from the game camera); bevelled edges; one shared palette
texture; simple decals (crosses, stars, numbers); light weathering via vertex colour or a shared grime mask. Detail
that reads from ~40 m above: hatches, cupola, mantlet, muzzle brake, road wheels, track guards, Schürzen, tools as
simple blocks. No rivets, no tiny bolts.

The first two finished tanks (Pz IV H, M4 Sherman 75) set the **quality bar**; David approves renders
(`design/models/<id>/`), then every other tank is built to the same bar by the same builder.

## Why it holds together

- One pipeline: every tank comes from the same script, so bevels, palette, texel density and detail match.
- The look comes from lighting (sun + sky, shadows, SSAO, tonemapping, a little bloom), colour grading and effects,
  not from polygons.
- No humans anywhere (waves are vehicles), so no animation problems.

## Tank spec (data for the builder)

`assets/source/tanks/specs/<tank_id>.json` (or inside `data/tanks/<id>.json` under `model`; decide in Phase 4):

- hull: length, width, height, plates (front upper/lower, sides, rear, roof) with slopes - the same slopes as the
  armour data where possible
- tracks/wheels: count, diameter, return rollers, sprocket front/rear, skirts
- turret: shape type (box, cast round, hex), size, position, mantlet, cupola, hatches
- gun: calibre class, barrel length, muzzle brake type
- details: list of named parts (stowage box, exhausts, spare tracks, ...)
- paint: base colour from palette, camo pattern id, markings

Builder: Blender Python in `assets/source/tanks/build_tank.py`; output `assets/models/tanks/<id>.glb` with nodes
`Hull`, `Turret` (pivot at the ring), `Gun` (pivot at the trunnion), `Muzzle` empty, `TrackL`/`TrackR` (UV scroll
material), `Wheels*` (optional spin), collision not needed (sim uses data shapes). Triangle budget ~3-8k per tank
(to be set by the quality bar).

## In-game motion (game/, all code)

Turret yaw, gun recoil, track UV scroll and wheel spin from speed, small hull pitch on accel/brake, suspension bob,
dust trail, exhaust puffs, muzzle flash + smoke, tracer, impact sparks / dirt, ricochet spark, burning wreck.

## World

Greybox until Phase 4; then terrain with a few CC0 Poly Haven textures (hotf's credited ones may be copied),
low-poly houses, walls, hedges, trees and props built in the same style (own scripts). Planes for call-ins in the
same style.

## Reuse from hotf

Allowed: hotf's CC0 Poly Haven textures and CC0 / CC BY sounds with their credit lines (copy them into
`CREDITS.md`). Not: hotf's Sketchfab tank models (different style), anything from `/data/art/archive/`.

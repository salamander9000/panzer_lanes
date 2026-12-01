# 0010. Stylised low-poly (not too low) from our own Blender builder; no humans
- Status: Accepted
- Date: 2026-11-28
- Decided by: David + architect
- Area: art

## Context
hotf's realistic look came out clunky: models from many authors that don't match, realistic humans with retargeted
animation, and a realism bar the rest of the scene couldn't meet. Tanks are rigid (hull, turret, gun), so motion is
simple code; consistency is the real problem.

## Decision
- Stylised low-poly, **not too low**: clean shapes, readable historical silhouettes, one shared palette, consistent
  bevels and detail level. The exact level is set by the first "finished" tanks David approves.
- Every tank is a **spec** (dimensions, plates and slopes, turret, gun, wheels, colours) built by one Blender script
  into a glb with Hull / Turret / Gun pivots. Armour slopes in the spec can come from the same data as the rules.
- Sketchfab models and photos only as proportion references; CC0 textures/HDRIs allowed.
- The look comes from lighting, shadows, grading and effects. No humans: waves are vehicles.
- Greybox (boxes) first; art pass in Phase 4. Detail: [specs/art_style.md](../specs/art_style.md).

## Alternatives
- Realistic downloaded models: inconsistent, slow to adjust, the world must match them.
- Very low poly / toy look: cheap but David wants more than that.

## Consequences
- Adding or changing a tank = edit a spec and rebuild, same quality every time; no CC BY credit burden.

## Amendment (2026-12-01, David): textured, weathered, realistic colours
After the realism pass (A19): "more detail is fine, but just plain colour on top of it does not sell 'tank'". The
look moves from flat palette colours toward **painted, weathered textures and realistic colours**, at roughly the level
of *Steel Division* (not War Thunder): baked ambient occlusion, edge wear / chipping, dust and mud, rust and grime
streaks, period paint tones (optionally camouflage), markings, normal detail for welds / castings. Shapes stay ours,
from the builder; the textures come from our own bake step plus CC0 materials. Proved first on the Pz IV G and M4
(look study, David approves), then rolled out to every tank and wave unit. Performance must allow a 5v5 match.

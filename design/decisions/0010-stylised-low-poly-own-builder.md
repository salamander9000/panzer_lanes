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

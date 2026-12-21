# 0072. Attached details: nothing hovers off the armour, checked by a tool

- Status: Accepted
- Decided by: David (the rule, 2026-12-21: "make it rule and call subagents to fix it"), orchestrator (wording, the checker, tolerances)
- Extends [0017](0017-reference-driven-tank-models.md) (reference-driven models) and [0039](0039-baked-tank-textures.md) (markings baked into the texture).

## Context

David saw details standing off tank surfaces: Panzer IV G turret side escape doors that float where the flat side plate
turns in to the rear plate (measured 13 mm at the front of the door to more than 10 cm at its rear end), and a turret
number on the Panther that looked like a plate in front of the armour. Critics had passed both: the 2026-12 packs had
no view along the surfaces, and the builder joins every part into one mesh per node, so a part that touches at its
centre or one end looks attached in ordinary 3/4 renders.

## Decision

- **Rule** (one place: [MODEL_GUIDE section 2, rule 19](../process/MODEL_GUIDE.md#2-get-it-right-in-round-1); critic side:
  [CRITIC_GUIDE 1.7 and section 2](../process/CRITIC_GUIDE.md#17-build-faults)): markings are paint and lie fully on one flat
  plate; doors, hatches, ports, visors, hinges and handles sit on or in the armour along their whole outline; stowage
  has visible supports; intentional stand-offs are declared on the spec part (`"standoff": "<reason and support>"`).
  Critic packs include grazing-angle close-ups of both turret sides, the turret rear and the hull sides; a visible
  hover on a main surface is a fix-now fault.
- **Checker**: `assets/source/tanks/check_attached.py` (headless Blender) rebuilds the placement of every box-type spec
  part, samples its whole contact face and casts against the exported glb mesh; it fails on a gap above the tolerance
  anywhere on the footprint, on unsupported parts and on markings that do not lie on one flat plate. Command and
  tolerances: [MODEL_GUIDE 1.10](../process/MODEL_GUIDE.md#110-checks).

## Consequences

- Every new model and every model change passes `check_attached.py` before a critic round.
- Curved / lathe / convex parts (cylinders, cast mantlets, handles as rods) are not measured by the tool; the grazing
  close-ups cover them.
- Fixes to existing tanks keep silhouettes and approved looks; a fix that changes a turret or hull shell is reported
  with its effect on the data dimensions.

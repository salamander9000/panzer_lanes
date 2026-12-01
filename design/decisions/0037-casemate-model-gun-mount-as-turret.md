# 0037. Casemate tank models: the gun mount is the `Turret` node
- Status: Accepted
- Date: 2026-12-01
- Decided by: orchestrator (models-t1 task)
- Area: art
- Builds on: [ADR 0025](0025-model-variants-parts-glb.md), node contract in [art_style as built](../specs/art_style.md#as-built)

## Context
The view (`game/view/tank_view.gd`) needs `Hull` > `Turret` > `Gun` > `Muzzle` in every tank glb, yaws `Turret` by
the gun's yaw relative to the hull, recoils `Gun` and shifts / tilts `Turret` on the wreck. A casemate tank (StuG III,
later Jagdpanzer IV, M10 is turreted) has no turret: the sim keeps its gun within `turret.gun_arc_deg` of the hull axis
and puts the muzzle `barrel_length_m` ahead of the hull centre (pivot offset 0).

## Decision
- The whole casemate superstructure is part of `Hull`.
- `Turret` is the **gun mount**: a small mesh with its origin on the real traverse pivot inside the casemate front
  (where the real gun sits, also off the centre line: StuG +0.11 m right); it yaws within the gun arc.
- `Gun` (origin on the trunnion) carries the mantlet that elevates with the gun; `Gun_<id>` variants include their own
  mantlet / mount (ADR 0025).
- `check_variants.gd` has a casemate mode (data `turret.casemate` or no `shape.turret`): no ring check, the muzzle is
  measured forward from the hull centre against `barrel_length_m`, its height and lateral offset are printed.
- The team plate hangs on the gun mount (`team_plate_position_m` in its frame), placed over the casemate roof.

## Consequences
No game code change: casemates draw through the same contract. The sim muzzle stays on the centre line (the StuG's
0.11 m lateral offset is not simulated). The wreck pose shifts / tilts the gun mount like a turret (see BUGS for how it
looks); a casemate-specific wreck pose would be a view change.

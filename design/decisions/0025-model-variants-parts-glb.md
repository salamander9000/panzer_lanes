# 0025. Model variants ship as a parts glb next to the unchanged base glb
- Status: Accepted
- Date: 2026-11-30
- Decided by: orchestrator (model-variants task)
- Area: art
- Implements: [ADR 0024](0024-upgrades-change-the-model.md)

## Context
ADR 0024 lets guns select turret variants and armour kits select hull variants or add parts. The game already draws
`pz4g.glb` through the node contract (`Hull` > `Turret` > `Gun` > `Muzzle`, `TrackL/R`, `WheelsL/R`,
[art_style](../specs/art_style.md#as-built)) and looks nodes up by name. Hidden-by-default nodes are not reliable
through Blender's glTF export and Godot's import, and Blender object names must be unique (no second `Muzzle`).

## Decision
- `<id>.glb` stays the **base combination** (approved look, same nodes, same build). The game keeps working unchanged.
- `<id>_variants.glb` (same builder module, `--variants`) holds every swappable part as a **top-level node**, each
  with glTF extras `slot`, `variant`, `attach` and (kits) `for`:
  - `Gun_<gun id>`: one per gun of the tank, base gun included; origin at its trunnion, transform = its pose in the
    `Turret` frame of the turret it belongs to (extras `turret`); child `Muzzle_<gun id>` at the tip.
  - `Turret_<variant>` (only tanks with turret variants, base included): mesh with the origin on the ring centre,
    transform = its pose in the `Hull` frame.
  - `Hull_<variant>` (only tanks with hull variants, base included): mesh in the `Hull` frame; running gear, tracks
    and the ring position stay shared (a variant that moves the ring says so in extras `ring_pos`).
  - `Kit_<model_part>` or `Kit_<model_part>_<hull/turret variant>`: add-on meshes in the frame of `attach`
    (`Hull` or `Turret`).
- Assembling a loadout in the view: instance `<id>.glb`; take `Hull.mesh` from `Hull_<kit model.hull>`,
  `Turret.mesh` from `Turret_<gun model.turret>`, `Gun.mesh` + transform from `Gun_<gun id>` and the `Muzzle`
  transform from its `Muzzle_<gun id>`; add the `Kit_*` nodes of the fitted kits' `model_parts` (the one whose `for`
  matches the current hull / turret variant) under `attach`. Every combination keeps the contract by construction.
- The builder checks every combination headless (`assets/source/tanks/check_variants.gd`).

## Consequences
- One extra file per tank, no change to the shipped base. The game-side swap (view) and the data keys
  (`model.hull`, `model.turret`, `shape` overrides) are wired by a later task; the keys and hit-box sizes are listed in
  [art_style as built](../specs/art_style.md#as-built).
- Separate full-combination glbs (12 for the Pz IV) were rejected as duplication; toggled hidden nodes inside one glb
  were rejected because hidden state does not survive export / import reliably.

# tank_traps
- Date: 2026-11-30
- Made by: gpt-artist for structures
- What: three Czech angle-iron hedgehogs with centre gussets and snapped-steel wreck
- Source / licence: own work; real proportion photo outside git
- Status: pending David (A9)

Model: `assets/models/structures/tank_traps.glb`. Conservative6.2x2.1m group placement envelope
(includes the gaps); actual5.709x2.105m,1.61m high.1472 intact triangles,396 wreck.
`closeup_front34.jpg`, `side.jpg`, `top.jpg`, `wreck.jpg`: model-only approval evidence.
Three perpendicular L-section beams per obstacle,2.1m length, centre joining plates; dark steel,
lighter bevel edges and a few bolt heads reuse tank entries. No solid cuboid/I-beam substitutes.
Limits: angle leg0.18m instead of nominal0.14m, visual thickness25mm, for game-scale read;
not every historical rivet/hole. Centre marker is supported on the central gusset.

**Critic round1:** ready-for-David; no fix requested. GLB, geometry and materials are unchanged in the single
fix round. Only the common evidence was rerendered. 1472 intact /396 wreck triangles unchanged.

Full reproducible commands, reference URLs, importer contract and limitations:
[structure pipeline](../../../assets/source/structures/README.md).
David's single review folder: `/data/panzer_lanes/review/2026-11-30_structures/`.

Both fresh critics: **ready for David**; recognizable angle-section hedgehogs and believable scale.
Chunkier beams are a deliberate camera-read adaptation. S4 backlog: team plate dominates the central trap (B063).

## Texture bake (2026-12-03, task map-assets)

Baked look of the tanks via `assets/source/units/bake/bake_group.py` (group atlas, wreck baked too; geometry and
triangles unchanged). Rusty steel (Rust 009 layer). Critic R1: yes / mostly; orange rust strongest saturation in the set, reads brick-red far out (backlog / taste for David). Fix round: TeamMarker on the shared white `assets/textures/team_marker.tres`, so the runtime
tint is the true team colour. Critique log and commands: [units README "Texture bake"](../../../assets/source/units/README.md#texture-bake-2026-12-03-task-map-assets).

# at_gun_bunker
- Date: 2026-11-30
- Made by: gpt-artist for structures
- What: Regelbau667-inspired AT casemate, pedestal gun and separate collapsed wreck
- Source / licence: own work; proportion references outside git
- Status: pending David (A9; one critic fix round complete)

Model: `assets/models/structures/at_gun_bunker.glb`. 6.4x6.8m body envelope, nominal2.65m high
(vent2.744m); gun extends to5m forward of origin. 1320 intact triangles, 520 wreck.
`closeup_front34.jpg`, `side.jpg`, `top.jpg`, `wreck.jpg`, `gun_extremes.png`: model-only approval evidence.
Wide, dark actual embrasure and exposed gun read from above; substantial clean roof is intentionally larger
than a tank. Adapted exposed portion and roof notch, not an exact historical667. Fixed gun no humans.
Initial self-check removed coplanar shell overlap. Limits: no earth banking/underground interior; clean concrete.

**Critic fix round:** suppressed bright internal join bevel lines while retaining roof silhouette highlights;
bounded lower-wall vertex-value variation. Wreck now has chipped/broken slab edges, skewed fractured pieces and
a jagged surviving rear corner instead of tidy blocks on an intact tray. Rear evidence added:
`closeup_rear34.jpg` and the central `07_rear_access.png`. References unchanged. No further geometry fix round.

Full reproducible commands, reference URLs, dimensions, importer contract and limitations:
[structure pipeline](../../../assets/source/structures/README.md).
David's single review folder: `/data/panzer_lanes/review/2026-11-30_structures/`.

Fresh critic R2: **ready for David**; convincing mass and readable throat / gun. R667-inspired adaptation, not a
replica. S4 backlog: pristine concrete, understated rear entrance and generic rubble identity (B063).

## Texture bake (2026-12-03, task map-assets)

Baked look of the tanks via `assets/source/units/bake/bake_group.py` (group atlas, wreck baked too; geometry and
triangles unchanged). Weathered grey concrete (stains, board marks, damp foot), Dunkelgelb gun. Critic R1: yes / yes; marker takes both colours. Fix round: TeamMarker on the shared white `assets/textures/team_marker.tres`, so the runtime
tint is the true team colour. Critique log and commands: [units README "Texture bake"](../../../assets/source/units/README.md#texture-bake-2026-12-03-task-map-assets).

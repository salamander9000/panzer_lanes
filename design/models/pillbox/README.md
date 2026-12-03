# pillbox
- Date: 2026-11-30
- Made by: gpt-artist for structures
- What: compact regular-hexagonal FW3/22-inspired concrete pillbox
- Source / licence: own work; plan reference outside git
- Status: pending David (A9; one critic fix round complete)

Model: `assets/models/structures/pillbox.glb`. Conservative3.8x3.34m placement envelope,1.93m high.
1504 intact triangles,460 wreck. Five actual recessed loopholes, rear low doorway; no crew/gun.
`closeup_front34.jpg`, `side.jpg`, `top.jpg`, `wreck.jpg`: model-only approval evidence.
Regular hexagonal roof gives a distinct small-bunker silhouette beside the much larger AT casemate.
Initial self-check moved window surrounds inward to the wall plane. Limits: simplified interior and clean
concrete, no camouflage; plan-led generic FW3/22, not Tobruk. External photo download blocked this pass.

**Critic fix round:** the original lower hexagonal solid wrongly blocked the rear entry up to0.92m.
It now has a ground-level0.82m-wide rear channel with a dark recess reaching ground. Verified rear3/4 evidence:
`closeup_rear34.jpg` and central `07_rear_access.png`. Construction-join highlights reduced; bounded lower-wall
value breakup. Wreck keeps a chipped **hexagonal** base and jagged surviving shell sections with irregular
fractured rubble, no square tray. References unchanged. No further geometry fix round.

Full reproducible commands, reference URLs, importer contract and limitations:
[structure pipeline](../../../assets/source/structures/README.md).
David's single review folder: `/data/panzer_lanes/review/2026-11-30_structures/`.

Fresh critic R2: **ready for David**; hexagonal form, loopholes and ground-reaching rear access read clearly.
Plan-based historical proportions remain less supported without an exterior photo. S4 concrete / wreck polish: B063.

## Texture bake (2026-12-03, task map-assets)

Baked look of the tanks via `assets/source/units/bake/bake_group.py` (group atlas, wreck baked too; geometry and
triangles unchanged). Weathered grey concrete. Critic R1: yes / yes; marker takes both colours (now on the white `team_marker.tres`). Fix round: TeamMarker on the shared white `assets/textures/team_marker.tres`, so the runtime
tint is the true team colour. Critique log and commands: [units README "Texture bake"](../../../assets/source/units/README.md#texture-bake-2026-12-03-task-map-assets).

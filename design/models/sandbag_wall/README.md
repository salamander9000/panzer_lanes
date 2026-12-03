# sandbag_wall
- Date: 2026-11-30
- Made by: gpt-artist for structures
- What: six-course low sandbag wall with broken joints and alternating headers/stretchers
- Source / licence: own work; US FM5-15 proportion reference outside git
- Status: pending David (A9; one critic fix round complete)

Model: `assets/models/structures/sandbag_wall.glb`. Conservative4.24x0.84m placement envelope;
actual sacks4.167x0.549m,0.90m high.5624 intact triangles,1440 wreck.
`closeup_front34.jpg`, `side.jpg`, `top.jpg`, `wreck.jpg`: model-only approval evidence.
Flattened octagonal pillows rather than spherical sacks/rigid bricks. Colours from shared world
entries plus tank olive-drab-worn; the bag thickness is modestly exaggerated from FM5-15 for readability.
Limits: repetitive clean sacks, no tied ends/stitches; a short vertical game-cover wall, not a
full earth-backed breastwork. Wreck is a low spilled pile, not a tinted standing wall.

**Critic fix round:** replaced the neat uniformly black wreck course with deterministic sideways offsets,
rotations, four partly overlapping upper sacks and retained dusty sack tones among charred sacks.
Intact bags receive bounded4% width/depth variation and <1degree yaw; course/base heights remain fixed.
References unchanged. No further geometry fix round.

Full reproducible commands, reference URLs, importer contract and limitations:
[structure pipeline](../../../assets/source/structures/README.md).
David's single review folder: `/data/panzer_lanes/review/2026-11-30_structures/`.

Fresh critic R2: **ready for David**; low-cover scale, flattened sacks and spilled wreck pass.
S4 backlog: sack profiles / crown remain regular and team plate dominates the low silhouette (B063).

## Texture bake (2026-12-03, task map-assets)

Baked look of the tanks via `assets/source/units/bake/bake_group.py` (group atlas, wreck baked too; geometry and
triangles unchanged). Hessian sacks (CC0 hessian_230), olive sacks kept. Critic R1: yes / yes. Fix round: TeamMarker on the shared white `assets/textures/team_marker.tres`, so the runtime
tint is the true team colour. Critique log and commands: [units README "Texture bake"](../../../assets/source/units/README.md#texture-bake-2026-12-03-task-map-assets).

# render_views game camera vs the real game (B328, 2026-12-08)

[side_by_side.png](side_by_side.png), 2x nearest-neighbour crops of 1920x1080 frames, pz4g heading north, 21.2 m
south of the camera focus (where the duel frame had it):

| Panel | Source | Tank on screen (body w x h, px) |
|---|---|---|
| in game | `PL_SHOT_RES=1920x1080 tools/shot.sh res://game/duel/duel.tscn 40 <png> -- --autostart --player=pz4g --target=tiger1 --demo` | 32 x 54 |
| render_views now | `render_views.game_cam` (fitted from data: 147.7 m, rectangle 153.6 x 104 m) | 32 x 53 |
| render_views before | the old fixed 103 m | ~45 x ~76 (~40 % too big) |

Why 147.7 m and not the 125 m the trial assumed: the default range preset is `short` (`data/rules/ranges.json`
`defaults`), which has `camera_fit`, so the duel and match fit a default rectangle made from the tank's 50 m sight
(`CameraMath.rects_from_sight`: 2 x (50 x 1.0 + 2) = 104 m tall, ratio of 130 x 88), not the fixed `zoom_rects_m`.
The greybox pz4h check gave the same answer (top width 32 px measured, 31.3 predicted at 147.7 m, 36.9 at 125 m,
44.6 at 103 m).

Glb byte check for B327 (scratch, not committed): pz4g built through the live `blender` MCP before the fix
1011528 bytes with `scenes[0].extras` `blendermcp_*`; after the fix 1011460 bytes, sha256 `c87c4ec0...` = the
headless `--factory-startup` build.

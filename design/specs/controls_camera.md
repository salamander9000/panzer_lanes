# Controls, camera, HUD

- Status: ready (Phase 1)
- Decisions: [ADR 0004](../decisions/0004-elevated-follow-camera.md), [0005](../decisions/0005-tank-controls-mouse-turret.md)

## Controls (default, rebindable later)

| Input | Action |
|---|---|
| W / S | throttle forward / reverse |
| A / D | turn hull left / right |
| Mouse | turret aims at the ground point under the cursor |
| LMB | fire |
| RMB (hold) | precision aim: camera look-ahead further toward the cursor, slight zoom |
| Mouse wheel | zoom within a small range |
| 1-4 | use inventory item (Phase 2+) |
| B | shop (at the HQ, Phase 2) |
| Tab | scoreboard (Phase 2) |
| Esc | pause menu (vs AI only) |
| F1 | toggle control scheme (Phase 1 test only) |
| F2 | toggle camera (Phase 1 test only) |

- The aim point is the cursor ray hit on the ground plane (y = 0), clamped to gun range for the reticle.
- **Scheme B (test)**: screen-relative WASD: the hull turns toward the pressed direction (8 directions) and drives
  there; S alone reverses along the current heading. Kept only if David prefers it.

## Camera

- Elevated follow: pitch ~55 deg, distance so a medium tank is ~150-200 px tall at 1080p, fixed north-up.
- Look-ahead: camera target = tank + `lookahead * (cursor - tank)` clamped (e.g. 0.25 of the way, max 25 m); RMB raises it.
- Smoothing: critically damped follow, no lag that makes aiming feel late.
- Zoom range small (e.g. 0.8x-1.3x). No free camera in play (a debug free camera is fine).
- Ultrawide (3440x1440) must work: horizontal FOV must not give a big advantage; clamp to a max horizontal view.
- **Third person (test only)**: behind the turret, ~8 m back, 3 m up; mouse yaw turns the turret. Compare once.

## HUD (Phase 1)

- Bottom centre: HP bar, reload ring around the cursor (fills while loading), ammo type.
- Armour outline on the own tank ([tank_combat](tank_combat.md#feedback-game)).
- Enemy HP bars over enemy tanks; hit markers; small kill feed.
- Range indicator in the reticle (in range / out of range colour).
- Pause menu: restart duel, bot difficulty, control scheme, camera, quit.

## Duel scene (Phase 1)

`game/duel/duel.tscn`: arena from `data/maps/duel_arena.json`, player tank and one bot (choose tanks and bot level
in a small start panel), restart key R. Launch: `tools/play.sh res://game/duel/duel.tscn`.

## As built

(filled in by the implementing orchestrator)

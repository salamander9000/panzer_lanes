# Target practice duel (roadmap 1.5)
- Date: 2026-11-28
- Made by: playtester for orchestrator task duel-view
- What: greybox duel scene vs a stationary target: start panel, first PEN hit, kill + wreck + kill feed, pause menu
- Source / licence: own work (in-game screenshots, Xvfb software render 1280x720)
- Status: pending David (APPROVALS A2)

Taken before the fix round (hit-marker outline and stacking, button frames, banner hidden under the pause menu
came after); layout and content are otherwise current.

| File | Shows |
|------|-------|
| `01_start_panel.png` | Start panel: player tank, target tank, start scenario |
| `02_first_hit_pen.png` | PEN marker, enemy HP bar, reticle with range text and reload ring |
| `04_kill_wreck_killfeed.png` | Dark smoking wreck, kill feed, "TARGET DESTROYED" banner, armour outline grey |
| `05_pause_menu.png` | Pause menu (bot difficulty disabled "coming with the bot") |

Play it: `tools/play.sh` (the duel is the main scene).

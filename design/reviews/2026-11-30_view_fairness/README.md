# View fairness playtest (B031 shared-rect arrows, ADR 0018 HULL-DOWN tag, end banner), 2026-11-30

Playtester, Xvfb software render, worktree `pl-view-fairness` (uncommitted changes). Godot launched by hand with
`--resolution 3440x1440 -- --autostart --player=m4_75 --target=pz4g --opponent=still --start=headon --seed=1` and the MCP
attached; positions set with run_script (the enemy teleported), window resized to 1920x1080 for shot b.

| File | What |
|---|---|
| a_uw_arrow.png | 3440x1440 (viewport 2580x1080): enemy teleported to (85, 60), 85 m east of the player, in sight and outside the 130 m rectangle. No hull, no HP bar in the extra side area (ground and houses only); a red arrow "85 m" sits on the rectangle border (65 m, screen x 2056 of 2580, matches `screen_of`). |
| b_fhd_arrow.png | 1920x1080, same situation: the arrow sits at the same ground distance from the player (rect border), enemy not drawn. |
| c_hulldown_tag.png | Player east of `hedge_e` (30, 15), pz4g 41 m west right behind it: yellow "HULL-DOWN" tag over the enemy's name and bar. |
| d_own_hulldown.png | Sides swapped: the player (25, 15) behind the hedge, enemy 41 m east: yellow "HULL-DOWN" over the player's own tank, no tag over the (exposed) enemy. |
| e_you_win_banner.png | Win against `normal` bot: green "YOU WIN" + "R = restart  Esc = menu" at the top (y 12 %), wreck and reticle stay clear below. |

## Checked without a screenshot
- Still target (`--opponent=still`): `end_banner_text()` = "TARGET DESTROYED"; vs `normal` bot: "YOU WIN" (shot e) and "YOU LOSE" (player at 1 HP, bot killed it in < 15 s).
- Shot at the hull-down pz4g from 41 m (event log): `aim_height 2.05` (turret centre), `hull_down true`, shell `hit_height 2.53`, `over 1`, ended by range at x=-54: it flew over the target. One sample only (tests cover the statistics: `tests/sim/test_hull_down_spread.gd`).
- A bot (`normal`) walking in from (78, 82): while outside the rect `outside_view` = true, view hidden, one edge arrow; it hit the player (500 -> 400 HP) while outside the rect and a hit-direction arc was queued (`_hit_dirs` 1). Shots hitting while it was still drawn gave no arc, as designed.
- Debug output: nothing in the game log (no errors, no warnings). The MCP attached session does not capture stderr; the log of the hand launch (`/tmp/opencode/pl-vf.log`) has only the version, Vulkan line, bridge line and "duel: match seed ..." lines.

## Findings
No S1-S3 defects found.
- S4 (cosmetic, ui): the "HULL-DOWN" tag is very small and dim at default zoom (about 8-9 px text over a 1080p tank); easy to miss next to the name and bar (shots c, d). Own tag is readable but at the edge of "noticeable".
- S4 (cosmetic, ui): in shot e the reticle sits on top of the enemy wreck, so the wreck is hard to read at that moment; not a banner problem (the banner itself does not cover it).
- Note (test harness, not a bug): teleporting the enemy to (85, 60) puts it on the edge of `house_nw_m` and the sim logs an obstacle collision event for it.

## After the fix round (orchestrator)
- Tag enlarged: `hull_down_tag.font_size` 20, colour [1, 0.85, 0.1, 1] (HUD outline). Reticle on the wreck: B051.
- Balance (balancer, normal, seed 1): pz4g vs m4_75 head-on 200 runs 51.0 % (TTK 22.5 s), flank 200 runs 53.3 %;
  m4 mirror swap off 100 runs seat 0 60.3 % of decided; ladder 40 runs: m4 hard > normal 72.5-80 %, normal > easy
  100 %; pz4g hard > normal 47.5 % (50.5 % at 100 runs; was 30-34 % before hard `max_bloom_deg` 0.9), normal > easy
  90 %. Hit rate vs hull-down: ~91 % open, 87.5 % at mult 2.0, 66-79 % at 3.0 (chosen), 60 % at 4.0 (hull-down side
  wins 69 % in the flank start: too strong). Own time hull-down 0-6 % (B050).
- For David: `/data/panzer_lanes/review/2026-11-30_view_fairness/` (01-05).

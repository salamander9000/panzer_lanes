# 0043. Small fights first: skirmish without waves, the fight fits the screen, one step per play check
- Status: Accepted (experiment; each step ends with David playing)
- Date: 2026-12-01
- Decided by: David + architect
- Area: game | process

## Context
David played the first 5v5 match on lanes_01 and was disappointed: "whole gameplay is bad", "you have no idea what
is going on", "you are shooting at great distances, so you have to be zoomed out to have awareness and then you
cannot shoot", "you do not even know what to angle, what to shoot". The duel sandbox had felt "much better". The test
was also unfair to the design: ~15 fps (the 5v5 sim barely runs in real time on one core), allied bots wore the enemy
marker (B179), wave vehicles pushed his tank, wrecks ate shots. And the process failed: waves, economy, bots and
pacing were stacked on the duel in one night with no play check in between.

One finding is design: **the fight is bigger than the screen.** Guns reach 110 m and sight 100 m, the default view
shows ~44 m above and below the own tank; zoomed out to see the fight, tanks are too small to aim at.

Rejected in the discussion (David): an auto-gunner (slow shells would miss and frustrate), several weapons per tank
(would need a new damage profile), always-hit auto fire for now.

## Decision
- **Manual aiming stays.** Go back to what worked and grow in small steps, David plays each one: **2v2 without waves
  -> 3v3 without waves -> one small wave -> gold and shop -> bigger teams.** The step where it stops being fun is the
  layer to redesign. The match loop on lanes_01 stays in the game, parked.
- **Skirmish mode**: NvN (2v2, 3v3) with bots on a small map with cover, no waves, no gold or shop, respawn, a kill
  score to win; the player picks tank and loadout, bots take tanks of the chosen tier.
- **The fight fits the screen**: an engagement-range setting scales sight and gun range (and the bots' fight bands)
  so that everything that can shoot you is on screen at the default zoom. Presets to feel the difference in one
  session (short ~45 m, medium ~70 m, long = today's 110 m); the default zoom follows the sight. Supersedes the
  fixed 100 m of [ADR 0016](0016-fair-view-vision-range.md) while the experiment runs.
- **60 fps in a full match is a hard requirement** before David judges a mode again.
- **Fixes** (David): tank wrecks no longer stop shells (wrecks block movement only; amends
  [ADR 0032](0032-readable-damage-curve-no-hull-down.md) / tank_combat), wave vehicles cannot push a tank, supply
  trucks leave the waves for now.
- **Readability experiments** in the same build: a threat cue on the own hull (which visible enemy guns bear on you,
  coloured by whether they pen the face they would hit), always-on info plates (HP in 100-HP segments, front / side /
  rear armour, pen and damage), and the Phase 1 third-person camera (F2, ROADMAP 1.8) checked in the skirmish.
- **On hold** until the fight is fun at team size: the HUD build (A27 / A28), stat items ([ADR 0040](0040-stat-items-and-recipes.md)),
  the texture rollout, the balance pass, tier 3+ content.

## Alternatives
Auto-gunner / auto fire (Battle Tanks proper): kept only as a fallback if manual aim still fails once the fight fits
the screen at 60 fps. Keep building on the 5v5: no way to tell which layer breaks the fun.

## Consequences
- Tasks: `perf-60fps`, `skirmish` (mode, small map, range presets, fixes), `fight-readability` (threat cue, info
  plates, third-person check).
- Process: no more than one new gameplay layer between two of David's play checks.

# 0042. Match pacing: respawn grows with time, stronger waves after a depot, HQ fountain
- Status: Accepted
- Date: 2026-12-01
- Decided by: David
- Area: game

## Context
5v5 bot matches on lanes_01 never end (B159): 12 / 12 runs time out with both HQs untouched. Both teams brawl where the
lanes meet, depots flip back within 20-120 s, defenders respawn in 8-15 s next to two AT bunkers. Opening the HQ from
the start changed nothing; respawn x3 gave one HQ kill in 8 runs; a won 5v2 push does take the HQ (~14:25). Bots with
siege logic made no difference ([ADR 0041](0041-match-bots.md)), so the rules must give a won fight momentum.

## Decision
David picked four levers (2026-12-01):
- **Respawn grows with match time** (DotA-like): the respawn time per tier also rises with the match clock, so late
  deaths cost much more (first guess: ~8 s early, ~30-40 s by minute 15). Data in `data/rules/match.json`.
- **Stronger waves after a depot** (super waves): while a team holds the enemy's depot on a lane, its waves on that
  lane are stronger / bigger, so a won push keeps rolling toward the HQ. Losing the depot ends the bonus.
- **HQ heals like a fountain**: own tanks near their HQ heal quickly (radius and rate in data). Helps comebacks and
  shop trips; respawn growth and super waves must still let a winning team end the match.
- **Stat items as the gold sink** ([ADR 0040](0040-stat-items-and-recipes.md)): built after David's review of 0040,
  in its own task.

Not chosen: weaker HQ defences (can come later as a balance number).

## Alternatives
Weaker / fewer HQ bunkers or HQ HP; an easier HQ gate than holding the depot; bots only (tried, no effect).

## Consequences
- Task `match-pacing`: respawn growth, super waves, HQ fountain in the sim + data + HUD (respawn timer already shown;
  a super-wave marker on the lane; fountain ring at the HQ), bots use the fountain on shop trips and value depots.
- Success check (not balance): a 12-run 5v5 bot batch where most matches end by an HQ kill inside ~15-30 min.
- As built (match-pacing, 2026-12-01; all estimated, `data/rules/match.json`): respawn `respawn_s[tier]` + 2 s per minute after
  minute 2, cap +30 s (tier 0: 8 s -> 34 s at min 15); super waves on lanes within 40 m of the held enemy depot (lanes_01: the
  road) +1 halftrack +1 AT halftrack, hp x2, damage x1.5, decided at the wave's spawn tick; fountain 30 m round the own living HQ,
  8 %/s, only 3 s after the last combat (orchestrator: so an HQ defence is not immortal; no heal for structures). Batch 12 runs /
  30 min: 10 / 12 end by HQ kill (median 20:47, 8:00-27:59), 3 of them before 12 min; the Allies won all 10 (B160).

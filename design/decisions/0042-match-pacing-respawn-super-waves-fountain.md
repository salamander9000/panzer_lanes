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

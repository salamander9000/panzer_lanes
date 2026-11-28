# 0003. All numbers in data; historical baseline, tuned for fun
- Status: Accepted
- Date: 2026-11-28
- Decided by: David + architect
- Area: game

## Context
The tanks are historical, but the game is arcade. Real penetration and armour make some match-ups hopeless and
some tanks pointless.

## Decision
- No tank, gun, item or rule numbers in code; JSON in `data/` with `source` / `estimated` / `refs`.
- Historical values are the starting point (hotf's sourced gun and armour tables can be copied), kept next to the
  game value where they differ (`data/README.md`), then tuned for fun with batches.
- A Tiger must feel like a Tiger (front armour, gun), but no tank wins by reputation alone.

## Alternatives
- Pure history: authentic, unbalanced. - Pure invention: loses the point of WW2 tanks.

## Consequences
- Balancing is data work; the balancer proposes, the architect decides.

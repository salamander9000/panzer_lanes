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

## Amendment (2026-11-30, David)
Order of priority: **balance, fun, readability**, then history. Game armour and gun values are simplified
"effective" values. They may be lower than the real plate to stand in for weak spots (a Tiger's 100 mm front can be
less in the game), rounded to clean numbers, and the same across similar faces, so that a player reads armour from
the outline colours and a few rules of thumb, never from metallurgy. Real values stay under `historical` for
reference. Every number is a starting point that the balance batches and David's play keep tuning.

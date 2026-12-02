# 0047: The data holds the game-scale numbers; range presets are multipliers over it

- Status: Accepted
- Date: 2026-12-01
- Decided by: orchestrator (short-range-match, roadmap 2b.5)

## Context

[ADR 0045](0045-short-range-is-the-game-scale-flat-penetration.md) makes the short scale (sight ~50 m, gun ranges 35-50 m by
class) the game's scale. Until now the data was written for 110 m guns and 100 m sight, and the `short` preset of
[ADR 0043](0043-small-fights-first-fight-fits-the-screen.md) scaled it down at match build (range x45/110, sight x45/100, the
bot distances, ability distances and arc gravity). Keeping that would mean the numbers in `data/` are not the numbers in play,
and per-class gun ranges would have to be written at a scale nobody plays.

## Decision

- Every gun's `max_range_m`, every unit weapon and sight, tank sight (`rules/sim.json` 50 m), the bot fight distances
  (`ai/difficulty.json`, `ai/abilities.json`), the ability and status distances and the arcing guns' `gravity_mult` are written
  **at the game scale** (bot, ability and status distances: old value x50/110 for ranges, x50/100 for sight, rounded; gun ranges by class and
  wave unit / structure sight and ranges set per unit (35-50 m), see ADR 0045; all `estimated`).
- `rules/ranges.json` presets carry `range_mult` / `sight_mult`: `short` = 1.0 / 1.0 (the data, default in every mode),
  `medium` 1.4 / 1.4, `long` 2.0 / 2.0 (comparison only; 2.0 rather than 2.2 so no gun outreaches the sight). The same keys
  as before are scaled; arc gravity is multiplied by `range_mult ^ -arc_gravity_exp`.
- Validator and tests: `range_mult <= sight_mult` in every preset, every gun and unit weapon range <= tank sight.

## Alternatives

Keep the data at 110 m and the short preset as a divisor (numbers in data are not the numbers in play); delete medium / long
(David wants them for comparison).

## Consequences

- The lane-match distances in `ai/match.json`, `rules/match.json` and `economy.json` are written at the game scale but are
  not scaled by the preset: medium / long matches are for comparison only, not for tuning.
- `--range=short` is the plain data; batches at the default need no flag.
- `long` is no longer bit-identical to the pre-0045 game (flat pen, class ranges x2.0); old baselines are not comparable.

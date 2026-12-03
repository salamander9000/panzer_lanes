# Open questions for David

Owner: David. The architect adds questions with options and a recommendation; David answers inline; the answer
moves into an ADR / the GDD and the row is closed.

| # | Question | Options | Recommendation | Answer |
|---|----------|---------|----------------|--------|
| Q1 | Asymmetry model (decide after Phase 2) | A) team = side roster; B) each player picks a nation, mixed teams; C) every tank buyable by everyone | A, balanced by role, with side doctrines ([ADR 0009](decisions/0009-sides-allies-vs-germany.md)) | open |
| Q2 | Number of tiers for ~40 min matches | 3 / 4 / 5 | decide with match batches in Phase 3 | **0-5** (David 2026-11-30; tier 5 rare and expensive) -> [ADR 0019](decisions/0019-progression-tiers-upgrades-caps.md) |
| Q3 | Fog of war / spotting in matches? | none / simple spotting / full fog | simple spotting (needed for overwatch), decide in Phase 3 | open |
| Q4 | Upgrades inside a tank: gold only, or also XP earned in that tank (play a new tank before you can max it)? | A) gold only (built); B) per-tank XP unlocks the upgrade line, gold pays (a data switch to try both); C) crew XP levels also open upgrades | B as a data switch, tried in a 5v5 | **B**: XP earned in that tank unlocks, a small gold fee fits (David 2026-12-03) -> [ADR 0050](decisions/0050-progression-overhaul.md) |

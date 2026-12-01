# 0045. Short range is the game's scale: sight ~50 m, gun ranges by class, flat penetration
- Status: Accepted (numbers are first guesses)
- Date: 2026-12-01
- Decided by: David
- Area: game

## Context
David played the 2v2 / 3v3 skirmish at the short range preset ([ADR 0043](0043-small-fights-first-fight-fits-the-screen.md)):
"short range skirmish is actually promising". He asked to (1) get rid of penetration depending on range "to make it
easier", (2) let some guns have a little more and some a little less range, around 50 m, (3) prepare the match
settings at this scale so he can test with waves ("creeps"), with their vision adjusted too.

## Decision
- **The short scale is the game's scale** in every mode (duel, skirmish, match): sight about **50 m**, and the default
  camera fits it. The old medium / long presets stay selectable only for comparison.
- **Gun range by class, around 50 m** (first guesses): long guns (long 75s, 76 mm, 3-inch, 6-pdr, 5 cm L/60, 88, TD guns)
  ~50 m; standard guns (75 mm M3 / QF 75, 37 / 40 mm) ~45 m; short guns (L/24, howitzers, CS guns) ~40 m; autocannons
  and MGs ~35 m. Gun range stays <= sight ([ADR 0016](0016-fair-view-vision-range.md)).
- **Flat penetration**: one penetration value per gun and ammo, no change with distance (replaces the pen-by-range
  tables in play; the historical tables stay in the data as reference). The value is today's at about 25 m, so the
  matchups barely move. The +-10 % pen spread and the damage curve ([ADR 0032](0032-readable-damage-curve-no-hull-down.md)) stay.
- **Match at this scale** for David's next test: wave units, bunkers and the HQ get sight and weapon ranges at the
  same scale (never beyond a tank's sight); every match distance follows (fountain, depot capture, gold share radius,
  super-wave rule, bot distances). The test runs as **3v3 with light waves** (fewer units, longer interval) on the
  existing lanes_01 (no new map: David, 2026-12-01); a Waves option (off / light / normal) lets him compare.

## Alternatives
Keep pen falloff inside 50 m (differences of a few mm that nobody can read); keep one range for every gun (no gun
identity). A smaller lane map for this scale was the architect's addition and was withdrawn (David did not ask for it).

## Consequences
- Pinned hashes, bot fight bands and batch baselines move; the balance pass (later) starts from this scale.
- ALT cards, info plates and the aim readout show one PEN number per gun.
- Task `short-range-match`.

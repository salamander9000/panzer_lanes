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

## As built (2026-12-02, task short-range-match)
- Tank sight 50 m; gun ranges long 50 (KwK40 L/43, L/48, 76 mm, 3-inch, 6-pdr, 5 cm L/60, 88), standard 45 (75 mm M3 / QF 75,
  37 mm, 2-pdr), short 40 (L/24, howitzers, CS guns), autocannon / MG 35 (20 mm, twin .50). Data at this scale, presets as
  multipliers ([ADR 0047](0047-data-at-game-scale-presets-as-multipliers.md)).
- Flat pen `pen_mm` = old table at 25 m (e.g. L/48 117, 88 133, 76 mm 108 / APCR 190, 75 mm M3 88, L/24 HEAT 100); old table kept
  as `pen_mm_table_ref`.
- Wave units sight 45 (trucks 40), weapons: armoured cars / AT half-tracks 40 (Sd.Kfz. 222 20 mm 35), MG half-tracks 35;
  AT bunker 50 / 50, pillbox 50 / 45.
- Match: bot fight / push / siege / structure distances x~0.45, wave stop range 0.7 x gun range, gold share 60 m; map
  geometry (depot 22 m, fountain 30 m, bunker link 60 m, super-wave lane reach 40 m, respawn ring 8 m) kept. Waves option
  off / light / normal; light = armoured car + half-track per lane every 50 s (+ AT half-track every 3rd wave), growth +1 half-track
  after 600 s, super waves +1 half-track. Match defaults 3v3, lanes_01, light, short. Spawn protection 5 s / 15 m / until firing
  (also skirmish, B193). Details: [progression as built](../specs/progression.md).

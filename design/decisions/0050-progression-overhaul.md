# 0050. Progression overhaul: tiers by gold, tank upgrades by XP + gold, items, ricochet chance, gun power by tier

- Status: Accepted (rules); every number is a first guess for balancing
- Date: 2026-12-03
- Decided by: David (shaped with the architect)
- Area: game
- Amends: [ADR 0019](0019-progression-tiers-upgrades-caps.md) (tier unlocks, kits / engines), [0036](0036-match-economy-and-shop.md) (no refunds -> selling), [0040](0040-stat-items-and-recipes.md) (items), [0021](0021-crew-levels-abilities.md) (Brace)

## Context
David (2026-12-03): tier upgrades need balancing. Today a new tier does not hit harder (stock gun DPS 21-31 from tier 0
to tier 3), the short 7.5 cm HEAT out-damages the long 75s, a tier 2 Churchill (152 mm) is tougher than a tier 3 Tiger,
the Pz II cannot hurt a Stuart, and 75 % of the gold is passive. Baseline:
[progression_baseline_2026-12-03](../reviews/progression_baseline_2026-12-03/README.md).

## Decision
- **Three layers:** a tier is bought with gold (no tier timers); tank upgrades are unlocked with XP earned in that
  tank plus a small gold fee ("mainly you need to unlock it"); items are bought with gold and stay with the player.
- **Every tank** gets better hulls (early marks and prototypes first; history as a guide, invented steps allowed) and
  several guns. A gun upgrade must change the calibre, the shell type or the use; no "L/43 93 pen -> L/48 98 pen".
  Special ammunition is part of the tree. The Churchill VII stays as an expensive last hull step; no Jumbo for now.
- **Selling a tank** at the HQ returns 60 % of what was spent on it.
- **Income:** a small base income; waves and kills pay most ("you need to farm").
- **Gun power:** damage per shot grows with the gun (the Panther's L/70 hits harder than a StuG's L/48), DPS grows by
  tier; the 76 mm hits harder, the 17-pounder penetrates more.
- **Ricochet:** a flat chance by class on front hits (heavy best, then casemate TD, medium, light / turreted TD);
  overpenetration lowers it; each tank keeps a floor; items raise it (own) or lower it (optics, on the target).
- **Items:** armour, HP, penetration, damage, ricochet, optics, speed, traverse, reload; combined items and an
  expensive second level; turret traverse in one combined item only.
- **E abilities** stay open.

Details, numbers, build order and tests: [progression_overhaul](../specs/progression_overhaul.md).

## Alternatives
- Gold-only upgrades (built): nothing to earn in a tank, upgrades bought at once. XP-only: no gold sink.
- Tier timers kept: the clock, not play, decides the pace.
- Ricochet growing with the angle: more realistic, too complicated to read (David).

## Consequences
- Sim: tank XP per owned tank, hull steps, ammunition choice, sell action, a stat modifier layer, a conditional rng
  draw for the ricochet chance (no draw at 0, so old seeds stay valid).
- Data: every tank file gets a tree; kits and engines retire; gun numbers change; tests pinning live numbers move to
  fixtures.
- About 20 new model parts (barrels, a few hulls, roof kits); until then the nearest part stands in.

## Amendment (2026-12-03, David): build decisions
- **No new models now.** The steps tagged "new model part" (15 guns, 5 hulls) ship as data; the view draws the
  nearest existing barrel or hull. Each stand-in is listed in [BUGS](../BUGS.md) as an art leftover.
- **HVAP** is an unlockable round, no longer the Sherman 76's E ability; the 76 gets the Stabilizer for now. David:
  the Stabilizer "is weak, it will have to be changed" to one of the proposed immobilising / blinding / slowing shots
  when the E abilities are redone.
- **Vision is a balance lever:** "when we do not want to play with penetration / armour numbers, we can adjust
  vision" (sight by role stays parked as a feature, [IDEAS](../IDEAS.md)).
- Architect: step 1 is built in sub-steps (spec "Build order"); a gun that changes E (a configuration) costs XP + a
  fee like every gun; "wave gold x3.5, bounty x2.2" multiply today's whole values; the duel-only `pz4h` is unchanged.

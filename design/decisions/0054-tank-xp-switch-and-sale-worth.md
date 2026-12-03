# ADR 0054: Tank XP switches on with the data; sale and bounty share one worth

- Status: accepted (2026-12-03)
- Decided by: orchestrator (task `tu-sim`, progression overhaul steps 1b-1d)
- Context: [progression_overhaul](../specs/progression_overhaul.md) (Rules §1, "As built" Steps 1b-1d),
  [ADR 0050](0050-progression-overhaul.md), [ADR 0053](0053-tank-upgrade-tree-data-form.md)

## Decision

1. **Tank XP is on only when the data has XP costs.** `EconomyRules.tank_xp_on` is true when any tank file carries an
   `xp` key (a hull step, a configuration, a gun-line entry or one of its rounds). Without it no tank XP is awarded, no
   `tank_xp` event is sent and nothing new is hashed, so a data set without trees plays, logs and hashes exactly as
   before. With it every match-mode tank earns XP for its active family, independent of `crew_xp` and the crew level cap.
2. **The tree state of an owned family is hashed only when it is not at its default** (`OwnedFamily.has_tree_state`):
   XP, fees paid, hull step, owned rounds, loaded rounds. Old pinned hashes stay valid until the data flips.
3. **Assist tank XP reads the economy damage record** (`TankEconomy.damagers`, which exists in every match) with the
   crew's assist window, because the crew record is only filled while crew XP is on.
4. **One worth per family** (`Economy.family_worth`): the tank's price (or `free_tank_price` for a price-0 starter) +
   fees paid on it + the gold price of every old-path upgrade it owns. The bounty reads the active family's worth; a
   sale pays `floor(tank_sell_frac x worth)` in integer per-mille. A gun-line entry or configuration with `xp` costs XP
   + `fee` and its `price` is never read.
5. **No tier timers** when `tier_unlock_min` is absent or all zeros: every tier is open from tick 0.

## Why

A per-data switch keeps the old path bit-identical through the sub-steps (the brief's rule: live data does not change
until `tu-content`), without a flag in `data/`. One worth function keeps the sale, the bounty and the shop's numbers
from drifting apart.

## Consequences

- When `tu-content` flips the data, `tank_xp_on` turns on and `PINNED_HASH` is re-pinned once.
- A data set with a single `xp` key anywhere gives every tank XP; harmless (XP on a tank with nothing to buy is unused).
- Without timers the bots' `reserve_gold` always reserves for the tank they save for (no unlock window); `tu-view-bots`
  revisits bot saving.

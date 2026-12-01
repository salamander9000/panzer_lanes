# 0036. Match economy and shop: gold, ownership, shop commands, items
- Status: Accepted (first slice; numbers are first guesses, David may overrule any rule below, see APPROVALS)
- Date: 2026-12-01
- Decided by: orchestrator (task `match-economy`, roadmap 3.3 / 3.4)
- Area: sim, data, game
- Builds on: [ADR 0019](0019-progression-tiers-upgrades-caps.md), [ADR 0026](0026-roster-families-configurations.md), [ADR 0028](0028-configurations-inside-the-tank-file.md), [ADR 0034](0034-match-units-in-the-sim.md)

## Context
The [progression spec](../specs/progression.md) describes gold, bounty, the HQ shop and items, but leaves open how
"owned earlier tanks stay usable" (ADR 0026) fits the 60 % upgrade refund, how caps count with one human in a 5v5
map, and what the shop commands look like for players and bots alike.

## Decision
- **Only in match mode** (`MatchSetup.match_rules`). The duel / sandbox keep free loadouts and no economy; the pinned
  hashes do not change. Numbers live in `data/economy.json` and `data/items.json`, all `estimated`.
- **Gold is a whole number per tank** (`TankState.econ`, hashed in match mode):
  - **waves**: an enemy wave vehicle or structure destroyed pays its kind's `wave_gold`, split (floor) among the
    living allied tanks within `wave_share_radius_m` of where it died; nobody near, nobody paid. No last hit.
  - **bounty**: the killer gets the victim's bounty `bounty_base + bounty_worth_mult * worth` (worth = active family
    price + every upgrade owned in that family); the other enemies that damaged the victim within `assist_window_s`
    split `assist_share` of it. A victim killed by a wave unit pays only the assists.
  - **depots**: every `depot_tick_s`, each depot pays `depot_income` to every tank of its owner (dead ones too).
  - **passive**: whole gold every `passive.tick_s`, rising by steps with the clock, capped.
  - **start**: `start_gold`.
- **Ownership instead of refunds.** A seat owns families, and inside each family the configurations, guns, kits and
  engines it bought. Buying a family puts you in its stock configuration at full HP; your earlier tanks and their
  upgrades stay owned and you switch back at the HQ for free. **No 60 % refund** (the spec's refund only made sense
  when an old tank was lost; with "owned tanks stay usable" there is nothing to refund). Kits are owned too: the other
  kit is not refunded, you swap kits for free. Buying an upgrade equips it at once.
- **Shop commands** are fields of `TankCommand` (`shop_action`, `shop_kind`, `shop_id`, `shop_slot`), one per tick,
  the same for a player and a bot: `buy_tank`, `switch_tank`, `buy_upgrade` (kind `configuration` / `gun` / `kit` /
  `engine`), `equip_config`, `equip_gun`, `equip_kit`, `equip_engine`, `buy_item`, `sell_item` (the whole stack). The sim validates (alive, within
  `shop_radius_m` of the own HQ objective, side roster, built not planned, tier unlocked, gold, `requires`, caps,
  free slot) and logs `bought` / `equipped` / `shop_refused {reason}`. `Shop.check(...)` returns the same reason
  without acting, so the panel greys out and explains with the sim's own rule (no rules in `game/`).
- **Swaps keep the HP fraction**; only a newly bought family starts at full HP.
- **Tier unlock** on the match clock, `tier_unlock_min` (first guess for the 15-20 min prototype: 0 / 3 / 7 / 12 /
  16 / 20 min; tiers 3-5 have no built family yet and show "later").
- **Caps** count the active configuration's role of the *other* tanks of the team (dead ones too); the cap table is
  chosen by the map's `team_size` (lanes_01: 5, front_01: 10; seats that are empty do not count). Light and medium
  below tier 2 are free (neither counted nor checked).
- **Items**: 4 slots, keys 1-4 (the crew level-up cards keep 1-3 while an offer is open). Repair kit: consumable,
  heals over a few seconds, cancelled by damage, cooldown. Binoculars: passive while carried, +sight after standing
  still for a short delay. Items sell at the HQ for `sell_frac` of the price.
- **Crew XP in matches**: the match turns `crew_xp` on; wave kill XP to the tank that killed the unit, depot capture
  XP to the capturing tanks in the ring, damage / kill / assist as in the duel.

## Consequences
- Match bots (next task) buy with the same commands and can ask `Shop.check` first.
- Owning everything makes late matches flexible (switch roles at the HQ within caps); if that feels too strong,
  David can bring the refund back (questions in APPROVALS).
- The gold curve is reported by `tools/match_smoke.sh --gold-curve`; tuning waits for match bots and batches.

## Amendment (2026-12-01, David)
Ownership instead of refunds stays for now. Whether upgrades inside a tank should also need XP earned in that tank
(play a new tank before you can max it) is parked until David has played a 5v5 with bots ([QUESTIONS](../QUESTIONS.md) Q4).

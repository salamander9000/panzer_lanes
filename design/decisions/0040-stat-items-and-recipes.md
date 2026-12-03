# 0040. Stat items with flat and percent bonuses, recipes, 6 shared slots
- Status: Accepted with the changes of [ADR 0050](0050-progression-overhaul.md) (optics item, recipes; David 2026-12-03).
  Built 2026-12-03 (`match-items`, [as built](../specs/progression_overhaul.md#step-3-match-items-sim-2026-12-03)); differs in small points: a stat item is held at most once, a
  lower level is refused while a higher one is carried, a level replaces the lower level's bonus, no actives on combined items yet (the "small extra" is a third stat), no aim-spread item
- Date: 2026-12-01
- Decided by: David + architect
- Area: game

## Context
First 5v5 bot matches (match-bots) show the bots owning every built tank by ~14 min and sitting on 8-13k gold.
Gold needs a sink that keeps every purchase a choice. David: "add some items to buy, some that add health, some that
increase armour, shell upgrades like more damage, more pen, faster shot; something you have to combine, so you can
spend your money on something."

## Decision
- **Inventory: 6 shared slots** for stat items and consumables (repair kit, binoculars); actives on keys 1-6.
  Choosing between stats and consumables is a build decision (replaces the 4 slots in
  [progression](../specs/progression.md#inventory-items)).
- **Flat and percent bonuses, both on offer** (David): flat items are what a weak tank looks for, percent items what a
  strong tank looks for; a medium has to choose. One pair per stat, e.g. HP (Sandbags +flat HP / Reinforced hull +% HP),
  armour (Spare track links +mm on every face / Extra plating +%), penetration (Capped AP +mm / Tungsten cores +%),
  damage (HE filler +flat per hit / Bigger charge +%), reload (Loader drill -s / Ready rack -%); plus shell speed,
  aim spread / settle and speed.
- **Stacking:** all flat bonuses first, then the percentages (summed per stat), each stat with a cap in data so
  stacking cannot break the armour rules.
- **Recipes (DotA style):** cheap components with a small bonus; two components + a recipe price combine into a bigger
  item, often with a small extra (e.g. an active: next shot +% pen, a short sprint for any role, slow regeneration
  out of combat). Two levels to start.
- **Items stay with the player** through death, respawn and tank changes (like the existing items), count toward
  worth and so the **bounty**, and can be sold (rate in data).
- **Readability:** the ALT cards, the pen preview on the aim line and the hit numbers use the boosted values (they
  already come from the sim).
- **Bots** buy items from their build lists, flat or percent by their tank.
- All names, numbers, prices and caps are first guesses in `data/items.json`, tuned in the balance pass.

## Alternatives
- Percent only: scales with the tank, but nothing for light tanks. Flat only: very readable, but huge on lights and
  tiny on heavies.
- 4 + 4 split slots (consumables / stats): easier, no trade-off. Keep 4 shared slots: too tight with recipes.
- No items, more tiers / upgrades as the gold sink: needs content (tiers 3+) that does not exist yet.

## Consequences
- Sim: a per-tank stat modifier layer (flat, then percent, capped) applied when composing HP, armour, gun and mobility
  values; recipe combine as a shop command; tests for stacking order, caps and combining.
- Shop: Items tab with the recipe tree; HUD: 6 slots.
- Balance: items feed the snowball (bounty counts them); the balance pass checks the gold curve and item power.
- Task: `match-items`, after match-bots.

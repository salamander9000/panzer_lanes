# ADR 0053: The data form of tank upgrade trees

- Status: accepted (2026-12-03)
- Decided by: orchestrator (task `tu-schema`, progression overhaul step 1a)
- Context: [progression_overhaul](../specs/progression_overhaul.md) ("Data schema", "Decisions taken for the build"),
  [ADR 0050](0050-progression-overhaul.md), [ADR 0026](0026-roster-families-configurations.md) /
  [0028](0028-configurations-inside-the-tank-file.md)

## Decision

1. **Hull steps** are a list `hulls` on the tank family. Each step's values replace the family's (absolute, not
   stacked on the step before); the family's own top-level fields are step 1. The hull step takes the place of the old
   kit layer in composition. A configuration may not change armour / HP / mobility in a tree tank.
2. **Ammunition** stays the gun file's `ammo` object, now keyed by a **round id** with a `kind` (`ap` / `he` / `heat`);
   the four old ids keep their implicit kind (`apcr` = `ap`). Round damage stays a **multiplier** (`damage_mult`) on
   the gun's damage, not an absolute value: one damage number per gun to tune, and percentage damage items reach every
   round.
3. **Unlock costs** (`xp`, `fee`) live on the tank: on gun-line entries, on non-stock configurations, on hull steps 2+,
   and per round in the gun-line entry's `ammo` list. They scale with the tank's price, so the same gun on two tanks
   costs differently; the gun file holds only what the round is.
4. **Bot buying** is a short **policy per role** (`shop.upgrades.<role>`: an ordered list of kinds `hull` / `gun` /
   `ammo`, each occurrence one purchase) with an optional `gun` pin in a plan step, not explicit per-tank plans: the
   bots stay correct when trees and ids change in balancing.
5. **Reload share** is a number on the tank (`reload_mult`), not a rules table by class: no "class" exists in the data
   yet, balancing can tune one tank, and the converter writes the class value.

## Why

Every key is optional so steps 1b-1h land on `main` with today's data still playing; the flip (`tu-content`) is one
converter run. Keeping `ammo` an object (not a list) keeps today's files valid without a rewrite and lets the HVAP
ability keep reading `ammo.apcr`.

## Consequences

- `tu-sim` adds `kind` to `GunDef.AmmoDef` and passes the kind (not the id) to `Armour.resolve`; loadout keys `hull`
  and `ammo` name ids from these lists.
- Readers that show a round use `name` and fall back to the kind.

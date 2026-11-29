# 0028. Configurations live inside the tank (family) file; loadout = configuration + gun + kit + engine
- Status: Accepted
- Date: 2026-11-30
- Decided by: orchestrator (task `roster-families`, roadmap 2.1b)
- Area: game data
- Builds on: [ADR 0026](0026-roster-families-configurations.md), [0019](0019-progression-tiers-upgrades-caps.md), [0024](0024-upgrades-change-the-model.md)

## Context
ADR 0026 makes a tier's chassis a **family** bought once, with **configurations** inside it (gun choices and
conversions with their own role, model and E). The data needed a place for them and a loadout that names one.

## Decision
- A tank file (`data/tanks/<side>/<id>.json`) **is the family**: shape, armour, mobility, hp, tier, price, kits and
  engines. Its configurations are an array `configurations` in the same file. Each has its gun line (the old
  `upgrades.guns`), `abilities.E`, role, price, and optional model variants, shape / armour / mobility deltas, a
  casemate flag, kit / engine exclusions and labels. Conversions that are not built yet are `planned` entries.
- Why inside the file, not `data/configurations/`: a configuration has no meaning without its chassis; every
  cross-check (gun line vs muzzle and hit boxes, kits vs hull) stays in one file; one file to edit per family;
  configuration ids are namespaced by the family, so `short_75` can exist on several families.
- A **loadout** is `{configuration, gun, kit, engine}` (each optional: stock configuration, its stock gun, none, none).
  Composition order: family -> configuration -> gun -> kit -> engine.
- A tank without `configurations` has one implicit configuration `stock` (Phase 1 files such as `tiger1`, `pz4h`).
- Rosters list families per tier: built families by tank id (their configurations come from the tank file), planned
  families inline with their planned configurations.

## Alternatives
- `data/configurations/<family>_<config>.json`: many small files, cross-file checks for every rule, ids need a prefix.
- Configurations in the roster: mixes the shop catalogue with the chassis data; the sim would need the roster to build
  a tank.

## Consequences
- Schema and checks: [data/README](../../data/README.md); as built: [progression](../specs/progression.md#as-built).
- Tools that read `upgrades.guns` of a family must read the configurations' `guns` instead (the art check script
  `assets/source/tanks/check_variants.gd`, [BUGS](../BUGS.md) B063).

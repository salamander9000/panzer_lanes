# 0024. Upgrades can change the model: hull and turret variants
- Status: Accepted
- Date: 2026-11-30
- Decided by: David + architect
- Area: art
- Extends: [ADR 0019](0019-progression-tiers-upgrades-caps.md), [0017](0017-reference-driven-tank-models.md)

## Context
David (2026-11-30):
- The M4 model (M4A1, cast hull) is fine as the base: it is an early model with less armour.
- The front armour upgrade can make it the boxier welded-hull **M4A2**, with a sloped front plate but without the
  cast hull's rounded angles.
- "Different gun sometimes meant a different turret", e.g. the M4's 76 mm in the T23 turret.

## Decision
- An upgrade may swap whole model parts, not only add pieces:
  - an **armour kit** may select a **hull variant** (data: `model.hull`), e.g. the M4 front kit -> M4A2 welded
    hull;
  - a **gun** may select a **turret variant** (data: `model.turret`), e.g. 76 mm M1 -> T23 turret, 105 mm -> its
    own mantlet and turret.
- Add-on parts (Schürzen, track links, sandbags) stay as `model_parts`.
- If a variant changes the silhouette, it also changes the sim's hit boxes: the data may override `shape.hull` /
  `shape.turret` per variant, so what you see is what is hit.
- Armour stays one set per tank ([ADR 0023](0023-one-armour-set-per-tank.md)). The kit's `armour_add` and an
  optional gun `armour_add` (a heavier turret front) change the tank's front or side.
- Each variant is built like a tank: blueprint planes, references, a fresh critic, and it matches the base model's
  style.

## Consequences
- More model work per tank (2-3 hull and turret variants for the M4). The builder assembles a tank from base +
  variants + add-ons; the game swaps parts when the loadout changes at the HQ.

# Modular progression

**Status:** Phase A prototype design, 2026-12-13. [Decision 0064](../decisions/0064-modular-progression-playground.md).
The main question for David: after buying everything, are there still two builds
you want to switch between?

## What the player chooses

Start at T0. Develop five slots independently through T5. Gold buys options
for this match; capacity limits what can be equipped at once. There is no overall
vehicle tier or permanent class choice. Keep the same choices, costs, stats and
capacity when changing Axis/Allies appearance. Fictional variants are fine.

**Next visual pass:** [0065](../decisions/0065-modular-visual-progression.md)
replaces the playground's separate T0 choices with a single starter per side.
See the [hull proposal](../proposals/modular_hulls.md) for the T1–T5 branches.

| Slot | Role |
|---|---|
| Hull | Light, medium or heavy. Supplies capacity, base HP, protection and mobility. Higher tiers increase capacity and reduce mobility, most noticeably for heavies. |
| Turret | Light, medium or heavy. Adds HP to one shared pool and contributes to the protection rating, rotation and sight. |
| Weapon | Independent arcade attack style and tier. Show any restrictions before purchase. |
| Engine | Recovers mobility at a cost in capacity that could go elsewhere. |
| Radio | Reconnaissance and team utility. |

Use the integrated casemate option on eligible medium and heavy hulls. It follows
the hull tier, costs no separate turret gold, uses reduced but nonzero capacity
and gives up independent rotation. Switching back preserves turret ownership.

## Garage transaction

1. Edit a draft. Show the model, stat changes, total price and capacity against
   the equipped build. Allow intermediate over-capacity drafts so a player can
   exchange two parts without committing a temporary downgrade.
2. Capacity used is the sum of the four non-hull slots, priced by family and
   tier. The hull supplies the limit. Unlimited gold still respects this limit.
3. Track the highest purchased tier per slot and family. Charge only for missing
   steps. Skipping tiers costs the same as buying them one at a time. Choosing
   a lower owned tier frees capacity without selling or losing higher tiers.
4. Apply the whole valid draft together. If unaffordable, incompatible or over
   capacity, explain why and leave gold, ownership and equipped build intact.
5. Remember multiple configurations in a session. Recalling a build cannot
   bypass the purchase rules. Returning to owned choices costs nothing.

## Provisional, for the first play check

Use estimated costs and game ratings. Try a 65/35 hull/turret split for the
protection display, three broad weapon size choices and one engine and radio
line. The light turret excludes the heavy choice. Model stand-ins can repeat
across tiers. These are experiments, not final balance or roster decisions.

**Gun families follow-up (David, 2026-12-14), experimental.** Two more
fictional arcade families, each tiered T0-T5 and owned on its own: the
**autocannon** (rapid bursts) and the **howitzer** (slow shells with splash).
Each turret gets its own use: the light turret is the only mount for the
autocannon; the medium turret carries all three conventional guns, heavy
included, for less capacity than the heavy turret; the heavy turret or a
casemate is the only mount for the howitzer. Garage preview only: no combat
meaning yet. As built: [gun families](modular_garage.md#phase-a-modular-progression-playground-as-built).

## What to try

- With a budget, buy an upgrade, choose a lower tier, then restore it. Check
  the price before each step. Can you tell what you own?
- Fill capacity. Swap two investments in one edit. Does the preview make the
  sacrifice obvious? Try a blocked combination, then resolve it.
- Compare two saved builds on different hulls. Try a casemate, upgrade the
  hull and switch back. Toggle faction and verify only presentation changes.
- With unlimited gold, find two builds worth keeping. If one always wins or
  one slot is always sacrificed, identify which decision is missing.

## After the garage

Each step depends on the preceding play check. B: drive and compare builds in
a sandbox. C: try the HQ purchase loop in a separate match with preset opponents,
keeping crew XP and inventory, replacing tank XP with purchases. D: teach bots
to choose builds. E: fill visual gaps and balance. F: decide whether to replace
the current progression. Before match integration settle component families,
abilities, radio and call-ins, items, income, bounty and resale rules with David.

## As built

See the [garage implementation notes](modular_garage.md) for the available
scenes and controls.

# 0052. Damage by face 100 / 120 / 150 %, a damage-reduction item, depots do not heal, super waves by paint

- Status: Accepted (numbers are David's; the item's price and the reading of "overall" are first guesses)
- Date: 2026-12-03
- Decided by: David (play feedback)
- Area: game
- Amends: [ADR 0006](0006-armour-faces-damage-curve.md) (face damage multipliers), [0040](0040-stat-items-and-recipes.md) / [0050](0050-progression-overhaul.md) (items), [0034](0034-match-units-in-the-sim.md) / [0042](0042-match-pacing-respawn-super-waves-fountain.md) (depot heal, super wave marker)

## Context
David after playing (2026-12-03): "Front -> you receive 100 % damage, side 120 % damage, rear 150 % damage, but you
can buy items that will upgrade it. So you would get 10 % reduction, lvl 2 20 % reduction, lvl 3 30 % reduction
overall." "Super creeps should have different camo and not a yellow ring around them." "Depots should not
automatically heal you, maybe only base."

## Decision
- **Damage by face:** a hit on the front does 100 % of its damage, on the side 120 %, on the rear 150 %
  (`armour.json face_damage_mult`; before: front 80 %, side / rear / roof 115 %). The roof stays at 115 % (David did
  not name it). A glancing hit on an angled side still counts as front (`face_bonus_max_angle_deg`).
- **Damage-reduction item:** an item with **three levels** that lowers all damage the tank takes by 10 / 20 / 30 %
  (level 3 on the front: 70 %, side 84 %, rear 105 %). It is built with the items (progression overhaul step 3); it
  is the first item with a third level.
- **Depots do not heal.** Only the own HQ heals (the fountain of ADR 0042). Depots keep capture, income, XP and the
  super waves. Bots that want to heal go to the HQ. Repair yards (front_01) are their own objective and still heal.
- **Super wave units are told apart by their paint** (a different camouflage on the same models), not by a yellow
  ring under them. The minimap and the lane toast keep saying where a super wave runs.

## Alternatives
- Reduction only on the side and rear bonus: David said "overall".

## Consequences
- Every fight gets shorter from the front (+25 % damage there) and flanking pays more (rear 150 %): the draft duel
  tables of the progression overhaul were calculated with front 80 % and are regenerated.
- A depot is no longer a place to hold a lane from; retreating to the HQ costs time. Bot matches may change (B202).
- A paint variant per wave vehicle (material or texture, no new models).

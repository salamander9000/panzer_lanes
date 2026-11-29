# 0006. Armour faces from geometry, damage curve instead of a hard wall, one HP pool
- Status: Accepted
- Date: 2026-11-28
- Decided by: architect
- Area: game

## Context
Armour must matter (angling, flanking) but tiers make real penetration-vs-armour into hard walls: a tier-1 gun
could never hurt a tier-3 front, and that player is out of the game.

## Decision
- Hull and turret are oriented boxes; the shell's hit point gives face (front/side/rear) and impact angle; plate
  slope comes from data. Roof only for call-ins.
- Effective armour = mm / (cos(horizontal angle) * cos(plate slope)).
- Damage multiplier from r = penetration / effective armour: full at r >= 1, partial below, a small chip floor;
  ricochet above a steep angle unless the gun overmatches the plate. All thresholds in data.
- One HP pool per tank. No ammo-rack instant kills, no long immobilisation at first.
- Clear feedback for hit / partial / bounce, and the player's hull outline coloured by armour strength toward each
  visible enemy.
- Full rules: [specs/tank_combat.md](../specs/tank_combat.md).

## Alternatives
- Probability of penetration (hotf's model): hides why a shot worked. - Module damage (WoT): too much to learn.

## Consequences
- Low tiers stay useful from the side; good angling still pays; batches measure bounce and partial shares.

## Amendment (2026-11-30)
Armour is one set per tank (front, side, rear, roof) used for hull and turret alike: [ADR 0023](0023-one-armour-set-per-tank.md).

## Amendment (2026-11-30, David): damage by face
Damage after the armour result is scaled by the face hit: `rules/armour.json` `face_damage_mult` = front 0.8, side
1.15, rear 1.15, roof 1.15 (first guesses). Flanking pays twice: thinner armour and more damage. Readable without
numbers: "side and rear hurt more".

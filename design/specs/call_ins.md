# Call-ins

- Status: draft (Phase 3)
- Decisions: [ADR 0008](../decisions/0008-call-ins.md)

## Who

- Scouts: call-ins are their role abilities (cooldown, upgraded with modules: shorter delay, more shells, longer
  overwatch).
- Everyone else: one-off call-in items from the shop (higher price, one use).
- Allies have more types and shorter cooldowns (air superiority); Germany has stronger artillery but fewer planes.

## Types (first)

| Call-in | Target input | Telegraph | Effect |
|---|---|---|---|
| Artillery barrage | circle on the map | red circle on the ground for everyone after `delay_s`, whistle sound | N shells land at seeded random points in the circle over `duration_s`; HE vs **roof** armour + splash |
| Airstrike run | line (start + direction) | plane shadow and engine sound along the line, warning line | strafing or bombs along the line; roof hits |
| AT-plane overwatch | area | plane circling, siren when it dives | for `duration_s` the plane dives on enemy tanks in the area that are spotted or fire; one attack per `dive_interval_s` |

All numbers in `data/call_ins.json`. Germany examples: Stuka (dive), Nebelwerfer (barrage). Allies: P-47 / Typhoon
rockets, Il-2 (overwatch), Soviet / US artillery.

## Counters

- Move out of the circle or line; telegraphs are always visible to the target team.
- AA MG item: shoots at planes in range (reduces hit chance / chance to shoot the plane down); later a flak vehicle
  (Wirbelwind / M16) as support role.
- Smoke hides a tank from overwatch.

## Spotting (needed for overwatch)

Phase 3 adds simple spotting: a tank is spotted if any enemy (tank, wave unit, binoculars item) has line of sight
within `spot_range`; firing reveals for `reveal_s`. Unspotted enemies are not drawn (fog) - decide in Phase 3 whether
fog is in at all.

## Roof armour

Data per tank `roof_mm`; artillery and air attacks use `roof` face with angle 0. HE roof hits use the normal damage
curve, so open-topped TDs (M10, M36, Marder) are especially vulnerable.

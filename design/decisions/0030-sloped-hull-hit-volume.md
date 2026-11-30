# 0030. Sloped hull front in the hit volume, from measured insets
- Status: Accepted
- Date: 2026-11-30
- Decided by: orchestrator
- Area: sim

## Context
David (sandbox, 2026-11-30): "a hit in front of the tank ricochets the shell; move the box to copy the hull". The hull
hit box was a full-height rectangle, but a glacis leans back, so its top-front corner was air in front of the model.
The brief offered two ways: lean the front by the armour's `slope_deg`, or a measured inset per tank.

## Decision
- The hull hit volume is a convex prism: the front (and optionally the rear) end is vertical up to
  `shape.hull.front_inset_from_m`, then leans back linearly to `front_top_inset_m` behind the front end at the hull top
  (rear pair `rear_inset_from_m` / `rear_top_inset_m`). Defaults 0 = the old box, bit-identical.
- Values are **measured per tank off the builder spec**, not derived from the armour slope: the armour set is a game
  blend per tank (ADR 0023; Sherman 56 deg from the ground would cut 2.8 m off the top, the Pz IV blend of 9 deg
  ignores its stepped nose).
- An entry through the slant is face `front` / `rear` when the shell comes from that end, else `roof`; the plate
  slope for effective armour still comes from the armour data. The 2D footprint (bots' and HUD's `face_hit`,
  collision) stays the full box.
- `TankDef.hull_profile()` gives the side profile for the F4 hit-box overlay.

## Alternatives
- Slope from `armour.front.slope_deg`: wrong shapes for blended plates. - Full mesh hit test: too costly, not needed.

## Consequences
- Tanks without a builder spec (tiger1) stay boxes until measured. Rear ends left vertical (engine decks are decks).
- Rules: [tank_combat as built](../specs/tank_combat.md#as-built).

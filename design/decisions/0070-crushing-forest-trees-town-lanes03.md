# 0070. Crushing by weight and speed, forests as destructible trees, animated destruction, a central town (lanes_03 round 3)

- Status: Accepted for play (merged to main 2026-12-16 at David's request; taste sign-off pending, A68)
- Date: 2026-12-15
- Decided by: David ("ok go" on the round-3 brief, 2026-12-15: all visible trees destructible incl. forests, trunk
  colliders, crush by hull weight and impact speed with the class rules below, animated destruction, a central town
  with a market square); data shape, formulas, numbers (estimated), index and bot rules by orchestrator
- Area: sim / game / tools / data / assets
- Amends: [ADR 0068](0068-destructible-scenery-villages-lanes03.md) ("Destructible forests: they stay solid" is
  reversed; "a tank hull touching a lone tree breaks it" becomes the crush rule),
  [ADR 0069](0069-village-kit-r2-broken-state-convention.md) (the town kit follows its conventions)

## Context

David played round 2 and approved the next iteration with a detailed brief: lone trees and forests must all be
destructible with colliders matching the trunks; how easily a hull flattens a tree, fence or wall must depend on its
weight and speed (houses stay solid to ramming); destruction must be animated, not a mesh swap; the centre of the
map becomes a small French town with a market square reserved for a later objective.

## Decision

- Contract: [destructible_scenery, Round 3](../specs/destructible_scenery.md#round-3-2026-12-15-crushing-forests-as-trees-animated-destruction-town).
- **Forests are trees:** every forest tree inside the bounds is a map obstacle (`look: tree`, trunk box for hulls,
  canopy square for sight and shells), generated with the map, indexed spatially in the sim; forest outlines survive
  only as an AI steering hint (`tree_groups`) and as a view-only backdrop outside the bounds.
- **Crush rule:** momentum = weight x approach speed at a fresh contact, per-class `min_weight_t`, `break_momentum`,
  `chip_momentum` and speed keep in `rules/scenery.json`; partial damage shares the shell hit points; rams never cost
  the tank hit points; a dozer blade stat item raises crush and lowers the slowdown.
- **Animation is view-only**, authored and bounded; the sim state changes in one tick as before.

## Alternatives

- **Keep forests solid** (ADR 0068): rejected by David's brief.
- **Small tree clumps as one obstacle:** fewer entries, but a clump breaks as a unit and its box is wider than its
  trunks (the "ghost box" David complained about).
- **Physics-driven debris:** not deterministic and heavy; rejected in ADR 0068.

## Consequences

- lanes_03 gets thousands of tree obstacles; collision, shells, vision, units, bots and the view's fog / minimap
  need spatial indexes (no hot path over all trees).
- Forest sight walls hold while the trees stand; a cleared path opens sight and fire lanes.
- Light tanks can no longer flatten large trees (they could flatten every lone tree in round 2).
- Fog: to keep the fog's cost equal to main with thousands of canopies the fog mask refreshes at 12 Hz (was 20) with a shape budget of 2 (view-only data, `fog.json`).
- Town square 60 x 40 m (not 40 x 40): the road corridors stay where they were, so the square straddles the middle crossing and its north side opens onto the main road.
- As built and numbers: the spec; open items: BUGS B414-B432.

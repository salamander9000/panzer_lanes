# 0031. Map terrain and objectives in the map file: water, cliffs, lanes, objectives
- Status: Accepted (greybox step; the match loop will extend it)
- Date: 2026-11-30
- Decided by: orchestrator (task `maps`, roadmap 3.1 / 3.1b)
- Area: sim, data
- Builds on: [ADR 0029](0029-maps-by-team-size.md) (+ its terrain amendment), [ADR 0020](0020-ballistic-shells-heat.md)

## Context
David wanted `front_01` (and `lanes_01`) built to drive around, with every proposed objective placed, and terrain
(cliffs, canyons, ridges) for flanking under the fog. The map schema only had box / poly obstacles with a height.

## Decision
- **`terrain`** on an obstacle (`obstacle` default, `water`, `cliff`); the shape key `kind` (box / poly) stays.
  - **Cliff** = a `high` obstacle with a required `height_m` (12 m on our maps): it blocks movement, sight and shells
    through the existing rules, so vision and shells did not change.
  - **Water** goes into its own list (`MapDef.water`), not into `obstacles`: it blocks tanks only (collision and bot
    steering), never shells, sight, hull-down or bot cover. Fords and the bridge are gaps between water pieces.
  - `rough` (slows) is not built: it needs a movement rule in `sim/tank`.
- **`look`** (obstacles) and **`ground`** (decal areas) are view-only hints; the sim ignores them.
- **`lanes`** (named polylines with a width) and **`objectives`** (`hq|depot|supply|repair|observation|bunker|spawn`,
  team 0 / 1 / null, position, radius, label) live in the map file. They carry no capture, gold or HQ rules yet.
- The only objective effect now: a **repair yard** heals any living tank inside its radius at `heal_frac_s` x max HP
  per second (a third heal source next to Repair Aura and Field Repairs, strongest wins, any team because there is no
  capture yet). The observation post is drawn only.
- Maps are **generated**: `tools/maps/gen_maps.py` authors the west half and mirrors it (point symmetry), and checks
  clearances; `tools/maps/render_map.py` draws the labelled top-down plan.

## Consequences
- Duel arena data and batches are unchanged (no new keys there).
- Phase 3 adds capture, ownership, gold and HQ gating on top of `objectives`, and waves on `lanes`.
- Water as a separate list means new shell or sight code never sees it by accident.

## Amendment (2026-12-03): fair skeleton, per-side detail
Maps may carry per-side detail on a mirrored skeleton with a fairness check instead of strict point symmetry:
[ADR 0056](0056-fair-mirrored-skeleton-per-side-map-detail.md) (first map: `lanes_03`).

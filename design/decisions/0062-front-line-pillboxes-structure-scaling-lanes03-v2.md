# 0062. lanes_03 v2: a front line of pillboxes gates the depots, structures scale with match time, tank damage multiplier, forest blocks

- Status: Accepted (front pillbox tuning interim; the rule change after David's playtest is open)
- Date: 2026-12-08
- Decided by: David (proposal answers 2026-12-07/08); data shape, event names and the tree-box rollout by orchestrator
- Area: game / sim / tools
- Amends: [ADR 0055](0055-heal-point-behind-hq-kick-from-tanks-lanes-rework.md) (the lanes rework map),
  [0056](0056-fair-mirrored-skeleton-per-side-map-detail.md) (the skeleton now includes the front pillboxes; new generator checks),
  [0034](0034-match-units-in-the-sim.md) (structures)

## Context
David played `lanes_03` (island chain) and asked for a v2:
- Trees are hard to drive round: the hit box (4 x 4 m, random heading) is far bigger than the drawn tree.
- Pillboxes should hold a front line forward of the depots and stop early pushes.
- Density should sit between the islands and the Battle Tanks W3 map: forest blocks, small clearings with a purpose, narrow streets.
- The dead corners behind the HQs should be closed.
- Flank tracks must not be straight tubes.

The proposal ([map_lanes_03_v2](../proposals/map_lanes_03_v2.md), two rounds) was approved on 2026-12-08.

## Decision
- **The map:**
  - lanes_03 v2 replaces `lanes_03` under the same id and becomes the Match default (lanes_02 stays selectable).
  - Size 900 x 460 m.
  - Streets 14-18 m; the inner sight lines are broken by a few big rock outcrops, and the streets bend round them.
  - Forest blocks: convex polygon obstacles with the look `forest`.
  - Clearings with cover.
  - Closed forest corners behind the HQs.
  - Winding flank tracks with loops, pockets and side exits.
  - The longest straight sight line along any route is < 70 m (generator check).
- **Trees:** on every generated map a lone tree is a **2 x 2 m axis-aligned box** (the root flare a hull touches). A gap next to a tree, hedge or forest is either closed (< 2 m) or passable (>= widest hull + 2.5 m).
- **Front line:**
  - 4 front pillboxes per team: one beside each lane and one in each inner gate, forward of the depots.
  - Each lists the depots it gates (map key `gates`).
  - **A depot cannot be captured while a front pillbox gating it lives**; the sim exposes the lock state for the HUD and bots.
  - Front pillboxes never flip (dead = gone); the depot keeps its own pillbox, which still flips.
  - The flank tracks have no front pillbox.
  - The HQ rule is unchanged.
- **`tank_damage_mult`** per structure unit: tank shells (incl. howitzer splash) deal that fraction to the structure; wave units deal full damage. Front pillbox 0.5, HQ AT bunker 0.75, others 1.0.
- **Structure scaling** per unit (`scaling`):
  - Every `step_s` of match time, up to `max_steps`, +hp % (current hp keeps its fraction), +damage %, +pen %.
  - Front pillbox 15 / 10 / 0, depot pillbox 60 / 30 / 30, HQ AT bunker 25 / 15 / 10, every 300 s, 4 steps.
  - The HQ does not scale.
  - The step shows on the structure marker and in the aim readout.
- **Front pillbox stats:** armour 60, damage 50 every 2 s, pen 150, range 50, gold as a bunker.
  - hp starts at 1750 and is tuned from live batches toward a first fall at a median of 6-10 min. If it falls early the knob is more hp (David).
  - **Amendment 2026-12-09 (David: merge so he can play):** at 1750 / 1200 no front pillbox fell in live 3v3 batches; interim hp **600**
    and the bots' `gate_group_min` **1** (first fall median 11.3 min, but no bot match ended in 25 min). Merged for his playtest with
    lanes_03 v2 as the Match default; the rule change (A lane pillbox alone unlocks, B armour ~45, C HQ rule, D bot siege stay rule,
    E as is; recommended A + D) is his open decision ([STATUS](../STATUS.md#maps-the-other-agent), [report](../proposals/maps/lanes_03v2_balance_live.md)).

## Alternatives
- **A front pillbox on each flank track:** rejected; the loops are the answer.
- **Fewer front pillboxes, or none (gate by depot pillbox only):** does not stop early pushes.
- **Scaling as one rule in `rules/match.json`:** the three structures need different values, and the unit file already holds their stats.
- **Thin rock shards to cut sight lines (round 2):** they read as clutter; David chose bigger outcrops.

## Consequences
- **Sim:** depot lock, pairing skips gating bunkers, damage multiplier, scaling step; new state fields are in the hash.
- **Bots:** they must siege the front pillboxes of a half before its depot.
- **View:**
  - a `forest` look (polygon + dense trees);
  - trees drawn at their real size;
  - the lock on the depot ring and minimap;
  - the structure step.
- **Generator:** new checks (front line, gate coverage, tree gaps, street widths, open circle, sight lines, cover balance).
- **Balance:** the first-fall time and match length are measured on the live map; the hp is tuned there.

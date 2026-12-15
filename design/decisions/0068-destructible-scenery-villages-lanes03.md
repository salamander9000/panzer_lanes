# 0068. Destructible scenery and two villages on lanes_03 (prototype)

- Status: Accepted for play (merged to main 2026-12-15 for David's performance test; taste sign-off pending, A66)
- Date: 2026-12-13
- Decided by: David (feedback 2026-12-13: open the centre, villages in the empty space, destructible cover, trees);
  data shape, damage model, authored states and the bot rule by orchestrator
- Area: sim / game / tools / data
- Amends: [ADR 0062](0062-front-line-pillboxes-structure-scaling-lanes03-v2.md) (lanes_03 layout, the lone tree box),
  [0020](0020-ballistic-shells-heat.md) (obstacle heights stop shells; a broken obstacle leaves no blocker)

## Context
David played lanes_03 v2: the centre's cliffs and rocks are hard to drive through, the ground above and below the
lanes is empty, he wants a village and a destructible environment (hide behind buildings, but walls can be breached
and houses destroyed, so cover changes), and lone trees still feel like a big box that cannot be destroyed.

## Decision
- **Opt-in per obstacle:** a `breakable` object on a map obstacle (`tree`, `wall`, `house`); only lanes_03 uses it, so
  every other map, fixture and pinned hash is unchanged. Contract: [destructible_scenery](../specs/destructible_scenery.md).
- **One authored state change, no physics:** tree -> gone (stump + fallen trunk drawn, non-blocking); wall span -> gone
  (the span is the opening; spans >= 6.2 m); house -> the remnant boxes the generator authored (solid ruin cover)
  with a >= 6.2 m drive strip through the rest of the footprint.
- **Damage model (first version):** the damage of a shell that stops on the obstacle (any shooter, HE x `he_mult`)
  against an `hp` per kind in `data/rules/scenery.json` (estimated); splash never hurts scenery; a tank hull touching
  a lone tree breaks it.
- **Per match state** in the sim (hashed only when a map has breakables); the frozen map data is never mutated; a
  map version counter invalidates every obstacle cache and the bots' nav snapshots.
- **Bots** drive through lone trees like a player; walls and houses block them until broken.
- **Layout:** centre opened (fewer, rounder islands, no wedges or pinches, measured with the largest hull), two
  village clusters in the empty space between the lanes and the flank tracks, through routes with entrances from the
  lane and the flank.

## Alternatives
- **Hit points with several visual stages:** more states to author and draw; one change reads clearly first.
- **Splash damages scenery:** HE spam would flatten villages from range; direct hits keep it deliberate.
- **Physics debris / runtime fracture:** not deterministic, heavy for the sim (IDEAS "heavy for the sim").
- **Destructible forests:** forest blocks are the map's frame and sight walls; they stay solid.

## Consequences
- Sim: new state in the hash on lanes_03; cache versioning; bot nav refresh on a break.
- View: per-instance hide of breakable kit pieces, broken-state dressing from existing assets, minimap / fog refresh.
- Generator: checks run with everything intact and with everything broken.
- **Amends ADR 0062's map checks (named for David):** the island-street sight line limit goes from < 70 m to < 160 m (the
  old limit held only with the rock-finger clutter he found hard to drive; flank tracks keep 70 m), the largest open circle
  fail from 30 to 34 m, and lone trees no longer need the 2-6.2 m gap rule (they break on contact). The GDD is updated only
  if David keeps the prototype.
- Balance not touched (no balancing while building); durability values are first guesses.

## Amendment 2026-12-14 (round 2, David rejected round 1)

David: "village looks terrible, lacks real roads and village character, middle still cramped and unusable, no passing through it." Decided (orchestrator, within his brief):
- lanes_03 interior rebuilt around a broad cross-map road and three N-S crossings (25-35 m clear, two big hulls pass), road hierarchy painted in the splat
  (`road_main` > `road` > `street` > `path`), density / sight-line checks off for lanes_03 (they only added blockers), flank tracks without teeth;
- villages rebuilt as a street village with an inn-and-well square and a bocage hamlet, kit-ready (`prop` ids of the village kit contract), no stand-in churches;
- new breakable kind `fence` (low, yields on contact), view-only map key `dressing`;
- acceptance by driving: `tools/route_drive.sh` (both directions, offsets, two opposing Tigers) instead of area percentages.

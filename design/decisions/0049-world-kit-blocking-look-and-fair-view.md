# 0049. World kit: what you see is what blocks, and props never hide a visible unit

- Date: 2026-12-03
- Status: Accepted
- Decided by: orchestrator (task `map-assets`, brief from the architect); David can overrule (A38)
- Builds on: [ADR 0031](0031-map-terrain-objectives-schema.md) (view-only `look` / `ground`), [ADR 0010](0010-stylised-low-poly-own-builder.md) (+ 2026-12-01 amendment), [ADR 0039](0039-baked-tank-textures.md)

## Context

The maps were greybox prisms. The world kit had to make them look like a place without touching layout or the sim,
and a top-down game at pitch 55 must not let art lie about cover or hide units the rules let the player see.

## Decision

1. **The sim obstacle is the silhouette.** Every blocking prop is built to a nominal footprint box with nothing
   outside it and is scaled per axis (stretch) or tiled in whole segments (walls, hedges, rails) to the exact obstacle
   box and `height_m`; trees never scale above 1 and keep their crown inside the footprint circle. A test checks all
   maps. The look follows the blocking class: low obstacles look see-over, high ones solid; decorative clutter is low
   or thin and never placed on obstacles, lanes, water, objective rings or start seats. Cliffs are generated from the
   polygon with noise that only moves inward.
2. **Selection is deterministic view data**: by `look`, box aspect and a hash of the obstacle id; an optional
   view-only `prop` key on an obstacle forces a variant. No runtime randomness, no sim change.
3. **Fair view**: fragments of tall props (> 1.5 m) that lie in front of a unit the player's side can see, inside a
   5 m screen circle at the unit's depth, are dithered out (4x4 Bayer). Fog is respected: hidden units never punch
   holes. Radius and count in `world.json` `map.fair_view`.
4. Textures: ground from a splat generated at map load from the map data (no hand painting); props from one baked
   atlas per kit part (shared material, MultiMesh).

## Consequences

- Roofs are flatter than real Normandy roofs while houses are 5-6 m in the sim (question in A38).
- Map layout work can add props by adding obstacles with a `look` (and optionally `prop`); the view follows.
- Contract: [world kit README](../../assets/source/world/README.md); as built: [art_style](../specs/art_style.md#world-kit-2026-12-02).

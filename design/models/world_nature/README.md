# World kit: nature / linear / clutter (round 1)

- Made by: modeller B, task `map-assets` (ROADMAP 5.2 / 5.3), 2026-12-02
- What: 17 props of the world kit ([contract](../../../assets/source/world/README.md)): walls, fence, bocage hedge,
  three trees, three rock outcrops, bridge rail and deck, road-side clutter. Builder and commands:
  [assets/source/world/nature](../../../assets/source/world/nature/README.md).
- Source / licence: own geometry; 13 CC0 tiling textures (Poly Haven, ambientCG) baked into one atlas
- Status: round 1, waiting for the critic; then one fix round; then David

## Look at these first

Scratch (agents): `/data/art/work/panzer_lanes/map_assets/nature/sheet_r2.png` (3/4 + game camera per prop),
`footprint_r2.png` (each prop inside its box), `renders_r2/` (per-prop PNGs, `scene_game.png`). Round 1: `sheet_r1.png`, `footprint_r1.png`, `renders_r1/`.

## Props

| id | fit | blocks | footprint x x depth (m) | height (m) | segment (m) | tris | nodes |
|---|---|---|---|---|---|---:|---|
| `wall_stone_low` | tile | low | 4.0 x 1.2 | 1.0 | 4.0 | 588 | Body |
| `wall_stone_high` | tile | high | 4.0 x 1.2 | 2.5 | 4.0 | 402 | Body |
| `fence_wood_low` | tile | low | 3.0 x 1.2 | 1.0 | 3.0 | 228 | Body |
| `hedge_bocage` | tile | low | 5.0 x 1.5 | 1.4 | 5.0 | 1,542 | Body |
| `tree_oak` | scatter | high | 4.0 x 4.0 (canopy r <= 2.75) | 10.0 | | 1,136 (Trunk 176, Canopy 960) | Trunk, Canopy |
| `tree_poplar` | scatter | high | 4.0 x 4.0 (canopy r <= 2.75) | 10.0 | | 848 (64 / 784) | Trunk, Canopy |
| `tree_pine` | scatter | high | 4.0 x 4.0 (canopy r <= 2.75) | 10.0 | | 700 (140 / 560) | Trunk, Canopy |
| `rock_outcrop_s` | scatter | low | 3.0 x 3.0 | 1.5 | | 250 | Body |
| `rock_outcrop_m` | scatter | high | 6.0 x 4.0 | 4.2 | | 406 | Body |
| `rock_outcrop_l` | scatter | high | 8.0 x 6.0 | 5.0 | | 564 | Body |
| `bridge_rail_stone` | tile | low | 4.0 x 0.8 | 1.0 | 4.0 | 214 | Body |
| `bridge_deck_stone` | stretch | none | 28.0 x 18.0 | 0.3 (below_ground_m 3.2) | | 234 | Body |
| `telegraph_pole` | scatter | none | 1.3 x 0.3 (thin) | 7.0 | | 290 | Body |
| `crate_stack` | scatter | none | 2.4 x 1.6 | 1.0 | | 266 | Body |
| `hay_bales` | scatter | none | 2.6 x 1.6 | 1.15 | | 342 | Body |
| `fuel_drums` | scatter | none | 1.9 x 1.6 | 0.9 | | 722 | Body |
| `cart_wreck` | scatter | none | 3.8 x 2.4 | 1.2 | | 628 | Body |

Extras on the root node (= prop id): `prop_id`, `fit`, `footprint_m`, `height_m`, `blocks`, `tris`, `part: "nature"`,
`segment_m` (tiles), `canopy_radius_m` (trees), `below_ground_m` (deck). Materials `world_nature` (all bodies and
trunks) and `world_nature_canopy` (canopies), both on the one atlas (`assets/textures/world/nature/`, 2048²,
albedo + normal + ORM, 16 MB VRAM compressed).

## For the view (code owner; not changed here)

- Tiles: segment along X; a strip of length S uses round(S / segment_m) segments (at least 1) scaled to fit exactly;
  depth scaled to the strip thickness. Walls of the maps (1.2 x 12) = 3 segments; hedges 30 / 55 m = 6 / 11; rails 28 m = 7.
- Fence vs low wall: pick `fence_wood_low` for some `wall` obstacles with `height_m` 1 (seeded); never for 2.5 m walls.
- Bridge deck: stretch to the `bridge` decal length x (decal width + both rail strips + gaps): front_01 28 x 18. Its
  parts below y 0 (arches, pier) only show if the river surface sits below 0 and is not opaque.
- Trees: the canopy reaches r 2.6 m (oak), 2.57 (pine), 1.71 (poplar) from the centre, so it overhangs the 4 x 4
  box by up to 0.6 m on the axes (inside the circumscribed circle, as briefed). A random Y rotation keeps it inside
  the circle. Scale variation 0.9-1.1 is safe for height only if the obstacle height allows (10 m: <= 1.0 for the poplar 9.85).
- Rocks: `scatter` dressing on / along cliffs; nominal boxes 3 x 3 x 1.5, 6 x 4 x 3, 8 x 6 x 5.
- Canopy fade: `world_nature_canopy.tres` is a plain StandardMaterial3D on the same atlas; the view can replace it
  with its fade material (same three textures).

## Method

Shapes from common proportions, no scale drawings (generic field walls, bocage banks, trees and props, not a specific
vehicle): Normandy dry-stone and mortared rubble walls ~1 m / 2-2.5 m; bocage bank ~0.6 m with shrub; Lombardy
poplar columnar crown; Scots pine with a tall bare trunk and flat clumps; 200 l drums Ø 0.58 x 0.88 m; hay bales
0.95 x 0.48 x 0.37 m; telegraph pole 7 m with a crossarm and four insulators; a two-arch stone road bridge. No
reference images were used beyond the CC0 texture sources; nothing traced, nothing imported.

## Checks

- Builder contract check (Blender): 17 props, 0 failures (`CHECK` lines). Two builds byte-identical (sha256 of all 17 glbs).
- Godot `check_nature.gd`: 17 props, 9,360 triangles in all, 0 failures (round 2); tile seams: all end vertices matched with
  equal normals (wall low 8/8, high 17/17, fence 30/30, hedge 25/25, rail 14/14).
- Godot also checks triangle winding against the shading normals (consistent on all 17; flat faces would pass anyway,
  so orientation rests on the builder: hulls wound away from their centroid, lofts / lathes wound outward by construction).
- Bake: 123 s on an idle GTX 1080 Ti (albedo 34, AO 32, roughness 26, normal 27), 450-500 s while other bakes shared
  the GPU, plus the queue on the bake lock. Two bakes of the same build are **not** byte-identical: 1 / 255 on 14 albedo
  texels and 2 / 255 on 1 normal texel out of 4.2 M (GPU Cycles); the glbs are byte-identical.
- Texel density (px/m): walls / rail / clutter 44-53, hedge 40, trees 25-27, rocks 22-33, deck 14.

## Critique log

- Round 1 (self, before the critic): rail pilaster caps coplanar with the coping baked black -> coping 3 cm lower, plinth
  1.5 cm inside; hull faces of boxes / rocks were wound inconsistently (holes under back-face culling) -> hulls
  oriented from their centroid, no normal recalculation; foliage too dark / teal -> warmer and lighter; hay greyish ->
  warmer straw.
- Critic round 1 (`/data/art/work/panzer_lanes/map_assets/critic_round1.md`, nature: fix round, light). Fixed (round 2):
  1. `rock_outcrop_m` blocks high but was 3.0 m (= hull height): `height_m` 3.0 -> 4.2 (footprint 6 x 4 kept), the hulls
     scale to the new box; it now towers over the pz4g at the game camera.
  2. `wall_stone_low`: upright "piano key" coping -> 8 flat cap stones of irregular length filling the segment
     (chamfer 3.5 cm, slight tilts, top 0.955 m); `drystone` graded lighter / greyer (sat 0.32, val 1.6, tint
     (142,136,120), mix 0.55, contrast -0.15), now in the tone family of the high wall and the rail. 808 -> 588 tris.
  3. `bridge_deck_stone`: the 2 m column repeat came from the setts source's own mottle repeating with `tile_m`: new
     kind key `contrast` (Bright/Contrast on the source, -0.3), tile 1.5 -> 1.0 m, value variation and mottle layers at
     5-9 m and weaker, value 0.66 -> 0.58 (darker).
  4. `fuel_drums`: 8 -> 12 sides, smooth, hoops as one low rounded ridge (+7 mm) each, rust patches smaller (cell
     0.06-0.07 m), browner and half as strong, ground rust weaker. 478 -> 722 tris (over the 500 aim: 4 drums x 12 sides).
  5. `tree_oak`: trunk 0.88 -> 1.2 m at the flare, ~0.66 m at 2 m, 10 sides, forks at 2.75 m into two 0.48 m limbs that
     show below the crown, plus two thin limbs inside it. Trunk 138 -> 176 tris.
  Backlog and taste items of the critic were not touched (BUGS / David).

## Known weaknesses (round 1)

- Trees are stylised clump trees: the oak and the poplar read as "cloud" crowns, the pine's flat clumps read a little
  like stacked mushrooms; one size each (variation left to the view's scale and Y rotation).
- Rocks are faceted convex hulls (low-poly look), not layered limestone; 250-564 tris, the small one under the 300 aimed for.
- Bridge deck is plain: setts and kerbs read, no wear ruts; the spandrels / arches below 0 are only seen if the river is drawn below 0.
- Hedge segment is 1,542 tris (a 55 m strip = 17k); LODs are generated on import.
- No end-cap pieces for walls / hedges (a run ends in the flat profile cap).
- Canopy material is a plain StandardMaterial3D; the fade is the view's job.

# World asset kit (map props, ground, water)

Task `map-assets` (ROADMAP 5.2 / 5.3). The world kit makes the existing maps look like a place without changing
layout or gameplay. Style: [art_style](../../../design/specs/art_style.md) (ADR 0010 amendment, ADR 0039 baked look);
method: [MODEL_GUIDE](../../../design/process/MODEL_GUIDE.md) section 7.

## The contract every kit glb follows

- One glb per prop: `assets/models/world/<id>.glb`, built by our own headless Blender builders in this folder
  (`buildings/`, `nature/`), deterministic (two builds = identical glbs).
- Metres, origin at the centre of the **nominal footprint** on the ground (y = 0), front = Godot -Z, X = width.
- glb root extras: `prop_id`, `fit` (`stretch` | `tile` | `scatter`), `footprint_m` [x, z], `height_m`, `blocks`
  (`high` | `low` | `none`), `tris`. Tile props add `segment_m` (length along X that one piece covers).
- **What you see is what blocks.** Every mesh of a blocking prop stays inside its nominal footprint box (no roof
  overhang, no stairs, no chimney sticking out) and at or below `height_m`. The view scales the prop to the obstacle's
  exact box (`stretch`: x / z / y independently; `tile`: repeats segments along the long side and scales them to fit
  exactly), so the drawn silhouette is the sim's obstacle. Decorative props (`blocks: none`) are low (<= 1.2 m) or
  thin (poles), and the view places them off lanes and outside obstacles.
- Nodes: `Body` (all intact meshes). Structures that change team or can be destroyed (HQ, depot) also have
  `TeamMarker` (flag / pennant / roof band; its material is tinted at runtime: keep it a separate material with a
  light neutral base) and a hidden `Wreck` (its own collapsed mesh), like `assets/models/structures` (MODEL_GUIDE 7).
  Trees: `Trunk` and `Canopy` as separate meshes (the canopy gets the fair-view fade material).
- Materials: few and shared. Each kit part bakes into **one shared atlas** (`assets/textures/world/<part>/`:
  albedo + normal (+ ORM if used)), so every instance of every prop of that part shares one material and MultiMesh
  can batch. Material names in the glb: `world_<part>` (and `world_<part>_team`, `world_<part>_canopy`).
- Looks: realistic WW2 north-west Europe (Normandy / Low Countries), painted-and-weathered like the tanks
  (`review/tank_texture_look_2026-12-01/`), muted and a little darker / cooler than the units so tanks pop.

## Obstacle -> prop (what the maps use today; never change the obstacles)

| `look` | kind / height | footprints in the maps (x by z, m) | prop |
|---|---|---|---|
| `house` | high, 5-6 m | 9x8 .. 18x16 | 3 house variants + 1 ruin, `stretch` |
| `barn` | high, 4-7 m | 4x14, 18x12, 12x10 | barn, `stretch` |
| `ruin` | high | (not used yet) | ruined house |
| `wall` | low 1 m / high 2.5 m | 1.2..1.5 x 6..14 | stone wall low / high, wooden fence (low only), `tile` |
| `hedge` | low 1.4 m | 24..55 x 1.5 | hedge / bocage bank, `tile` |
| `tree` | high 10 m | 4x4 | 3 tree kinds, canopy inside the footprint circle |
| `rock` (terrain cliff) | high 10-12 m | 14x10 .. 130x60, polygons | procedural cliff body (code) + rock outcrop props as dressing inside the footprint |
| `bridge_rail` | low 1 m | 28x0.8 | bridge railing, `tile`; deck + abutments decorative on the `bridge` ground decal |
| `hq` | high 8 m | 12x12, 14x14 | HQ building, `stretch`, TeamMarker + Wreck |
| `depot` | high 4 m | 6x6, 8x8 | supply-yard block (crate stacks under a tarp / tent, flag pole), `stretch`, TeamMarker |
| `supply` / `repair` / `observation` | high 2.5 / 4 / 10 m | 6x4, 10x6, 4x4 | optional: supply stack, workshop shed, watch tower |
| decorative | none | - | telegraph pole, crates, haystack, fuel drums (sparse, off lanes) |

The selection (variant per obstacle, seeded by obstacle id / position, never by runtime randomness) lives in
`game/view/` and `data/view/world.json`; an optional view-only `prop` key on an obstacle in `data/maps/*.json`
forces a variant.

# Town kit (vt_) — lanes_03 central town

Task `island-town-crushing`, modeller. Builders, contract, node names and rebuild commands:
[assets/source/world/town/README.md](../../../assets/source/world/town/README.md). Review copies for David:
`/data/panzer_lanes/review/island_town_crushing_2026-12-15/kit/` (git-ignored).

## What it is

Game-designed buildings (no specific real building, no drawing to overlay): plausible 1944 Normandy *bourg*
architecture in the village kit r2 style and palette (ADR 0069), read from the top-down game camera.

| id | design notes (what it borrows from) |
|---|---|
| `vt_church` | Normandy parish church type: west tower in three stages with a slate octagonal broach spire (the common Calvados / Manche rural type), aisleless nave with stepped buttresses and lancets, a small gabled south porch, lower chancel with a canted apse; buff limestone (Caen-stone look), dark slate. The tallest object of the map: the town's landmark. |
| `vt_town_hall` | 19th-century *mairie* type (Third Republic): symmetric two-storey block, projecting centre under a pediment with a clock, hipped slate roof with a bell lantern, tricolour flags on brackets, MAIRIE board, balcony. |
| `vt_shop_a`, `vt_shop_b` | terraced *maisons de ville* with painted timber shopfronts (bakery, grocer) and striped awnings, party-wall gables with fire-wall copings; two heights / roof families (slate + dormers vs low pantile) so a terrace alternates. |
| `vt_workshop` | village forge / garage: brick and limestone, big plank doors, forge chimney, corrugated lean-to. |
| decor | market stall, fountain, bench, street lamp: square furniture, `blocks: none`. |
| `vt_dozer_blade` | generic tank dozer blade after the US M1 dozer (curved moldboard, push arms to the hull sides, lift struts); no specific drawing: art-scale, the view scales it to the hull width. |

## Numbers

See `assets/source/world/town/manifest_part.json` (tris per glb, remnant boxes, drive strips, animation nodes) and the
build's CHECK lines. Atlases: church 2048 (27.6 px/m), buildings 2048 (28.9 px/m), props 512 (42 px/m); the village
houses are at 30 px/m.

## Renders (round 1)

`01_square_game` (square vignette, game camera), `02_square_game_2x`, `02b_square_top`, `03/04_lineup_game` (with
vk_barn_stone, vk_house_halftimber, vk_inn_landmark, pz4g), `05_lineup_q34`, `11-15_<id>` (3/4 front / rear, roofless,
broken xn / xp, game camera), `21-25_<id>_broken` (remnant boxes and drive strips at the game camera), `30_decor`,
`31_overlay` (silhouettes in the nominal boxes). Full-size PNGs in the review folder.

## Critique log

- **Round 1 critic** (fix round): the town hall's cross roof over the pediment stayed when the roof nodes were hidden
  and the trusses ran into it (S3); a bright blue flag scrap on the town hall ruin floor read as a team mark (S4);
  cheap ones: a gap in the church ruin floor between nave and chancel, a loose rubble lump at the tower's south foot.
- **Round 2 changes**: the pediment's cross roof is its own node `roof_pavilion` (hinged on the pediment's front foot,
  `hinge_axis x`), its stone front stays in `Body`; the hall's trusses moved out of the avant-corps width
  (x = +-3.0 / +-3.8); the flag scrap became two grey-blue shutter boards; the church ruin floors overlap (nave, chancel
  a step higher, apse; the xn floor now reaches the west wings); the tower-foot heaps sit against the tower walls.
  Sheets 11, 12, 21, 22, 31 refreshed.
- **Left for David** (taste): the spire broaches (read as separate spikes), church ruin debris density, shop B's
  pantile tint, the plain workshop, the uniform slate roofs.

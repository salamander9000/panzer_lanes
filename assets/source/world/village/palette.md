# Village kit r2 palette

`palette.json` (same `surfaces` format as `assets/source/world/buildings/specs/buildings.json`; copy entries unchanged
into your part's spec, ids prefixed `vk_`). Swatch sheet: `review/island_villages_2026-12-14/kit/palette/01_palette_swatches.png`
(approximate re-tone of the 1k texture to its tint, labelled with hex, luminance L 0-255 and weather kind; the real bake adds mottling,
damp band, rain streaks, moss/lichen, and so comes out ~5-10 % darker and a bit greyer).
All textures are Poly Haven **CC0** (authors below; also in `/data/art/cache/polyhaven/sources_village.md`); `ours` = flat procedural colour.
No new downloads: everything is already in `/data/art/cache/polyhaven/` (1k diff + nor_gl).
Tints are muted, a little darker/cooler than the tank palette so tanks pop; they sit near the existing buildings kit
(`stone_buff` 140,128,108 / `roof_tile_red` 108,60,46 / `roof_slate` 74,80,88), so old and new may share a street.

How to use: copy the entries you need; give every surface used in your part a slot in the atlas (the baker packs one cell per
surface). `weather` decides which weathering rules the baker adds (`wall` ground-dirt band + streaks + green at the foot, `roof` moss/lichen +
streaks, `wood`, `burnt` soot, `none`). Intact parts use the clean surfaces; **broken glbs use the `*_burnt`, `rubble_*`, `ash_floor`,
`plaster_interior*` and `timber_charred` entries**, and a ruin keeps its original wall colour on the surviving faces with `stone_burnt` /
`plaster_burnt` on the top half and around openings (soot above windows).
Use `ridge_*` for ridge / hip caps (a touch darker than its roof). `glass_lit` on about 1 window in 4 (inhabited); `interior_dark` for
every void so openings read as black at the game camera.

## Surfaces

| id | for | texture | author | tint (L) | size_m |
|---|---|---|---|---|---|
| `vk_limestone` | limestone rubble walls (buff): cottage, barns, outbuilding, high garden walls | old_stone_wall | Charlotte Baglioni | #867c68 (L125) | 2.2 |
| `vk_limestone_pale` | lighter limestone for a second house / wall coping / bakehouse; neighbours of vk_limestone | old_stone_wall | Charlotte Baglioni | #988e7a (L143) | 2.0 |
| `vk_granite` | grey granite rubble (Cotentin style): cottage ground floors, plinths, gateposts, wells | castle_wall_varriation | Rob Tuytel | #6a6a64 (L106) | 2.2 |
| `vk_quoin` | dressed quoins, window / door surrounds, lintels, sills, ball caps (small size_m = small blocks) | old_stone_wall | Charlotte Baglioni | #9e9684 (L151) | 0.9 |
| `vk_stone_damp` | damp / mossy ground-floor band, plinth, well and trough stone; green-grey | castle_wall_varriation | Rob Tuytel | #5a6056 (L94) | 2.2 |
| `vk_mortar` | chimney cap, wall coping mortar, step, flat stone tops; light neutral | concrete_wall_003 | Dimitrios Savva, Rico Cilliers | #8a8274 (L131) | 1.5 |
| `vk_plaster_cream` | lime plaster, warm cream (farmhouse, inn) | white_rough_plaster | Rob Tuytel | #a09680 (L151) | 2.4 |
| `vk_plaster_ochre` | lime plaster, ochre / yellow wash (the one warm accent house) | white_rough_plaster | Rob Tuytel | #a28454 (L137) | 2.4 |
| `vk_plaster_grey` | grey-white weathered render, damp patches (cottage gable, outbuilding) | worn_mossy_plasterwall | Amal Kumar | #929086 (L144) | 2.4 |
| `vk_daub` | pale infill between the colombage timbers (smaller size_m than the render so it reads as panels) | white_rough_plaster | Rob Tuytel | #aca490 (L164) | 1.2 |
| `vk_brick` | red-brown brick: dressings, chimneys, ground floor of the half-timber house, brick garden wall | red_brick_03 | Rob Tuytel | #6e4436 (L78) | 1.4 |
| `vk_brick_dull` | duller / browner brick for chimney stacks and the second brick wall (never next to vk_roof_terracotta_a at the same value) | red_brick_03 | Rob Tuytel | #685044 (L85) | 1.4 |
| `vk_roof_terracotta_a` | warm weathered terracotta flat tile roof (main tone) | clay_roof_tiles_03 | Amal Kumar | #704434 (L79) | 2.6 |
| `vk_ridge_terracotta_a` | ridge / hip caps for roof_terracotta_a | clay_roof_tiles_03 | Amal Kumar | #623a2e (L68) | 1.5 |
| `vk_roof_terracotta_b` | duller, browner pantile (second terracotta tone; lichen shows through) | roof_09 | Rob Tuytel | #765240 (L90) | 3.4 |
| `vk_ridge_terracotta_b` | ridge for roof_terracotta_b | roof_09 | Rob Tuytel | #664638 (L77) | 2.0 |
| `vk_roof_tile_mossy` | old tile roof, green-brown moss (barns, outbuilding, the 'old' house) | roof_07 | Rob Tuytel | #60543e (L85) | 2.6 |
| `vk_ridge_tile_mossy` | ridge for roof_tile_mossy | roof_07 | Rob Tuytel | #524836 (L73) | 1.6 |
| `vk_roof_slate` | blue-grey slate (cottage, inn) | roof_slates_02 | Rob Tuytel | #464c54 (L75) | 3.0 |
| `vk_ridge_slate` | ridge / lead-look hips for slate | roof_slates_02 | Rob Tuytel | #383c42 (L60) | 2.0 |
| `vk_roof_slate_dark` | darker, greener slate/stone-tile roof (mansard of the inn, second slate neighbour) | grey_roof_tiles | Rob Tuytel | #3c4042 (L63) | 3.0 |
| `vk_roof_thatch` | thatch, only on one low outbuilding at most; ridge in the same | thatch_roof_angled | Rob Tuytel, Dimitrios Savva | #786646 (L104) | 0.8 |
| `vk_roof_zinc` | dormer cheeks, flashing, small zinc roofs | concrete_wall_003 | Dimitrios Savva, Rico Cilliers | #5c6062 (L95) | 3.0 |
| `vk_oak_frame` | colombage frame timbers, posts, beams, hoist beam (dark oak) | weathered_planks | Dario Barresi, Dimitrios Savva | #382e26 (L48) | 1.6 |
| `vk_boards_grey` | barn boarding, silvery-grey | weathered_planks | Dario Barresi, Dimitrios Savva | #646058 (L96) | 2.2 |
| `vk_boards_brown` | barn boarding, brown; carts, gates, fences, lean-to | weathered_brown_planks | Dimitrios Savva, Rico Cilliers | #5e4a38 (L78) | 2.2 |
| `vk_boards_tarred` | tarred black-brown boarding (sheds, lower barn, hayloft) | dark_planks | Rob Tuytel | #342e28 (L47) | 2.0 |
| `vk_wood_post` | posts, rails, paling fence, trough rim; light unpainted wood | dark_planks | Rob Tuytel | #5c4e3e (L80) | 1.0 |
| `vk_logs` | firewood, chopping block | weathered_brown_planks | Dimitrios Savva, Rico Cilliers | #685640 (L89) | 1.0 |
| `vk_straw` | hay, straw, loft loads | thatch_roof_angled | Rob Tuytel, Dimitrios Savva | #9e8a58 (L140) | 0.8 |
| `vk_shutter_greyblue` | shutters/doors, faded grey-blue (the Normandy classic) | blue_painted_planks | Rob Tuytel | #54626c (L96) | 1.0 |
| `vk_shutter_sage` | shutters/doors, faded sage green | green_rough_planks | Rob Tuytel | #566450 (L96) | 1.2 |
| `vk_shutter_oxblood` | shutters/doors, oxblood (one accent per street at most) | dark_planks | Rob Tuytel | #60342e (L64) | 1.2 |
| `vk_shutter_cream` | pale painted shutters / window frames on dark colombage | dark_planks | Rob Tuytel | #968c76 (L141) | 1.2 |
| `vk_door_oak` | plank doors, unpainted oak; cart doors with boards_* | dark_planks | Rob Tuytel | #44362a (L57) | 1.2 |
| `vk_door_greyblue` | darker grey-blue door leaf | blue_painted_planks | Rob Tuytel | #46525a (L80) | 1.0 |
| `vk_frame_white` | window frames / bars (painted off-white) | worn_mossy_plasterwall | Amal Kumar | #b2aea2 (L174) | 0.8 |
| `vk_glass` | window panes (dark, cool) | procedural | ours | #22282e (L39) | - |
| `vk_glass_lit` | a window with a warm curtained glow: use on 1 in 4 windows (inhabited look) | procedural | ours | #58482c (L74) | - |
| `vk_interior_dark` | doorway / barn-door / broken window voids; always the same near-black | procedural | ours | #121110 (L17) | - |
| `vk_curtain` | curtains, window-box cloth | hessian_230 | colormass (photo), Rico Cilliers | #a09680 (L151) | 0.4 |
| `vk_iron` | wrought iron: hinges, straps, gate fittings, window bars, well winch, wheel tyres | procedural | ours | #2e2f2e (L47) | - |
| `vk_iron_rust` | rusty iron: old roof hardware, cart tyres, chimney pots | procedural | ours | #583a2a (L65) | - |
| `vk_cloth_white` | laundry: sheets (muted white) | hessian_230 | colormass (photo), Rico Cilliers | #c4c0b4 (L192) | 0.5 |
| `vk_cloth_blue` | laundry: faded blue work smocks | hessian_230 | colormass (photo), Rico Cilliers | #58687a (L102) | 0.5 |
| `vk_cloth_ochre` | laundry: ochre / sacking; hay-cart cloth | hessian_230 | colormass (photo), Rico Cilliers | #987c4c (L128) | 0.5 |
| `vk_cloth_red` | laundry: one faded red item; sign banner | hessian_230 | colormass (photo), Rico Cilliers | #76423a (L80) | 0.5 |
| `vk_sign_paint` | painted sign board face (inn) / shop lettering ground | worn_mossy_plasterwall | Amal Kumar | #968a6e (L139) | 0.8 |
| `vk_plaster_interior` | exposed insides of ruins (cream-brown, dirty) | worn_mossy_plasterwall | Amal Kumar | #847864 (L121) | 2.0 |
| `vk_plaster_interior_blue` | alternate exposed interior wall (faded blue-grey wash) | worn_mossy_plasterwall | Amal Kumar | #707878 (L118) | 2.0 |
| `vk_stone_burnt` | sooty stone: gable ruin tops, chimney stacks, blast face (ruin versions of limestone/granite) | castle_wall_varriation | Rob Tuytel | #46423e (L67) | 2.4 |
| `vk_plaster_burnt` | sooty render on ruins | worn_mossy_plasterwall | Amal Kumar | #4e4842 (L73) | 2.0 |
| `vk_brick_burnt` | sooty brick, chimney stacks | red_brick_03 | Rob Tuytel | #423632 (L57) | 1.4 |
| `vk_daub_burnt` | sooty colombage infill left in a ruin | white_rough_plaster | Rob Tuytel | #544e46 (L79) | 1.2 |
| `vk_timber_charred` | charred rafters, joists, beams, door stubs | dark_planks | Rob Tuytel | #221f1d (L32) | 1.5 |
| `vk_slate_burnt` | fallen slates in a ruin | roof_slates_02 | Rob Tuytel | #2e2f30 (L47) | 3.0 |
| `vk_tile_burnt` | fallen / cracked tiles in a ruin | clay_roof_tiles_03 | Amal Kumar | #46342e (L56) | 2.0 |
| `vk_rubble_stone` | stone rubble, wall breaks, floor debris | rubble | Amal Kumar | #665e54 (L95) | 1.5 |
| `vk_rubble_brick` | brick rubble | red_brick_03 | Rob Tuytel | #6c4a3c (L82) | 1.0 |
| `vk_rubble_dust` | pale plaster / mortar dust and fine debris floor | concrete_debris | Amal Kumar | #766e62 (L111) | 2.0 |
| `vk_ash_floor` | burnt floor / soot-black ground in the ruin footprint | concrete_debris | Amal Kumar | #36322e (L51) | 2.0 |

## Combination rules (per building type)

Roofs are most of what the camera sees at pitch 55 deg: **decide the roof first, then pick walls to contrast with it.**

Roof value rules (game camera; ground is mid L ~80-115, grass darker, road / village ground lighter):
1. Roofs live in L 55-95: darker than the village ground and the walls (L 110-170), so each building is a dark cap on a pale body.
   Never lighter than L 100. Slate L 75 and slate_dark L 63, terracotta L 77-90, mossy tile L 85 (ridge caps 5-10 lower; zinc only in small areas).
2. Alternate **cool and warm** roofs between neighbours: slate / slate_dark (blue-grey) against terracotta a/b (brown-red) against mossy tile
   (olive-brown). Never two neighbours with the same roof id; never two adjacent warm-terracotta roofs.
3. Ridge caps are one step darker than the roof (the `ridge_*` entries); chimney stacks are brick / brick_dull / stone, lighter than the roof,
   so they read as pale-or-red blocks sticking out of the dark plane.
4. Use `roof_thatch` at most once per village (one low outbuilding), `roof_zinc` only on dormer cheeks / flashing.
5. Keep roof texture size_m large (2.6-3.4): small tiles turn to noise at 150 m across the screen.

Per type (walls / roof / accents, preferred combinations; the layout rotates through the alternatives so neighbours differ):
- **Stone cottage** (`vk_house_stone_cottage`): limestone or granite walls, quoin corners, roof slate (or terracotta_b), shutters greyblue or sage,
  door oak. Granite + slate + sage is the cold version; limestone + terracotta_b + greyblue the warm one.
- **Plaster farmhouse** (`vk_house_plaster_farm`): plaster_cream or plaster_ochre, quoin corners, roof terracotta_a or tile_mossy, shutters oxblood /
  greyblue / sage; plaster_ochre + roof slate_dark for the one eye-catching house. Never cream + terracotta_a next to cream + terracotta_a.
- **Half-timber house** (`vk_house_halftimber`): oak_frame + daub, brick or limestone ground floor with `stone_damp` plinth, roof terracotta_b or
  tile_mossy (slate_dark when the neighbour is warm), shutters cream or oxblood, door oak.
- **Inn / landmark** (`vk_inn_landmark`): plaster_cream or limestone_pale + quoins, mansard in slate_dark (distinct from every house roof
  nearby), shutters oxblood + a painted sign_paint board, cloth_red banner, glass_lit in most windows; the pale tall block is the landmark.
- **Stone barn** (`vk_barn_stone`): limestone or granite rubble (not the same as the nearest house), roof tile_mossy or terracotta_b, door_oak with
  iron straps, interior_dark under the arch.
- **Timber barn** (`vk_barn_timber`): boards_grey or boards_brown (boards_tarred on the hayloft only) on a granite / limestone plinth, roof
  roof_tile_mossy or slate_dark; hoist beam oak_frame, straw in the loft door.
- **Half-timber press-house / cart barn** (`vk_barn_halftimber`): oak_frame + daub (or boards_brown infill), roof terracotta_b or tile_mossy;
  open bay interior_dark, cart with boards_brown + iron_rust tyres.
- **Lean-to / outbuilding**: lean-to boards_brown on wood_post, roof zinc or tile_mossy; outbuilding limestone_pale + roof_thatch (once per village)
  or terracotta_b with brick_dull chimney.
- **Walls / fences / yard decor**: high stone wall limestone or granite with mortar coping and `stone_damp` foot; brick wall brick / brick_dull with
  terracotta_b coping; low wall granite; fences wood_post / boards_grey; gateposts quoin + mortar; well / trough stone_damp + oak_frame;
  gate boards_brown + iron; laundry cloth_white / cloth_blue / cloth_ochre (at most one cloth_red).
- **Neighbour rule** (layout): consecutive houses along a street differ in wall family (stone / plaster / timber / brick), in roof family (cool vs warm)
  and in shutter colour. Accent colours (ochre plaster, oxblood shutters, cloth_red) at most one per village cluster. Ruins keep their
  family (burnt variants), so the ruin still tells the house it was.
- **Broken states**: ground / floor debris is `rubble_dust` + `rubble_stone` + a few `tile_burnt` / `slate_burnt` shards and `timber_charred`;
  standing gable: original wall surface low, `stone_burnt` / `plaster_burnt` above the window line and around holes; exposed inner faces
  `plaster_interior` (or `_blue`); everything of the broken glb is darker than the intact one so a ruin reads as dead ground next to living roofs.

# world_buildings (world kit, buildings part)
- Date: 2026-12-03
- Made by: modeller A for task `map-assets`
- What: 11 building props for the maps (3 village houses, a ruin, a barn, a cart shed, the HQ command post, the supply
  depot, and the optional supply stack / repair workshop / observation tower), one shared baked atlas
- Source / licence: own geometry and own bake; CC0 Poly Haven textures as bake inputs; photos proportion / style only
- Status: fix round done (critic round 1 findings 1-5), waiting for the final critic

Pipeline, commands, contract as built: [assets/source/world/buildings/README.md](../../../assets/source/world/buildings/README.md).
Kit contract: [assets/source/world/README.md](../../../assets/source/world/README.md).

## Look at these first

Scratch (not for David yet): `/data/art/work/panzer_lanes/map_assets/buildings/sheet_r2.png` (per prop: 3/4 front with
a pz4g, 3/4 rear, game camera at native pixels, wreck), `game_r2.png` (all game-camera crops), `overlay_r2.png` (top
and front silhouettes against the nominal footprint box). Single renders: `.../buildings/r2/<id>_<view>.png` (round 1: `sheet_r1.png`, `r1/`).

## The props

| id | nominal x x z, h (m) | for the obstacles | live tris | wreck tris | what |
|---|---|---|---:|---:|---|
| house_a | 12 x 10, 5.5 | house 9x8 .. 14x12 | 1,058 | | cream rendered cottage, stone quoins / plinth, red-brown flat tiles, rear lean-to, shed dormer, gable chimney, green shutters, door hood |
| house_b | 16 x 10, 5.5 | long houses 16x12, 14x8, 12x8 | 1,390 | | longere: rubble stone, slate roof, two shed dormers, a chimney at each gable, blue-grey shutters, stable door |
| house_c | 12 x 12, 5.5 | square houses 12x12, 14x14, 10x11 | 1,101 | | Low Countries brick L-plan: main block, cross wing with its gable to the street, felt-roofed lean-to with batten seams and a zinc flashing; pantiles, white frames, oxblood shutters |
| house_ruin | 12 x 10, 5.5 | look `ruin` (or a house variant) | 2,362 | | thick broken walls with real openings, both gables standing to 4.5-5 m (left with its chimney), back wall to the 3.4 m eave, roof remnant with charred rafters, fallen roof slab, rough rubble heaps under 60 stone / brick / plaster / tile chunks, beams |
| barn | 18 x 12, 7 | barn 18x12, 12x10 | 880 | | stone base, dark vertical boards, oak posts and gable framing, cart doors, hay-loft doors, grey tiles with two patches of newer, slightly warmer tiles, ridge ventilator, rear lean-to, rafter ends |
| barn_shed | 4 x 14, 4 | narrow barns (skirmish 4x14 h4), aspect > 2.5 | 1,586 | | open cart shed, plank walls, rusty corrugated mono roof, posts, hay bales, cart, logs; open side +X |
| hq | 12 x 12, 8 | hq 12x12, 14x14 | 2,440 | 704 | two-storey stone farmhouse, hipped slate roof, quoins, string course, sandbagged windows, sandbag breastwork + blast wall, radio mast with guys; TeamMarker = roof recognition panel + flag |
| depot | 6 x 6, 4 | depot 6x6, 8x8 | 1,572 | 470 | tarp-covered crate stack, crate stacks, jerrycans, drums under a camouflage net on a pole; TeamMarker = pennant + cloth panel on the tarp |
| supply | 6 x 4, 2.5 | front_01 `supply` | 994 | | low tarp-covered stack, crates, jerrycans, drums; TeamMarker = pennant |
| repair | 10 x 6, 4 | front_01 `repair` | 898 | | deep plank workshop over the whole footprint, corrugated gable roof, windows in the long walls, open +X gable end; inside an A-frame gantry with a hoist over an engine, bench, spare engine, wheel stack, drums; TeamMarker = pennant on the closed gable's ridge |
| observation | 4 x 4, 10 | front_01 `observation` | 640 | | timber tower: closed plank-clad base to 3.8 m (door, belt) inside splayed legs with X braces as relief, platform + parapet at 7.4 m, pyramid roof, ladder from the base; TeamMarker = pennant |

Every vertex is inside the nominal box (builder CHECK and Godot check, 2 cm). Fill of the box (Godot AABB / nominal):
1.00 x 1.00 for houses, barn, shed, hq, repair; depot 0.98 x 0.97, supply 0.93 x 0.95, tower 0.98 x 0.98.

## Stretch

The view scales each prop to its obstacle box in x / z / y independently. No round features that egg visibly (drums
and pots are small, wheels inside the shed), windows spaced evenly along the walls, roofs keep their ridge on the
long axis. Three aspect ratios (1.0, 1.2, 1.6) plus the 0.29 shed keep the stretch for the maps' house footprints
within about +-25 % if the view picks the variant by aspect and turns a prop 90 deg when the box is deeper than wide
(world.json `structures` already turns structures). Heights: the maps' houses are 5-6 m, so the nominal 5.5 m stretches
by at most 0.91-1.09.

## References (style and proportion only, never shipped)

`/data/art/cache/buildings_refs/` (list with URLs in `sources.md`): Wikimedia Commons `Bauernhof_Normandie.jpg`
(User:Ulamm, public domain: rubble-stone longere, slate roof, gable chimneys, white frames), IWM `The British Army in
Normandy 1944 B9541` (Wilkes, public domain: stone farm buildings, dressed window surrounds, dormers), IWM `B8587`
(George Laws, public domain: burnt farmhouse, standing chimney, bare rafters: the ruin), `Ruins_of_St._Lô.jpg` (US Army
history, public domain: rubble), `Carentan_-_Farmhouse_Attack.jpg` (public domain: bocage farm layout),
`Chaumière_Lindebeuf.jpg` (GillesJer, CC BY-SA 4.0: half-timbered Normandy cottage, reference only). No drawing: these
are generic village types, not a measured building; proportions are the maps' footprints with storey heights of
2.5-3 m and Normandy wall / roof materials.

## Designed parts

All of it is designed (generic buildings). Real-world anchors: door 1.0 x 2.1 m, windows 0.85-0.9 x 1.1-1.3 m, sills
0.9 m, storeys ~2.6 m, sandbags 0.58 x 0.17 courses (FM5-15 as the structures kit), 200 l drums 0.58 x 0.88 m,
jerrycans 0.17 x 0.34 x 0.47 m.

## Texture

One 2048 atlas for all 11 props (albedo BC7, normal BC5 OpenGL, ORM: AO 0.6-1 / roughness / 0), 4,531 islands at
25.6 px/m uniform (Wreck 0.75x, hidden-ish parts 0.7-0.8x); baked at 4096 and averaged down. Shared materials
`world_buildings.tres` and `world_buildings_team.tres` (ORMMaterial3D). VRAM ~16 MB for the three maps. Bake ~5 min
on the GTX 1080 Ti (passes ~4.5 min: albedo 26 s, roughness 25 s, edge 36 s, AO 61 s, cavity 55 s, normal 39 s;
composite ~25 s; last run 212 s total). Roof colours from above: red-brown flat tile (house_a, ruin), blue-grey slate (house_b, hq),
orange-brown pantile (house_c), grey tile (barn, tower), rusty corrugated iron (shed, repair), dark felt (house_c
lean-to).

Determinism: two builder runs give byte-identical glbs (all 11). Two bakes: albedo and ORM byte-identical, the normal
map differs by 1/255 on a handful of texels (GPU float order in the Cycles normal pass).

## Godot check

`godot --headless --path . --script res://assets/source/world/buildings/check_buildings.gd` -> `BUILDINGS: 11 checked,
0 failures` (nodes, extras, bounds, tris = extras, shared materials, UVs in 0..1, Wreck hidden).

## Known gaps (round 1)

- Houses and barn are under the brief's 1.5k triangle floor (880-1,390): the detail is in the walls and the bake; more
  geometry would go into wall recesses (windows are proud frames, not real openings).
- Roof pitch 27-37 deg: real Normandy roofs are 45-50 deg, which the 5-6 m obstacle heights do not allow (data proposal
  below).
- Walls are flat planes (no window reveals); behind-the-frame wall areas still take atlas space.
- The ruin, the depot / supply yards, the HQ front yard and the tower top do not fill their box up to height_m
  everywhere: the sim blocks the whole box where the model shows air (backlog rows, critic round 1).
- Single-sided tarps and camouflage net: seen from below they vanish (never at the game camera).
- No interiors; HQ wreck and depot wreck are generic.

## Data / code proposals (not mine to change)

- Houses `height_m` 7 (instead of 5-6) would allow realistic 45 deg roofs; barns 8-9.
- `game/view`: pick the variant by aspect (1.0 house_c, 1.2 house_a / ruin, 1.6 house_b, < 0.4 barn_shed) and turn
  the prop 90 deg when the box is deeper than wide; seed by obstacle id.
- The observation site would read better as a non-blocking tower (sight passes the legs) or with a solid base.

## Critique log

### Round 1 (critic `/data/art/work/panzer_lanes/map_assets/critic_round1.md`, verdict fix round)

| # | Finding | Change |
|---|---|---|
| 1 | observation: blocking 4x4x10 box drawn as an open lattice | closed plank-clad base (barn boards) to 3.8 m just inside the legs, with a door and a plank belt; legs and X braces stay outside as relief; the ladder starts on the base. Still `blocks: high`, no data change |
| 2 | repair: empty apron inside the blocking box | rebuilt as one deep workshop over the full 10 x 6 footprint (roof and walls), windows in both long walls, open on the +X gable end only; gantry, engine, bench, wheels and drums under the roof; pennant on a short pole on the closed gable's ridge |
| 3 | house_ruin: black faces at wall ends, smooth boulder rubble, too low for a 5.5 m block | the black slits were coplanar end faces of the long walls in the gables' outer planes (z-fight, baked occluded): the long walls are now clipped between the gables (`ruin_wall(clip=)`, also in the HQ wreck). Rubble = rougher low heaps (roughness 0.45) under 60 stone, brick (new `rubble_brick` surface), plaster and broken-tile chunks. Eave 2.9 -> 3.4, ridge 5.0 -> 5.2: both gables stand to 4.5-5 m (the right one shot through, with a window hole), back wall to the eave |
| 4 | camo-like rust blotches on barn_shed / repair roofs, saturated red patches on the barn | corrugated iron: base texture contrast 0.35, rust noise finer (scale 2.6) and weaker (0.18 instead of 0.35); barn patches now `roof_tile_patch` (the barn's grey tile, a little warmer) instead of red clay |
| 5 | house_c: featureless dark felt lean-to, warmest pantile orange | felt lighter (66,66,64) with more texture (contrast 0.45), batten seams every ~0.9 m down the slope and a zinc flashing along the top; pantile saturation 0.9 -> 0.75, tint (140,84,56) -> (128,84,62), ridge likewise |

Not done (backlog / taste, for BUGS and David): HQ front yard inside the 8 m box, depot / supply gaps, dormer cheek
shadows, low roof pitch, single-sided flags; roof colours, HQ panel size, cleanliness. Taller houses not taken.

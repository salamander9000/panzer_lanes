# First world structures
- Date: 2026-11-30
- Made by: gpt-artist for structures
- What: own deterministic four-structure builder, export and render pipeline
- Source / licence: own work; proportion references outside git only
- Status: pending David (A9; one critic fix round complete)

## Rebuild and evidence

From the worktree root:

```bash
/data/hotf/tools/blender.sh -b --factory-startup -P assets/source/structures/build_structures.py
godot --headless --path . --import
godot --headless --path . --script res://assets/source/structures/check_structures.gd
/data/hotf/tools/blender.sh -b --factory-startup -P assets/source/structures/render_structures.py
python3 assets/source/structures/compose_review.py
```

Builder imports tank `Node`, `Palette`, `finalize`, `make_material`, and M4's deterministic ordering/bevel helper.
It never calls a tank build, writes a tank file, or regenerates a tank texture. The shared tank palette is read-only;
`palette_additions.json` layers three unused cells (26–28 and their worn-edge twins) into a separate embedded
512px atlas. Concrete is a new shared world entry; sandbags use that shared sandbag entry with occasional existing
olive-drab-worn sacks. Timber, steel, char and blue marker use existing entries. No per-asset RGB colours.
Cycles CPU, AgX, exactly the tank approval sky gradient/key-sun helper for close-ups and lineup. Game-scale
evidence uses the current 55-degree / FOV40 camera's fitted default 130x88m rectangle, 2560x1440 source, a native
1300x640 crop with no enlargement. This is a Blender camera/light approximation, not an integrated Godot scene.

## Contract / importer (also a note to the checker owner)

Each file has a ground-origin named root, sibling `Body`, `TeamMarker`, `Wreck`; bunker also sibling `Gun` > `Muzzle`.
`Gun` pivot is Godot (0,1.24,-2.35); the muzzle is 2.65m forward of it. Gun rotation.y = traverse; rotation.x =
elevation. Tested art envelope ±25° yaw, -5/+12° elevation; these are mesh-clearance limits, NOT gameplay values.
All geometry uses metres, Blender +Y forward -> glTF/Godot -Z. Root and Body extras:

- `footprint_m: [width,depth]`: conservative **static ground-body placement envelope**, not gun projection;
  tank traps includes the gaps between the three obstacles; no collision mesh is supplied.
- `front_axis: "-Z"` (also `axis_front` for the original brief), `origin: "footprint_center_ground"`, `units: "metres"`.
- `structure_id`, `height_m` (nominal structure height, small vent may exceed it), `wreck_policy`.
- `Wreck`: `variant: "wreck"`, `default_visible: false`.

**Mandatory import policy:** every committed `.glb.import` sets `import_script/path` to
`res://assets/source/structures/import_structures.gd`. That EditorScenePostImport sets `Wreck.visible=false`;
the default PackedScene contains only visible live art. Raw glTF itself has no portable visibility guarantee:
do not bypass this importer. A raw-GLB viewer must hide Wreck explicitly (the renderer does). No
`KHR_node_visibility` extension dependency. `gltf/embedded_image_handling=0` avoids extracted duplicate textures.

Runtime selection later (code owner): live = Body/Gun/TeamMarker visible, Wreck hidden; destroyed =
Body/Gun/TeamMarker hidden, Wreck visible. They are siblings, so hiding Body does not hide Wreck.
Preserve this policy on import-setting changes. No game code or integration was changed.
The checker reads extras from raw GLB JSON if Godot does not expose them; it should also assert hidden default
Wreck, inspect body-only bounds, and check muzzle parent/facing. Current supplied checker passes 4/4.

## Budget / determinism

| Asset | Intact tris (includes marker) | Wreck tris | Declared footprint X x Z m |
|---|---:|---:|---|
| at_gun_bunker | 1320 | 520 | 6.4 x 6.8 |
| pillbox | 1504 | 460 | 3.8 x 3.34 |
| sandbag_wall | 5624 | 1440 | 4.24 x 0.84 |
| tank_traps | 1472 | 396 | 6.2 x 2.1 |

Two fresh headless builds of all four were byte-identical. Final GLB hashes and build/check logs:
`/data/art/work/panzer_lanes/structures/` (agent audit, not David's review folder). Static Body AABBs, Godot:
6.409x6.800m bunker (thin form lines add9mm), 3.756x3.292m pillbox, 4.167x0.549m wall,
5.709x2.105m traps. All centred within5cm, ground within1cm. Bunker barrel reaches Godot Z=-5m, so total
live projection is6.41x8.40m when forward; do not derive collision size from the whole scene including Wreck.

## References and honest adaptations

Downloads are in `/data/art/cache/structures/`, not git. No downloaded meshes/textures or reference images ship.

- `regelbau667_plan.png`: <https://www.bunkerinfo.nl/2010/01/regelbau-600-serie-661-tm-670.html>;
  author/licence unknown, check. Original image URL is recorded in `sources.md` in cache.
  Read the marked 6.40x6.80m plan, thick shell, splayed embrasure and pedestal gun; model rotates the flanking
  shooting axis to front. Exposed height2.65m, simplified roof notch and side/back doorway are artistic
  adaptations; no underground rooms/earth mound. This is **667-inspired**, not an exact measured replica.
- `bunker_photo.jpg`: <https://commons.wikimedia.org/wiki/File:Kazemat_Ruquet1.JPG>;
  DennisPeeters, public-domain dedication. Real surviving WW2 casemate: broad roof, squat mass and deep slot.
- `pillbox_plan.svg` / raster: <https://commons.wikimedia.org/wiki/File:British_WWII_Pillbox_FW3-22_section.svg>;
  author/licence unknown, check. Reference article:
  <https://en.wikipedia.org/wiki/British_hardened_field_defences_of_World_War_II#Type_22>.
  Five loopholes, regular hexagon, rear doorway, published wall length~1.8m. Model is a generic bulletproof
  FW3/22-inspired pillbox, not a Tobruk; no crew or weapon model. External photo downloads were blocked in this pass.
- `sandbag_plan.jpg`: <https://digital.library.unt.edu/ark:/67531/metadc96654/m1/45/med_res/>;
  US War Department, FM5-15 (14Feb1944) fig11; public-domain US government manual, scanned by UNT.
  Filled dimensions from p38:19x10x4.75in. Model0.52x0.27x0.15m (thickness slightly exaggerated),
  broken joints, alternating headers/stretchers; no tiny seams. Vertical short gameplay wall, not full 3ft
  thick field breastwork with earth core.
- `pak40_photo.jpg`: <https://commons.wikimedia.org/wiki/File:Bundesarchiv_Bild_101I-203-1690-25,_Albanien,_deutsche_Gesch%C3%BCtzstellung.2.jpg>;
  Bundesarchiv, photographer/licence unknown, check (not shipped). Wartime low fixed gun-position context only;
  bunker gun is a KwK-like pedestal piece, not a claim that a PaK40 historically occupied a667.
- `hedgehog_photo.jpg`: <https://commons.wikimedia.org/wiki/File:Rozsoch%C3%A1%C4%8D.jpg>;
  author/licence unknown, check (not shipped). Three orthogonal angle irons and centre gussets.
  <https://en.wikipedia.org/wiki/Czech_hedgehog>: later2.1m bars;0.14m nominal angle leg enlarged to0.18m,
  25mm visual web thickness, for clean game-scale read. Two uprights and horizontal third axis are mutually
  perpendicular. Three obstacles per group; wreck is snapped low steel, not intact crosses with a tint.

## Evidence and limits

Everything for David is in `/data/panzer_lanes/review/2026-11-30_structures/`, numbered01–07.
`round1/` in scratch preserves the submitted first stage before the single critic fix round.
Seal the submitted first stage with `python3 assets/source/structures/compose_review.py --audit-round1`;
later default compositions do not overwrite that audit. It is preserved from the first submitted stage.
Model-only JPG q90 views and pending-David README live under `design/models/<id>/`.
No optional HQ, terrain, collision, materials remapping, sim numbers or live match integration in this task.
Markers are palette-blue defaults requiring team swapping in future view code. Concrete intentionally clean,
slightly chunky; wreck rubble is stylised and does not preserve every shell fracture.

## One critic fix round (2026-11-30, A9)

First fresh critic: bunker/pillbox/sandbags needs-fix; hedgehogs ready-for-David.
This is the one and only geometry fix round; the architect arranges the fresh final critic.

- **Pillbox access:** the complete solid base blocked the rear opening up to0.92m. Its rear profile now has
  an0.82m-wide channel from ground into the shell, and the dark back recess runs to ground.
  New `07_rear_access.png` and model-only `closeup_rear34.jpg` show both concrete structures from behind.
- **Poured concrete, not precast blocks:** concrete boxes have6mm geometry bevels without bright worn-edge
  tags at joins; roof lower seams and pillbox lower-shell top seams are also unhighlighted. Roof silhouette
  bevels and exposed shell corners remain. Existing `Col` shading adds a bounded broad low-wall variation
  (8–18% extra at the base, fading by1.6m), not a noisy texture or new colours.
- **Concrete wrecks:** chipped slab outlines rather than rectangular trays; the pillbox keeps a hexagonal
  base and two jagged original-shell remnants. Skewed five-sided fractured chunks replace identical
  bevelled blocks; the bunker retains its broken gun and a surviving rear corner. Wreck triangles decrease.
- **Sandbag wreck:** fixed hashed sideways offsets, yaw, size changes and four partly overlapping upper
  sacks; retained dusty sandbag/olive tones among charred sacks, not a straight uniformly black mat.
- **Intact sacks:** bounded4% width/depth variation and <1degree yaw; course/base heights unchanged, avoiding
  grounding gaps. No stitches/tied ends or new gameplay implications.
- **Hedgehogs:** no geometry/material change; GLB hash still
  `9b26819d102fc0a9341bb01b12783c54dff7308ac1a2adc77e6a2d8e7168b653`.

Final exports again byte-identical across two headless builds. Strengthened import checker:4 assets,0 failures,
Wreck hidden on all. Logs/hashes in `/data/art/work/panzer_lanes/structures/round2/`.
References and their limitations are unchanged. No further geometry iteration after the final critic;
the architect records any remaining issues.

## Fresh final critic (round 2)

All four **ready for David** (A9), with no demonstrated S3 blocker. Rear pillbox access, fragmented wrecks and
spilled / mixed-colour sacks visibly pass. Remaining S4 polish: clean concrete, regular sacks, large low-prop team
plates, understated bunker rear doorway and generic concrete-wreck identity. These are backlog, not another fix round.
Critic reports: `/data/art/work/panzer_lanes/structures/critic_round1.md` and `critic_round2.md`.
The native camera sheet is an approximation; live-scene clutter, team swapping and wreck switching remain integration work.

## Texture bake (2026-12-03, task map-assets)

Baked with the wave units through the tank bake: `assets/source/units/bake/bake_group.py --group structures`, config
`bake/structures.json`; pipeline, commands and checks in [the units README](../units/README.md#texture-bake-2026-12-03-task-map-assets).
One 2048² atlas `assets/textures/structures/structures/` for the four structures and their wrecks; the bunker gun keeps
Dunkelgelb paint. After the tank composite (AO, cavity grime, thin edge wear, dust, a low dirt band) a surface pass:

- **concrete** (`concrete`, `concrete_dark`): unpainted grey; value breakup from Poly Haven `concrete_wall_003` (CC0,
  luminance only, 2 m tile, `assets/textures/structures/detail/concrete.png`), large faint patches, dark water stains
  running down the walls, a damp darker foot (0-0.55 m), rough 0.92, a slight height bump.
- **hessian** (`sandbag`, the olive sacks): Poly Haven `hessian_230` (CC0, 0.27 m tile, `detail/hessian.png`) value
  weave, per-sack tone noise, earth at the foot.
- **rusty steel** (hedgehogs): the tanks' Rust 009 colour layer over most of the steel, dark steel left in patches.
- **wrecks**: charred sacks / steel / timber, smoke-blackened concrete (half strength), ash on top faces.

TeamMarker is on the shared white `res://assets/textures/team_marker.tres` (StandardMaterial3D, mapped in the `.glb.import`):
`set_structure_team` sets its albedo_color, so the plate shows the true team colour. Critique log: units README.

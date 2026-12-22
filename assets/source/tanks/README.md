# Tank builder

One Blender Python script turns a per-tank spec (+ the tank's data file) into a `.glb`. Look and rules:
[art_style.md](../../../design/specs/art_style.md), [ADR 0010](../../../design/decisions/0010-stylised-low-poly-own-builder.md).
Everything is built from primitives in `build_tank.py`; no imported meshes. Deterministic: the same spec, data and
palette give byte-identical `.glb` and textures.

## Commands (from the repo root)

```bash
blender -b --factory-startup -P assets/source/tanks/build_tank.py -- --spec assets/source/tanks/specs/pz4h.json --out assets/models/tanks/pz4h.glb
blender -b --factory-startup -P assets/source/tanks/build_tank.py -- --spec assets/source/tanks/specs/pz4h.json --out assets/models/tanks/pz4h_low.glb --detail low
godot --headless --path . --import      # after a new model
# approval renders (imports the .glb; CPU by default, --device CUDA only when no game runs)
blender -b --factory-startup -P assets/source/tanks/render_views.py -- --glb assets/models/tanks/pz4h.glb \
    --out /data/art/work/panzer_lanes/tank_model/renders --views game,front34,rear34,side,wire,poses,shade --data data/tanks/germany/pz4h.json
```

Options: `--detail high|low` (default high), `--shading soft|crisp|faceted` (default from the spec),
`--blend <path>` saves the scene for inspection (scratch only). Every build also rewrites
`assets/textures/tanks/palette.png` and `track.png` from `palette.json` (same bytes every time).

## Files

| File | What |
|---|---|
| `build_tank.py` | the builder |
| `render_views.py` | approval renders: game camera (from `data/view/camera.json`), close-ups, side view with the real-dimension outline, wireframe, turret/gun extreme poses; `--weathering preview` mixes towards dust / mud by the vertex alpha |
| `check_weathering.gd` | headless Godot: vertex colour alpha (weathering mask) per mesh of imported glbs |
| `check_textures.gd` | headless Godot: baked-texture contract of a tank (`-- <id> [<id> ...]`), see [Checking garage-only models](#checking-garage-only-models-gx_) |
| `texture_bake.py`, `bake/` | texture bake post-process (atlas, albedo / normal / ORM, camo option), see [Texture bake](#texture-bake) |
| `check_attached.py` | audit: details sit on the armour, markings on one plate, see [check_attached](#check_attached-details-sit-on-the-armour-markings-on-one-plate) |
| `bake_look.py` | Cycles look check of a baked tank (close-ups, game camera at ~100 / ~200 px hull) |
| `look_shots.gd` / `.tscn` | in-game look screenshots (game light, real TankView, variants, camo, light test option) |
| `palette.json` | the one shared palette: swatches, camo patterns, track texture |
| `specs/<id>.json` | one spec per tank |

## Output (node contract)

Blender +Y forward / +Z up exports to glTF/Godot **-Z forward / +Y up**; origin on the ground under the hull centre.

```
<id> (root Node3D after import)
  Hull            mesh, origin (0,0,0)
    Turret        mesh, origin on the turret ring centre (child of Hull); rotation.y + = turn left
      Gun         mesh, origin on the trunnion; rotation.x + = elevate
        Muzzle    empty at the muzzle tip
    TrackL/R      mesh, material tank_track; U across the track, V = belt length / link pitch (1 link per tile),
                  V grows in the direction the belt moves when driving forward (bottom run: front -> rear)
    WheelsL/R     all running gear of one side in one mesh (no spin), or with wheels_split = per_wheel one node
                  per wheel (WheelsL_road0 ...) with its origin on the axle
```

Hull extras (Godot: `Hull.get_meta("extras")`): `tank_id`, `detail`, `track_link_pitch_m`.
Materials: `tank_palette` (all but tracks) and `tank_track`. The `.glb.import` files map them to the shared
`assets/textures/tanks/tank_palette.tres` / `tank_track.tres` (external materials, embedded images discarded), so
all tanks share one material and one palette texture. The grime is a vertex colour (COLOR_0) multiplied into the
albedo (`vertex_color_use_as_albedo = true` in those materials; Godot's glTF importer does not set it by itself).

## Palette (`palette.json` -> `palette.png`, 512 x 512)

- Swatches: 16 px cells in the top 64 rows. Faces painted with a swatch get their UVs collapsed to its centre.
- Camo slots: 256 x 192 px each (6.4 x 4.8 m) below the swatches. Faces painted `base` on a tank whose
  `paint.camo` names a pattern get a box projection (side faces: length x height, front/rear: width x height,
  top: length x width) into that slot. Patterns are generated from a seed (`kind: bands`, or `kind: patches` with
  `scale`, `edge`, `strength`, `coverage`: slot 1 `ger_late_patches` and slot 2 `ger_late_turret`, used by pz4g).
- Edge wear (`edge_wear`): every swatch has a lighter worn-paint twin at index + 32 (row 1 of the swatch grid) and
  every camo slot a half-resolution twin (128 x 96 px) in the free slot-3 area (256, 256). Twin colour =
  mix(paint x `lift`, `toward_srgb`, `mix`). `Node.bevel` tags the faces it creates (face int layer `edge`, kept by
  `repeat` / `mirror` duplicates); `finalize` maps tagged faces on convex edges to the twin (concave bevels keep the
  paint). Result: a thin lighter line along every bevelled edge, on every tank built with either builder, with no
  spec key (`paint.edge_wear: false` turns it off). Only new cells were added, so older glbs keep their UVs.
- Nations and teams differ by palette entries; a spec only names entries.
- Track texture (`track_texture` -> `track.png`): `kind: links` (since 2026-11-30, 64 x 64 px, one link per tile)
  draws a generic link: dark gap with the pin and light end connectors, a raised grouser bar (bright worn leading
  edge, shadow behind), two dark recesses either side of the darker centre guide, darker link edges, tileable dirt
  noise and a mud tint (`weather_mud`) that collects in the gaps and recesses. Every band is a fraction of the tile
  (`*_v` along the belt, `*_u` across, `*_k` value multipliers), so the size can change without new numbers; one
  shared texture for steel and rubber-block tracks. Without `kind` the old 32 px bar tile is drawn. The UV
  convention (U across, V = belt length / link pitch) is unchanged.

## Weathering mask (`paint.weathering`, opt-in)

A dust / mud mask baked into the vertex colour **alpha** by `finalize`: `alpha = 1 - mask` (1 = clean). The mask
says how much the Godot tank shader (`assets/textures/tanks/tank_surface.gdshader`, `weather_mask = 1 - COLOR.a`)
weathers; the shader maps it to dust above / mud low down and sets the final strength. The RGB grime is unchanged;
without the key alpha stays 1.0, so every model that does not ask for it is unchanged.
`render_views.py --weathering preview` shows a Blender approximation: the albedo mixed by the mask (100 %) towards
the `weather_mud` swatch low down and `weather_dust` higher up.

- Spec: `"paint": {"weathering": {}}` (or `true`) uses the defaults in `palette.json` `weathering`; any key given in
  the spec overrides that default (dicts such as `nodes`, `node_min`, `paint_min`, `breakup` merge key by key);
  `false` / absent = off.
- Targets of the defaults (2026-12-01, pz4g critic round 1): roofs / deck / fenders ~0.3, turret roof <= 0.2,
  tyres / tracks 0.6-0.7, lower hull / nose / bottom of the glacis / fender undersides 0.4-0.5, markings 0.3-0.4.
- Mask (world metres, z up, rest pose; `build_tank.weather_mask`):
  `dust` everywhere; plus the larger of two mud bands, `mud` x (1 - smoothstep(`mud_z`[0], `mud_z`[1], z)) (tyres,
  tracks, running gear) and `mud_high` [amount, z full, z zero] (lower hull, nose, bottom of the glacis); plus
  `dust_up` x smoothstep(`up_nz`[0], `up_nz`[1], normal.z) x (1 - smoothstep(`up_z`, z)) (fenders, deck, roofs);
  plus `under` x smoothstep(0.3, 0.8, -normal.z) x (1 - smoothstep(`under_z`, z)) (fender undersides, sponson
  floors). Then max(sum x node factor, floor), x (1 - `breakup.amount` + 2 `breakup.amount` x noise) (two octaves
  of integer-hash value noise, `breakup.cell` m, `breakup.seed`: deterministic), clamped to [0, `max`].
- Node factor `nodes`: exact node name, then `Node.weather_as` (variants kits: their attach node), then the name
  before the first `_` (`Gun_kwk40_l48` -> `Gun`, `Hull_m4a1` -> `Hull`), then `default`. Defaults: Turret 0.6,
  Gun 0.5, rest 1.0.
- Floor = max(`node_min`[node] (same lookup; default TrackL / TrackR 0.55: muddy all round, also the top run),
  `paint_min`[paint] (default black / white / marking_red 0.35: markings take part of the weathering instead of
  looking stuck on; `exhaust_rust` 0.25)).
- Swatches `weather_dust` (index 90), `weather_mud` (91) are the colours (`dust_swatch` / `mud_swatch`);
  `exhaust_rust` (92) is a sooted, desaturated exhaust paint.
- Check that the alpha arrives in Godot: `godot --headless --path . --script
  res://assets/source/tanks/check_weathering.gd -- pz4g pz4g_variants` (alpha min / mean / max per mesh).

## Spec keys (`specs/<id>.json`)

`"data:<dotted.path>"` reads a value from the data file named in `data` (a string there such as `"80 @ 12 (14 in some)"`
yields 12). Keys starting with `_` are comments. Slopes are degrees from vertical; positive = the plate leans in
toward the tank centre as it rises; `"lean": "out"` flips it (a lower nose plate that faces down).

| Key | Meaning |
|---|---|
| `id`, `data`, `palette` | tank id, data file (repo-relative), palette file |
| `hull.length / width / roof_z` | from data `shape.hull`; width = over the tracks |
| `hull.lower_width` | optional; default width - 2 x track width |
| `hull.belly_z`, `hull.fender_z` | belly height, fender / sponson floor height |
| `hull.front_plates[]` | from the belly upward: `slope_deg`, `rise`, optional `lean`; the most forward point lands on length/2 |
| `hull.superstructure` | sloped box over the tracks from the top front plate to `rear_y`: `front_slope_deg`, `side_slope_deg` |
| `hull.engine_deck_drop` | engine deck below the roof |
| `hull.rear_plates[]` | from the belly upward, `rise: "to_deck"` for the last; `rear_overhang` keeps room for the muffler |
| `running_gear.track` | `width`, `thickness`, `link_pitch` |
| `running_gear.road_wheels` | `arrangement` (`bogie_pairs` with `bogie_y` + `pair_spacing`, or `list` with `y`), `diameter`, `width` |
| `running_gear.return_rollers` | `diameter`, `width`, `y[]`, `z` (`auto` = under the line sprocket top -> idler top) |
| `running_gear.sprocket` / `idler` | `y`, `z`, `diameter` (+ `teeth`); a rear sprocket is just a sprocket with negative `y` |
| `running_gear.wheels_split` | `side` (default) or `per_wheel` |
| `fenders` | `front_y`, `rear_y`, `front_flap` [length, drop] |
| `skirts.hull` | Schuerzen: `plates`, `front_y`, `rear_y`, `z` [bottom, top], `gap` outside the track, `thickness`, `plate_gap`, `missing_plates` [[side, index]] |
| `skirts.turret` | open plan polyline (turret-local) `points`, `z`, `thickness` |
| `turret.shape` | `box_faceted` (plan polygon from `front_y`, `front_half_width`, `cheek_y`, `length`, `width`, `rear_chamfer`; per-edge `slopes`) |
| `turret.ring_z / pivot_y / pivot_x / height` | ring height, pivot forward of the hull centre (data), lateral ring offset, turret height |
| `turret.cupola` | `x`, `y`, `radius`, `height`; `side_hatches`; `stowage_bin` |
| `gun` | `barrel_length` (data: pivot -> muzzle), `muzzle_z` (data), `trunnion_y` (turret-local), `calibre_class` (37/50/75/76/88), `muzzle_brake` (`double_baffle`, `none`), `mantlet`, `coax_mg` |
| `details[]` | named parts with `lod` (`both` or `high`): driver_visor, hull_mg_ball, roof_hatches, glacis_hatches, spare_tracks_nose, headlight, tow_hooks, engine_deck_hatches, muffler, tools_fenders, jack_rear, antenna, skirt_brackets, turret_vision_ports, turret_roof_vent, turret_skirt_brackets |
| `paint` | `base` swatch, `camo` pattern id (or null), `markings.cross` (`on`: hull_skirt_sides), `markings.number` (`text`, `fill`, `outline`, `height`, `on`: turret_skirt_sides, turret_skirt_rear) |
| `detail_levels.high / low` | segment counts, track points, bevel width, small-part bevels |
| `shading` | `soft` (weighted normals, rounded-looking chamfers), `crisp` (flat chamfer facets), `faceted` |

## Pz IV G: reference-driven builder (`build_pz4g.py`, `specs/pz4g.json`)

The second approach, used for the Pz IV G after the parametric pz4h was rejected ("not resembling a Pz IV"): every
part is a list of coordinates placed on the aligned blueprint views (David's blueprint-plane method; method,
references and checks in [design/models/pz4g](../../../design/models/pz4g/README.md)). `build_pz4g.py` imports
`build_tank.py` for the palette, camo, grime, materials, track UVs, finalize and export, so the node contract, the
shared materials and the determinism are the same.

```bash
blender -b --factory-startup -P assets/source/tanks/build_pz4g.py -- --spec assets/source/tanks/specs/pz4g.json \
    --out assets/models/tanks/pz4g.glb [--blend <scratch.blend>] [--strict]
```

Spec format (metres, Blender X right / Y forward / Z up, origin = hull centre on the ground):

- `data`, `palette`, `blueprint` (measured ring y / z, gun axis z, muzzle y: compared with the data file on every
  build, CHECK lines, WARN above 2 cm, `--strict` fails), `ring_x` (lateral ring offset), `trunnion_y`.
- `hull`, `turret`: part lists. Types: `prism_x` (side profile `[[y, z]]` extruded from x0 to x1), `strip_x` (thin
  plate along a side polyline, e.g. fenders), `loft_y` (stations `[y, top z, chamfer z]` of a chamfered box section),
  `loft_rings` (rings of explicit `[x, y, z]` vertices; one ring = a flat polygon), `convex` (convex hull of explicit
  `points`, coplanar triangles merged into flat plates; `mirror_points` + `mirror_x` add the mirror of one side:
  plates meeting at their true corners, e.g. the turret shell; `Node.convex` in `build_tank.py`), `box` (min / max), `obox` (centre,
  size, rotation in degrees: boxes on sloped plates), `cyl`, `lathe` (profile `[[r, axial]]` along `dir`), `studs`
  (bolt heads as small pyramids). Any part: `paint` (palette swatch, `base` = hull paint / camo), `bevel`,
  `repeat {count, step}`, `mirror` (across x = 0).
- `gun`: lathe profile `[[y, r]]` along the bore (its tip must equal ring y + data barrel length) plus `parts`.
- `running_gear`: track (x range, thickness, link pitch, loop points, sag, link blocks `grouser`, guide `horn`,
  `faces` to keep), road wheels (centres, lathe profile, paints, holes, hub paint), bogies (box parts relative to the
  pair centre), return rollers, sprocket (teeth, rings, hub, holes), idler (rings, spokes).
- `paint` (base, camo, markings: crosses and numbers with explicit frames), `node_camo` (other pattern per node;
  `null` = plain base paint, used for the running gear),
  `turret_camo_shift`, `vertex_shade` (value multipliers along a node-local axis: readability from the game camera).

Generalising this into the shared builder (or a per-tank module per tank) is open until David approves the look.

**Variants** ([ADR 0025](../../../design/decisions/0025-model-variants-parts-glb.md)): `build_pz4g.py --variants
specs/pz4g_variants.json --out assets/models/tanks/pz4g_variants.glb` builds only the swappable parts (`Gun_<gun id>`
with `Muzzle_<gun id>`, `Kit_<model part>`, glTF extras `slot` / `variant` / `attach` / `turret` / `for`; guns in the
`gun` format, Hull kits in hull coordinates, Turret kits turret-local), sorted for byte-identical output (B047 fixes,
`--variants` only; the base build is unchanged). Extra part types for kits: `skirt_plate` (polygon in (y, z), outer
face leaning between `x_out` at `z_lean`, `thickness`) and `wall` (open plan polyline `points_xy`, `z` [z0, z1],
`thickness`). `check_variants.gd` (headless Godot, `-- <id>`) assembles every gun x kit loadout from the data file and
checks the node contract, ring, muzzle distance and triangles; `render_variants.py` renders loadouts (game camera,
3/4, ortho, poses, silhouettes for blueprint overlays). Details: [design/models/pz4g](../../../design/models/pz4g/README.md#variants-upgrade-guns-and-kits-adr-0025).
**Conversions** ([ADR 0038](../../../design/decisions/0038-conversion-models-as-family-variants.md), 2026-12-01,
Jagdpanzer IV and Brummbär): the pz4g variants spec may add `hulls` (`Hull_<config>` = the base spec's hull parts
minus `drop` plus `add`, with `markings`), `turrets` (`Turret_<config>`, the casemate gun mount, origin and transform =
`pivot`, hull camo) and `mount_guns` (`Gun_<gun>[_<turret>]` posed in that mount: `gun`, `turret`, `trunnion`, gun
block, `check` {hull_centre_to_muzzle, gun_axis_z} printed as CHECK lines); kits may name their model part in
`variant` and the hull variant in `for`. A spec without these keys builds the same glb as before. Godot's importer
makes node names unique scene-wide, so a second `Muzzle_<gun>` imports as `Muzzle_<gun>2`. Details:
[design/models/jagdpanzer_iv](../../../design/models/jagdpanzer_iv/README.md), [brummbaer](../../../design/models/brummbaer/README.md).
The M4 (`build_m4_75.py --variants specs/m4_75_variants.json --out assets/models/tanks/m4_75_variants.glb`) adds hull and
turret variants: `Hull_<variant>` (mesh in the Hull frame, extras `kit`), `Turret_<variant>` (origin on the ring, extras
`gun`), the base ones (`Hull_m4a1`, `Turret_m34a1`, `Gun_m3_75`) built by the base build steps in the same process and
marked extras `base`, so they equal the nodes of `m4_75.glb`; guns may set their own `trunnion_y`; kits name their data
model part in `variant` and the hull / turret variant they fit in `for`. `check_variants.gd -- m4_75 --proposal
res://assets/source/tanks/specs/m4_75_variants.json` applies the spec's `data_proposal` in memory (data the model
needs but `data/` does not have yet). Details: [design/models/m4_75](../../../design/models/m4_75/README.md#variants-upgrade-guns-and-kits-adr-0025).
Conversions in the family (ADR 0038; since 2026-12-01 each one is a tank of its own in the data, `models.json` names the parent's glb as its scene; the M10, [design/models/m10](../../../design/models/m10/README.md)): a turret
variant may name its own `ring` [x, y, z] (the node's origin and pose; the M10's ring is h 1.80, the base 1.92), and a
gun sitting in such a turret takes its own `axis_z` and `data_proposal.guns.<id>.barrel_length_m` (other guns keep the
base axis and the data length, so their output is unchanged). Part key `inner_paint` (+ `inner_floor_paint`,
`inner_center` [x, y], `inner_z_max`): the faces of a closed shell that look into it (walls / ramps towards
`inner_center`, floors facing up, below `inner_z_max`) take that paint: the M10's open turret is one `loft_rings` shell
(inner floor, inner walls, rim, outer walls) with a dark interior.
Note: `bt.Node.loft` leaves face normals unset, so `bt.Node.bevel` finds no edges on `obox` / `box` parts.
`build_pz4g.py` patches it for both its builds since 2026-11-30 (`deterministic()`: normals first, sorted edges,
canonical convex hulls, sorted meshes), so base and variants are bevelled alike (B053) and byte-identical between
builds (B047). `build_tank.py`'s own parametric path keeps the old behaviour. Road wheels and return rollers take
`inner_cap` (`null` = no cap on the hull side, never seen). Any bevelled part may name `bevel_skip` [x, y, z]: the
edges of the face looking that way (lying against a plate or the fender) stay unbevelled. `vertex_shade` entries
with `center` [x, y, z] shade by the distance from that point (k0 within z0 m, k1 beyond z1: soot round an exhaust).

**Pz II Ausf. F** (`build_pz2.py`, `specs/pz2.json`, `specs/pz2_variants.json`; [design/models/pz2](../../../design/models/pz2/README.md)):
same method and part types (imports `build_pz4g.py`), plus the Pz II running gear (`running_gear.suspension`: swing arm,
quarter-elliptic leaf spring and bracket per wheel relative to the wheel centre; sprocket `disc_profile` + one toothed
ring + `bolts`; idler `kind` disc or spoked). Deterministic for both builds. Realism pass: opted in like pz4g
(`paint.weathering` with the palette defaults). Variants: `Turret_<variant>` (base one
marked `base`; others = the base part list minus `drop` plus `add`) and `Gun_<gun id>`. The variants spec's
`data_proposal.tank` keys are applied over the tank data file in memory (stand-in while the file is missing), gun
lengths from `data_proposal.guns` first; `check_variants.gd -- pz2 --proposal res://assets/source/tanks/specs/pz2_variants.json`
applies the same (`tank` replaces those keys of the data file).

```bash
blender -b --factory-startup -P assets/source/tanks/build_pz2.py -- --spec assets/source/tanks/specs/pz2.json --out assets/models/tanks/pz2.glb
blender -b --factory-startup -P assets/source/tanks/build_pz2.py -- --spec assets/source/tanks/specs/pz2.json \
    --variants assets/source/tanks/specs/pz2_variants.json --out assets/models/tanks/pz2_variants.glb
```

**M5A1 Stuart** (`build_stuart.py`, `specs/stuart.json`, `specs/stuart_variants.json`; [design/models/stuart](../../../design/models/stuart/README.md)):
same method and part types, but **self-contained**: it imports only `build_tank.py` (the primitives, part types, track
loop and data checks of `build_pz4g.py` and the worn-edge keys, stars, gun, finalize, export and deterministic-order
helpers of `build_m4_75.py` are copied in, @ 782809f, because both modules are being changed by another task). Adds the
M3/M5 running gear (`build_wheels_stuart`: single tyred road wheels in VVSS bogies, return rollers on hull brackets,
13-tooth sprocket with a pressed star hub (`star_ribs`), spoked trailing idler with `rim`, `spokes`, `arm`,
`spring_housing`), the optional track `horn`, guns without a single tube (`profile: null` + `tip_y`, the twin .50),
and `data_fallback` in the spec: the measured shape the geometry follows (ring, gun axis, muzzle; the data file only
feeds the CHECK lines, as build_pz2.py applies its proposal), variant gun lengths from the variants spec's
`data_proposal.guns` first. Realism pass as m4_75: `paint.weathering`, `paint.weather_paint_scale`, part key
`edge_wear: false`. Base
boxes are bevelled with their normals updated (the B053 fix, from the start). The hull roof CHECK reads the first
point of the part marked `roof`. The spec is written by `/data/art/work/panzer_lanes/stuart/tools/make_spec.py`
(scratch); the variants spec's `data_proposal` (`guns`, `tank` = shape + configurations) is what
`check_variants.gd -- stuart --proposal res://assets/source/tanks/specs/stuart_variants.json` applies.

```bash
blender -b --factory-startup -P assets/source/tanks/build_stuart.py -- --spec assets/source/tanks/specs/stuart.json --out assets/models/tanks/stuart.glb
blender -b --factory-startup -P assets/source/tanks/build_stuart.py -- --spec assets/source/tanks/specs/stuart.json \
    --variants assets/source/tanks/specs/stuart_variants.json --out assets/models/tanks/stuart_variants.glb
```

**M24 Chaffee** (`build_m24.py`, `specs/m24.json`, `specs/m24_variants.json`; [design/models/m24](../../../design/models/m24/README.md)):
imports `build_stuart.py` (part types, track loop and end connectors, star decals, gun, finalize, export, deterministic
order, `data_fallback` + CHECK lines) and adds only the torsion-bar running gear (`build_wheels_m24`): dual road wheels
(`road_wheels.discs`, each a lathe from its outer face), trailing arms with the pivot housing and bump stop as
wheel-relative `suspension.parts` (`lathe_x` / `obox`, given for the right side), shock absorbers on the wheels listed in
`shock_on`, dual return rollers on brackets, a two-ring 13-tooth sprocket with hub and final-drive housing, a dual idler
on its arm with the link to the last wheel arm. The muzzle CHECK uses the sim's barrel precedence (stock configuration
`shape.muzzle` > gun file > tank shape). The spec is written by `/data/art/work/panzer_lanes/models_t2/m24/tools/make_spec.py`
(scratch); `m24_variants.glb` holds the base parts (one gun today) and the `data_proposal`.

```bash
blender -b --factory-startup -P assets/source/tanks/build_m24.py -- --spec assets/source/tanks/specs/m24.json --out assets/models/tanks/m24.glb
blender -b --factory-startup -P assets/source/tanks/build_m24.py -- --spec assets/source/tanks/specs/m24.json \
    --variants assets/source/tanks/specs/m24_variants.json --out assets/models/tanks/m24_variants.glb
```

**Luchs** (`build_luchs.py`, `specs/luchs.json`, `specs/luchs_variants.json`; [design/models/luchs](../../../design/models/luchs/README.md)):
same method and part types (imports `build_pz4g.py` and `build_pz2.py`, both unchanged), plus the VK 13.03 running gear
(`build_wheels_luchs`: five road wheels per side interleaved in two rows, `road_wheels.rows` in / out with `x` per row and
the inner row's long hub caps, torsion-bar arms, spoked sprocket with one toothed ring and spoked idler (`spokes`,
`hub_profile`, `bolts`), no return rollers: `return_rollers.yz` empty, the top run is the straight sprocket -> idler line
with `sag`), the part key `edge_wear: false`, and a variants build: `turrets` {variant: "base" | {`parts` (a full designed
part list) or `drop` / `add`, `numbers`}}, `guns` (own `trunnion_y`, `gun_dx`, `axis_z`; posed in `gun_turret`'s turret;
barrel by the sim's precedence on the data with the proposal applied), `kits` (`attach`, `for`, `variant`; hull
coordinates, a Turret kit's node origin is the ring). `TURRETBOX` / `HULLBOX` / `HITBOX` lines give the hit-box numbers
for the `data_proposal`. The spec is written by `/data/art/work/panzer_lanes/models_t2/luchs/tools/make_spec.py` (scratch).

```bash
blender -b --factory-startup -P assets/source/tanks/build_luchs.py -- --spec assets/source/tanks/specs/luchs.json --out assets/models/tanks/luchs.glb
blender -b --factory-startup -P assets/source/tanks/build_luchs.py -- --spec assets/source/tanks/specs/luchs.json \
    --variants assets/source/tanks/specs/luchs_variants.json --out assets/models/tanks/luchs_variants.glb
```

## Tier 3 builders (2026-12-03)

Six tanks, all baked (see [Texture bake](#texture-bake)); each model's README has the exact commands, checks and
scratch tools. Every builder rewrites `palette.png` / `track.png` on each run: don't run a bake's composite while
another builder runs (a read once failed; rerun with `--reuse-bake`).

- **Tiger I** (`build_tiger1.py`, `specs/tiger1.json`, `specs/tiger1_variants.json`;
  [design/models/tiger1](../../../design/models/tiger1/README.md)): thin module over `build_luchs.py` (imports it
  unchanged) that adds `build_wheels_tiger` (eight A / B torsion-bar stations per side, wheel rows with their own `x`,
  `width`, `kind` `full` or `simple`, per-side sprocket / idler `ring_x`, `hub_segs`) and runs `build_luchs.main()`.
  The horseshoe turret and the cast mantlet in the Gun node are spec data. The spec is written by a scratch generator
  (`/data/art/work/panzer_lanes/tiger1/tools/make_spec.py`).
- **Panther** (`panther/build.py` + `panther/spec.json`, which also generates `specs/panther.json` and
  `specs/panther_variants.json`; [panther](../../../design/models/panther/README.md)): its own standalone builder.
- **Jagdpanther** (`build_jagdpanther.py`, `specs/jagdpanther.json`, `specs/jagdpanther_variants.json`;
  [jagdpanther](../../../design/models/jagdpanther/README.md), chassis: [former
  Panther](../../../design/models/jagdpanther/chassis_former_panther/README.md), the `panther` model until 2026-12-22):
  thin module over `build_luchs.py`; adds `build_wheels_panther` (eight double-wheel stations interleaved in four disc
  rows via `road_wheels.pairs` / `discs`, two-ring sprocket, double-ring idler, small return rollers) and `MEASURED`
  hull-end inset lines. The Jagdpanther is a **conversion** in `jagdpanther_variants.json` (`hulls` / `turrets` with a
  `pivot` / `mount_guns`, ADR 0038) built by `build_pz4g.build_conversions`; a turret (mount) block's `camo_node` key
  (`"Gun"`) gives the mount ring the gun's paint and shading instead of the hull's. A duplicate `Muzzle_` name is
  fixed in the exported glb.
- **Pershing** (`build_pershing.py`, `specs/pershing.json`, `specs/pershing_variants.json`;
  [design/models/pershing](../../../design/models/pershing/README.md)): thin over `build_m24.py` (unchanged: the M26
  running gear is spec values) plus `HULLBOX` / `MEASURED hull-end insets` / `TURRETBOX` printouts. It treats a gun
  file without `barrel_length_m` (the `m3_90` file shared with the M36) as absent for this process, so the
  data/README barrel precedence (configuration > gun file > tank `shape.muzzle`) falls through to the tank.
- **Comet** (`build_comet.py`, `specs/comet.json`, `specs/comet_variants.json`;
  [design/models/comet](../../../design/models/comet/README.md)): runs the **British path** (`build_matilda2.py`
  steps + `uk_common.py`, both unchanged, as `build_crusader.py`); everything Comet-specific is spec data, including
  the return rollers (one more `wheels` lathe entry and four more `loop_circles`) and the Type A exhaust cowls.
- **M36** (conversion in `build_m4_75.py`, `specs/m4_75.json` / `m4_75_variants.json`;
  [design/models/m36](../../../design/models/m36/README.md)): `Hull_m36`, `Turret_m36`, `Gun_m3_90_m36` in
  `m4_75_variants.glb`, additive (M4 / M10 nodes unchanged). New gun keys in `build_m4_75.py`: `gun` (the data gun id,
  separate from the node key: `m3_90_m36` builds `Gun_m3_90_m36`, extras variant `m3_90`), `barrel_length_m` (ring ->
  muzzle measured on the drawing, for a shared gun file without one), `data_check` {tank, configuration} (compares ring
  height, gun axis and barrel with the tank's configuration `shape`); the muzzle is `Muzzle_<gun>_<turret>` (node
  suffix, `Muzzle_m3_90_m36`). Rebuilding the family needs the family re-bake (`texture_bake.py -- --tank m4_75`).

The committed glbs are the **baked** ones: build into a scratch dir (`--out /tmp/opencode/<topic>/<id>.glb`) and
re-bake with `texture_bake.py -- --tank <id> --rebuild-input` (the m36 and Jagdpanther parts: the family bake
`m4_75` / `jagdpanther`); an unbaked variants glb inside a baked family shows stray marks.

```bash
for id in tiger1 jagdpanther pershing comet; do   # base and variants glb per tank (m36: build_m4_75.py, variants only)
  blender -b --factory-startup -P assets/source/tanks/build_$id.py -- --spec assets/source/tanks/specs/$id.json --out /tmp/opencode/$id/$id.glb
  blender -b --factory-startup -P assets/source/tanks/build_$id.py -- --spec assets/source/tanks/specs/$id.json \
      --variants assets/source/tanks/specs/${id}_variants.json --out /tmp/opencode/$id/${id}_variants.glb
done
```

New tank checklist: put the entry in `data/view/models.json` early (`check_variants` of a conversion needs it), and
map `tank_palette` / `tank_track` in the new `.glb.import` like `luchs.glb.import`
([MODEL_GUIDE section 9](../../../design/process/MODEL_GUIDE.md#9-lessons-from-tier-3-2026-12-03)).

## Pz III family (`build_pz3.py` -> `pz3_common.py`, `specs/pz3_chassis.json`, `specs/pz3.json`)

Same reference-driven method and part types as the Pz IV G, in a self-contained module (`pz3_common.py`, imports only
`build_tank.py`): geometry follows the spec's `blueprint` block (the drawing wins; the data file is compared, CHECK /
WARN, `CHECK skipped` without a data file), gun ids come from one `gun_ids` mapping (configuration -> data gun id),
`guns` holds one gun block per configuration (each may carry its own mantlet in `parts` and its own `trunnion_y`),
deterministic in every build (canonical convex hulls, sorted and bevelled box edges, sorted verts / faces). Specs
can `include` other specs: `pz3_chassis.json` (lower hull, fenders, chassis details, torsion-bar running gear:
`arms`, `bump_stops`, `dampers`, rollers on brackets, toothed sprocket, spoked idler) is shared with the StuG III;
a spec without `turret` parents the gun to the hull. Variants: `--variants specs/pz3_variants.json` writes
`Gun_<gun id>` + `Muzzle_<gun id>` per configuration and `Kit_<model part>` (hull coordinates; part types `skirt_plate`,
`wall` with `inner_paint`). Realism recipe: `paint.weathering` (kits weather as their attach node), part key
`edge_wear: false` for thin plates and fittings. Details: [design/models/pz3](../../../design/models/pz3/README.md).

```bash
blender -b --factory-startup -P assets/source/tanks/build_pz3.py -- --spec assets/source/tanks/specs/pz3.json --out assets/models/tanks/pz3.glb
blender -b --factory-startup -P assets/source/tanks/build_pz3.py -- --spec assets/source/tanks/specs/pz3.json \
    --variants assets/source/tanks/specs/pz3_variants.json --out assets/models/tanks/pz3_variants.glb
```

## StuG III G (`build_stug3.py` -> `pz3_common.py`, `specs/stug3.json`, casemate)

The first casemate: `specs/stug3.json` includes `specs/pz3_chassis.json` and adds the G superstructure as `hull` parts;
`turret` holds the **gun mount** (Turret origin on the gun traverse pivot, `ring_x` = the gun's lateral offset,
`blueprint.ring_y` / `ring_z` = the pivot); each gun block carries its own mantlet. `build_stug3.py` runs `pz3_common`
unchanged and swaps in the casemate data checks for its process only (no ring; muzzle measured from the hull centre:
`hull_centre_to_muzzle`, `barrel <gun id>`). `check_variants.gd` treats a tank whose data has `turret.casemate` (or no
`shape.turret`) the same way. Details: [design/models/stug3](../../../design/models/stug3/README.md).

```bash
blender -b --factory-startup -P assets/source/tanks/build_stug3.py -- --spec assets/source/tanks/specs/stug3.json --out assets/models/tanks/stug3.glb
blender -b --factory-startup -P assets/source/tanks/build_stug3.py -- --spec assets/source/tanks/specs/stug3.json \
    --variants assets/source/tanks/specs/stug3_variants.json --out assets/models/tanks/stug3_variants.glb
```

## British tanks (`build_matilda2.py` + `uk_common.py`, `specs/uk_scheme.json`)

Matilda II and the Crusader III use the same part types as the Pz IV G (imported from `build_pz4g.py`) plus
`uk_common.py`: the British paint scheme and nation mark in one file (`specs/uk_scheme.json`; spec paint names
`uk:base` / `uk:dark` / `uk:worn` / `uk:light`, paint base / camo `scheme`: today SCC 2 brown, plain; `mark`: the Allied
white star, placed by the spec's `paint.markings.stars` and projected onto the surface like the m4_75's), the B047 determinism fixes (canonical convex
hulls, sorted and normal-updated bevels so box bevels apply, sorted verts / faces), `edge_paint` / `edge_break`, a
track loop from an explicit circle list (`running_gear.loop_circles`: idler, jockey, road wheels of several sizes,
sprocket, skid points of a top run without return rollers) and CHECK lines measured vs data (`CHECK skipped` without a
data file). The drawing wins: ring, gun axis, trunnion and muzzle come from the spec's `blueprint`. Gun ids come from
one `gun_ids` mapping (role -> data gun id). Realism recipe: opt-in `paint.weathering`, no edge wear on parts under
5 cm (`uk_common.build_part`, or `edge_wear: false`), exhausts in `exhaust_rust`. Details: [design/models/matilda2](../../../design/models/matilda2/README.md).

```bash
blender -b --factory-startup -P assets/source/tanks/build_matilda2.py -- --spec assets/source/tanks/specs/matilda2.json --out assets/models/tanks/matilda2.glb
blender -b --factory-startup -P assets/source/tanks/build_matilda2.py -- --spec assets/source/tanks/specs/matilda2.json \
    --variants assets/source/tanks/specs/matilda2_variants.json --out assets/models/tanks/matilda2_variants.glb
```

**Crusader III** (`build_crusader.py`, `specs/crusader.json`, `specs/crusader_variants.json`): runs the same British
path (`build_matilda2.py` steps + `uk_common.py`, both unchanged); everything Crusader-specific is spec data (Christie
running gear: five big twin road wheels on the `loop_circles`, no return rollers, toothed rear sprocket; the designed
3-inch CS gun swap with its own external mantlet in the variants spec). Details: [design/models/crusader](../../../design/models/crusader/README.md).

```bash
blender -b --factory-startup -P assets/source/tanks/build_crusader.py -- --spec assets/source/tanks/specs/crusader.json --out assets/models/tanks/crusader.glb
blender -b --factory-startup -P assets/source/tanks/build_crusader.py -- --spec assets/source/tanks/specs/crusader.json \
    --variants assets/source/tanks/specs/crusader_variants.json --out assets/models/tanks/crusader_variants.glb
```

## Texture bake

(2026-12-01, look pending David.) A post-process on the builder's glbs (any builder: tanks now, wave units later) that replaces the flat palette look
with one painted, weathered texture set per model ([ADR 0010 amendment 2026-12-01](../../../design/decisions/0010-stylised-low-poly-own-builder.md)).
It never edits a builder or a spec. Rollout to another tank = the bake (+ an optional `bake/<id>.json`); it runs the
tank's builder itself when it needs the unbaked input (see "Input / idempotency").

```bash
blender -b --factory-startup -P assets/source/tanks/build_<id>.py -- ...          # as before (writes the unbaked glbs; not needed before a bake)
blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank <id> [--size 2048] [--device CUDA|OPTIX|CPU] [--reuse-bake] [--no-export] [--work DIR] [--rebuild-input] [--input-only]
blender -b --factory-startup -P assets/source/tanks/bake_look.py -- --tank <id> --out /data/art/work/panzer_lanes/tank_texture/renders \
    [--albedo albedo|albedo_camo] [--views close,rear,game100,game200] [--variant Turret=Turret_t23,Gun=Gun_m1a1_76]
```

Bake time (GTX 1080 Ti, CUDA, 2048 px): pz4g ~5 min, m4_75 ~6 min (Cycles ~2.5-3.6 min, composite ~2-3 min);
`--reuse-bake` (composite + export only, for look tuning) ~2-3 min. CPU works too. After a bake: `tools/tank_texture_imports.sh <id>`
and `godot --headless --path . --import`.

In-game look shots (real GPU, the game light and sky, the real `TankView` with variants; camo with `PL_TANK_CAMO=1`):
`PL_DISPLAY=desktop tools/godot.sh --path . --resolution 1920x1080 --windowed res://assets/source/tanks/look_shots.tscn --
--tanks=pz4g:1,m4_75:0 --view=close|game|far --out=/abs/out.png [--clean] [--eye=x,y,z --target=x,y,z] [--light=sun_energy=2.1;ambient_energy=0.42]`
(`--list` prints the loadout indices; `--light` tests a light without touching `world.json`).

- **Input / idempotency**: the bake needs the builder's unbaked glbs, kept in
  `/data/art/work/panzer_lanes/tank_texture/<id>/input/` (`--work DIR` moves the root). When `assets/models/tanks/<id>.glb` /
  `<id>_variants.glb` are unbaked (no `<id>_body` material: the builder just ran), they are copied there and baked; when
  they are already baked, the cache copy is the input (two runs give byte-identical PNGs and glbs, checked, GPU). A baked
  model **without a cache copy** (fresh checkout) or `--rebuild-input` (forces it, also over an unbaked model) runs the
  tank's own builder headless into the cache dir (`blender -b --factory-startup -P build_<id>.py -- --spec specs/<id>.json
  [--variants specs/<id>_variants.json] --out <cache>/<name>.glb`, 2-5 s per glb), never into `assets/models`; the log says
  which path each glb took. A tank whose builder deviates from that pattern sets `builder` in `bake/<id>.json`
  (`{"script", "spec", "variants", "args"}`, paths relative to this folder; see `bake/defaults.json` `_builder_doc`). The
  builders are deterministic (B047): a rebuild is byte-identical to the earlier output as far as the geometry goes (the
  palette PNG embedded in the glb is re-encoded by Blender; the pixels are identical). `--input-only` prepares the inputs
  and exits (no bake, no GPU): the cheap check of this path. Note the builders also rewrite `assets/textures/tanks/palette.png`
  (same content).
- **Unwrap**: glbs imported with merged vertices, both files together; meshes identical to another (the variants'
  copies of base parts: `Gun_kwk40_l48`, `Hull_m4a1`, `Turret_m34a1`, `Gun_m3_75`) share its islands. Smart UV
  Project (66 deg), islands averaged to one texel density, then scaled by `unwrap.density` (running gear 0.55) and
  `down_facing` (undersides 0.35), packed with rotation, 4 px gaps, inside 0..1 (Blender 5.3's `FRACTION` margin
  collapses islands, so `ADD` is used and the result rescaled). pz4g ~3000 islands, 132 px/m (7.6 mm/px); m4_75
  (2 hulls, 3 turrets) ~4000 islands, 101 px/m. Most islands are the builder's many separate small parts.
- **Cycles passes** (fixed seed, emission bakes, margin 0, per-pixel coverage pass): palette UV (-> which swatch /
  camo cell each texel is), vertex colour RGB (builder shading) and alpha (weather mask), world position and normal,
  object index, AO (1.1 m; per **configuration**: variant parts are baked with the base parts they replace hidden and
  their own turret / gun / hull shown), cavity AO (9 cm, local). Caches: `<work>/<id>/bake_<size>/*.npy`.
- **Sharp edges** from the mesh (dihedral > 28 deg, convex / concave), sampled every 6 mm per object; texel distance
  to them = the edge mask (wear 1-4.5 cm wide).
- **Composite** (numpy, seeded value noise in world space; all numbers in `bake/defaults.json`, per tank overrides in
  `bake/<id>.json`): period tones per swatch (`paint.tones`; the palette camo re-toned per tone) x vertex shading,
  panel and mottle variation, sun fade on tops; edge wear (lighter worn paint, broken in long stretches) and chips
  (primer / steel, slightly metallic and dented); cavity grime; vertical grime / rust streaks; exhaust soot around
  `exhaust_rust` / `rust` texels; a dirt film growing toward the ground; dust (up-facing, corners, the builder mask)
  and mud / splashes low down (wet at the very bottom); CC0 grunge from `assets/textures/tanks/detail/` (`detail`:
  fine grime specks everywhere, vertical streaky dirt on side faces, rust colour variation; ambientCG, see `CREDITS.md`),
  sampled triplanar in world space; baked AO and cavity multiplied into the albedo.
- **Markings painted into the albedo** (round 1): the spec's `paint.markings` (crosses, numbers, stars) and the
  variants spec's `hulls` / `turrets` / `kits` `.markings` (kit coordinates in their attach node's frame) are drawn by
  signed distance at the texel size (anti-aliased, crisp at any zoom): Balkenkreuz black with a white outline in the
  builder's proportions, turret numbers as rounded 7-segment strokes with an outline, five-point stars. The builder's
  bitmap decal geometry stays in the mesh but its texels are repainted with the surface paint under them, so the
  stair steps don't show. Markings take `marking_weather` (0.35) of the weathering. Normal map from a height field (cast grain where
  `cast` says, faint plate grain, weld beads in inside corners, chip dents, mud relief), differentiated in UV space,
  so it is tangent space for the atlas UV (OpenGL, Y+).
- **Round 2 (critic round 1)**: the builder's edge-wear twins (pale swatch / camo twin cells) and `paint.remap`
  names (`olive_drab_worn` and other worn bands) are painted as their base paint, so only the bake's own thin, broken edge wear
  remains; palette camo is re-toned to pure tones with a sharpened edge (`camo_sharpen`, feather ~5 cm); paint
  graded more saturated than the swatch (`grade.saturation` 1.2: the game ambient greys it); open-panel dust capped
  (`weather.open_cap`, ~15 % on screen), dust kept in recesses / corners / low parts; tyres (`rubber*`) dark with at
  most 30 % dust / mud, wheels less mud (`node_mud`); exhaust texels painted rust, soot around them but little on the
  muffler; turret digits as plain sans strokes with an outline that follows the glyph, markings only on faces
  within ~21 deg of the marking plane (no squeezed copies on chamfers). Wheels now get full texel density. Check the
  on-screen colour with `python3 assets/source/tanks/measure_screen.py <frame.png>` (game camera, `--clean`).
- **Conversions (ADR 0038, 2026-12-01)**: guns posed for a turret variant (`Gun_<gun>_<turret>`, extras `turret`)
  are placed under that turret part; a conversion hull bakes its AO with its own superstructure (`Turret_<variant>`) and
  gun, kits `for` a conversion with that hull and superstructure. Zero-area islands are collapsed before packing (one
  degenerate M10 face pair had blown up to the whole tile). One 2048 atlas per family: pz4g 78 px/m, m4_75 80 px/m.
- **Round 3 (critic round 2)**: the builder's marking decal faces (palette cells in `paint.markings` lying in a
  marking's plane) are deleted from the meshes, so only the painted markings show; small islands in a marking region
  get `unwrap.marking_density` (2x) texels. Baked occlusion is floored before it darkens the albedo (`ao.floor`,
  `cavity_floor`) and ORM.r = `orm_floor`..1: deep pockets (lower hull behind the running gear) baked to ~0 and, with
  the game's SSAO on top, went black on the light Dunkelgelb tank (the olive M4 hid it). The low band is light dried
  mud at <= 40 % (`mud_colour`, `mud_opacity`); grime streaks stay on side faces (`detail.streaks.top`); paint
  boundaries (tyre / disc, hubs) are antialiased over ~3 texels (`aa_px`). m4_75 edge wear thinner and olive
  (`bake/m4_75.json`). Triangle counts drop by the deleted decals.
- **Camo option** (`camo_option`, -> `<id>_albedo_camo.png`): `spray3` = ridged-noise bands of two colours over the
  base (pz4g: Olivgruen bands, thin Rotbraun lines), `patches` = hard-ish blobs (m4_75: US 1944 black over OD).
  Running gear excluded (`paint.camo_exclude_nodes`).
- **Output**: `assets/textures/tanks/<id>/<id>_albedo.png`, `_albedo_camo.png` (sRGB, contain paint + vertex shading
  + weather + AO: the game material must not multiply vertex colour or palette again), `_normal.png`, `_orm.png`
  (R AO incl. cavity, G roughness, B metallic), 2048 px. Body meshes (material not `tank_track`): TEXCOORD_0 = atlas,
  TEXCOORD_1 = palette UV, COLOR_0 kept, material `<id>_body` with a 512 px preview albedo embedded. Tracks, node
  names, hierarchy, extras, transforms and `Muzzle*` empties unchanged (`check_variants.gd` gives the same result as on the
  builder output). 1024 px: no visible difference at the game camera (100-200 px hull), softer chips close up.
- **Debug**: `BAKE_DEBUG_MASKS=1` writes every mask as PNG to `<work>/<id>/masks/`; `UNWRAP_DEBUG=1` logs UV area per mesh and the largest islands; `UNWRAP_ONLY=1` stops after the
  unwrap (island count, density).
- **Not done yet**: hidden faces (hull floor, turret underside) still take atlas space; the decal geometry could be
  dropped from the builders once every tank is baked.

## Checking garage-only models (`gx_*`)

The modular garage's game-design models (`gx_*.glb`, no `data/tanks` file, not in `data/view/models.json`; spec
[modular_garage](../../../design/specs/modular_garage.md)) run through the same checks:

```bash
godot --headless --path . --script res://assets/source/tanks/check_textures.gd -- gx_ax_heavy2 gx_tiger1_cm gx_al_scout
godot --headless --path . --script res://assets/source/tanks/check_weathering.gd -- gx_ax_heavy2 gx_ax_heavy2_variants
```

`check_textures.gd` does everything it does for a real tank (materials, UV atlas, tangents, the four textures and their
import settings) on `<id>.glb` and, when it exists, `<id>_variants.glb`. For an id that starts with `gx_` and has neither a
data file nor a models.json entry, a missing `<id>_variants.glb` is only noted (a casemate tank or a one-gun hull has none)
and the loadout-assembly check is skipped (it needs the tank data). Any other id (a real tank, a typo) still fails without
its variants glb. `check_variants.gd` needs tank data and does not apply to `gx_*`: the garage tests check the node
contract and the parts named in `data/view/garage_playground.json` (`tests/unit/test_garage_art_complete.gd`).

## check_attached (details sit on the armour, markings on one plate)

`check_attached.py` audits the shipped glbs against their specs: do doors, hatches, ports, visors, hinges and handles
sit on or in the armour along their **whole outline**, and does every marking lie on **one flat plate**? Blender headless,
read-only, deterministic, whole fleet in ~3 minutes:

```bash
blender -b --factory-startup -P assets/source/tanks/check_attached.py -- pz4g [ids ...] | --all \
    [--json out.json] [--verbose] [--hide-ok] [--spec specs/x.json --glb x.glb]   # --spec / --glb: one id only
    [--focus [--top N]] [--focus-file f.txt]        # all parts but the standoff-like on Hull / Turret, and markings; folded
    [--render DIR [--render-cap 60] [--render-skip pz4g,..]]   # two grazing close-ups per focused FAIL / FREE part + index.csv
    [--turret-shots DIR]                            # textured grazing shots of both turret sides of the first id
    [--marking-shots DIR [--marking-list m24:star:1,churchill:star:3]]   # textured straight + grazing shots of Turret markings
    [--model-dir DIR] [--spec-dir DIR]              # check older glbs / specs (e.g. a bake from git history) instead of the shipped ones
blender -b --factory-startup -P assets/source/tanks/check_attached.py -- --self-test   # synthetic plate + boxes, PASS / FAIL
```

Exit code 1 = a FAIL / FREE part or a failing marking, 2 = only NOT FOUND, 0 = clean. Renders use the Workbench engine
(CPU is fine, ~0.2 s per image). A full `--all` run takes about 2.5 minutes.

- **What is checked**: every `obox` / `box` part of the spec (all copies from `repeat` / `mirror`; name `part~N` when a
  name repeats, `#rN` repeat copy, `#mirror`) in the base glb and in every variants-glb node (kits, `Hull_*`, `Turret_*`,
  `Gun_*`). Other types (cyl, lathe, convex, prism_x, strip_x, loft_*, skirt_plate, wall, studs) are only counted per asset.
  Each part gets a **class** from its name: `opening` (door, hatch, visor, port, periscope, hinge, handle, slit, glass),
  `stowage` (box, bin, lid, crate, locker), `fitting` (hook, eye, lifting, light, lamp, hitch, tow, axe, shovel, pick, crowbar,
  jack, head, horn), `standoff-like` (skirt, schuerzen, guard, rail, bracket, mudguard, cable), `other`; tested in the order
  standoff-like, fitting, opening, stowage. `--focus` and the renders cover every class but standoff-like.
- **Locating**: spec coordinates are matched against the glb, never trusted: a copy is *located* when the OUTWARD-facing
  mesh triangles lying on its surface (within 1.5 mm, bevel allowed) cover >= 60 % of its area (a lid's underside and the
  top of the bin below share a plane and a footprint; the facing tells them apart; a box built with swapped min / max is
  inside-out, still found and tagged). The per-node offset (hull frame or turret-local; variants nodes attached to the
  turret are shifted by that turret's ring centre) is the one that locates most parts. Not located = **NOT FOUND**.
- **Armour for a part** = the node's whole mesh (plus the base node a kit attaches to) minus the part itself and the smaller
  parts that rest on it (a lid is no support for its box): every other located part counts, whatever its own verdict, so a
  fault is reported once, on the part that hovers. Each part is judged against a LOCAL BVH (triangles within 30 cm, own
  triangles absent): a face lying exactly on a plate is then an ordinary front-face hit (skipping own hits in one big BVH
  lost coplanar armour behind them, which read flat roof hatches as 50 % overhang).
- **Contact face** = the best-supported of all six faces: score = share of its samples within 10 mm of armour x min(1, area / half
  the biggest face) (so a thin edge buried in a plate cannot beat the face that lies on it); when no face scores 0.15 (nothing
  seated) the face with the smallest median gap among those >= 25 % of the biggest. Straps, handles and slits are thus
  judged on the side they lie on.
- **Samples** on the contact face (grid <= 1 cm, inset max(2 mm, bevel), <= 6000 per face) cast along the face's outward
  normal from 0.1 mm behind the face, max ray 0.25 m. Each is **contact** (gap <= 1 mm; embedded counts: the first hit is
  a back face, or a 3-ray inside vote, needed because hulls are unions of touching solids), **recede** (armour behind it,
  gap > 1 mm: air between part and armour, the pz4g hatch) or **overhang** (no armour within 0.25 m, or a step down
  behind the plate's edge: neighbours whose gaps differ by more than a ramp, max(1.5 x spacing, 20 mm): the part sticks out
  past the end of its support, a lid wider than its box). An overhang reaching at most 15 mm past supported samples is a
  **lip**. Reported: `max_recede_mm`, `recede_area_cm2` (area with recede > 6 mm), `overhang_pct` / `overhang_area_cm2`, the
  **outline gap** (`perim_recede_mm`, `perim_run_cm`: largest recede on the perimeter samples and the longest perimeter run
  above 6 mm; what a viewer sees as air behind an edge), and the **clearance** (`clearance_mm`: nearest distance from any
  of the part's six faces to any armour) with `touch` (a sample within 1 mm on any face, or an embedded one).
- **Verdicts**: `FREE` = touches nothing (no face within 1 mm of armour) and the clearance is > 6 mm all round (free-floating;
  counts as FAIL); `FAIL` = recede > 6 mm over >= 2 cm2 or along an outline run >= 2 cm, or an overhang >= 25 % of the contact
  face that is more than a lip; `WARN` = anything smaller that shows (recede > 3 mm, any recede > 6 mm, any overhang, a lip); `OK`; `STANDOFF`; `NOT FOUND`. Constants at the top of
  the file. Fleet distribution of the max recede (6883 located copies, 2026-12-21): 57 % touch (<= 0.5 mm), 5 % are 1-3 mm
  (faceting, deliberate offsets), then a plateau from 3 mm up with spikes at the builders' round offsets (4 / 5 / 10 / 15
  mm): no natural gap, so 3 / 6 mm are "invisible at the game camera / visible in a close-up".
- **Declared stand-off**: a spec part key `"standoff": "<why it stands off and what holds it>"` (non-empty string)
  makes its verdict STANDOFF (numbers still printed, with the reason). Use it for Schuerzen, rails, handles, guards, lifting
  rings: a real gap with a real support. `"held_by": "<part name>"` (the AA ammo box on its MG) is the lighter form: the verdict becomes
  STANDOFF when the part touches armour within 6 mm (the named part is only recorded; it may be a cyl, which is not located). A
  part the checker still FAILs although it is held by something the checker cannot see is declared `standoff`. The builders read only the keys they know, so the key never changes a glb.
- **Markings** (spec `paint.markings` and variants `hulls` / `turrets` / `kits` `.markings`): the footprint is the one the
  texture bake paints (`texture_bake.marking_sdf`), rays from 5 cm outside along -normal into the marking's node mesh. The
  surface the marking lies on is the node's shell, or the one part it lies on (a star on an engine hatch). FAIL when > 0.5 %
  of the samples miss, the normals of that surface differ > 5 deg or its depth spread is > 3 mm (0.5 % outliers at each end
  ignored), a part stands in front of > 0.5 % of the footprint (named in the line), or the bake would cut it (|depth| >
  45 mm, normal off by more than the bake accepts). Unbaked glbs (pz4h): isolated rectangular decal quads in a marking
  swatch (found by palette cell) standing > 1.5 mm off the plate FAIL.
- **Leftover decal plates** (`MARK-PLATE`, baked glbs): the bake deletes the builder's decal faces, the painted marking is in the
  texture. A baked mesh keeps its palette UVs (TEXCOORD_1), so a decal the bake missed is found as an OPEN island (welded
  vertices, an edge used by one triangle only; a closed solid in a marking colour is a part, e.g. black glass) made only of
  marking-swatch faces (white / black / marking_red and their worn twins). It belongs to the marking whose footprint box
  (+20 %, within 15 cm of the plane) holds most of its faces, else to the nearest marking (`~plate` in the name: not inside any
  footprint, so possibly a lamp sheet, not a star). The standoff is the gap behind it, cast along -(marking normal) against the node
  without any leftover decal face: > 1.5 mm = FAIL (position, area and faces in the line), flush = WARN. Cause found 2026-12-22:
  `strip_decals` removed only faces within 6 cm (stars) / 3 cm (numbers) of the marking's plane, so the part of a star on a curved
  casting (pershing turret: 6-10 cm off the plane) stayed as a plate 8 mm off the wall. Fixed in `texture_bake.strip_decals`: the
  whole open sheet that a face within 25 cm of the plane belongs to is deleted, and the bake logs a WARNING when an open
  marking-colour sheet is left inside a marking's extent. Tanks baked before the fix are re-baked on their next bake.
- **Triage renders** (`--render`): per focused FAIL / FREE row (worst first, <= 60) two 512 x 512 orthographic close-ups
  (`_a`, `_b`), the part orange, the node grey, the camera outside the armour (an unblocked line of sight is searched for)
  10 deg off the plane the part sits on: view A from the side of the worst gap, view B 90 deg round the surface normal,
  frame = 4.5 x the part; `index.csv` lists both files, asset, node, part, class, verdict, max recede, outline gap, overhang
  %, clearance, view directions. `--render-skip` leaves assets out (a model being rebuilt).
- **Limits**: parametric `pz4h` has no part list (decals only); parts supported by wheel or track nodes are judged against
  their own node only; the ramp / step split is a heuristic (a one-sample strip along a plate edge can still read as recede);
  a part that stands on a small end face only (a post) scores low on every face and may read as overhang.

## Not built yet (for the next tanks)

- M4 Sherman: turret shape `cast_round` (loft of rounded sections), VVSS bogies (bogie style with volute springs and
  the return roller on the bogie), one-piece 56 deg glacis up to the roof (superstructure front of zero height must be
  allowed), rounded transmission cover (2-3 plates work as a stand-in), cast mantlet; front sprocket and sponsons work.
- Decals other than the cross and 3-digit numbers (stars, roundels), other camo kinds.

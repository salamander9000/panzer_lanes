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
| `render_views.py` | approval renders: game camera (from `data/view/camera.json`), close-ups, side view with the real-dimension outline, wireframe, turret/gun extreme poses |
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
The M4 (`build_m4_75.py --variants specs/m4_75_variants.json --out assets/models/tanks/m4_75_variants.glb`) adds hull and
turret variants: `Hull_<variant>` (mesh in the Hull frame, extras `kit`), `Turret_<variant>` (origin on the ring, extras
`gun`), the base ones (`Hull_m4a1`, `Turret_m34a1`, `Gun_m3_75`) built by the base build steps in the same process and
marked extras `base`, so they equal the nodes of `m4_75.glb`; guns may set their own `trunnion_y`; kits name their data
model part in `variant` and the hull / turret variant they fit in `for`. `check_variants.gd -- m4_75 --proposal
res://assets/source/tanks/specs/m4_75_variants.json` applies the spec's `data_proposal` in memory (data the model
needs but `data/` does not have yet). Details: [design/models/m4_75](../../../design/models/m4_75/README.md#variants-upgrade-guns-and-kits-adr-0025).
Note: `bt.Node.loft` leaves face normals unset, so `bevel` on `obox` / `box` parts is skipped in the base build
(calc_face_angle reads 0); the variants build updates normals first, so kit boxes are bevelled.

## Not built yet (for the next tanks)

- M4 Sherman: turret shape `cast_round` (loft of rounded sections), VVSS bogies (bogie style with volute springs and
  the return roller on the bogie), one-piece 56 deg glacis up to the roof (superstructure front of zero height must be
  allowed), rounded transmission cover (2-3 plates work as a stand-in), cast mantlet; front sprocket and sponsons work.
- Tiger: `interleaved` road wheels (inner/outer rows), no return rollers (an empty `y` list works), wide tracks
  (just `width`), horseshoe turret (a free plan polygon instead of `box_faceted` parameters), Tiger muzzle brake.
- Decals other than the cross and 3-digit numbers (stars, roundels), other camo kinds.

# Art style and the tank builder

- Status: as built for tanks (ADR 0017, models made with each content item); world art Phase 5
- Decisions: [ADR 0010](../decisions/0010-stylised-low-poly-own-builder.md)

## Look

Stylised low-poly, **not too low**: a tabletop diorama of WW2 tanks. Clean, slightly chunky shapes; real proportions
and silhouettes (a Tiger reads as a Tiger, a T-34 as a T-34 from the game camera); bevelled edges; one shared palette
texture; simple decals (crosses, stars, numbers); light weathering via vertex colour or a shared grime mask. Detail
that reads from ~40 m above: hatches, cupola, mantlet, muzzle brake, road wheels, track guards, Schürzen, tools as
simple blocks. No rivets, no tiny bolts.

Real vehicles keep their real shapes. Fits and conversions the game invents (a gun a tank never carried, a changed
turret) are designed small and plausible, from real pieces where they exist
([ADR 0017](../decisions/0017-reference-driven-tank-models.md), "Designed parts").

The first two finished tanks (Pz IV H, M4 Sherman 75) set the **quality bar**; David approves renders
(`design/models/<id>/`), then every other tank is built to the same bar by the same builder.

## Why it holds together

- One pipeline: every tank comes from the same script, so bevels, palette, texel density and detail match.
- The look comes from lighting (sun + sky, shadows, SSAO, tonemapping, a little bloom), colour grading and effects,
  not from polygons.
- No humans anywhere (waves are vehicles), so no animation problems.

## Tank spec (data for the builder)

`assets/source/tanks/specs/<tank_id>.json` (or inside `data/tanks/<id>.json` under `model`; decide in Phase 4):

- hull: length, width, height, plates (front upper/lower, sides, rear, roof) with slopes - the same slopes as the
  armour data where possible
- tracks/wheels: count, diameter, return rollers, sprocket front/rear, skirts
- turret: shape type (box, cast round, hex), size, position, mantlet, cupola, hatches
- gun: calibre class, barrel length, muzzle brake type
- details: list of named parts (stowage box, exhausts, spare tracks, ...)
- paint: base colour from palette, camo pattern id, markings

Builder: Blender Python in `assets/source/tanks/build_tank.py`; output `assets/models/tanks/<id>.glb` with nodes
`Hull`, `Turret` (pivot at the ring), `Gun` (pivot at the trunnion), `Muzzle` empty, `TrackL`/`TrackR` (UV scroll
material), `Wheels*` (optional spin), collision not needed (sim uses data shapes). Triangle budget ~3-8k per tank
(to be set by the quality bar).

## In-game motion (game/, all code)

Turret yaw, gun recoil, track UV scroll and wheel spin from speed, small hull pitch on accel/brake, suspension bob,
dust trail, exhaust puffs, muzzle flash + smoke, tracer, impact sparks / dirt, ricochet spark, burning wreck.

## World

Greybox until Phase 5; then terrain with a few CC0 Poly Haven textures (hotf's credited ones may be copied),
low-poly houses, walls, hedges, trees and props built in the same style (own scripts). Planes for call-ins in the
same style.

## As built

The working how-to distilled from everything below: [MODEL_GUIDE](../process/MODEL_GUIDE.md),
[TEXTURE_GUIDE](../process/TEXTURE_GUIDE.md), [CRITIC_GUIDE](../process/CRITIC_GUIDE.md).

First model (Pz IV H, 2026-11-29, quality bar pending David: [design/models/pz4h](../models/pz4h/README.md)).

- **Builder**: `assets/source/tanks/build_tank.py`, Blender Python, headless and deterministic (two builds give
  byte-identical glbs): `blender -b --factory-startup -P assets/source/tanks/build_tank.py -- --spec
  assets/source/tanks/specs/pz4h.json --out assets/models/tanks/pz4h.glb [--detail low]`. Primitives only. Each build
  also rewrites the shared `assets/textures/tanks/palette.png` and `track.png`. Approval renders:
  `assets/source/tanks/render_views.py` (renders the exported glb).
- **Spec location**: `assets/source/tanks/specs/<id>.json`, not a `model` block in `data/tanks/`. Why: `data/` holds
  gameplay numbers the sim reads and validates; the spec is art-only (wheel counts, camo, detail parts). The spec
  names its data file (`"data"`) and the builder reads hull / turret size, ring height, pivot offset, muzzle height,
  barrel length and plate slopes from it, so model and armour agree; the spec only adds what data lacks. Keys
  documented in `assets/source/tanks/README.md`; palette swatches and camo patterns in
  `assets/source/tanks/palette.json`.
- **Node contract**: `Hull` (root mesh) > `Turret` (origin at the turret ring centre) > `Gun` (trunnion) > `Muzzle`
  (empty); `TrackL`/`TrackR` and `WheelsL`/`WheelsR` under `Hull`. Metres, origin at hull centre on the ground,
  front = Godot -Z. Turret `rotation.y` + turns left, Gun `rotation.x` + raises. Track UV: V increases in the
  direction the track moves when driving forward; link pitch in `Hull` extras (`track_link_m`). A one-node-per-wheel
  option exists (untested in Godot).
- **Materials**: one shared palette material `assets/textures/tanks/tank_palette.tres` and a track material
  `tank_track.tres`; the glb `.import` files map to them (keeps the vertex-colour grime and stops per-model
  copies). Track scroll needs a per-instance material or shader parameter (game/ task).
- **Shading**: soft bevelled (soft / crisp / faceted compared, near identical from the game camera).
- **Budget**: main ~6.9k triangles (Pz IV H 6856), `--detail low` ~3.6k (3572); bar pending David.
- **Gaps for later tanks**: M4 needs a cast round turret, VVSS bogies and a single glacis up to the roof; Tiger needs
  interleaved road wheels and a horseshoe turret. Not modelled: Zimmerit, cupola MG ring, track guide horns.

Second model, Pz IV G late (2026-11-29, pending David: [design/models/pz4g](../models/pz4g/README.md)), after the pz4h
was rejected as "not resembling a Pz IV":

- **Reference-driven**: proportions from a real 4-view drawing and museum photos, never invented. David's
  blueprint-plane method: the cut views sit as scaled planes around the model origin and each part's vertices are
  placed on them (top, then side, then front / rear); an overlay check measures the silhouette against the drawn lines.
- **Per-tank builder module for now**: `assets/source/tanks/build_pz4g.py` with `specs/pz4g.json` holding explicit
  coordinates (side profiles, lofted sections, vertex rings, boxes on sloped plates, lathes) instead of parameters.
  It reuses `build_tank.py` for palette, camo, grime, materials, track UVs and export. Whether the next tanks get the
  same treatment in one generalised builder is decided after David approves this look.
- **Data link**: ring position / height, gun axis and ring-to-muzzle come from the data file; the build checks the
  measured values against it (2 cm tolerance).
- **Readability**: per-node camo (`ger_late_turret` on the turret and gun: smaller, softer), vertex-colour value
  contrast (dark turret base band, darker hull roof than turret roof, dark ring disc) so the turret separates from
  the hull at the game camera. New camo kind `patches` in `palette.json` (slots 1-2); slot 0 (pz4h) unchanged.
- **Node contract unchanged** (Hull > Turret > Gun > Muzzle, TrackL/R, WheelsL/R, shared materials via the import mapping).
- **Budget**: ~12k triangles (pz4g 12.1k); the parametric bar was ~7k. Most of it is the visible running gear.

Polish (2026-11-30, ADR 0017 amendment), shared by every tank the builder makes:

- **Edge highlights**: `build_tank.py` tags every face a bevel creates (`Node.bevel`, survives repeats and mirrors);
  in `finalize` the tagged faces on convex edges map to a lighter twin of their paint (inside corners keep the
  paint). Twins live in free palette cells: swatch index + 32, camo patterns as half-size twins in the slot-3 area
  (`palette.json` `edge_wear`: `swatch_index_offset`, `camo_origin_px`, `camo_slot_px`, `camo_slots_per_row`,
  `lift` 1.12, `toward_srgb` (222, 214, 190), `mix` 0.34). On by default; `paint.edge_wear: false` in a spec turns it
  off; the build refuses overlapping cells. Unbevelled lathes (wheels, cupola, barrel) get no line. Reads as a thin
  clean line close up, ~1 px at the game camera: there the light does the work.
- **Convex primitive**: `Node.convex` / spec part type `convex` (with `mirror_points`) for plated shapes such as the
  pz4g turret.
- **Running gear** in fixed colours (base paint discs, dark rubber tyres, dark hub caps), never camo.
- **Approval light** (`render_views.py`): Cycles, AgX; key sun 3.6 W/m2, 2 deg disc, 40 deg high, 22 deg off the
  camera azimuth turned away from the tank end the camera sees, so roof / long side / glacis and the front plates
  get different values; sky fill = gradient of the duel ProceduralSky colours at 0.42.
- **In-game light (recommended; applied 2026-11-30, see [In game](#in-game-2026-11-30))**: DirectionalLight3D
  `rotation_degrees` (-48, -75, 0), `light_energy` 1.6, shadows on (PSSM 4 splits), `light_angular_distance` 0 (plain PCF, `shadow_blur` 0.5; not PCSS, see [In game](#in-game-2026-11-30));
  ambient from the ProceduralSky (`ambient_light_sky_contribution` 1.0, energy 0.6) instead of a flat colour;
  tonemap AgX, exposure 1.0 (Filmic, white 6, as fallback); SSAO on (radius 1.0, intensity 2.0, power 1.5, detail
  0.5, horizon 0.06, sharpness 0.98, light_affect 0.15); no outline at default zoom (optional 1 px dark inverted-hull
  pass at far zoom only). Light values go in `data/view/world.json` `light`, the Environment in
  `game/duel/duel.tscn` / `game/boot/boot.tscn`. Table with today's values: [pz4g Lighting](../models/pz4g/README.md#lighting).
  The critic found turret / hull and plate separation at the game camera depends on this light (B036).

### In game (2026-11-30)

The pz4g model and the recommended light are in the duel (`game/view/tank_view.gd`, `tank_motion.gd`, `world_light.gd`,
`model_outline.gd`; tests `tests/unit/test_tank_motion.gd`). Numbers live in `data/view/models.json` and
`world.json` `light` ([data/README](../../data/README.md#viewjson)); this lists what the code does.

- **Which tanks get a model**: the explicit list `data/view/models.json` `models.<tank id>.scene` (+ `offset_m`, zero:
  the glb lines up with the sim's hull frame and pivot, `Turret` sits at `-pivot_offset_m` as in the data). `pz4g`,
  `m4_75` (2026-11-30), `pz2` and `stuart` (2026-12-01) are listed; "a glb exists" is not the rule (pz4h.glb exists and was rejected). Every other tank keeps the greybox.
  The duel's default player tank is `pz4g` (`duel.json`); pz4h stays selectable.
- **One class**: `TankView` keeps its API (`hull_root`, `turret_root`, `update`, `apply_visibility`, `hit_height`,
  `render_pos`, `expired`; new `update(..., delta)`, `fire()`, `muzzle_world()`, `set_outline()`). The model sits on a
  `body` node under `hull_root`; `turret_root` stays a ground-level frame at the pivot (the armour outline hangs on it)
  and the model's own `Turret` node gets the same yaw. The greybox's ground team plate stays under the model, plus a
  small plate on the turret roof (`team_plate`); a `models.<id>` entry may override its position and size with
  `team_plate_position_m` / `team_plate_size_m`, and a per-configuration `configurations: {<config id>: {team_plate_position_m?,
  team_plate_size_m?}}` block replaces those two for that configuration only (the view reads the id from
  `TankDef.loadout.configuration`; e.g. a plate over an open turret's crew well). The HUD far-zoom squares are unchanged.
- **Nodes used**: `Turret` (yaw), `Gun` (recoil along local +Z), `Muzzle` (world position for the muzzle flash and
  smoke via `FxView.muzzle_provider`; greybox tanks keep the sim's point), `TrackL` / `TrackR` (UV scroll on a
  per-tank copy of `tank_track.tres`), `Hull` extras `track_link_pitch_m` (one texture tile per link). The palette
  material is copied once per tank (wreck tint). `WheelsL` / `WheelsR` are **one mesh per side**: no wheel spin; the
  code spins the children of those nodes if a model ever has one node per wheel (`motion.wheel_radius_m`).
- **Motion** (`TankMotion` helpers, all numbers in `models.json` `motion`): side speeds from the hull speed and the
  turn rate (`speed +- turn_rate * half_track`; a pivot turn gives opposite directions), measured per frame on the
  interpolated pose; recoil from `shot_fired` (0.18 m back in 0.06 s, 0.35 s home); hull pitch from the filtered
  acceleration (nose up when accelerating, down when braking, clamped) and a sine bob that follows the distance
  driven, both on `body` only. Dust trail behind a driving tank: `effects.json` `trail_dust`, one emitter per tank, off
  for unseen enemies (fair view).
- **Wreck**: the copied palette / track materials are tinted (`wreck.tint`), the turret is shifted and tilted, the gun
  droops, tracks stop; the roof plate hides. The burning-wreck smoke is unchanged.
- **Light**: `world.json` `light` applied by `WorldLight.apply` to the sun and the Environment of `duel.tscn` and
  `boot.tscn` (the sky colours stay in the scenes); values and meaning in the [pz4g Lighting
  table](../models/pz4g/README.md#lighting). AgX, sky ambient, soft shadows from the west-south-west, SSAO. Shadows: 4 PSSM splits over a range that follows the camera distance (`shadow_range_cam_factor` x distance, the visible ground is only 0.85-1.45 distances away), 4096 shadow map and a high soft filter quality 3 (`project.godot`; 8192 is a little cleaner but cost ~35 fps); a fixed 420 m range with 2 splits gave saw-tooth shadow edges.
  **Shadow filter (B121 / B352 / B365, 2026-12-10)**: `sun_angular_distance_deg` is **0** (plain PCF, kernel = `shadow_blur` 0.5 shadow texels). Any value above 0 makes Godot's directional light use
  **PCSS** (blocker search + penumbra filter, the kernel rotated per pixel by a screen hash, the search radius growing with the receiver's depth in the split). At the high game camera the
  search misses and the per-pixel rotation shows as a light / dark dither inside tank shadows (far zoom) and a black / cream checker on the floor of open-topped vehicles (Wespe well, M7 Priest
  compartment, M10 turret well) at default and far zoom; there is no TAA to average it. `0` removes it at no cost; 0.5 texels keeps the edge as narrow as before (10-90 % edge width 5 px at
  the default zoom, same as PCSS 1.5; `shadow_blur` 1.0 gives 8 px, 2.0 gives 15 px) and the same darkness. Raising the PCSS filter quality (`soft_shadow_filter_quality` 4 / 5) or the angular
  distance down to 0.5 only thins the dither; it does not remove it. The old look stays as the preset `shadow_today` (`--look=shadow_today`); the measuring tool is
  `tools/shadow_look.sh` (+ `tools/shadow_metrics.py`). Do not set `sun_angular_distance_deg` above 0 again for "soft" shadows: widen `shadow_blur` instead.
- **Outline switch**: `models.json` `outline.enabled` (default false): an inverted-hull overlay
  (`material_overlay`, cull front, grown along the normals) on every model mesh while the wheel zoom is at or beyond
  `min_zoom`; its width follows the camera so it stays about `grow_px` wide.

Third model, M4A1 Sherman (75) (2026-11-29, pending David A6: [design/models/m4_75](../models/m4_75/README.md)): Pressed
Steel Car, Aug 1943, same method and node contract as pz4g; 13.9k triangles; not yet in `data/view/models.json`.
What the M4 needed that the Pz IV didn't:

- **Own module, shared builder untouched**: `assets/source/tanks/build_m4_75.py` + `specs/m4_75.json`; `build_tank.py`
  unchanged (pz4g geometry identical; its glb hash only differs by the embedded palette image, which Godot replaces
  through the import mapping).
- **Deterministic order**: bmesh returned bevels, duplicates and convex hulls in an address-dependent order, so 1 in 4
  builds differed; `build_m4_75.py` sorts bevel edges, rebuilds convex hulls canonically and sorts verts / faces before
  export. The shared builder has the same flaw (pz4g, B047).
- **Cast forms**: upper hull as lofted cross-sections with 26-34 cm soft shoulders, a slight side bulge and a
  bulbous rear; hoods as convex blisters on the glacis; a crowned turret shell. Flat plates (appliqué) keep plain bevels.
- **Edge wear on rounded castings**: spec keys `edge_paint` (bevel faces of a part take a given swatch, here
  `olive_drab_worn`) and `worn_bands` (a worn line along a lofted crest), broken by `paint.edge_break` (a fixed hash
  leaves 15 % of bevel faces / 25-35 % of band faces unworn). Module-only keys.
- **Plain paint instead of camo**: olive drab (80, 76, 49) with value shading by face slope (tops full value, sides
  x0.86-0.88, running gear x0.84) and the pz4g turret-base band and ring disc; markings as mesh stars (crisp edges),
  not decal cells.
- **Palette**: `olive_drab` revalued, new cells `wood_dark` 19, `olive_drab_worn` 20, `olive_drab_dark` 21,
  `rubber_light` 22 (pz4g cells unchanged).
- **Swappable gun**: everything that elevates is the spec's `gun` block built by `build_gun()` (or `gun_ref` to a
  separate gun JSON), for the later 76 mm / 105 mm variants (ROADMAP 2.3).
- **Drawing scale per axis**: the only 4-view found (the-blueprints 60116) doesn't match the published dimensions at
  one scale (137 / 129 / 133 px/m along / up / across), so each view was resampled per axis.

### Upgrade variants (2026-11-30)

Pz IV G guns / kits and M4 T23 / 105 / M4A2 / side plates, pending David (A7): [pz4g variants](../models/pz4g/README.md#variants-upgrade-guns-and-kits-adr-0025),
[m4_75 variants](../models/m4_75/README.md#variants-upgrade-guns-and-kits-adr-0025). Format: [ADR 0025](../decisions/0025-model-variants-parts-glb.md).

- **Delivery**: `<id>.glb` stays the base combination (not rebuilt: `pz4g.glb`, `m4_75.glb` unchanged, bytes and
  hashes too). `<id>_variants.glb` (`build_<id>.py --variants specs/<id>_variants.json`) holds every swappable part as
  a top-level node with glTF extras `slot` (gun / turret / hull / kit), `variant`, `attach` (Turret / Hull), plus `turret`
  (guns), `gun` / `kit` (turret / hull variants), `for` (kits: the hull / turret variant they fit) and `base` on the
  copies of the base parts (identical to the base nodes, compared per node). Two variants builds are byte-identical.
- **Nodes**: pz4g: `Gun_kwk37_l24`, `Gun_kwk40_l43`, `Gun_kwk40_l48` (+ `Muzzle_<gun id>`; sleeve / tube / brake only,
  the mantlet stays in the base turret), `Kit_track_links`, `Kit_front_plates`, `Kit_schuerzen_hull` (Hull),
  `Kit_schuerzen_turret` (Turret). m4_75: `Hull_m4a1` / `Hull_m4a2`, `Turret_m34a1` / `Turret_t23` / `Turret_m4_105`,
  `Gun_m3_75` / `Gun_m1a1_76` / `Gun_m4_105` (+ muzzles; the gun shield / mantlet elevates as on the base),
  `Kit_side_plates` (for m4a1), `Kit_side_plates_m4a2`, `Kit_track_links_m4a2`. The ring does not move on any variant.
- **Assembly** (the view, later task): instance the base; `Hull.mesh` <- `Hull_<model.hull>`, `Turret.mesh` <-
  `Turret_<model.turret>`, `Gun` mesh + transform <- `Gun_<gun id>`, `Muzzle` transform <- `Muzzle_<gun id>`
  (a gun posed for a non-base turret variant, e.g. the Jagdpanzer IV's mount, is the top-level node
  `Gun_<gun id>_<turret variant>` with extras `slot` gun, `variant` the gun id, `turret` that variant and its own
  `Muzzle_<gun id>`; it is taken first when the turret variant in use matches, else `Gun_<gun id>`; the muzzle is the
  child `Muzzle_<extras variant>`, else the gun part's only `Muzzle_*` child, since the glTF importer renames a second
  `Muzzle_<gun id>` to `Muzzle_<gun id>2`; a `Hull_<v>` / `Turret_<v>` part with extras `no_kit_parts: [<part>, ...]` has no
  model for those kit parts by design (a casemate has no turret skirt): the assembly adds nothing and logs no note, and
  `check_variants.gd` prints "none by design" instead of failing); add the
  `Kit_<part>` of each fitted kit's `model_parts` whose `for` matches, under `attach`. `assets/source/tanks/check_variants.gd`
  (`godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- <id> [--proposal <spec>]`) does
  that for every gun x kit loadout and checks the contract, the ring, muzzle vs data `barrel_length_m` (2 cm) and
  triangles; pz4g 12/12, m4_75 12/12 with the proposal below (8/12 fail on today's data).
- **New builder pieces** (module-local, base output unchanged): pz4g part types `skirt_plate`, `wall` (keys
  `inner_paint`, `camo_scale`); variant parts get normals updated before bevelling (the base build skips box bevels,
  B053) and the B047 sort fixes; `render_variants.py` renders loadouts (`--combos`, game / 3/4 / ortho / silhouettes).
- **Triangles** (base -> range): pz4g 12,060 base, 11,628 (L/24, no kits) to 15,524 (L/48 all-on); m4_75 13,856 base
  to 16,880 (T23, M4A2, side kit). Tables per loadout in the model READMEs.

**Loadout parts in the view (2.5, 2026-11-30)**: `game/view/variant_assembly.gd` (`VariantAssembly`) + `tank_view.gd`;
tests `tests/unit/test_variant_assembly.gd`.

- **Recipe**: `TankView` instances `<id>.glb`, reads `<id>_variants.glb` once (cached: per part the extras, mesh, transform
  and the gun's `Muzzle_` transform; no nodes kept) and assembles from the `TankDef`: `loadout.gun` -> `Gun_<gun>` (mesh,
  transform, `Muzzle` transform); `model_turret` -> `Turret_<variant>`; `model_hull` -> `Hull_<variant>`; `model_parts` ->
  the `Kit_` node whose `variant` = the part and `for` = the hull (attach `Hull`) / turret (attach `Turret`) variant in
  use, added as a mesh under its attach node. It runs before the outline / wreck material copies, so kit meshes are
  outlined, tinted and shimmered like the rest. The base combination (pz4g L/48, M3 Sherman) swaps in the identical base
  parts: the same look.
- **Def fields**: the kit's data reaches the view through the def: `TankDef.model_parts` (the kit's `model_parts`) and the kit's
  `model.hull` / `model.turret` replacing the configuration's `model_hull` / `model_turret` (the kit wins; test in
  `test_variant_assembly.gd`). No rule uses them.
- **The muzzle**: the drawn `Muzzle` node is the sim's muzzle (`TankState.muzzle()` at `muzzle_height_m`): all 21 built
  loadouts (pz4g 4 guns, m4_75 3 guns, each with no kit and both kits), at two poses, are within 0.1 mm forward and in
  height; sideways the pz4g model's 6.65 cm ring offset (unmodelled in the sim, B067) shows. `TankView.muzzle_world()`
  returns it; the muzzle flash / smoke (`FxView.muzzle_provider`) start there, tracers at the sim point (the same place),
  the aim line from `TankState.muzzle()` (the sim point, hud.gd). Greybox: the sim point.
- **A loadout without parts** (pz4g `howitzer_105`: gun `kwk_105_pz4`, turret `pz4_105`): the base turret is drawn, the
  barrel is the longest of the tank's guns not past the sim barrel (the L/24 for the 2.85 m of the 105), and the `Muzzle` node is
  put on the sim's muzzle point so flash and tracer still start where the shell does (the flash then sits 0.8 m ahead
  of the drawn barrel). One `push_warning` per missing part; `TankView.assembly()` reports `gun_exact` / `turret_exact` /
  `notes`. Open for the artist: `Gun_kwk_105_pz4` + `Turret_pz4_105`.
- **`check_variants.gd`** (B064) reads the built `configurations[].guns` and the configuration `model.turret` / `model.hull`
  (a configuration with neither a gun nor a turret model is `SKIP`, not a failure): pz4g 12 combinations ok (+ the 105
  skipped), m4_75 12 ok.
- **m4_75** is in `models.json` (offset 0); its team plate sits at `team_plate_position_m` `[0, 0.79, -0.1]` on the turret
  roof (the Pz IV's position is under the Sherman's crowned roof). Sim turret boxes vs the drawn turrets (B072): the T23
  box (2.06 x 2.47 x 0.78) matches the drawn T23 shell to 1 cm across; behind it the shell is 5 cm longer, in front the
  box ends 0.25 m past the shell, where the gun mantlet sits (Gun node), so box and drawn turret + mantlet agree; the cupola
  is above the box (as pz4g).
- **Ambush shimmer**: `TankView.set_shimmer(on)` (called by the HUD for the player's tank while `ambushed`), numbers in
  `models.json` `shimmer`: `game/view/shimmer.gdshader` as `material_overlay` (rim glow + faint bands) and a see-through pulse
  (`GeometryInstance3D.transparency` between `transparency_min` / `_max`); greybox tanks too; it takes the overlay slot
  from the outline while on and gives it back; a wreck ends it. `setup()` can run again on the same view (restart with another
  loadout: the old frame is freed, anything hung on `hull_root` / `turret_root` must be made again).

**Data keys and hit boxes to wire** (B057; **data wired** by roster-families 2.1b, 2026-11-30: the T23 / 105 turret keys went to the m4_75 **configurations** `gun_76` / `howitzer_105` as `model.turret` + `shape.turret`, not onto the guns, [ADR 0028](../decisions/0028-configurations-inside-the-tank-file.md); the view assembly is built, see above):

| Where | Key | Value | Why |
|---|---|---|---|
| `data/guns/m1a1_76.json` | `model.turret` | `"t23"` | ADR 0024: the 76 mm comes in the T23 turret |
| `data/guns/m4_105.json` | `model.turret` | `"m4_105"` | the 105 turret / M52 shield |
| `data/guns/m3_75.json` | `barrel_length_m` | 2.95 -> **2.80** | the approved model and `m4_75.json` shape.muzzle; 2.95 puts the sim muzzle 15 cm ahead |
| `data/kits/m4_front_applique.json` | `model.hull`, `model_parts` | `"m4a2"`, `["track_links"]` (drop `sandbags`) | David: front kit = welded M4A2 hull |
| `data/kits/m4_side_applique.json` | `model_parts` | `["side_plates"]` (already) | node `Kit_side_plates` / `_m4a2` |
| `data/kits/pz4_front_plates.json`, `pz4_schuerzen.json` | `model_parts` | already match the `Kit_` nodes | - |
| pz4g + Schürzen | `shape.hull.width_m` | 2.88 -> **3.33** (3.36 over the hangers) | skirts widen the hull |
| pz4g + Schürzen | `shape.turret` | width 2.0 -> **2.55**, length 2.7 -> **3.05**, `box_offset_m` -0.35 -> **-0.37** | turret skirt; heights unchanged |
| m4_75 + M4A2 hull | `shape.hull` | 5.86 x 2.62 x 1.92 (data today 5.84 x 2.62 x 1.92: keep) | ring unchanged |
| m4_75 + side kit | `shape.hull.width_m` | 2.62 -> **2.82** (both hulls) | plates over the sponsons |
| m4_75 + T23 | `shape.turret` | length **2.47**, width **2.06**, height **0.78**, `box_offset_m` **-0.01** (pivot 0, ring 1.92); muzzle height 2.235, barrel 4.20 | T23 casting + M62 mantlet |
| m4_75 + 105 | `shape.turret` | length **2.21**, width 2.0, height 0.725, `box_offset_m` **+0.06**; muzzle height 2.235, barrel 2.85 | high bustle + M52 shield |
| pz4g guns | - | none: barrels 2.05 / 3.80 / 4.12 and muzzle height 2.06 match | - |

The data schema needs a way to override `shape` per gun / kit (ADR 0024; e.g. `shape_override` on the gun / kit:
for a gun the turret box, for a kit the hull / turret widths), decided by the wiring task.

### Tier 0 models (2026-12-01)

Pz II Ausf. F (`pz2`, [design/models/pz2](../models/pz2/README.md)) and M5A1 Stuart (`stuart`,
[design/models/stuart](../models/stuart/README.md)): same method, node contract, palette and realism opt-in
(`paint.weathering`) as pz4g / m4_75; `build_pz2.py` imports `build_pz4g.py`, `build_stuart.py` is self-contained
(imports only `build_tank.py`). Geometry follows the measured drawings; the data file is only compared (the specs'
`data_proposal` holds the measured `shape` / barrel lengths until the data is corrected, B129). Variants (ADR 0025):
`pz2_variants.glb` `Gun_kwk38_l55_20`, `Gun_kwk36_l45_37` (designed fit), `Turret_f`, `Turret_f_37` (designed
mantlet); `stuart_variants.glb` `Gun_m6_37`, `Gun_m2hb_twin` (designed twin .50, no turret change), `Hull_m5a1`,
`Turret_m5a1`. Tris: pz2 9,972 (37 mm 10,048), stuart 9,810 (twin 9,774). Per-model roof plates
(`team_plate_size_m`) because both turret roofs are small. Checks: `check_variants.gd -- <id> --proposal
res://assets/source/tanks/specs/<id>_variants.json`, `check_weathering.gd`.

### Tier 1 models (2026-12-01)

Pz III Ausf. L (`pz3`, [design/models/pz3](../models/pz3/README.md)), StuG III Ausf. G (`stug3`,
[design/models/stug3](../models/stug3/README.md)), Matilda II Mk III/IV (`matilda2`,
[design/models/matilda2](../models/matilda2/README.md)) and Crusader III (`crusader`,
[design/models/crusader](../models/crusader/README.md)): same method, node contract, palette, edge highlights and
realism opt-in (`paint.weathering`) as pz4g / m4_75; all four drawn in the game (`data/view/models.json`).

- **Builders**: `pz3_common.py` (self-contained German builder, imports `build_tank.py` only) + `specs/pz3_chassis.json`
  (lower hull, fenders, running gear) shared by `build_pz3.py` and `build_stug3.py`; `uk_common.py` (British builder:
  `uk:` paint names, edge-wear rules, the Allied star `mark`) + `specs/uk_scheme.json` shared by `build_matilda2.py`
  and `build_crusader.py`. No thin-part edge wear (`edge_wear: false`, parts under 5 cm), exhausts `exhaust_rust`.
- **British scheme** (orchestrator's choice, a question for David in A22): plain **SCC 2 Service Colour Brown**, one place
  to change (`specs/uk_scheme.json`, palette cells `uk_scc2` 26, `_dark` 27, `_worn` 28, `_light` 29), gun tubes in
  `uk_scc2_light` so short guns read over the brown hull, white **Allied star** marks (glacis / skirts / turret sides,
  a flat deck star on the Crusader). German tanks: the pz4g scheme.
- **Casemate** ([ADR 0037](../decisions/0037-casemate-model-gun-mount-as-turret.md)): the StuG superstructure is `Hull`,
  `Turret` is the gun mount on the real pivot (0.11 m right of the centre line), `Gun_` variants carry their mantlets;
  `check_variants.gd` casemate mode measures the muzzle from the hull centre.
- **Variants** (ADR 0025): `pz3_variants.glb` `Gun_kwk39_l60` (with the L's spaced mantlet plate), `Gun_kwk37_l24` (Ausf. N
  mantlet), `Kit_schuerzen_hull`, `Kit_schuerzen_turret`; `stug3_variants.glb` `Gun_kwk40_l48` (box mantlet),
  `Gun_kwk37_l24` (designed early-style mount, game fit), `Gun_stuh42_105`, `Kit_schuerzen_hull`;
  `matilda2_variants.glb` `Gun_qf2_40`, `Gun_qf3in_how`; `crusader_variants.glb` `Gun_qf6_57`, `Gun_qf3in_how`
  (designed gun swap in the Mk III turret with a designed cast mantlet, game fit). No `Turret_` / `Hull_` variants.
- **Game-camera exceptions**: gun tubes thickened where the real ones vanish (Matilda 2-pdr +40 %, both 3-inch CS tubes
  ~2x, StuH 42 sleeve), value steps on short guns (light sleeve / dark muzzle) so variants read apart.
- **Triangles** (base / range with kits): pz3 12,276 (14,352 with Schürzen), stug3 11,052 (L/24 10.7k .. L/48 +
  Schürzen 12.1k), matilda2 11,204 (CS 11,184), crusader 11,348 (CS 11,406).
- **Data**: geometry follows the drawings; `data/tanks` `shape` / barrel lengths differ (estimates, B108) and
  `check_variants.gd` fails on today's data only on ring / barrel; the measured values are in each README
  ("measured vs data") and pass with `--data` / `--proposal`. Follow-up rows in BUGS.

### Tier 2 models (2026-12-01)

All six tier 2 vehicles are drawn in the game (lineup: review `models_t2_2026-12-01/01_lineup_t2.png`). Same method, node contract, palette and realism opt-in as tiers 0-1 (models-t2 task).

- **Conversions as family variants** ([ADR 0038](../decisions/0038-conversion-models-as-family-variants.md)):
  Jagdpanzer IV ([design/models/jagdpanzer_iv](../models/jagdpanzer_iv/README.md)) and Brummbär
  ([design/models/brummbaer](../models/brummbaer/README.md)) are `Hull_` / `Turret_` (gun mount, ADR 0037) / gun parts in
  `pz4g_variants.glb`, the M10 ([design/models/m10](../models/m10/README.md)) in `m4_75_variants.glb`; the base glbs are
  unchanged and the running gear / tracks are the family's. The configuration's data `model` {hull, turret} selects them; since 2026-12-01 the three are tank families of their own in the data (`jagdpanzer_iv`, `brummbaer`, `m10`) and their `models.json` entries name the parent's glb as `scene` (the variants glb follows the scene).
  The Jagdpanzer IV's L/48 is `Gun_kwk40_l48_jagdpanzer_iv` (posed for its mount). The mounts list
  `no_kit_parts: ["schuerzen_turret"]`, the Jagdpanzer IV hull `["front_plates"]`; the Schürzen / track-link / nose-plate
  kits have `Kit_*` parts `for` the new hulls.
- **Look choices** (questions in the APPROVALS row): Jagdpanzer IV mid-1944 (double-baffle muzzle brake as every reference
  shows, cast Saukopf in a raised collar, no Zimmerit, gun 0.19 m right); Brummbär series IV (MG ball, driver's periscope hood, no Zimmerit, gun 0.18 m right); M10 late
  (duckbill counterweight, open turret with a dark well, pale ready rounds, no AA MG). Team plates per `models.json`
  entry (casemate roofs, the M10's front roof plate).
- **Game-camera exceptions**: the Jagdpanzer IV L/48 tube ~12 % thicker and plain darkened dunkelgelb, the brake helps the far-zoom read; the M10's M7 tube
  dark (a round-2 critic suggests olive x0.92 instead, open for David).
- **Triangles** (bare / with kits): Jagdpanzer IV 11,286 / 13,086, Brummbär 11,300 / 13,352, M10 13,048, M24 12,448, Churchill 12,114, Luchs 11,276 / 11,668.
- **M24 Chaffee** (`m24`, [design/models/m24](../models/m24/README.md)): own builder `build_m24.py` (on the Stuart's helpers,
  torsion-bar running gear with 5 dual road wheels), welded hull, cast M64 shield, 75 mm M6 without a brake (tube 25-50 %
  thicker than real so it reads as a 75), .50 on the turret post, no sandshields; m4_75 olive drab, stars on the turret
  sides and deck. Small team plate (0.4 x 0.3) on the turret rear left. 12,448 tris.
- **Churchill VII / VIII** (`churchill`, [design/models/churchill](../models/churchill/README.md)): own builder
  `build_churchill.py` on `uk_common.py` / `build_matilda2.py` (11 bogies a side, track over the panniers, guards 2 cm
  proud of the track), the VII's composite turret with rounded corners and a flared base; `Gun_qf75` (dark tube, brake in
  `uk_scc2_light`: a light tube vanished on this hull) and `Gun_qf95_how` (tube +45 % / collar +40 % over drawn, same
  recess, bore 5 cm lower as drawn). British SCC 2 scheme with stars (family choice). 12,114 tris.
- **Luchs** (`luchs`, [design/models/luchs](../models/luchs/README.md)): own builder `build_luchs.py` (on the pz4g /
  pz2 builders), interleaved running gear, the real 2 cm turret; the **designed** 5 cm fit `Turret_l_50` after the
  Daimler-Benz VK 16.02 Leopard / Puma turret (sloped hexagonal, cast Saukopf with a chin, double-baffle brake; tube
  r 0.065 so it reads thicker than the 2 cm), `Gun_kwk39_l60` posed for it; kit `luchs_front_plate` has a hull and a
  turret part (`front_plates`, `front_plates_turret`). pz4g scheme. 11,276 (2 cm) / 11,668 (5 cm) tris.
- **Data**: `shape` (incl. the ADR 0030 front / rear insets) and the configuration muzzle fitted to the measured models
  (values in each README).

### Tier 3 models (2026-12-03)

Six tier 3 families, all baked ([ADR 0039](../decisions/0039-baked-tank-textures.md)), `check_variants` /
`check_textures` / `check_weathering` with 0 failures, data `shape` and muzzles measured from the models. Same method,
node contract and palette as tiers 0-2; each README has the measurements, critique log and rebuild commands.

| Tank | Model | Builder | Variants (ADR 0025 / 0038) | Tris (baked) |
|---|---|---|---|---|
| `tiger1` | Tiger I mid-production Ausf. E, 1943 ([README](../models/tiger1/README.md)) | `build_tiger1.py` over `build_luchs.py` (own running gear) | `Turret_e`, `Gun_kwk36_l56`; no kits | 13,558 |
| `panther` | Panther Ausf. G, Bovington ([README](../models/panther/README.md)) | `build_panther.py` over `build_luchs.py` | `Turret_g`, `Gun_kwk42_l70`, `Kit_schuerzen_hull` | 13,868 (14,564 with the kit) |
| `jagdpanther` | late "G2", casemate ([README](../models/jagdpanther/README.md)) | `build_panther.py` | conversion in `panther_variants.glb`: `Hull_jagdpanther`, `Turret_jagdpanther` (gun mount), `Gun_pak43_3_l71_jagdpanther` | 13,604 |
| `m36` | 1945 with the muzzle brake ([README](../models/m36/README.md)) | `build_m4_75.py` | conversion in `m4_75_variants.glb`: `Hull_m36`, `Turret_m36`, `Gun_m3_90_m36`; M4 / M10 nodes unchanged, family re-baked (M4 look unchanged) | 14,648 |
| `pershing` | M26 in Europe, 1945 ([README](../models/pershing/README.md)) | `build_pershing.py` over `build_m24.py` | `Hull_pershing`, `Turret_pershing`, `Gun_m3_90`; no kits | 14,328 |
| `comet` | Comet I Type A with exhaust cowls ([README](../models/comet/README.md)) | `build_comet.py` (British path, spec data) | `Gun_qf77_hv`; no kits | 13,124 |

- **Triangles**: 13.1-14.6k, at the top of the ~12k aim because of the running gear (the Tiger has 40 wheel bodies);
  the MODEL_GUIDE ceiling for a Tiger / Pershing is ~14k, the M36 sits just over it.
- **Paint**: German tanks the pz4g scheme (the Jagdpanther on the Panther's patches), US tanks m4_75 olive drab with
  stars, the Comet SCC 2 brown (the shared British scheme); each has a camo option in the bake.
- **Gun lengths**: when two published figures agree they win over the drawing (Pershing -0.24 m to the published
  2.32 m overhang; Jagdpanther +0.2 m = the published +1.01 m over the Panther on one chassis). The Jagdpanther's gun x
  +0.09 is modelled only, not simulated.
- **Questions for David**: A37 in [APPROVALS](../APPROVALS.md). Follow-ups in [BUGS](../BUGS.md) (B232 on).

### SPG models (2026-12-09)

Model only, not in the game yet ([ADR 0051](../decisions/0051-artillery-mode-on-howitzer-tanks.md): dedicated SPG
tanks come with a later integration task). Same method, node contract, palette and bake as the tier 0-3 tanks.

- `wespe`: Sd.Kfz. 124 Wespe, series production 1943-44 ([README](../models/wespe/README.md)); `build_wespe.py` over
  `build_pz2.py` / `build_pz4g.py`; open-topped fighting compartment, the howitzer on a casemate-style mount
  ([ADR 0037](../decisions/0037-casemate-model-gun-mount-as-turret.md): `Turret` = mount, traverse ±17°, elevation
  -5 / +42°), `Gun_lefh18_105` in `wespe_variants.glb` (no kits); 11,426 triangles baked, one 2048 atlas; the team
  plate proposal sits on the loaders' well floor (moves with the mount). Critic R1 + critic-expert ready, polish R3
  checked; questions in [APPROVALS](../APPROVALS.md) A56.
- `m7_priest`: 105 mm HMC M7, 1943 ALCO production as used in NW Europe 1944 ([README](../models/m7_priest/README.md));
  `build_m7_priest.py` over `build_m4_75.py` / `build_pz4g.py` (HD VVSS, three-piece nose, open compartment with
  `inner_paint`, pulpit + .50 in `Hull`), casemate mount (`Turret`, traverse 15° L / 30° R, elevation -5 / +35°),
  `Gun_m2a1_105` in `m7_priest_variants.glb` (no kits); olive drab + stars as m4_75; 14,406 triangles, own 2048 atlas;
  team plate proposal 0.8 x 0.55 m on the compartment floor. Critic R1 ready, critic-expert R2 fix round (front
  planes, cradle), R3 fixes checked by critic: ready; questions in [APPROVALS](../APPROVALS.md) A58. A58 round
  (2026-12-10): canvas-cover bows up with the tarpaulin stowed (folded on the deck / left basket), expanded-metal
  baskets on the rear bins; canvas = the unused `british_green` palette cell with a Priest-only bake tone (the palette
  has no canvas swatch yet); 15,230 triangles; critic + critic-expert ready.
- **Sherman-family nose depth** (B363, 2026-12-10, all hulls on the M4 lower hull: `Hull_m4a1`, `Hull_m4a2`, `Hull_m10`,
  `Hull_m36`, `m7_priest`): the cast differential cover / housing front sits ~0.31 m ahead of the sprocket axis and
  ~0.1 m behind the track front, with final-drive drums at its ends (spec-only change, no builder code).

### Structures (2026-11-30)

First world-art set, brought forward at David's request: AT gun bunker (depot / HQ defence and support emplacement),
pillbox, sandbag wall and Czech hedgehog tank traps. Own scripted geometry, proportion references linked in each
model README; reference images remain outside git. Approval **A9 pending**; these assets are not registered in
`data/` or used by `game/`, and their dimensions do not establish gameplay balance.

For David: `/data/panzer_lanes/review/2026-11-30_structures/` (01 lineup beside the two tanks, 02 close-ups,
03 reference comparisons). Optional farmhouse / command-post HQ is deferred to keep this first set focused.

- **Pipeline**: [structure builder and commands](../../assets/source/structures/README.md),
  `assets/source/structures/build_structures.py` + `specs/structures.json`. Imports tank `Node`, `Palette`,
  `finalize`, material helpers and the M4's deterministic mesh-ordering helpers; no tank source, palette or texture
  is changed. `palette_additions.json` adds concrete / sandbag tones in unused cells of a separate embedded atlas;
  existing timber / steel / team swatches and the shared bevel-edge highlight recipe are reused.
- **Contract**: metres, origin at the ground footprint centre, forward Godot **-Z**. Root siblings `Body`,
  `TeamMarker`, `Wreck`; AT bunker also `Gun` > `Muzzle` (empty). Gun pivot Godot `(0, 1.24, -2.35)`, muzzle
  2.65 m forward; yaw via `rotation.y`, elevation via `rotation.x`. Tested mesh-clearance envelope ±25° yaw,
  -5°/+12° elevation is art evidence, not a sim rule. Marker is a separate blue-default mesh for later team swapping.
  Root and Body glTF extras include `footprint_m: [width, depth]`, `front_axis: "-Z"`,
  `origin: "footprint_center_ground"`, `units: "metres"`, `structure_id`, `height_m` and `wreck_policy`.
- **Wreck selection**: collapsed / charred geometry under sibling `Wreck`, not a tint on the standing model.
  Every `.glb.import` uses `assets/source/structures/import_structures.gd` to hide it on import. Keep that import
  policy: runtime later selects live (`Body`, optional `Gun`, `TeamMarker`) **XOR** `Wreck`.
  Raw glTF viewers must hide the wreck explicitly; portable glTF visibility is not assumed.
- **Checks**: `godot --headless --path . --import`, then
  `godot --headless --path . --script res://assets/source/structures/check_structures.gd` checks all four imported
  scenes, nodes, extras, body centring / grounding, placement envelope, muzzle parenting / facing and hidden wrecks.
  Two builds of each GLB are byte-identical. Approval lineup / close-ups use the tank render lighting helper;
  native-scale game-camera evidence is a Blender approximation of the 55° / FOV40 / 130×88 m view, not a live scene.

| Model | Placement footprint X×Z (m) | Intact triangles (marker included) | Wreck triangles | Proportion reference |
|---|---|---:|---:|---|
| [AT gun bunker](../models/at_gun_bunker/README.md) | 6.4×6.8 | 1,320 | 520 | Regelbau 667 plan and surviving casemate photos, adapted frontal gun |
| [Pillbox](../models/pillbox/README.md) | 3.8×3.34 | 1,504 | 460 | British FW3/22 hexagonal plan |
| [Sandbag wall](../models/sandbag_wall/README.md) | 4.24×0.84 | 5,624 | 1,440 | US FM5-15 (1944) bag dimensions and broken joints |
| [Tank traps](../models/tank_traps/README.md) | 6.2×2.1 | 1,472 | 396 | Czech hedgehog angle-iron photos; three per group |

Footprints are conservative static **Body** placement envelopes, including the gaps between the three traps,
not collision shapes or whole-scene bounds. The bunker gun projects beyond the footprint: forward live envelope
about 6.41×8.40 m. Ground-body details may protrude by under 1 cm (5 cm check tolerance). No sim shapes were changed.

One polish round after the first fresh critique opened the pillbox rear access down to ground, reduced internal
concrete highlight seams, fractured the concrete wreck silhouettes (hexagonal pillbox base retained), and scattered
the sack wreck with dusty / charred colour variation. Rear-access evidence is `07_rear_access.png` in the review folder.
The second independent fresh critic judged all four **ready for David**, with remaining S4 polish in B063
([BUGS](../BUGS.md)); no second geometry fix round. Live-scene clutter and wreck readability still need integration evidence.

**Texture bake (2026-12-03, task map-assets).** The four structures now have the baked look of the tanks
([Texture bake](#texture-bake-2026-12-01)): one 2048² atlas `assets/textures/structures/structures/` (albedo, normal,
ORM, material `structures_body.tres` on `tank_baked.gdshader`, 16 MB VRAM) for all four and their wrecks, made by
`assets/source/units/bake/bake_group.py --group structures`, a wrapper that uses `texture_bake.py` unchanged and adds a
surface pass: unpainted weathered grey concrete (CC0 concrete value breakup, water stains, damp foot), hessian sacks,
rusty steel hedgehogs, charred wrecks; the bunker gun keeps Dunkelgelb. `TeamMarker` is on the shared white
`assets/textures/team_marker.tres` (StandardMaterial3D), so `set_structure_team` shows the true team colour. Geometry
and triangles unchanged. Commands and checks: [units README "Texture bake"](../../assets/source/units/README.md#texture-bake-2026-12-03-task-map-assets).

### Wave units (2026-11-30)

Eight AI wave vehicles, assets only ([progression Waves](progression.md#waves), ADR 0026 amendment).
Approval **A13 pending**; no `data/`, `sim/` or `game/` integration. For David:
`/data/panzer_lanes/review/2026-11-30_wave_units/`: 01 lineup beside the unchanged Pz IV G and M4A1,
02 German close-ups, 03 US close-ups, 04 photographic comparisons. The lineup is a Blender approximation of the
default game camera at native 1440p scale, not an integrated Godot screenshot.

- **Build:** [unit builder and commands](../../assets/source/units/README.md),
  `assets/source/units/build_units.py` and eight coordinate specs. Shared tank geometry, palette, bevel-edge
  highlights, track UV and deterministic mesh-ordering helpers are imported read-only; tank assets are unchanged.
  German Dunkelgelb/camo and US olive drab/stars use the existing palette and import materials.
  The 251 variants share one hull function, as do the M3A1/T48; only their weapon furniture changes.
- **References:** calibrated top/side/front drawing planes, explicit metre coordinates (plan, then side, then front),
  and re-imported GLB silhouette overlays. Drawing previews are approximate art-scale references, not surveyed
  vehicle measurements; per-model READMEs link the source drawings, photographs, registration and limitations.
  All third-party images stay outside git. No verified museum photograph of an intact 251/22 was found:
  its comparison uses an explicitly labelled exact wartime ETO Report 308 photograph and museum PaK 40 inset.
- **Contract:** metres, origin at the footprint centre on the ground, Godot **-Z** forward.
  Root siblings `Body`, `TeamMarker`, hidden `Wreck`; armoured cars `Body > Turret > Gun > Muzzle`,
  half-tracks `Body > Gun > Muzzle`; trucks unarmed. `WheelsL/R` are grouped meshes, not individually
  spinnable wheels. Half-tracks add `TrackL/R` with UV-scroll material and `Body.track_link_pitch_m`.
  Root and Body extras: `unit_id`, `footprint_m: [width,depth]`, `units: "metres"`,
  `origin: "footprint_center_ground"`, `front_axis: "-Z"`. Footprints are conservative static body
  placement envelopes excluding moving weapons, **not sim collision shapes**.
- **Import:** committed `.glb.import` sidecars use `assets/source/units/import_units.gd` to remove a redundant
  identity wrapper and hide `Wreck`. Raw glTF visibility is not portable: other viewers must hide it explicitly.
  Live = Body/TeamMarker; destroyed = Wreck alone. Future view code must duplicate materials for scrolling,
  tinting and team colours. No crew/humans. Wrecks deliberately share the silhouette within each half-track pair.
- **Checks:** `godot --headless --path . --import`, then
  `godot --headless --path . --script res://assets/source/units/check_units.gd`.
  The checker validates all eight imported hierarchies, metadata, grounded/centred body envelopes (5 cm art
  tolerance), muzzle direction, wheels, track UV/materials and hidden wrecks; prints intact/wreck triangles.
  Two fresh builds of every GLB are byte-identical; manifests live beside the builder.

| Model | Placement footprint X×Z (m) | Intact triangles (marker included) | Wreck triangles |
|---|---|---:|---:|
| [Sd.Kfz. 222](../models/sdkfz222/README.md) | 2.00×4.80 | 6,248 | 844 |
| [Sd.Kfz. 251/1 Ausf. D](../models/sdkfz251_1/README.md) | 2.10×5.80 | 7,644 | 2,596 |
| [Sd.Kfz. 251/22](../models/sdkfz251_22/README.md) | 2.10×5.80 | 7,888 | 2,596 |
| [Opel Blitz](../models/opel_blitz/README.md) | 2.27×6.10 | 5,892 | 1,152 |
| [M8 Greyhound](../models/m8_greyhound/README.md) | 2.54×5.00 | 6,204 | 1,172 |
| [M3A1 half-track](../models/m3_halftrack/README.md) | 2.22×6.18 | 7,576 | 1,940 |
| [T48 GMC](../models/t48_gmc/README.md) | 2.22×6.18 | 7,492 | 1,940 |
| [GMC CCKW](../models/gmc_cckw/README.md) | 2.35×6.92 | 7,560 | 1,480 |

One fix round after the first fresh critique broadened the T48 shield to its drawing, separated both AT barrels
from their bonnets by paint value (no added length), simplified German half-track bonnet/cowl camo, enlarged the
truck team marks, softened the Opel bonnet/canvas and clipped the M8 front fenders. Footprints, gun pivots and
neutral muzzle transforms are unchanged. `05_native_wave_comparison.png` shows native-scale R1/R2 evidence:
truck marks grow from roughly 5×5 to 16×13 pixels at this angle/light. Final build hashes and measured bounds:
`assets/source/units/round2_manifest.json`; R1 manifest retained as historical evidence.
The second fresh critic judged **all eight ready for David**, the T48 with a caveat: its shield reads sooner than
its barrel at native size. Both truck markers and the 251/22 barrel now read. Remaining T48 identification/marker
checks and wreck/canvas/M8 polish are [B095-B096](../BUGS.md). No further geometry round; moving-wave,
terrain-clutter and opposing-heading evidence await integration.

**Texture bake (2026-12-03, task map-assets).** The eight units now have the baked look of the tanks
([Texture bake](#texture-bake-2026-12-01)): two 2048² atlases, `assets/textures/units/units_us/` (olive drab, a step greyer
than the tank default so the vertical-sided units match the m4_75 hull) and `units_de/` (Dunkelgelb + the builder's
ger_late patches re-toned like the German tanks), materials `<group>_body.tres` on `tank_baked.gdshader`, 16 MB VRAM
each; wrecks baked in the same atlas (charred, ash, sparse rust). Made by `assets/source/units/bake/bake_group.py`, a
wrapper that uses `texture_bake.py` unchanged (several glbs per atlas, AO per asset and per wreck). `TeamMarker` is on
the shared white `assets/textures/team_marker.tres` (StandardMaterial3D; `unit_view.gd` tints it to the true colour),
the plate enlarged on the M8 / 222 / 251s / M3 / T48 (spec `marker_size`); tracks keep `tank_track`. Triangles
unchanged. Commands and checks: [units README "Texture bake"](../../assets/source/units/README.md#texture-bake-2026-12-03-task-map-assets).

**ADR 0063 wave roles (2026-12-10, task wave-models).** Eight more units replace the stand-ins (David: "so you can tell
them better apart"): Kübelwagen + MG 34, Willys MB + .50 (fast; `Body > Turret > Gun > Muzzle`), Sd.Kfz. 251/17 (2 cm
Flak 38, shielded, 13° rest elevation) and M15A1 (M54 box mount) (autocannon), Sd.Kfz. 251/9 (closed late Aufbau,
7.5 cm L/24) and M3 75 mm HMC / T30 (tall shield, short howitzer) (light siege), Panzerwerfer 42 "Maultier" (armoured
half-track, 10 tubes) and a CCKW with a designed T27-type 3 x 8 rocket rack on a turntable (heavy siege; `Body > Gun >
Muzzle`, the Maultier with `TrackL/R`). Builder: `wave2_de.py` / `wave2_us.py` modules called from `build_units.py`
(spec key `module`, `--only`); atlases `units_de2` / `units_us2` (same recipes as `units_de` / `units_us`; `units_us2`
keeps the worn-OD weapon parts pale, 130/124/88, for the read from above) with super paint `units_*2_super`. Game-read
exceptions (in each model README): thicker barrels, 251/17 shield 1.05 x 0.45 m, pale weapon parts, the rocket rack
firing forward. Each slot reads apart at default zoom at every heading; at far zoom the 251/17 vs 251/22 and the T30 vs
T48 stay close (geometry cannot fix it; David decides, A60). Per-model READMEs: `design/models/<id>/`.

### UI style (HUD themes, 2026-12-01)

[ADR 0044](../decisions/0044-hud-themes-map-table-and-faction.md): the HUD and menus are a skin over one layout
([controls_camera as built](controls_camera.md#adr-0044-hud-themes-and-the-regrouped-layout-2026-12-01)), chosen in the Esc
menu. No rounded "cartoon" boxes: textured period panels, condensed type, numbers in dark number fields, text over the world
with a dark halo or plate.

- **Map table (E)**: walnut frame, calm crackle-paint radio panel with a backlit cream dial for the clock, map paper with
  grease-pencil marks for the minimap, telegram slips for the feed and messages, tin / wooden counters for Q / E and depots.
- **Faction (F)**, by the side you play: German panzer grey with white stencil bars and black number blocks; Allied olive
  drab planks with crate-stencil brackets.
- **Fonts** (all in `assets/fonts/<family>/` with their licence): Oswald (numbers, all themes, OFL), Special Elite (E type,
  Apache 2.0), Permanent Marker (E grease pencil, Apache 2.0), Allerta Stencil (German labels, OFL), Stardos Stencil (Allied
  labels, OFL).
- **Textures**: our own, `assets/source/ui/make_hud_textures.py` (deterministic numpy noise) -> `assets/ui/<theme>/`, small
  nine-patches with the bevel / border baked in. Nothing from other games.
- **Colour rule**: team blue / red only for teams (darker `*_ink` on paper), gold only for gold, the pen result scale only
  for armour results, amber only for warnings; ready / cooldown neutral.

**Shop drawer (2026-12-06, ADR 0058):** the match shop is a right-hand drawer in the same skin as the HUD: the faction theme's `menu_bg` nine-patch (German grey / Allied olive, `assets/ui/faction_*`),
its fonts (label font for tabs and headings, body for rows, the number field for gold and XP) and the colour meanings (gold = gold, blue = fitted, green = owned, grey = refused, salmon = what is missing).
Rows are dense two-line ledger rows with small bordered chips (role, provenance tag) and a state chip on the right; compare deltas are green (better) / red (worse); a view-only drawer gets an orange
"VIEW ONLY" strip and greyed chips; a refused row you click gets a red-orange outline and its reason in the footer. 14 px is the text floor (chips 13 px). All sizes and colours are in `hud.json` `shop`.

## Reuse from hotf

Allowed: hotf's CC0 Poly Haven textures and CC0 / CC BY sounds with their credit lines (copy them into
`CREDITS.md`). Not: hotf's Sketchfab tank models (different style), anything from `/data/art/archive/`.

### Realism pass (2026-12-01)

pz4g and m4_75 one step more real, same family (ROADMAP 5.1, pending David: [pz4g](../models/pz4g/README.md),
[m4_75](../models/m4_75/README.md), [ADR 0035](../decisions/0035-shared-tank-surface-shader.md)). The recipe every new
tank copies:

- **Shared surface shader**: `tank_palette.tres` / `tank_track.tres` are ShaderMaterials on
  `assets/textures/tanks/tank_surface.gdshader` (contract `albedo_texture`, `albedo_tint`, `uv_offset`, `roughness`,
  `metallic`, `specular`; set per tank through `ViewUtil.set_tint` / `set_scroll_v`). On top of palette x vertex RGB:
  object-space triplanar steel grain (1.0 m tiles, +-3 % value) and mottle (2.6 m, +-1.5 %, stretched 3x on side faces
  into streaks) from `tank_detail.png` (512 px, CC0 ambientCG Metal029 grain + own noise; built by
  `assets/source/textures/build_tank_detail.py`); cast grain from curvature (0.5-2 rad/m, none above ~6 rad/m so
  barrels stay smooth); glossier bevels; warm tan dust (max 30 %, thinning above 1 m to ~15 % on tops) and wet mud
  (below 0.8 m, 0.68) from the baked mask; decal-bright cells (stars, numbers) stay clean; detail normals fade out by
  70 m, so the game camera sees value / colour only. On the track the detail follows the scroll and the link gaps stay
  dark under mud. All values are uniforms in the two `.tres`; `realism = 0` is the old flat look.
- **Weathering mask** (`build_tank.py` `finalize`, opt-in `paint.weathering` in the spec, defaults in `palette.json`
  `weathering`): vertex alpha = 1 - mask (alpha 1 = clean, the default for every model without the key). Terms: low
  mud band (`mud`, `mud_z`, `mud_high`), dust on upward faces (`dust_up`, `up_z`), under-faces (`under`), base `dust`,
  hash breakup, per-node factors (`nodes`, `node_min`), per-paint floors (`paint_min`). Targets: tops ~0.3, turret roof
  <= 0.2, tracks / tyres 0.6-0.7, lower hull 0.4-0.5, markings ~0.35. Check in Godot with
  `assets/source/tanks/check_weathering.gd`; Blender preview `render_views.py --weathering preview` (a hint only).
- **Track texture**: `palette.json` `track_texture.kind: "links"`, 64 px per link (gap + pin, end connectors, raised
  bar with a worn edge, recesses, centre guide, dirt); shared by steel and rubber-block tracks.
- **Bevels on boxes**: the per-tank modules must update normals before bevelling (pz4g B053 / m4 had the same skip);
  `bevel_skip` (pz4g) / no bevel on small fittings; no edge wear on parts under ~5 cm (`edge_wear: false`, m4 module)
  so thin rims don't read as tape; no pyramid bolts.
- **Shapes**: only real parts from the drawing / photos that read at the game camera (fender tools as 3-6 px blocks,
  spare wheels, deck items, cast-shield rounding); check kit clearance with a sweep script.
- **Palette** (additive): `weather_dust` 90, `weather_mud` 91, `exhaust_rust` 92.
- **Budget**: pz4g 12,786 tris (was 12,060), m4_75 14,332 (was 13,856); +1 texture 512 px RGBA8 (~1.4 MB with mips),
  same draw calls (two shared materials); ~9 extra texture reads per tank pixel.

### Texture bake (2026-12-01)

pz4g and m4_75 (with all variants and the Jagdpanzer IV / Brummbär / M10 conversion parts) get painted, weathered
textures at roughly *Steel Division* level (ROADMAP 5.1 / 5.4, pending David: A24;
[ADR 0039](../decisions/0039-baked-tank-textures.md), amends [0035](../decisions/0035-shared-tank-surface-shader.md)).
Commands, keys and the unwrap / composite steps: [Texture bake](../../assets/source/tanks/README.md#texture-bake). The
rollout recipe (bake, config keys, tones, mud-band heights, checks, shots): [TEXTURE_GUIDE](../process/TEXTURE_GUIDE.md),
the one place it lives.

**Rollout (2026-12-02, texture-rollout, A25 approved for rollout)**: every tank family gets the same bake with the
pilot's defaults; per-tank `bake/<id>.json` only for tones, camo option, edge-wear width and mud-band height. German
tanks (pz2, pz3, stug3, luchs) the pz4g scheme (palette patches, spray3 option), US (stuart, m24) the m4_75 olive drab
(black patches option), British (matilda2, crusader, churchill) SCC 2 brown with white stars (SCC 14 blue-black
patches option); all camo options off. One 2048² set per family, 16 MB VRAM (21.3 with the camo albedo). All 11 families: 176 MB (234 MB if every camo albedo were loaded). fps (`tools/perf_tanks.sh`, GTX 1080 Ti, 2560x1440, 10 tanks + 4 units, machine under load ~18 from other tasks): ten *different* families 159 fps / GPU 2.53 ms (default zoom; far 169 fps / 2.44 ms) vs pz4g / m4_75 only 161 fps / 2.59 ms; draw calls 387 vs 414; texture memory 419 vs 291 MB: no measurable GPU cost. Per tank:
each model README "Texture bake"; evidence `review/texture_rollout_2026-12-02/`.

What the surface is (all in the bake; `bake/defaults.json`):

- **One 2048² atlas per family** (base + variants + conversions, ~76-80 px/m; the game camera needs ~30-40),
  `<id>_albedo.png` (+ `<id>_albedo_camo.png`), `<id>_normal.png` (OpenGL), `<id>_orm.png` (AO 0.6-1, roughness,
  metallic). Body meshes: UV = atlas, UV2 = old palette UV, material `<id>_body`; tracks keep `tank_track`.
- **Paint**: palette x vertex shading, graded 1.2x saturation; Dunkelgelb (200,172,106), Olivgrün (96,108,60),
  Rotbraun (134,78,52), olive drab (82,82,34), rubber (50,48,45), exhaust rust (110,60,38). On screen (game light,
  lit plates): pz4g ~(179,162,122) sat 0.32, m4 hue ~51 sat 0.30. Camo edges ~5 cm, antialiased.
- **Weathering**: baked AO and cavity, floored (0.5 / 0.4) so deep pockets don't go black on light paint; thin broken
  edge wear and a few chips from a curvature mask; light dried mud (max 40 %) low plus splashes; dust capped ~15 %
  on open panels, kept in recesses; vertical grime / rust streaks under fittings and the exhaust; slight sun fade;
  three CC0 ambientCG grime layers (`assets/textures/tanks/detail/`, bake input only, `.gdignore`).
- **Normal**: weld beads, cast grain (M4 turret, mantlets), chip dents; reads close up only.
- **Godot**: `tank_baked.gdshader` (albedo / normal / ORM + close-up `tank_detail.png` grain fading 12-40 m; 4 reads),
  `<id>_body.tres` / `<id>_body_camo.tres`; camouflage per model with `"camo": true` in `data/view/models.json`
  (`PL_TANK_CAMO=1` forces it for shots). Wreck tint and overlays as before.
- **Light**: unchanged (a test with sun 2.1 / ambient 0.42 / exposure 0.95 gave no gain; the albedo was the limit).
- **Budget** (GTX 1080 Ti, 2560x1440, 10 tanks + 4 units, `tools/perf_tanks.sh`): GPU 4.65 ms vs 4.60 before,
  same draw calls (414 default / 322 far zoom, 7-9 per tank), 16 MB VRAM per family (21 MB with the camo albedo).

### World kit (2026-12-02)

Task `map-assets` (ROADMAP 5.2 / 5.3): the maps get textured ground, water, cliffs and a prop kit; no layout or sim
change (match hashes equal to main). Kit contract (footprints, fit modes, nodes): [world kit README](../../assets/source/world/README.md).

- **Ground** (`game/view/terrain_view.gd`, `terrain_splat.gd`, `shaders/terrain.gdshader`; keys `world.json`
  `map.terrain`): one ground mesh over the bounds + margin, receives shadows only. At map load `TerrainSplat`
  rasterises the RGBA8 splats (as first built 2 px/m, long side capped at 640 px; the default look since 2026-12-08: 2.5 px/m, cap 2048, plus picture C, see
  below; A = field / dirt / mud / road, B = forest /
  village / rock / water depth; grass = the rest) from the map data, no hand painting: `ground` decals by look, mud
  banks round `terrain: water`, scree round `terrain: cliff`, lanes as road with a dirt margin, water depth (a ford
  is a shallow 0.4 cap). Build time of the first look under load: front_01 ~170 ms CPU, lanes_01 ~65 ms. The shader blends 8 tiled CC0
  layers (`assets/textures/world/ground/`, 1k, graded muted and low contrast by
  `assets/source/world/ground/grade_ground.py`; tile 3-10 m) with a 200 m macro noise, noisy borders, grass / dirt
  patches, per-layer and global grade (data). Constant roughness per layer (the `_rough` maps cost 8 reads for no
  visible gain). `map.terrain.enabled: false` brings back the greybox decals.
  **Look-study options (2026-12-07; default since 2026-12-08 = `ground_c` merged into `world.json`, with the cliffs below; the old look = preset `today`, the options `ground_a` / `ground_b` stay as presets; keys all in `map.terrain`):**
  `splat.px_per_m` / `max_px` / `edge_soft_m` / `lane.soft_m` (sharper splat); `splat.track` {enabled, max_lat_m, reach_m, decal_looks}
  = a third splat picture C (`TerrainSplat.image_c`): per pixel the distance to the road's centre line, the direction away from it and
  lane / street, for lanes and the `road` decals; `road` {rut_pos_m, rut_width_m, rut_darken, rut_depth_m (bump), rut_tint, wander_m,
  wander_scale_m, break, outer_pos_m / outer_strength (second, fainter pair on lane roads), centre_width_m / centre_strength /
  centre_tint (worn centre with grass tufts), dust, dust_scale_m} = wheel ruts, worn centre and dust cut in the shader from C (it
  samples C undistorted: the border noise `edge` would turn the lines into blobs, so the presets lower `edge.distort_m`);
  `hblend` {strength, gain, noise, noise_scale_m, layer_gain} = height blend: a layer's weight is multiplied by
  exp(strength x (relative luminance x gain + noise)), so borders follow the texture (ragged road / scree edges) instead of fading;
  `meadow` {strength, scale_m, strength2, scale2_m, dry_tint, lush_tint} = dry / lush drift of the grass at two scales;
  `macro.mid_scale_m` / `mid_strength` = a third brightness scale; `detail` {texture, scale_m, strength, fade_near_m, fade_far_m} = a
  fine tiling bump normal on top of everything, faded with camera distance. The hd set is just other `layers.*.albedo / normal / scale_m`
  paths (the shader binds one sampler per layer, so sizes may differ). Cost at 0.4 m / px: splat build ~3-4 s instead of ~0.3-0.6 s on lanes_03 (gone with the bake, below), +20 MB VRAM
  (+64 MB with the hd set); GPU cost under the noise of a 3v3 match.
  Fix round (critic): `splat.euclid` + per-decal `decals.<look>.soft_m` / `round_m` (decal and scree borders measured as the true distance to the
  polygon shrunk by `round_m`: round corners, per-look softness), `edge.mask_amp / mask_sharp / mask_scale_m / mask_scale2_m` (field / mud / forest /
  village masks get a noisy, sharper ramp: ragged patches), `splat.track.chain_decals` (decals named `<stem>_<n>` are one road: centres in order,
  U-turns split) + `fillet_m` (corners of lane and chain centre lines become arcs, so ruts curve), `road.fade_near_m / fade_far_m / fade_min`
  (ruts fade with the camera distance), `width_var`, `gauge_var_m / gauge_scale_m`, `break_floor` (rut width, spacing and gaps vary),
  `antitile` {strength, scale_m, ratio, layers} (a second texture sample turned 90 degrees shows where a noise says so: breaks the repeat of
  yard / grass / field / road). Splat build with all of it: ~5.8 s on lanes_03 (headless, load ~8; ~3.2 s on a quiet machine).
  **Cliffs** (look study B308, default since 2026-12-08 = `cliffs_a` "weathered", merged into `world.json` `map.cliff`, `map.kit.cliff_rocks` and the splat `scree`; documented key by key in
  `map.cliff.cliff_note`): per-island visual height 0.75-1.35x (the sim keeps `height_m`), a notched and eroded rim that rounds over into a domed, tilted top, grass spilling
  down the face as a ragged lip, per-island rock tint / hue / texture offset, `rock2_hd` layered limestone blended with `rock_hd` by macro noise, a dirt foot (scree `dirt`, 3.2 m) and small boulders at the foot
  (`kit.cliff_rocks.groups`). The old cliffs = preset `today`, the options `cliffs_b` (terraced) and `cliffs_c` (overgrown) stay as presets.
  **Game-camera fix round (2026-12-08, B332-B334, on top of the look above):** the pale "scree" patches beside the cliff feet were the `village` yard decals at the street
  crossings (`village_w_x1/x2`), not the scree: the village layer is warmer and darker (`tint` [1, 0.9, 0.76], brightness 0.7); the `mud` decals (road verges, the blocky dark patch at the
  depot) are rounder, softer and lighter (`round_m` 3.4, `soft_m` 5, strength 0.8; the woods-floor road-edge border is untouched); the foot rocks stand against the wall (`reach_frac` 0.15, scale 1.1-1.8) instead
  of being sunk into it, where the wall's lower half showed them as dark flat shards; the cliff shader's dirt foot is a soft gradient (noise 9 m, `mix(0.45, 1, ...)`) instead of a mottle. `tests/unit/test_look_presets.gd`
  `TWEAKS` lists these keys; `today` puts the old values back. Not fixed: the pale end faces at grazing angles (no UV stretch: triplanar, the same with sharpness 8; it is pale `rock2` in full sun seen edge-on).
  **Presets** ([data README](../../data/README.md)): `--look=NAME[+NAME2]` / `PL_LOOK` merges a preset over `world.json`; the presets are diffs of the new base and
  `tests/unit/test_look_presets.gd` pins them against frozen copies of the old files.
  **Splat bake (2026-12-08, B336):** the fine splat (and picture C) takes 3-6 s to rasterise on lanes_03, so each map's splat is baked: `tools/bake_splat.sh [map_id ...]`
  (headless, default look, no presets) writes `assets/maps/splat/<map_id>.res` (`TerrainSplatBake`, a binary zstd-compressed resource, lossless: size, origin, extent, the A / B / C bytes,
  `track_on` / `track_max`; Git LFS; lanes_03 2.1 MB, all six maps 3.8 MB). `TerrainView.build` loads it when its **staleness key** matches: SHA-256 over
  `TerrainSplat.BAKE_VERSION`, the bytes of `data/maps/<id>.json` and the canonical JSON (sorted keys) of the `map.terrain.splat` config in use. A missing or stale bake (a map edit, a splat
  config change, a look preset that changes the splat, a rasteriser change) is rasterised at load as before, with one `push_warning` per map ("run tools/bake_splat.sh"; no warning when a
  `--look` preset was asked for) and `TerrainView.splat_source` = `runtime` (`baked` otherwise; `build_ms` = the time either way). A map without `data/maps/<id>.json` (a test map) has no key and is
  always rasterised. `tools/maps/gen_maps.py` bakes the maps it writes (`--no-bake` skips); **bump `TerrainSplat.BAKE_VERSION` when the rasteriser's output changes** and re-bake. Tests
  (`tests/unit/test_terrain_bake.gd`): every shipped bake is fresh; a bake of skirmish_01 / lanes_01 equals a fresh rasterise byte for byte and in `weight_at` / `lateral_at` / `away_at`; a stale key
  falls back. Exports: the `.res` files are ordinary resources; `data/maps/*.json` must be in the export (the key reads the file).
  **Measured** (2026-12-08, GTX 1080 Ti, 2560x1440, lanes_03, 3v3 bots, 2 sim minutes, `tools/perf_match.sh --desktop`, two runs each, same state hash): old look (`--look today`) 11.4 ms / 87.7 fps average,
  GPU 8.2-8.3 ms, 728 MB video memory, map load 3.8 s to the first frame (splat 0.32 s); default look 11.6-11.8 ms / 84.6-85.9 fps, GPU 8.5-8.9 ms (+0.3-0.6), 826 MB (+98 MB), map load 4.0-4.1 s
  (splat loaded from the bake 27 ms); the same default look with the bake missing: splat 3.2 s, first frame 7.1 s. The 1 % low is ~23-26 fps in both (the wave-spawn stutter B307, not the look).
- **Water**: in the same shader from the depth channel: muddy blue-green, soft shore, two scrolling ripple normals
  (own `water_normal.png`, 10 m), light foam; fords are see-through to the road bed.
- **Cliffs** (`cliff_mesh.gd`, `shaders/cliff.gdshader`, `map.cliff`): one mesh for all `terrain: cliff` obstacles,
  sides subdivided with noise seeded by obstacle id that only moves **inward** (a test checks every vertex is inside
  its footprint), triplanar rock on the sides, grass with at most `top_rock_max` rock on top.
- **Readability rule**: the ground is muted, slightly desaturated and a little darker / cooler than the units (grass
  global brightness 1.07 after the fix round, road a darker narrow brown dirt road (72 % of the lane width), village toned down) so they don't compete with tanks; an M4 in olive drab
  on grass was the check case.
- **Fair-view rule** (`fair_view.gd`, `shaders/fair_view.gdshaderinc`, `map.fair_view`): *a prop never hides a unit
  the player can see.* Fragments of tall props higher than 1.5 m that lie in front of a visible unit (closer to the
  camera) inside a 5 m circle at the unit's depth are dithered out (4x4 Bayer screen-door, soft inner half, no sorting). The unit positions are a
  global 32x1 float texture + count, updated once per frame in `duel._render` from the units the player's side sees
  (fog respected: hidden units never punch holes). Applies to cliffs, tree canopies and trunks, buildings and the HQ;
  not to the shadow pass.
- **Prop kit** (`assets/source/world/buildings/`, `nature/`, glbs in `assets/models/world/`; model notes
  [world_buildings](../models/world_buildings/README.md), [world_nature](../models/world_nature/README.md)): 28 props
  from our own headless Blender builders, one baked 2048² atlas per part (`world_buildings`, `world_nature`, CC0 Poly
  Haven / ambientCG tiling sources + our AO / grime; 16 MB VRAM each). Buildings: house_a / b / c (aspects 1.2, 1.6,
  1.0), house_ruin, barn, barn_shed, hq and depot (Body / TeamMarker / hidden Wreck), supply, repair, observation
  (600-2.4k tris). Nature: wall_stone_low / high, fence_wood_low, hedge_bocage, bridge_rail_stone (tiles),
  bridge_deck_stone, tree_oak / poplar / pine (Trunk + Canopy, crown inside the footprint circle), rock_outcrop_s / m
  / l, and clutter (telegraph_pole, crate_stack, hay_bales, fuel_drums, cart_wreck; 200-1.5k tris).
- **Hookup** (`game/view/world_kit_view.gd`, `kit_plan.gd`, `kit_prop.gd`, `shaders/prop_textured.gdshader`; keys
  `world.json` `map.kit`): per obstacle by `look`, box aspect and an obstacle-id hash (deterministic; optional view-only
  `prop` key on an obstacle forces a variant). Houses take the nearest nominal aspect (turned 90° when deeper than
  wide), 15 % become ruins; barns with aspect > 2.5 become the shed; low walls 30 % fence. **What you see is what
  blocks**: stretch props are scaled x / z / y to the exact obstacle box and `height_m`, tile props repeat
  round(length / segment) whole segments scaled to fit, trees never scale above 1; a test checks every blocking prop on
  all maps lies inside its obstacle (2 cm). Rock outcrops dress the cliff tops (inside the footprint); clutter is sparse
  (< 3 per hectare), seeded per map, never on obstacles, water, rings, lanes or seats. One MultiMesh per prop / surface
  / 120 m cell; shadows for buildings, walls, trees, rocks; visibility ranges for small props. Tall props use the
  fair-view dither material built from their atlas. HQ and depot are single nodes: Wreck on destruction, TeamMarker
  tint on capture (B113 fixed). Draw calls (Xvfb, start frame): skirmish_01 212 -> 283, lanes_01 3v3 414 -> 448,
  front_01 427 -> 432. `map.kit.enabled: false` brings the prisms back.

**lanes_03 dressing (2026-12-04, task `lanes03`, ADR 0055):** the first map dressed for a finished look with the kit as is (no new props, no global
look change): noisy 25-31-point cliff islands of 10-12 m instead of faceted tables (B259 on this map), `road` decal chains so the island streets and
flank tracks read as farm tracks, fields split into rotated plots, `village` yards at street crossings (they bring the kit clutter), a walled ruin
clearing (west) and a pond with mud banks (east), copses of 3-9 jittered trees and clumped hedgerows instead of single files and grids, a woods backdrop and tree clumps along the end edges (295 trees),
behind each HQ, a 3-segment cliff horseshoe round the heal point. The global cliff settings (`world.json map.cliff`) are unchanged; the artist's
proposal to vary them for every map is open ([BUGS](../BUGS.md)).

**Destructible scenery look (2026-12-13, task `island-villages`, [spec](destructible_scenery.md#view-2026-12-13-coder)):** the broken states are dressed from the kit as is,
no new model. A broken lone tree leaves a 0.6 m stump with a pale cut top and the same tree glb lying along the way the shell flew; a breached wall span turns into a
band of flat rubble (`rock_outcrop_s` boulders and flattened `wall_stone_low` slabs, ~0.4 m high: clearly drivable); a destroyed house or barn disappears except the
`house_ruin` glb stretched over each remnant box of the sim (they stay solid cover), with the same flat rubble on the freed footprint and a dust cloud at the moment of
collapse. Numbers: `world.json` `map.scenery` and `effects.json` `scenery_break` (estimated). The splat is not rebaked (the yard decal stays under a ruin).

**Road hierarchy and village ground (2026-12-14, island-villages round 2, view side):** ground decals `road_main` (the broad cross-map road: road layer, 2 m soft rim, a 3 m dirt
shoulder, two rut pairs), `road` (secondary: 0.9 strength, one rut pair), `street` (village: road layer + 60 % packed-gravel `village` layer, crisp edge, 1.2 m dirt kerb, no ruts: the
shader sees picture-C kind 100 and keeps 30 % of the border distortion and 35 % of the noise break-up and height blend, plus a darker kerb line), `path` (dirt, 0.8 m rim),
`yard` (gravel + 30 % mud), `garden` (field + 22 % mud). Decal options in `world.json map.terrain.splat.decals`: `merge` (a group painted as ONE maximum coverage: chained boxes
and junction pads overlap without a seam or blob), `verge`, `layer2` / `strength2`; `track.kinds` gives the picture-C kind byte (`road_main` 255, `street` 100, default 0).
`TerrainSplat.BAKE_VERSION` 3 (every bake is stale until `tools/bake_splat.sh`). Clutter (`kit.clutter`) keeps `avoid_decals` + 2 m off roads, streets and paths, yard life
stands only in a `yard` decal along its edge (0.8-3 m in); house / village clutter lost the cart wrecks and fuel drums. `fence` look = `fence_wood_low` tiles (breakable: contact),
broken planks from the same piece. Village kit r2 drop-in: `VillageKit` merges `data/view/village_kit.json` (when present) into the kit; a forced `prop` that is not delivered
falls back to the look's rule; a prop with `front_axis: "+Z"` is oriented by the map's `heading_deg` (facade opposite to the box forward axis), the old glbs by `fit_box`
(their real facade is +Z too, see the finding in the status file: `fit_box` puts it away from the map centre); a house with manifest `broken.xn` / `broken.xp` swaps in place for the
broken glb on the remnant's side, a wall for its `broken` tile; without them the wall-run ruin / rubble band stays. Look tools: `tools/roads_look.gd`.

### Forest blocks and trees at real size (2026-12-08)

View half of [ADR 0062](../decisions/0062-front-line-pillboxes-structure-scaling-lanes03-v2.md) (lanes_03 v2; sim half: [progression as built](progression.md#lanes_03-v2-front-line-and-structure-scaling-2026-12-08)).
Data keys: [data/README](../../data/README.md) (`world.json`, `minimap.json`, `hud.json`, `effects.json`, `audio.json`). Tests: `tests/unit/test_forest_view.gd`,
`test_front_line_view.gd`.

- **`forest` look.** A forest block is a few convex `high` polygons (10 m) that share edges. `ForestPlan` (pure, hash-seeded by the map id and the lattice cell,
  no runtime rng) puts the trees: a **global** jittered lattice (`spacing_m` 5, jitter 1.3) inside every part, so two parts that share an edge are one wood (a tree is
  placed by whichever part contains it, nothing twice); a **wall row** (`edge_spacing_m` 3.4) along every edge that borders open
  ground, each tree **a canopy half-width inside the edge** (`canopy_reach_m.<prop>` x its scale, [method ForestPlan.wall_depth]: oak 2.4, pine 2.1, poplar 1.5 m, +- 0.25
  m) so the canopy ends at the polygon (the hit box) and the trunk stands inside it (critic round 1: with the trunk 1.2 m in, the canopy reached 3-8 m over the grass), none where another forest part lies against the edge (a probe 0.6 m outside the edge lies in another part); the lattice keeps `edge_band_m` 3.4 from the
  wall row; trees at least `min_gap_m` 1.8 apart across the whole map. `KitPlan.forest_items` turns them into kit items (`tree_oak` / `tree_poplar` / `tree_pine` by
  hash, scale 0.8-1.0, so never above the 10 m obstacle), role `forest`; `WorldKitView` draws them like every kit tree (MultiMesh per prop part and 120 m cell,
  shadows on, fair-view fade). A part without a kit tree (kit off) gets greybox cones of `map.tree.fixed` (`MapView._build_forest`). Under every forest part the splat
  paints the **forest floor** (`splat.obstacle_decals.forest`, the polygon grown 1 m so the parts leave no seam, soft rim 2 m; `TerrainSplat.BAKE_VERSION` 2: every
  shipped bake is stale until `tools/bake_splat.sh` is run). The minimap draws a forest part as a polygon in the wood colour.
- **Trees at real size.** `kit.looks.tree.scale_from: "fixed"`: a lone tree takes the kit's own scale (0.9-1.0 by hash), whatever the box, so the 2 x 2 m hit box is
  the trunk and the canopy (r 2.75 m) overhangs; the greybox draws the cones of `map.tree.fixed` (9 m, trunk 0.5, canopy 2.4). The old rule (scale to the footprint)
  stays selectable (`scale_from` absent).
- **Rock outcrops** are `terrain: cliff` and use the cliff mesh; the inset limit (`inset_inner_frac` 0.4 of the inner radius) keeps a 4.5 m wide capsule from
  folding. Round 2 (critic): `map.cliff.corner_round_m` (4) rounds every polygon
  corner that turns more than `corner_round_min_turn_deg` (40): a fillet of that radius (tangent T = R tan(turn / 2), at most 0.45 of the edge) as extra inset on
  the columns near the corner, with five columns over the rounded part (`CliffMesh.column_ts`) and the corner normals welded. Inward only, so the mesh stays inside the
  hit box (`tests/unit/test_cliff_corner_round.gd`); not part of the look presets. **Limit:** the inset cap (0.75 of the inner radius) keeps the effect small on a 4.5 m
  wide rock, and the flat end the critic pointed at is by design the *base* of a `rock_street_*` finger, which stands 0.3 m off the island wall it grows from
  (`lanes_03.py` `place_outcrops`): rounding that corner only opens a notch against the wall. Open (BUGS): let the base overlap into the wall, or emit the base with a
  fillet and a wall-flush plug, so no sliced face shows; and the faint streaks on a grass cap's rim (the cliff shader's top projection on the shoulder) are not fixed.
- **Locked depot.** `ObjectiveView.set_depot_lock` (the duel passes `DepotState.locked` / `gates_alive` every frame it changes): a dashed chain ring just outside the depot
  ring in a light, team-neutral colour over a dark underlay, a flat padlock on the ring centre (the depot prop of lanes_03 stands off it) and **under the padlock, inside the ring,
  the label "LOCKED (2)"** (round 2: it sat between the pillbox ring and the depot ring and read as the pillbox's caption; the depot keeps its name on the ring's north edge). The minimap draws a small padlock
  above the depot icon, the front pillboxes as bigger squares with a light outline, and a thin line from each living gate to the depot while it is locked.
  `MatchHud` toasts "Depot locked: destroy the front pillboxes (2 left)" (the `capture_progress` event with state `locked` names the own tank among the blockers; at
  most every 5 s) and "Depot E is open: capture it" (`depot_lock` unlocked, only for the team that attacks it).
- **Structure steps.** A structure that stepped up (`UnitState.step` > 0) shows its roman numeral on a small framed dark plate (15 px, `unit_bar.step_*`) right of its HP
  bar (the bar is the new max hp; an undamaged one only while the camera is at least `step_min_px_per_m` 1.0 close) and in the world label of its ring ("Front pillbox II",
  `ObjectiveView.set_step`). The aim readout puts the same title above its rows, but only when the aim line ends on an *enemy* structure, so an own pillbox shows its step in
  the world label and on the plate. Pillbox and bunker names are 34 px (`objective.kinds.bunker.font_size`), opaque, with the dark label outline. On
  `structure_stepped` a warm flash shows over the structure where the team sees it and the shipped `reload_done` cue plays once at the nearest one (no new asset).
- **Perf (2026-12-08, GTX 1080 Ti, 3440x1440, no vsync, 3v3 bots, seed 1, 1 sim minute, machine load about 1-2), live v2 lanes_03 (540 obstacles, 6551 forest view trees at
  5 m spacing + 61 lone trees, 85 cliffs) vs the proposal's old lanes_03 (350 obstacles, 295 lone trees):** old 66.4 fps (1 % low 21.9), 11.7 ms GPU, 614 draw calls,
  1212 objects; new 50.2 fps (15.8), 13.95 ms GPU (+20 %), 1077 draw calls, 1602 objects. The loss was CPU, not the trees: `WaveBrain._move_all` 5.4 vs 3.4 ms per call
  (`Collision.unit_hull_clear` ran a SAT call and a Dictionary per obstacle, 540 times per look-ahead sample). With the box test inlined (same answers, same state hash)
  the new map runs at 53.3 fps (16.5), `m.wave_brain` 6.5 -> 1.5 ms per tick (headless 3v3: 12.6 -> 7.2 ms per tick, old map 8.1). What is left over the old map: the duel
  bots' `d.think` (3.5 vs 2.2 ms per tick: `BotNav.point_free` / `first_block` / `probe3` and `_cover_spots` scan every obstacle) and `r.ring_fog` (2.2 vs 1.4 ms per frame:
  more fog rays round the many forest corners).

## UI polish rules (HUD round 2, 2026-12-02)

Learned in the pixel-polish round of the Faction skins ([ADR 0048](../decisions/0048-hud-round-2-minimal-plates-alt-overlay-leashed-aim.md),
[controls_camera as built](controls_camera.md#as-built)). Every HUD part follows them; a new one is checked against them.

The canvas is laid out at 1920x1080 and stretched, so at 2560x1440 and 3440x1440 one canvas unit is 4/3 screen pixels: sizes that were whole pixels at 1080 become fractions (41 x 40 plates, 8 px bars on odd interiors, dash rows with a stub, soft bracket ends). Rules:
1. **Snap in screen pixels, not in canvas units.** `UiPixels.scale_of(node)` = screen px per canvas unit (a window under half the base size counts as 1, so headless tests work in canvas units). Every panel, plate, bar and emblem rectangle has both edges on whole screen pixels (`UiPixels.snap_rect`; `HudPart.box()` does it for every panel); strokes are whole pixels wide, at least 1 (`UiPixels.stroke`).
2. **A centred glyph or emblem sits on an odd square of whole pixels** (`UiPixels.odd`, `odd_square`): it has a middle pixel, so it is exactly symmetric. Arms / bars of a cross are odd too.
3. **Text is centred by CAP height, not by the font box.** Each font role has `cap` (cap height / size, measured from the font file, in `hud_themes.json` `fonts.<role>.cap`: Oswald 0.81, Allerta Stencil 0.72, Stardos Stencil 0.70). `UiPixels.cap_baseline` rounds the cap height to whole pixels and puts its top on a whole pixel; `HudPart.put_centred` / `baseline_for` use it. Row of text and numbers on one line share ONE baseline and one size.
4. **Repeating decoration is drawn from code, never stretched from a texture.** Dash row: whole dashes, floored count, integer pitch, the remainder shared by both ends (an odd pixel widens the middle dash / gap): `PanelDecor.dash_layout`. Corner brackets: `PanelDecor.bracket_rects`. Round plates and discs: antialiased `draw_circle`; a shadow or rim is derived from the same shape, never a rectangle behind a rounded plate.
5. **Test the geometry as numbers** (`tests/unit/test_ui_pixels.gd`) and look at 1080, 1440 and 3440x1440 crops at 200 %; a mirror-difference of the emblem crop must be 0.
6. **Emblems are geometry, never a hand-drawn bitmap**: the Balkenkreuz is plain odd-width rectangles, the star an antialiased
   polygon, both built in code (`TankCluster._draw_emblem`) on an odd square plate with equal borders, centred on the middle pixel.

### Super wave paint (2026-12-03, ADR 0052)

Super wave units ([progression Super waves](progression.md)) are told apart in the 3D view by **paint, not by a ring**
(the gold ground ring of `MatchHud` is gone; the minimap lane highlight, the SUPER tag and the minimap super dot stay).

- **Paint:** a second albedo on the same atlas and UVs (same eight glbs, normal / ORM unchanged). German: Olivgrün base
  with Rotbraun + Dunkelgelb patches; US: a 12 % darker olive drab with large earth-brown (#7a5a3c) + black blobs, one
  patch layout per vehicle (critic round 2: ready for David; leftovers B270-B272). A plain base-colour margin of 1.5
  plate widths round each team plate on both sides. Wheels and `Wreck` keep the base paint. Builder, commands and checks: [assets/source/units/README.md](../../assets/source/units/README.md) "Super wave
  paint". Files: `assets/textures/units/units_{de,us}/units_{de,us}_super_body.tres` (+ `_super_albedo.png`).
- **Wiring:** `UnitView._apply_super_paint` (once, in `setup`: `UnitState.super_wave` is fixed at the wave's spawn tick).
  Every `MeshInstance3D` surface whose active material's `resource_name` is a key of `data/view/models.json` `super_paint`
  gets the mapped material as a shared surface override (the body is never tinted, so it is not copied). The team plate
  (tinted copy) and the half-track tracks (scrolled copy) are not in the map and stay as they are. Test:
  `tests/unit/test_super_paint.gd`.

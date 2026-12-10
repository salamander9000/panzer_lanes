# Wave vehicle miniatures
- Date: 2026-11-30
- Made by: gpt-artist for wave-units
- What: eight own scripted GLBs; round 2 for final independent critique
- Source / licence: own work; reference photographs and blueprint previews are local only
- Status: pending David

From the repository root:

```sh
/data/hotf/tools/blender.sh -b --factory-startup --python-exit-code 1 -P assets/source/units/build_units.py
# second fresh build: append -- --out /data/art/work/panzer_lanes/wave_units/round2/build2
godot --headless --path . --import
godot --headless --path . --script res://assets/source/units/check_units.gd
/data/hotf/tools/blender.sh -b --factory-startup -P assets/source/units/render_units.py
python3 assets/source/units/compose_review.py
```

Only `specs/*.json`, this builder, the existing tank helper modules and the shared palette/track PNGs are needed to rebuild the GLBs. No third-party models or image dependencies. Meshes made with `build_tank.Node`, `finalize`, `Palette`, M4's canonical ordering and sorted bevels, Pz IV's loft, track UV and GLB helpers. The builder reads the tank palette and track images, never runs the tank builds. Units import onto the existing `tank_palette.tres` and `tank_track.tres`.

## Modelling and audit

The sheet links in the eight model READMEs refer to **public previews of orthographic drawings**, not measurements taken from surviving hulls. Drawings/photos, including licence-unknown previews, are for proportion reference only and must not be published. Local sources: `/data/art/cache/wave_units/`; tool logs, overlays and R1 copies: `/data/art/work/panzer_lanes/wave_units/`. `reference_planes.py` creates an aligned Blender workspace per ID, with an actual textured mesh plane for each view: top on z=-0.01, side x=1.6, front y=-4. The `views` entries in each spec record source sheet id, crop pixel rectangle, crop-local origin and separate px/m. These register drawing body endpoints to an **approximate art-scale** envelope and tire contact to ground; they are not metrology of tracks, weapons or operators. Coordinates are authored in metres: plan extent first, add side height stations and wheel centres, then use the front to set transverse shoulders and width. `sections` rows run nose to tail: `[longitudinal_y, lower_halfwidth, lower_z, shoulder_halfwidth, shoulder_z, top_halfwidth, top_z]`. `bay`, turret polygon, axes and deck/cab coordinates share that frame. Shared chassis functions for each half-track pair; different weapon furniture. Interior details, stencils and wheel/tread relief are simplified. No operator, internal mechanisms or functional weapon parts.

To repeat the drawing check with cached reference cuts installed:

```sh
/data/hotf/tools/blender.sh -b --factory-startup -P assets/source/units/reference_planes.py -- --overlay
python3 assets/source/units/overlay.py
```

This saves scratch `*_planes.blend` with the GLB and the three textured planes. The overlay projects every re-imported intact polygon except TeamMarker through the plane calibration. The red contour in `*_overlay.png` is the projected silhouette, not hand-drawn evidence. Inspect at native sheet resolution: no numerical registration accuracy is claimed. The reference setup without `--overlay` needs no GLBs. Review boards go only to `/data/panzer_lanes/review/2026-11-30_wave_units/`; individual model-only views under `design/models/<id>/` are safe to publish.

## Scene contract

Raw glTF: one named identity root with children `Body`, `TeamMarker`, `Wreck`; both root and Body carry `unit_id: string`, `footprint_m: [width,depth]` (m, excludes the moving weapon), `units: "metres"`, `origin: "footprint_center_ground"`, `front_axis: "-Z"`. Dimensions are nominal placement envelopes within the checker's 5 cm visual-detail tolerance. Blender +Y forward becomes Godot -Z. Armoured cars: Body > Turret > Gun > Muzzle. Half-tracks: Body > Gun > Muzzle. Trucks have none. `WheelsL/R` are grouped meshes, not independently spinnable wheel nodes. Half-tracks also have `TrackL/R` UV-scroll meshes and `Body.track_link_pitch_m`. Later view code must duplicate materials per instance for scroll/team colours. The marker is a separate solid default red/blue mesh, not an allegiance rule.

**Visibility:** each `.glb.import` uses `import_units.gd`; Godot 4.7 wraps the asset in an extra identity Node3D. The hook removes that redundant level, transfers metadata, preserves direct siblings and sets Wreck invisible. Live = Body and TeamMarker; destroyed = Wreck alone. Raw glTF has no portable hidden state; hide Wreck yourself in any third-party viewer. Import is not gameplay integration. Art test poses are illustrative: cars yaw ±95°, half-tracks ±14°, all elevate +13° / depress −5°. These are not weapon-operation or historical firing limits.

## R1 submission (historical)

| ID | Footprint X × Z (m) | Intact triangles | Wreck triangles |
|---|---|---:|---:|
| `gmc_cckw` | 2.35 × 6.92 | 7556 | 1480 |
| `m3_halftrack` | 2.22 × 6.18 | 7576 | 1940 |
| `m8_greyhound` | 2.54 × 5.00 | 6164 | 1172 |
| `opel_blitz` | 2.27 × 6.10 | 6040 | 1152 |
| `sdkfz222` | 2.00 × 4.80 | 6248 | 844 |
| `sdkfz251_1` | 2.10 × 5.80 | 7644 | 2596 |
| `sdkfz251_22` | 2.10 × 5.80 | 7888 | 2596 |
| `t48_gmc` | 2.22 × 6.18 | 7444 | 1940 |

Two fresh headless builds, all eight pairs byte-identical (SHA-256 and measured neutral bounds in `round1_manifest.json`). Godot checker: eight scenes, zero failures, zero warnings. No game code, balance or collision representation is implied.

## Final R2 fix round

The R1 critic identified two gun carriers whose gun was lost against the hood and two truck team marks that read as pinpricks at default scale. R2 gives the T48 the broad swept shield of sheet 75675, keeps a lighter OD shaft against drab, and moves its marker off the hood. Both 251s keep three-colour flanks but have a plain yellow bonnet/cowl; the /22 gets an olive shaft and a quiet shield. Both truck cloth patches span 0.74 × 0.70 m and conform to bow and sag. The Opel has a narrower-crowned bonnet and three broad cargo-canvas bays; the GMC retains four. The M8's forward fender corners follow the clipped plan. No new palette cells, reference images, gameplay changes or different camera. No change in the nominal footprints, gun pivot or muzzle transforms, and no changes to wrecks. The 222 and M3A1 GLBs exactly match R1.

| ID | Placement W × D (m) | Measured live W × D × H (m) | Live tris | Wreck tris |
|---|---|---|---:|---:|
| `gmc_cckw` | 2.35 × 6.92 | 2.359 × 6.920 × 2.976 | 7560 | 1480 |
| `m3_halftrack` | 2.22 × 6.18 | 2.250 × 6.180 × 2.752 | 7576 | 1940 |
| `m8_greyhound` | 2.54 × 5.00 | 2.536 × 4.950 × 1.969 | 6204 | 1172 |
| `opel_blitz` | 2.27 × 6.10 | 2.279 × 6.100 × 2.876 | 5892 | 1152 |
| `sdkfz222` | 2.00 × 4.80 | 2.015 × 4.720 × 2.100 | 6248 | 844 |
| `sdkfz251_1` | 2.10 × 5.80 | 2.108 × 5.822 × 2.039 | 7644 | 2596 |
| `sdkfz251_22` | 2.10 × 5.80 | 2.108 × 5.822 × 2.139 | 7888 | 2596 |
| `t48_gmc` | 2.22 × 6.18 | 2.250 × 6.180 × 2.284 | 7492 | 1940 |

All eight pairs byte-identical, hashes and neutral AABBs in `round2_manifest.json`, previous builds retained in `round1_manifest.json`. `--import` then `check_units.gd`: **8 assets, 0 failures, 0 warnings**. R2 audit in `/data/art/work/panzer_lanes/wave_units/round2/`, including both SHA lines per GLB, checker and import logs, overlays, marked-up and unlabelled crops. `05_native_wave_comparison.png` in the central review directory compares R1/R2 native pixels for the carriers and supply vehicles (supplementary only; the four main sheets retain their R1 dimensions and cameras). One geometry/material pass completed; remaining issues go to review, not another builder iteration.

Native crop check: largest contiguous red/blue patch (4-connected, R−G and R−B >22 for red; B−G and B−R >16 for blue) grows from 5×5 px to 16×13 px on the Blitz and from 5×4 px to 16×13 px on the CCKW. These are axis-aligned pixel bounds for this angle/light, not a guarantee on other terrain. The T48 shield is a much broader V in plan; its lighter shaft is still less pronounced against olive paint than the German gun is against yellow. The import hook clears each hoisted child owner before reparenting and restores it afterwards; all eight scenes reimported without warnings.

## Fresh final critic

Two independent fresh GPT critic sessions, one intervening geometry/material fix round. All eight ready to show
David; historical types and palette/bevel-highlight style match the tanks. The T48 has a caveat: its widened shield
distinguishes it from the M3A1 at native size, but the barrel takes a second look. Check unlabelled identification in
a moving wave and its recessed marker from both headings after integration. Minor leftovers: generic wreck-family
identity, regular truck canvas folds, M8 rear corners/turret facets. Recorded in design/BUGS.md B095-B096.
Critic reports (scratch): `/data/art/work/panzer_lanes/wave_units/critic_round1.md` and `critic_round2.md`.
No further geometry round recommended. This is camera-matched render evidence, not a live gameplay test.

## Texture bake (2026-12-03, task map-assets)

The eight units and the four structures take the tanks' baked look (ADR 0039, `design/process/TEXTURE_GUIDE.md`) through
`assets/source/tanks/texture_bake.py` **used as a library, unchanged**: `bake/bake_group.py` imports it, runs its unwrap,
Cycles passes, edge points, composite and export, and adds only what a group of small glbs needs. One 2048² atlas per
group: `units_us` (gmc_cckw, m3_halftrack, m8_greyhound, t48_gmc; olive drab as the US tanks), `units_de` (opel_blitz,
sdkfz222, sdkfz251_1, sdkfz251_22; Dunkelgelb + the builder's ger_late patches re-toned as the German tanks) and
`structures` (config in `assets/source/structures/bake/structures.json`).

```bash
# bake (GPU, ~7-11 min per group on a busy GPU: Cycles 3.5-8 min + composite ~2 min); the input cache is filled first
flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/units/bake/bake_group.py -- --group units_us \
    > /data/art/work/panzer_lanes/map_assets/units/logs/bake_units_us.log 2>&1        # also units_de, structures
#   --reuse-bake: cached passes, composite + post + export only (~3 min, no GPU); --no-export; --input-only; --rebuild-input
python3 assets/source/units/bake/write_imports.py      # PNG import settings (as tools/tank_texture_imports.sh) + glb material maps
godot --headless --path . --import
godot --headless --path . --script res://assets/source/units/check_baked.gd     # materials, UVs, marker tint, VRAM
godot --headless --path . --script res://assets/source/units/check_units.gd
godot --headless --path . --script res://assets/source/structures/check_structures.gd
# look shots in the game light (real GPU, in the lock): before / after rows, close-ups, wrecks, team colours
flock /tmp/opencode/pl-bake.lock env PL_DISPLAY=desktop tools/godot.sh --path . --resolution 1280x720 --windowed \
    res://assets/source/units/look_units.tscn -- --items=tank:pz4g,unit:sdkfz222:t1,struct:pillbox:w --view=game --out=/abs/out.png
```

What the group bake does beyond a tank bake:

- **Inputs**: the builder glbs, cached in `/data/art/work/panzer_lanes/map_assets/<group>/input/` (copied while
  `assets/models` holds unbaked ones; a baked model without a cache copy runs `build_units.py` / `build_structures.py
  -- --out <cache>`). Any builder rerun needs a re-bake (the atlas follows the geometry).
- **Several roots in one atlas**: objects are renamed `<node>_<k>` while baking (node names repeat) and back to the
  contract names for the export, one glb at a time. The repeated `tank_palette` / `tank_track` materials are unified.
- **AO per asset**: each asset's live set (body, kept marker, tracks) and its `Wreck` are separate AO configurations
  (they overlap in space). `Wreck` gets half the texel density (`unwrap.density`).
- **Team marker**: `TeamMarker` stays out of the atlas and is exported on a plain white material `team_marker`
  (`keep_material`), mapped by the `.glb.import` to the shared `res://assets/textures/team_marker.tres` (white
  StandardMaterial3D). `unit_view.gd` (`ViewUtil.set_tint`) and `map_view.gd set_structure_team` replace its albedo with
  the team colour, so the plate shows the true colour (round 1 multiplied the tint into the red / blue palette cell: dark
  plum / navy for the non-default side). Plate size per spec `marker_size` [x, y] m (default 0.30 × 0.21; M8 0.60 × 0.30,
  222 0.50 × 0.30, 251s 0.42 × 0.30, M3 / T48 0.40 × 0.30; trucks keep their canvas panel). Half-track tracks keep
  `tank_track.tres` (scroll). No game code change: the `.glb.import` maps `<group>_body` and `team_marker`.
- **Post pass** (numpy, after the tank composite): the wreck burn (char, ash on top, sparse rust; `wreck`) and, for the
  structures, the surface rules (`materials`: concrete, hessian, rusty steel; below). No markings from specs: the units keep
  their builder stencil geometry (crosses, stars), the marking weather does not apply to them.
- **Structures palette**: their glbs embed their own 512 px palette (tank palette + `palette_additions.json` at cells
  26-28, where the tank palette has since put the UK cells); the bake reads that image and rebuilds the swatch table.

Output: `assets/textures/<category>/<group>/<group>_{albedo,normal,orm}.png` + `<group>_body.tres` (shader
`tank_baked.gdshader`); every glb rewritten in place (TEXCOORD_0 atlas, TEXCOORD_1 palette UV, 512 px preview). VRAM:
16 MB per group (3 maps × 5.33 MB), 48 MB for all three. Draw calls unchanged (one body material + marker + tracks).
Texel density: units_us 70 px/m, units_de 76 px/m, structures 75 px/m (the game camera needs ~30-40). Triangles
unchanged (`check_units` / `check_structures` counts identical to the R2 tables). Camo option: not shipped (the composite
writes one, it stays in the work folder).

### Critique log (texture bake)

- **Round 1** (critic `/data/art/work/panzer_lanes/map_assets/critic_units_round1.md`): identity kept on all 12, style
  mostly in the tank family. S3: the runtime team tint multiplied into the red / blue marker cell (US as red = dark plum,
  German as blue = dark navy, ~5 px). S4: US olive drab yellower / darker than the baked m4_75 hull.
- **Fix round** (2026-12-03): marker on the shared white `team_marker.tres` (units and structures), plates enlarged
  (`marker_size`, builder rerun: only `TeamMarker` meshes changed, all other nodes byte-identical); US olive drab tone
  (88,86,47) / dark (62,61,34) in `bake/units_us.json`. Composite re-run on the cached Cycles passes (`--reuse-bake`; the
  passes were baked with the smaller plates, the AO difference under the plate is not visible). Left for the backlog
  (critic rows): canvas dark rectangles on the trucks, unit wreck colour family (cool grey vs the tanks' warm char),
  hedgehog rust strength, marker size at far zoom; taste for David: rust strength, chalky edge lines on the 222 / 251,
  olive GMC canvas, wreck colour family.

## Super wave paint (2026-12-03, ADR 0052)

Super wave units (ADR 0042) differ by paint, not by a ring: a **second albedo** on the same atlas, same eight glbs.
`bake/units_de_super.json` / `bake/units_us_super.json` (`variant_of` the base group) repaint the base group's cached
Cycles passes with texture_bake's camo option (`kind: patches`, world-space fbm blobs; `cover` = share of the
paintable texels, turned into the noise threshold): German **Olivgrün base with Rotbraun + Dunkelgelb patches** (the
late-1944 factory scheme), US **olive drab with earth brown + black patches** (FM 5-20 disruptive pattern, ETO 1944).
Round 2 (critic round 1): US OD base darkened 12 %, earth brown lighter and redder (#7a5a3c), large hard black blobs,
~55 % of the top faces patched, the dark bed floors (`olive_drab_dark`) remapped to the base so the patches reach
them, each vehicle its own layout (`asset_shift`: the assets overlap at the bake placement); both sides keep a plain
base margin of 1.5 plate widths round the TeamMarker plate (`plate_margin`, a second composite without patches
blended in), so a red plate never sits on a brown patch.
Wheels and `Wreck` keep the base paint, so the wreck texels equal the base atlas. Normal / ORM, UVs, glbs and the base
atlases are untouched; the run first recomposites the base paint and stops unless it equals the shipped albedo (max
diff 0) and the unwrap equals the cached one. Run time ~3-4 min per side (three composites: check, paint, plate margin). Output: `<group>_super_albedo.png` + `<group>_super_body.tres` (the
base material with that albedo) in the base group's texture folder; +5.3 MB VRAM per side.

```bash
# no GPU, ~2.5 min per side; needs the base group's bake cache (/data/art/work/panzer_lanes/map_assets/<group>/)
flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/units/bake/bake_group.py -- --group units_de_super
#   --candidates all|<names>: the other candidates to <work>/units_de_super/cand_<name>_albedo.png; --coverage-only
python3 assets/source/units/bake/write_imports.py units_de_super units_us_super
godot --headless --path . --import
# look: flag s = the shipped super material, s<k> = a candidate albedo (--super_albedo_<group>_<k>=/abs.png)
flock /tmp/opencode/pl-bake.lock env PL_DISPLAY=desktop tools/godot.sh --path . --resolution 1280x720 --windowed \
    res://assets/source/units/look_units.tscn -- --items=unit:sdkfz222:t1,unit:sdkfz222:t1:s --view=game --out=/abs/out.png
```

Game wiring: on a super unit, every surface whose material is `units_de_body` / `units_us_body` gets
`units_de_super_body.tres` / `units_us_super_body.tres` (surface override; `Wreck` may be swapped too, its texels are
identical). Candidates and choice: `/data/panzer_lanes/review/feedback_2026-12-03/02-04_super_paint_*`.

## ADR 0063 wave roles: eight more units (2026-12-10, task wave-models)

Kübelwagen, Willys jeep, Sd.Kfz. 251/17, M15A1, Sd.Kfz. 251/9, M3 75 mm HMC (T30), Panzerwerfer 42 "Maultier" and a
rocket CCKW (designed T27-type rack) replace the stand-ins. References, real vs designed parts, measurements, rounds and
leftovers: `design/models/<id>/README.md`.

- **Builder:** a spec with `"module": "wave2_de"` / `"wave2_us"` is built by that module's `build(B, nodes, s, h)` (h =
  `build_units`, whose helpers it calls; `h.halftrack(..., weapon=False)` = the 251 / M3 chassis without weapon);
  `"side"` sets the paint side; marker, wreck, finalize, Muzzle and export stay in `build_units.build`. The eight older
  specs build byte-identical. **Always** `-- --only <ids> --out <scratch>`: a full run would write unbaked glbs over the
  baked ones in `assets/models/units/`.
- **Bake:** groups `units_de2` / `units_us2` (+ `_super`), configs copied from `units_de` / `units_us`; `units_us2` keeps
  `olive_drab_worn` as a pale weapon tone (130/124/88) for the read from above. The base `<group>_body.tres` is not
  written by the bake (made by hand from the `units_de` / `units_us` one; B-row). `check_units.gd` (16 assets) and
  `check_baked.gd` (4 unit groups) list them.
- **Renders / overlays:** `render_wave2_de.py`, `overlay_wave2_de.py`, `render_wave2_us.py`, `overlay_wave2_us.py`,
  `compose_wave2_us.py` (scratch output under `/data/art/work/panzer_lanes/wave_models/`).
- **Critic:** two rounds per side (critic R1 fix round for 251/17, 251/9, jeep, T30, rocket CCKW; R2 all eight ready for
  David). At far zoom 251/17 vs 251/22 and T30 vs T48 stay close (geometry cannot fix it).

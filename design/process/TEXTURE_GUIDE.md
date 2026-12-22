# Texture guide: baking a tank family

Short, practical: how a finished builder model becomes the baked, painted, weathered tank of
[ADR 0039](../decisions/0039-baked-tank-textures.md) (look approved for rollout: [APPROVALS](../APPROVALS.md) A25).
Building the model itself is in `MODEL_GUIDE.md` (next to this file); the full pipeline reference (unwrap, passes,
composite) is [assets/source/tanks/README.md "Texture bake"](../../assets/source/tanks/README.md#texture-bake); the look
in words is [art_style "Texture bake"](../specs/art_style.md#texture-bake-2026-12-01). This guide does not repeat them.

Marks: **(not run)** = command not run while writing this guide (2026-12-02); the rest was run in the texture rollout
(2026-12-02).

## 1. What the bake is

`assets/source/tanks/texture_bake.py` (headless Blender 5.3, Cycles on the GPU, fixed seed) reads the builder's
`<id>.glb` + `<id>_variants.glb` together, unwraps every body mesh into **one 2048² atlas per family** (base, guns,
turrets, hulls, kits, conversions), bakes AO / cavity / position / normal / palette-UV / vertex-colour passes and
composites paint, markings and weathering in numpy. Output: 4 PNGs + both glbs rewritten in place. Builders and specs
are never edited by it. Tracks keep `tank_track` (scrolling `track.png`); they are not baked.

## 2. Bake recipe, fresh checkout

Before you start:

- [ ] Blender 5.3 on PATH (`blender --version` -> `Blender 5.3.0`, `/usr/local/bin/blender`).
- [ ] `assets/models/tanks/<id>.glb` (+ `<id>_variants.glb`) exist (Git LFS pulled), built by the tank's builder.
- [ ] Inputs in git: `assets/source/tanks/palette.json`, `assets/textures/tanks/palette.png`, `specs/<id>.json`
      (+ `_variants.json`; markings come from there), `bake/defaults.json`, optional `bake/<id>.json`, the three CC0
      grime layers in `assets/textures/tanks/detail/` (bake input only; `.gdignore`, the game never loads them).
- [ ] GPU access goes through the shared lock: a bake with `--gpu-lock`, a light preview with `tools/gpu_preview.sh` ([GPU lock](#gpu-lock-bakes-and-previews)). One bake at a time.

```bash
# 0. Input. The bake needs the UNBAKED builder glbs; it keeps them in
#    /data/art/work/panzer_lanes/tank_texture/<id>/input/ (copied from assets/models while those are unbaked). A baked
#    glb with no cached input (fresh checkout) makes the bake run the tank's builder itself
#    (build_<id>.py -- --spec specs/<id>.json [--variants specs/<id>_variants.json], 2-5 s per glb) into the cache,
#    never into assets/models; a deviating builder: `builder` in bake/<id>.json. Prepare only, no GPU: add
#    --input-only. Force a fresh input: add --rebuild-input. A rebuild matches the old input except the palette PNG
#    Blender re-encodes inside the glb (same pixels, ~76 bytes).                                    (run: pz2, stuart, pz4g, m4_75)

# 1. Bake: GPU ~4-6 min per family (Cycles ~2.2-3.6 min + composite ~2 min); wall time 11-24 min with the shared
#    lock and a loaded GPU. --gpu-lock holds the lock for the Cycles part only: no outer flock.
nice -n 10 blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank <id> --gpu-lock \
    > /data/art/work/panzer_lanes/<topic>/<id>/bake.log 2>&1
#    look tuning after a first bake: --reuse-bake (cached passes, composite + export only, ~2-3 min)
#    textures only, glbs untouched: --no-export;  no GPU: --device CPU (same maps within a few 1/255)

# 2. Godot import settings for the 4 PNGs (rewrites the [params] of their .import files), then import
tools/tank_texture_imports.sh <id>
godot --headless --path . --import

# 3. Materials, first bake of a family only
#    copy assets/textures/tanks/pz4g/pz4g_body.tres      -> assets/textures/tanks/<id>/<id>_body.tres
#         assets/textures/tanks/pz4g/pz4g_body_camo.tres -> assets/textures/tanks/<id>/<id>_body_camo.tres
#    (texture paths -> the <id> PNGs), then map material "<id>_body" -> res://assets/textures/tanks/<id>/<id>_body.tres
#    in BOTH assets/models/tanks/<id>.glb.import and <id>_variants.glb.import (`_subresources` "materials",
#    use_external path + fallback_path exactly as pz4g.glb.import; keep meshes/ensure_tangents=true). Re-import.

# 4. Checks: section 5 (check_textures / check_variants / check_weathering were run for pz4g, m4_75, pz2)
```

### GPU lock: bakes and previews

Every GPU Blender job uses the same lock file, `/tmp/opencode/pl-bake.lock`. Keep CPU-only preparation and post-processing
outside it; independent CPU jobs go to the offload server ([AGENTS](../../AGENTS.md#cpu-offload-server)).

| Job | Command |
|---|---|
| Tank bake | `nice -n 10 blender ... texture_bake.py -- --tank <id> --gpu-lock` |
| Look tuning | the same with `--reuse-bake --gpu-lock`: takes the lock only if the cache can't be used |
| Lightweight preview, Cycles or EEVEE: tanks, units, structures and bunkers, props, world | `tools/gpu_preview.sh -- nice -n 10 blender ...` (at most two at once) |
| Heavy, high-VRAM or **unknown size** render, other bakes (`bake_group.py`, world bakes) | `flock /tmp/opencode/pl-bake.lock nice -n 10 blender ...` |

- **Replace** the outer `flock`, don't combine: `gpu_preview.sh -- flock <lock> ...` deadlocks. An outer `flock` around a
  `--gpu-lock` bake is detected and works, but holds the lock through the CPU part too.
- A second preview starts only with 4 GiB free after what the first is still expected to take (2 GiB each; `--reserve-mib N`
  for a bigger one). A first preview needs 2 GiB, a `--gpu-lock` bake 4 GiB. Change that with
  `--gpu-min-free-mib N` or `PL_GPU_BAKE_MIN_FREE_MIB`: only light tanks are measured (pz2, gx_al_light5: 1.2 GiB peak), so keep
  4096 or more for heavies until one is measured (`gpu_who.py`). ComfyUI,
  a desktop Godot and any render started without the lock (EEVEE too, even with `--device CPU`) still use the memory. `--serial`
  keeps other previews out, not those. A task's own `heavy.lock` is not the GPU lock: put `tools/gpu_preview.sh --` inside it.
- `python3 tools/gpu_who.py [seconds]` lists the processes with VRAM (script name and tank id only, no other arguments) and whether they hold the lock (read-only).
- Queued bakes are not overtaken by later previews. Parallel jobs need their own output files, bakes of one tank their own `--work`.
- **Exit codes:** 75 = too little free VRAM, nothing ran; 86 = out of GPU memory, don't use the output (Blender itself
  exits 0 then); 73 = `<work>/<id>` is in use; 64 = usage, or a `--gpu-lock` bake inside a preview.
- A bake that stops leaves `INCOMPLETE` in `<work>/<id>/bake_<size>/`, and `--reuse-bake` then bakes fully. Caches from before
  2026-12-22 have no such protection: if the old log says `out of GPU memory`, rebake without `--reuse-bake`.
- Tests (temporary lock, fake `nvidia-smi`): `python3 tools/gpu_preview_test.py`, `python3 tools/texture_bake_lock_test.py`.

Where things go:

| What | Where | Git |
|---|---|---|
| Albedo + camo albedo (sRGB), normal (OpenGL Y+), ORM (R AO, G rough, B metal) | `assets/textures/tanks/<id>/<id>_{albedo,albedo_camo,normal,orm}.png` | yes (LFS) |
| Materials (shader `tank_baked.gdshader`) | `assets/textures/tanks/<id>/<id>_body.tres`, `<id>_body_camo.tres` | yes |
| Baked glbs: TEXCOORD_0 atlas, TEXCOORD_1 old palette UV, material `<id>_body` (512 px preview embedded) | `assets/models/tanks/<id>.glb`, `<id>_variants.glb` (overwritten) | yes (LFS) |
| Cached builder input, Cycles passes (`.npy`), debug masks | `/data/art/work/panzer_lanes/tank_texture/<id>/{input,bake_2048,masks}/` | no |
| Shots, sheets, logs | `/data/art/work/panzer_lanes/<topic>/`; for David `/data/panzer_lanes/review/<topic>_<date>/` | no |

Rules:

- **Bake and glb export on one machine, in one run, from the same frozen inputs.** A bake on the offload server with the export on
  blackbird gave the Jagdmaus about 2000 faces with wrong UVs (2026-12-22): every run recomputes the unwrap, and
  it need not match an atlas baked elsewhere (likely cause). So don't finish a server `--no-export` bake with a local `--reuse-bake`. Bring back both glbs and all 4
  textures of that run together, and check that the glb UVs (TEXCOORD_0) match the baked atlas before committing;
  `check_textures.gd` only checks that they lie in 0..1.
- **Any builder rerun of a baked tank needs a re-bake** (the atlas follows the geometry). The bake is idempotent: a
  rerun on its own output gives byte-identical PNGs and glbs.
- **Never hand-edit the baked PNGs**: change `bake/<id>.json` and rebake (`--reuse-bake` is enough for paint / weather).
- The bake deletes the builder's pixel-grid marking geometry and drops zero-area triangles: `check_variants` triangle
  counts go a little down; everything else must stay identical to the run before the bake.

## 3. Per-tank config `bake/<id>.json`

`bake/defaults.json` is merged with `bake/<id>.json` (dicts merge key by key; lists and scalars replace). The defaults
cover everything: unwrap, Cycles samples (AO 48, seed 7), AO floors, grime, rust / soot, edge wear, dust / mud, film,
roughness / metal, CC0 detail layers, the German and US period tones. A tank sets only what differs.
Minimal file (US tank, cast gun shield and turret front, welded hull; the real `bake/m24.json` without its mud-band keys):

```json
{
	"_doc": "M24 + variants: m4_75 olive drab; camo option = US 1944 black over OD (as bake/m4_75.json).",
	"id": "m24",
	"camo_option": {"kind": "patches", "colours": {"a": [16, 16, 15]},
		"a": {"scale": 1.3, "threshold": [0.49, 0.497], "warp": 0.35, "seed": 5},
		"node_shift": {"Turret": [3.1, 0.0, 0.0]}},
	"cast": [{"nodes": ["Gun", "Gun_m3_75"]}, {"nodes": ["Turret", "Turret_m24"], "front_m": 0.45}],
	"edge_wear": {"edge_width": [0.004, 0.015], "worn_toward": [125, 118, 90], "worn_lift": 1.15, "worn_mix": 0.35}
}
```

| Key | What | Set it when |
|---|---|---|
| `camo_option` | second albedo `<id>_albedo_camo.png`: `spray3` (ridged bands, colours `base` / `a` / `b`) or `patches` (blobs, `a`); per band `scale` m, `threshold` [lo, hi] (narrow = hard edge, higher = less cover), `warp`, `seed`; `node_shift` offsets the noise per node so the turret pattern does not continue the hull's | always (copy `pz4g.json` German, `m4_75.json` US) |
| `cast` | list of `{nodes, z_min?, front_m?}`: cast-steel grain in the normal map | cast turrets, mantlets, cast hull fronts |
| `edge_wear` | `edge_width` [m, m], `worn_toward`, `worn_lift`, `worn_mix`, `chip_colour` | welded / flat-plate hulls: thin olive edges (m4_75); German chips `[74,52,40]` (pz4g); UK `edge_width` [0.004, 0.015], `worn_toward` [150,124,90], `worn_lift` 1.15, `worn_mix` 0.35 (the defaults gave a cream band on SCC 2) |
| `paint.tones` | sRGB per palette swatch name, replaces the palette colour | a nation the defaults don't cover (UK) |
| `paint.remap` | palette name -> name before painting (worn bands back to plain paint) | a new `*_worn` swatch |
| `base_swatch` | base paint the camo option paints over (default: the spec's `paint.base`) | the spec's base is not a palette name (UK specs say `"scheme"`) and a camo option is wanted |
| `weather.mud_z`, `splash_z`, `film.z`, `top_cut_z` | heights (m) of the mud band, splashes, dirt film, dust cut | small hulls (4.4) |
| `unwrap.density` | texel weight per node (`Kit_track_links` 0.6) | a big part nobody sees close |
| `builder` | `{script, spec, variants, args}` (paths relative to `assets/source/tanks`) if the builder isn't `build_<id>.py --spec specs/<id>.json [--variants specs/<id>_variants.json]` | no tank needs it today (all 11 families follow the pattern) |

Debug (env): `BAKE_DEBUG_MASKS=1` (every mask as PNG in `<work>/<id>/masks/`), `UNWRAP_DEBUG=1` (UV area per mesh,
largest islands), `UNWRAP_ONLY=1` (stop after the unwrap: island count, px/m).

## 4. Paint, camo, markings, weathering

### 4.1 Tones (sRGB; every paint is then graded x1.2 saturation, the game ambient greys it)

| Swatch | Palette cell (builder) | Bake tone (`paint.tones`) | Used by |
|---|---|---|---|
| `dunkelgelb` | (196,168,108) #c4a86c | (200,172,106) #c8ac6a | German base (pz2, pz3, stug3, pz4g, luchs) |
| `olivgruen` | (84,96,56) #546038 | (96,108,60) #606c3c | German camo |
| `rotbraun` | (112,64,44) #70402c | (134,78,52) #864e34 | German camo |
| `olive_drab` | (80,76,49) #504c31 | (82,82,34) #525222 | US base (stuart, m4_75, m24) |
| `olive_drab_dark` | (58,55,36) #3a3724 | (58,58,26) #3a3a1a | US details |
| `uk_scc2` / `_dark` / `_light` | (100,80,58) #64503a / (70,56,41) #463829 / (158,136,102) #9e8866 | (110,82,52) #6e5234 / (76,56,36) #4c3824 / (164,142,106) #a48e6a: no default, the same block in each British `bake/<id>.json` (matilda2, crusader, churchill) with `base_swatch: "uk_scc2"` (the UK specs say `paint.base: "scheme"`) | UK SCC 2 brown (`specs/uk_scheme.json`) |
| `soviet_green`, `british_green` | (78,92,52) #4e5c34, (88,86,60) #58563c | none yet | no baked tank yet |
| `white` / `black` | (228,226,218) / (24,24,24) | (214,211,200) #d6d3c8 / (26,26,25) #1a1a19 | markings |
| `marking_red` | (160,42,34) #a02a22 | palette | marking option |
| `rubber` / `rubber_light` | (48,46,44) / (76,74,70) | (50,48,45) #32302d / (56,54,50) #383632 | tyres |
| `exhaust_rust` | (84,70,62) #54463e | (110,60,38) #6e3c26 | mufflers (rust + soot) |

On-screen targets (game light, lit plates, `measure_screen.py`): pz4g ~(179,162,122) sat 0.32; olive drab hue ~51, sat
~0.30. A new nation's tone sits in that value / saturation family with its own hue (SCC 2: clearly brown, not olive,
not grey). Nations and teams differ by palette entries, never by a one-off colour.

### 4.2 Camo

- Default albedo = the spec's paint: German `paint.camo: ger_late_patches` (palette patches re-toned to the pure tones,
  edge sharpened to a ~5 cm feather by `paint.camo_sharpen`); US and UK plain.
- Option (`<id>_body_camo.tres`, off by default): German `spray3` as `bake/pz4g.json`; US black-over-OD `patches` as
  `bake/m4_75.json`; UK SCC 14 blue-black `patches` (28,28,30), `a` as m4_75's but `threshold` [0.455, 0.463] (needs `base_swatch`). Coverage: the m4_75 threshold 0.49 gives ~12 % of atlas texels / ~10 % of screen pixels; 0.455 about the same on screen on the British hulls (~25-30 % of the painted hull by eye). Measure it as screen pixels in a `PL_TANK_CAMO=1` game-camera shot.
- Switch per model: `"camo": true` in `data/view/models.json` (a data change: the primary agent decides);
  `PL_TANK_CAMO=1` forces it for shots. Running gear never takes camo (`paint.camo_exclude_nodes`).
- Camo must read at the game camera: value step >= ~25 % against the base on lit roofs, patches 0.8-1.5 m, dust over
  it <= 15 % (texture critic round 1). Camo default and strength are open questions for David (A25): keep the defaults.

### 4.3 Markings

- Only from the specs: `paint.markings` `crosses` / `numbers` / `stars` (`c`, `u`, `up`, `size` or `height`, `text`,
  `node`) and the variants spec's `hulls` / `turrets` / `kits` `.markings` (kits in their attach frame; base-spec
  markings on `Turret` also land on a variant turret without its own `markings`, e.g. the Luchs `Turret_l_50`); UK star kind
  in `uk_scheme.json` `mark`. Painted by signed distance (crisp at any zoom): Balkenkreuz black with white outline,
  numbers as plain strokes with an outline following the glyph (`fill` / `outline`, default black / white), five-point
  stars (`paint`, default white). Markings take 35 % of the weathering (`marking_weather`).
- On faceted cast turrets put each star inside one facet (M24: 0.34 / 0.28 m stars, a 0.4 m one crossed a facet line).
- A marking lands only on faces within ~21 deg of its plane (stars ~53 deg): no squeezed copies on chamfers, but a
  marking that straddles a bevel or a kit edge is cut there. Put it on one flat plate in the spec.
- Small islands (< 0.6 m²) in a marking region get 2x texels (`unwrap.marking_density`).
- A kit can cover a base marking (B055: turret number cut by the turret Schürzen): check every kit loadout.
- **Team plates are not baked**: the game adds the turret-roof plate from `models.json` `team_plate` (per model
  `team_plate_position_m` / `_size_m`). Nothing in a texture depends on the team.

### 4.4 Weathering

- From the defaults, every tank: baked AO / cavity floored (0.5 / 0.4; ORM.r 0.6-1) so deep pockets don't go black;
  thin broken edge wear (1-4.5 cm) and chips; dust capped ~15 % on open panels (`open_cap`), kept in recesses; light
  dried mud low (<= 40 %, `mud_opacity`) plus splashes; vertical grime / rust streaks; soot round `exhaust_rust`; slight
  sun fade; CC0 grime specks / streaks; tyres <= 30 % dust / mud.
- **Opt-in input**: the builder's vertex-alpha mask (`"paint": {"weathering": {}}` in the spec, defaults in
  `palette.json` `weathering`) adds dust / mud in the bake (`weather.mask_weight` 1.0). Without it the bake weathers
  procedurally only. All built tanks have it on; check it with `check_weathering.gd` (section 5).
- **Band height on small hulls**: the defaults suit the Pz IV / M4: `weather.mud_z` [0.5, 1.35] (full below 0.5 m,
  none above 1.35 m), `splash_z` 1.7, `film.z` [0.5, 1.7]. On a lower hull (data deck height: pz2 1.37, crusader 1.47, matilda2 1.52, pz3 / stug3 1.62 m; the stuart's 1.72 is
  about the pz4g's 1.74) that band covers almost the whole side; the builder mask is heavier too (hull alpha mean pz2 0.66 vs pz4g
  0.77). Used (texture-rollout, judged in the game-camera lineup next to the pz4g; the band ends at the fenders, below the deck):

  | Tank (deck) | `weather.mud_z` | `splash_z` | `film.z` | `top_cut_z` |
  |---|---|---|---|---|
  | pz2 (1.37), matilda2 (1.52), crusader (1.47) | [0.4, 1.0] | 1.3 | [0.4, 1.3] | [1.5, 2.05, 0.45] |
  | pz3, stug3 (1.62) | [0.4, 1.1] | 1.4 | [0.4, 1.4] | [1.55, 2.1, 0.45] |
  | stuart (1.72) | [0.45, 1.15] | 1.5 | [0.45, 1.5] | default |
  | m24 (1.52) as matilda2; luchs (1.55), churchill (1.66) as pz3 | | | | |

  Not a formula: deck / 2.0 m under-scales; lower the band only on clearly lower decks. The effect at the game camera
  is small. Specs are not edited for the bake (the British specs already have `mud_high` 1.05).

## 5. What to check, and how

| Check | Tool | Pass |
|---|---|---|
| Body material external `<id>_body.tres`, UVs in 0..1, tangents, tracks on `tank_track.tres`, `.tres` use `tank_baked.gdshader`, PNGs VRAM-compressed + mipmaps + <= 2048 px, normal flagged, VRAM, draw calls per loadout | `godot --headless --path . --script res://assets/source/tanks/check_textures.gd -- <id>` (run: pz4g, m4_75 0 failures; unbaked pz2 fails on every surface, the expected "before") | 0 failures |
| Node contract, muzzles, triangles per loadout | `... check_variants.gd -- <id>` (+ `--proposal res://assets/source/tanks/specs/<id>_variants.json`) (run: pz4g 0 failures) | same as before the bake, tris slightly lower |
| Weather mask arrived (bake input) | `... check_weathering.gd -- <id> <id>_variants` (run: pz4g, pz2) | Turret / Gun alpha ~0.85-0.95, Hull ~0.65-0.8, tracks / wheels ~0.35 |
| Lit on-screen tone | `python3 assets/source/tanks/measure_screen.py <frame.png>` (one tank, game view, `--clean`; lit values swing ~5 points with deck dust and sun angle, and dark track runs on top of a hull (Churchill) pull it ~20 down: a family check) | 4.1 targets |
| Texel density | bake log line `unwrap: N islands, density D px/m` | pz4g / m4_75 ~76-132 px/m (big families with conversions), smaller families 140-200 px/m (pz2 192, stuart 199, pz3 141, crusader 168) at 2048²; the game camera needs ~30-40 |
| fps / GPU time | `tools/perf_tanks.sh --ids=<id>,pz4g` (real GPU, ~25 s) (not run) | GPU ms within noise of before |

No script catches the rest. Look at in-game shots (section 6), close-ups as 2x crops of the native frame:

- [ ] **Seams**: paint / camo steps at island borders (bevels, turret ring, fender edges); small parts that take the camo
      as square blocks (B167: spare-wheel rack).
- [ ] **Markings**: every cross / star / number whole, not cut by a seam, bevel or kit; no stray rectangles of the old
      decal geometry (round-2 "814" fault); legible at the game camera.
- [ ] **Dark shaded sides**: shaded side toward the camera (heading 150, the game_b render): superstructure side luminance >= ~35, lower
      hull >= ~30, no black blob at default / far zoom (round-2 pz4g fault; light paints show it first).
- [ ] **Value steps** hull / turret / gun / tracks: turret separates from the hull (B036), the gun tube reads as its own
      value (light tube step on UK tanks), tracks darker than the hull, dark tyres (~50,48,45) against painted discs.
- [ ] **Mud band**: light dried mud, not a dark band; ends below deck / bins on small hulls (4.4).
- [ ] **Edges**: thin and broken, no continuous cream band (round-2 M10 fault); olive worn edges on US tanks.
- [ ] Every variant / kit / conversion textured (no flat palette part left); wreck tint and team plate still work.

## 6. Shots

The look is judged in game (Cycles `bake_look.py` renders are a hint; the light is Godot's):

```bash
PL_DISPLAY=desktop tools/godot.sh --path . --resolution 1920x1080 --windowed \
    res://assets/source/tanks/look_shots.tscn -- --tanks=<id>:0,pz4g:0,m4_75:0 --view=game --out=/abs/out.png --clean
#   --view=close|game|far, --list (loadout indices), --yaw=, --eye= --target=; PL_TANK_CAMO=1 for the camo option; --zoom=0..1, --wreck=i,j
blender -b --factory-startup -P assets/source/tanks/bake_look.py -- --tank <id> \
    --out /data/art/work/panzer_lanes/<topic>/renders --views close,rear,game100,game200                          (not run)
```

Minimum pack per family: lineup at the game camera default and far next to the baked pz4g and m4_75; before / after at
the same framing; 3/4 close-up; every variant loadout; camo option; the shaded-side heading; one wreck; one with team
plates. Which sheets critics found decisive: `/data/art/work/panzer_lanes/model-guides/sheets_notes.md` (to be folded
into the critic guide).

## 7. Budget and import settings

| Item | Number |
|---|---|
| Atlas | one 2048² per family (`bake/defaults.json` `size`); 1024 showed no difference at the game camera (100-200 px hull), only softer chips close up |
| Import (`tools/tank_texture_imports.sh`) | all: `compress/mode=2` (VRAM), `mipmaps/generate=true`, `process/size_limit=0`; albedo / camo: `compress/high_quality=true` (BC7), `channel_pack=0`; normal: `compress/normal_map=1` (BC5, Z rebuilt), `channel_pack=1`, `normal_map_invert_y=false` (bake is OpenGL Y+); ORM: BC7, `channel_pack=1` (linear) |
| glb import | `meshes/ensure_tangents=true` (normal map), `meshes/generate_lods=true` |
| VRAM per map | 5.33 MB (2048², compressed + mips; `check_textures.gd`) |
| VRAM per family | 16.0 MB (albedo + normal + ORM), 21.3 MB with the camo albedo |
| Draw calls | unchanged: 7-9 mesh surfaces per tank (one body material + tracks) |
| GPU cost | 10 tanks + 4 units, GTX 1080 Ti, 2560x1440: 4.65 ms vs 4.60 ms before |
| Shader | `tank_baked.gdshader`: albedo / normal / ORM + close-up `tank_detail.png` grain fading 12-40 m; 4 reads |
| Atlas waste | hidden faces (hull floor, turret underside) take ~10-20 % (B171, open) |

## 8. Open points

- [BUGS](../BUGS.md) B171: fresh-checkout re-bake needs the builder input (fixed by texture-rollout's builder auto-run);
  hidden faces still take atlas space. B166-B170: close-up limits of the pilot bake (flat M4 / M10 weathering,
  softened camo staircase, khaki Olivgrün on roofs, running-gear tones, small items).
- David's open A25 questions (camo default and strength, weathering per tank, Dunkelgelb hue, olive drab hue, turret
  number colour): keep the defaults until he answers; don't tune them per tank.

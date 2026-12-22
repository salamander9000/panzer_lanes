# gx_axis_light: Axis light garage pieces (Patrol hull, autocannons T1 / T3, fast scout hull)

- Date: 2026-12-15 (round 1 + fix round 2)
- Made by: modeller group `gx_axis_light`, task garage-art-complete (B382)
- What: three garage-only cosmetic pieces for the [modular garage](../../specs/modular_garage.md), **all designed by the
  game** ([ADR 0017](../../decisions/0017-reference-driven-tank-models.md) designed parts, [ADR 0065](../../decisions/0065-modular-visual-progression.md)):
  stylised, period-inspired, built from our own builder parts; not replicas of any real vehicle or weapon. No sim, data,
  roster or match change; no existing model file changed.
- Source / licence: own work (CC BY 4.0 like the other tank models, see the CREDITS line in the task report); no
  external references, drawings or meshes used.
- Status: critic round 1: patrol, ax3 and scout ready for David; ax1 fixed in round 2 (S3), waiting for the critic's look at round 2.

| Id / part | Garage slot (Axis) | Replaces | File |
|---|---|---|---|
| `gx_pz2_patrol` | hull light T1 "Panzer II Patrol" | `pz2` repeat (stand-in) | `assets/models/tanks/gx_pz2_patrol.glb` |
| `Gun_gx_ac_ax1` | gun autocannon T1 | `pz2` gun repeat ("repeat of starter") | `assets/models/tanks/gx_pz2_patrol_variants.glb` |
| `Gun_gx_ac_ax3` | gun autocannon T3 | `luchs` gun repeat ("repeat of starter") | `assets/models/tanks/gx_pz2_patrol_variants.glb` |
| `gx_ax_scout` | hull light T3 "fast scout" | `luchs` repeat (stand-in "VK 16.02 not built") | `assets/models/tanks/gx_ax_scout.glb` |

## Look at these first

Model-only renders here (Godot, game light, the real garage assembly, round 2): `before_after.png` (each replaced
stand-in, before vs after; look first), `autocannon_row.png` (starter pz2 gun -> ax1 -> luchs gun -> ax3 on the pz2),
`patrol_views.png`, `scout_views.png`. David's numbered copies: `/data/panzer_lanes/review/garage_art_complete_2026-12-15/gx_axis_light/`
(the row in `review/README.md` is the orchestrator's). Critic packs: `/data/art/work/panzer_lanes/garage_art_complete/gx_axis_light/round1/`, `round2/`.

## gx_pz2_patrol: "Panzer II Patrol" (hull light T1)

The starter `pz2` ([pz2 README](../pz2/README.md)) developed into a patrol hull. Kept from `specs/pz2.json`: running
gear (five swing-arm wheels, sprocket, idler, rollers, track), lower hull, fighting compartment with its visors and
ports, turret and gun (the node contract: the garage uses only the hull). ADR 0065 says details alone are hard to see,
so the **outline** changes:

| Designed part (all `_doc`ed "DESIGNED" in the spec) | Read |
|---|---|
| Engine compartment raised flush with the roof (1.37 m, the pz2 deck drops to 1.30) under a cooling hood to 1.50 m with louvres | side: long flat top from the turret to the tail |
| Large rear stowage bin (1.60 x 0.55 x 0.43 m) overhanging the tail, spare road wheel (0.55 m, the pz2 wheel) on its back, tail light | length 5.29 m (pz2 4.74): the longer, boxy rear from side and top |
| Air-identification cloth (off-white) tied over the hood with the faction cross painted on it (paint: the unused swatch `british_green`, re-toned off-white by `bake/gx_pz2_patrol.json`: the bake deletes `white` faces inside a marking region as decal geometry) | **top-view marking**: a white rectangle with a cross at game zoom |
| Long fender bins (1.50 m, pz2 1.33 m low boxes) with rolled olive canvas tarpaulins on top | raised fender line, olive bars beside the hull from above |
| Spaced side plates on the fighting compartment (stood off 6 cm, three brackets, the hull crosses move onto them) | side |
| Bolted add-on nose plate, five spare track links on the glacis | front |
| Jerrycan rack (3 cans, plain dunkelgelb with an embossed X, rim, handle and spout; round 2) on the left front fender, tool box + shovel on the right | front corners from above |
| Two aerial mounts on the rear deck corners | close-up |

Turret number `102` (pz2: `213`). Paint and bake as the starter (`bake/pz2.json` recipe): dunkelgelb + palette
camo patches, small-hull weather heights.

## Autocannon parts (gun autocannon T1 / T3)

Both are `Gun_<name>` parts of `gx_pz2_patrol_variants.glb` in the `pz2_variants.glb` convention: origin on the
trunnion, barrel forward (Blender +Y / Godot -Z), `Muzzle_<name>` child at the tip, extras `slot: gun`, `variant`,
`attach: Turret`, `turret: patrol` (the base turret, `Turret_patrol`, is in the glb because the builder needs one).
The garage puts the part on the chosen turret's gun mount; a part carries no turret.

| | `Gun_pz2` (starter) | `Gun_gx_ac_ax1` (T1) | `luchs` gun (T2) | `Gun_gx_ac_ax3` (T3) |
|---|---|---|---|---|
| trunnion -> tip | 0.97 m | **1.60 m** (short, heavy front) | 1.70 m | **2.35 m** |
| tube radius | 0.056 | 0.052 bare root, then a perforated cooling jacket r 0.095 over the front half | 0.056 | 2 x 0.056, 0.22 m apart |
| end feature | short flash hider | muzzle brake r 0.105 (2x the tube), 4 ports | flash hider | slotted muzzle sleeves r 0.085 |
| mount | none | cradle collar r 0.10 (covers the exit on the pz2 / pz3 / luchs faces), box magazine raised on the left (0.15 x 0.34 x 0.36 m, top 0.33 m over the barrel line) + feed throat | collar r 0.105 | armoured twin cradle housing 0.58 x 0.36 x 0.56 m (its own mantlet, vehicle paint), ribbed feed box on each flank, sight hood |
| tris | 308 | 1052 | 356 | 1404 |

T3 builder convention: the gun origin (trunnion) and the lathe profile are the **left** barrel (the builder's profile
tip = `Muzzle`); the housing is centred 0.11 m to its right. On the pz2 turret (gun 0.12 m left of the ring) that
centres the twin mount on the turret.

## gx_ax_scout: "fast scout" (hull light T3)

A new stylised hull, bigger and heavier than the `luchs` (T2): 6.06 m long (luchs 4.64), 3.14 m over the skirts
(luchs 2.50), roof 1.78 m (luchs 1.55). Built with `build_luchs.py` (unchanged) from `specs/gx_ax_scout.json`:

| Designed part | Read |
|---|---|
| One-piece glacis 57 deg from vertical from the nose (y 2.95, h 0.80) to the roof (y 1.45), lower nose plate | the sloped wedge front (luchs: vertical plates) |
| Sponsons over the tracks with 30 deg sides (+-1.50 m at the floor, +-1.15 m at the roof) | wider, sloped sides from the front and above |
| Six 0.80 m road wheels per side (14 segments) interleaved in two rows (luchs five 0.735 m), torsion arms, spoked sprocket and idler, 0.45 m track, no return rollers | the big overlapping-wheel running gear; the wheels stay fully visible under the skirts |
| Skirts: five plates per side on a rail, bottom 0.92 m (above the wheels), covering the top run; crosses on the third plate | side outline |
| Late-war fittings: twin exhausts with guards, rear stowage boxes, two fan grilles + louvres + engine hatch, driver visor and bow MG ball on the glacis, six spare links on the lower glacis, cleaning-rod tube / tool block (left), jack / tow cable / spare links (right), hatches with periscopes, headlight, antenna | detail density of the T3 neighbours |

A raised turret-ring collar (r 0.97, 8 cm over the roof; round 2) lifts the turret on the wide deck. Turret: the `luchs` turret (copied from `specs/luchs.json`, moved to this ring: +0.31 m up, -0.10 m back), turret number
`301`; gun: the `luchs` 2 cm (copied, moved the same). The garage's Axis light T3 turret, `luchs` `Turret_l_50`, sits on
this ring (ring at y -0.05, h 1.86 on the collar; checked: front to the glacis top 0.45 m clear, rear over the engine deck). Paint and
bake as the T3 neighbours (`bake/jagdpanther.json` recipe: dunkelgelb + palette patches, spray3 camo option; running gear
weathering 0.6).

## Files

| File | What |
|---|---|
| `assets/source/tanks/specs/gx_pz2_patrol.json`, `gx_pz2_patrol_variants.json` | specs (variants: `Turret_patrol`, `Gun_gx_ac_ax1`, `Gun_gx_ac_ax3`, the stand-in `data_proposal`) |
| `assets/source/tanks/specs/gx_ax_scout.json`, `gx_ax_scout_variants.json` | spec; variants: `Turret_scout` / `Gun_kwk38_l55_20` = the base parts (the usual pair of files; `check_textures` needs it) + the stand-in `data_proposal` |
| `assets/source/tanks/bake/gx_pz2_patrol.json`, `gx_ax_scout.json` | bake configs (`builder` key: these ids use the pz2 / luchs builders) |
| `assets/models/tanks/gx_pz2_patrol.glb`, `gx_pz2_patrol_variants.glb`, `gx_ax_scout.glb`, `gx_ax_scout_variants.glb` (+ `.glb.import`, body material mapped to `<id>_body.tres` like luchs) | baked models |
| `assets/textures/tanks/gx_pz2_patrol/`, `gx_ax_scout/` | `<id>_albedo(_camo)/normal/orm.png` (+ `.import`), `<id>_body(_camo).tres` |

Specs are written by scratch generators (`/data/art/work/panzer_lanes/garage_art_complete/gx_axis_light/tools/make_spec_patrol.py`,
`make_spec_scout.py`); the committed JSON is the source of truth and editable by hand. No data file exists for a gx id:
each spec's `data_proposal` (in its variants spec) is the stand-in the builders need (CHECK lines all `ok`).

## Rebuild

```bash
B="blender -b --factory-startup -P assets/source/tanks"
$B/build_pz2.py -- --spec assets/source/tanks/specs/gx_pz2_patrol.json --out assets/models/tanks/gx_pz2_patrol.glb
$B/build_pz2.py -- --spec assets/source/tanks/specs/gx_pz2_patrol.json --variants assets/source/tanks/specs/gx_pz2_patrol_variants.json \
    --out assets/models/tanks/gx_pz2_patrol_variants.glb
$B/build_luchs.py -- --spec assets/source/tanks/specs/gx_ax_scout.json --out assets/models/tanks/gx_ax_scout.glb
$B/build_luchs.py -- --spec assets/source/tanks/specs/gx_ax_scout.json --variants assets/source/tanks/specs/gx_ax_scout_variants.json \
    --out assets/models/tanks/gx_ax_scout_variants.glb
for id in gx_pz2_patrol gx_ax_scout; do
  flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank $id --device CUDA
done
tools/tank_texture_imports.sh gx_pz2_patrol gx_ax_scout
godot --headless --path . --import
```

## Checks (round 1)

| Check | Result |
|---|---|
| Builds (headless, twice) | byte-identical (all four glbs); CHECK ring / gun axis / muzzle / roof / turret height all `ok` against the stand-in `data_proposal`; no WARN |
| Triangles (built, round 2) | patrol 11,704 (Hull 3,894, Turret 942, Gun 308, TrackL/R 1,672, WheelsL/R 1,608); scout 14,168 (Hull 3,640, Turret 1,076, Gun 356, TrackL/R 1,580, WheelsL/R 2,968: six 14-segment interleaved wheels per side); Gun_gx_ac_ax1 1,052, Gun_gx_ac_ax3 1,404; baked (decal faces removed): patrol 11,448, scout 13,942 |
| Size | patrol 5.29 x 2.20 x 2.03 m (to the cupola; pz2 4.74 x 2.20); scout 6.06 x 3.14 m, roof 1.78, ring collar 1.86, turret top 2.48 (luchs 4.64 x 2.50, roof 1.55) |
| Bake (`texture_bake.py`, CUDA, 2048) | patrol 2,253 islands 176 px/m, 6 markings; scout 1,899 islands 149 px/m, 5 markings |
| `check_textures.gd` | gx_pz2_patrol 0 failures, gx_ax_scout 0 failures (16.0 MB VRAM, 21.3 MB with camo; no data file: assembled check skipped) |
| `check_weathering.gd` | patrol Hull 0.71 / Turret 0.92 / Gun 0.94 / ax1 0.93 / ax3 0.93 / tracks 0.35 / wheels 0.35; scout Hull 0.75 / Turret 0.94 / Gun 0.95 / tracks 0.36 / wheels 0.55 |
| Garage assembly (`GarageBuilder.build_parts`, headless, scratch `garage_check.gd`) | 24 combinations, 0 failures: each hull with its own turret and with pz2, luchs, luchs `Turret_l_50`, pz2 `Turret_f_37`, pz3, panther; both guns on pz2, pz2 `Turret_f_37`, luchs, luchs `Turret_l_50`, pz3 (Hull / Turret / Gun / Muzzle / tracks / wheels present; muzzle positions match the Blender assembly). Round 2 with GarageFit (origin/main): drop 0, slide 0, mantlet_k 1.0 in all 24 (nothing moved or narrowed) |
| `check_variants.gd` | not applicable (no data file for a gx id; garage only) |
| Looks (Godot, real GPU, game light, the real assembly) | `/data/art/work/panzer_lanes/garage_art_complete/gx_axis_light/round1/`, `round2/` (critic packs); David's copies `/data/panzer_lanes/review/garage_art_complete_2026-12-15/gx_axis_light/` |

Godot import notes: the `.glb.import` files map `<id>_body` to `assets/textures/tanks/<id>/<id>_body.tres` and
`tank_track` to the shared material (copied from `luchs.glb.import`); the four texture `.import` files come from
`tools/tank_texture_imports.sh`.

## Critique log

| Round | Critic said | Changed | Left |
|---|---|---|---|
| 1 (critic, `critic_round1.md`) | patrol, ax3, scout ready for David. **Fix now S3**: ax1 = the luchs gun's thin line at the game camera. Backlog S4: scout turret undersized on the deck; scout 14.7k triangles; ax1 on `Turret_l_50` shows no collar; patrol jerrycans flat dark grey. Taste: air-panel brightness, ax3 tube thickness, scout camo busyness | (round 2) ax1: short gun with a thick perforated jacket (1.8x) and a 2x muzzle brake, magazine raised 0.33 m over the barrel line, 1.60 m (was 1.95); jerrycans plain dunkelgelb with an embossed X, rim, handle, spout; scout wheels 18 -> 14 segments (13.9k baked); scout raised ring collar (+8 cm); mantlet grid re-shot with GarageFit | ax1 on `Turret_l_50`: collar still buried in the sloped face (GarageFit leaves it: burial 0.48 m), proposed BUGS row; taste items to David |
| 2 | (pending) | | |

Proposed `design/BUGS.md` rows: art S4 `Gun_gx_ac_ax1` on luchs `Turret_l_50`: the barrel enters the sloped face with no
collar showing (the collar is 0.10-0.26 m ahead of the trunnion, the l_50 face ~0.35-0.47 m); art S4 `gx_ax_scout` own
turret (the luchs copy) still small on the 3.1 m deck if David wants a bigger one (the garage puts `Turret_l_50` there).

## Taste for David

- `gx_pz2_patrol` air panel: near-white, the strongest value from above (the top-view read): keep or dirty it to cream.
- `Gun_gx_ac_ax3` tubes about 2x a real 3 cm tube for the read.
- `gx_ax_scout` camo: busier three-tone blotches than the luchs (matches the panther at T3, as briefed).

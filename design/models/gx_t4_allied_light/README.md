# gx_t4_allied_light: Allied light garage pieces T4 (hull, turret, light gun, autocannon)

- Date: 2026-12-16
- Made by: modeller group `gx_t4_allied_light` (task garage-t4)
- What: garage-only "designed by the game" pieces for the tier 4 slots of the modular garage
  ([spec](../../specs/modular_garage.md#single-starter-and-live-component-art-2026-12-14), [ADR 0065](../../decisions/0065-modular-visual-progression.md),
  [ADR 0067](../../decisions/0067-garage-only-game-design-models.md)):
  - `gx_al_light4` (`assets/models/tanks/gx_al_light4.glb`): Allied **light hull T4**, **light turret T4** and, as its base `Gun`,
    the Allied **light gun T4**;
  - `gx_al_light4_variants.glb`: Allied **autocannon T4** `Gun_gx_ac_al4` (+ `Muzzle_gx_ac_al4`), plus the base copies
    `Hull_gx_al4`, `Turret_gx_al4`, `Gun_gx_lg_al4` (extras `base`).
- Replaces the stand-ins: hull and turret T4 = labelled `m24`, light gun T4 = `m24` gun, autocannon T4 = `stuart` gun.
- Source / licence: own work (builder primitives from our specs); no drawing, photo or external asset used or shipped.
- Status: round 2 (fix round) done; critic r1: hull, turret, light gun ready for David, autocannon fix round (done in round 2). Garage only: no data, sim, roster, match or existing model change.

Every piece is **DESIGNED** by the game in [ADR 0017](../../decisions/0017-reference-driven-tank-models.md) terms: an original,
stylised, period-inspired look (theme: an early post-war US light tank, overall silhouette only), not a replica; no real
designations, calibres or specifications. Each designed part carries `DESIGNED` in its spec `_doc`.

## Look at these first

Round 2 sheets: `/data/art/work/panzer_lanes/garage_t4/gx_t4_allied_light/round2/sheets/` (`01_autocannon_T2_T3_T4_game.png` first).
Round 1 renders and the critic pack: `/data/art/work/panzer_lanes/garage_t4/gx_t4_allied_light/round1/` (`critic_pack.md`,
`sheets/`, `renders/`). Committed model-only renders in this folder: see [Renders](#renders).

## The pieces

### Hull T4 (`gx_al_light4` `Hull`, tracks, wheels)

A high, boxy welded light hull, more substantial than the T3 fast scout (`gx_al_scout`) and T2 `m24`:

| | T3 `gx_al_scout` | **T4 `gx_al_light4`** |
|---|---|---|
| Length over fenders / width | 5.56 / 3.00 | **5.92 / 3.24** |
| Deck (ring) height | 1.62 | **1.76** |
| Sides | sponsons leaning in 26.6 deg | **vertical sides x +-1.30 over full-length fenders (x to 1.62) with three bins per side** |
| Running gear | five 0.70 m dual wheels, four return rollers, **front** sprocket, rear idler | **six 0.60 m dual wheels**, **three** return rollers, **raised rear** sprocket, **raised front** idler |
| Glacis / rear | 63 deg glacis, twin mufflers across the lower rear | 60 deg glacis with a bolted access plate; **exhaust mufflers with guards on the rear fenders**, louvred grille across the rear plate |

Details: driver's hatch with three periscopes and a ventilator on the front deck, headlight clusters with brush guards on the
front fenders, tow shackles and eyes, engine deck with two large louvred grilles and access doors (deck star), fuel caps, tow cable
along the left deck edge, aerial base, tools and a jerrycan on the fenders between the bins, tail lights with guards, tow pintle,
phone box, weld beads. Running-gear part types and disc profiles from `specs/m24.json` (x0.93 wheels, rescaled sprocket / idler /
rollers). Ring at y +0.25, h 1.76; a flat deck x +-1.30 around it (checked with the m24, open `Turret_m10`, patrol, stuart, comet,
pershing and T4 medium turrets: all seat with no gap, no drop).

### Turret T4 (`gx_al_light4` `Turret`)

A low welded turret with a **wedge front** (1.24 m front plate at the base, cheeks raking back to the 2.12 m sides; front plate
leaning back 17 deg, sides 8 deg), flat roof 0.72 m above the ring, a **long overhanging bustle** (1.74 m behind the ring, undercut
to 0.24 m) and an **open rear stowage basket** (rails, tarp roll, bedroll, crate, jerrycan): 3.3 m long from above (m24 2.66).
Raised commander's cupola with six vision blocks and a heavy MG, loader's hatch, periscopes, ventilator, lifting eyes, two banks
of three smoke dischargers on the forward side walls, a vision block housing and two tie-down hooks on each side wall (round 2), grab rails, aerial; US stars on the flat bustle sides. Closed and wedge-shaped,
it reads apart from T3 (the open `m4_75` `Turret_m10`) and T2 (`m24`, cast-front and short).

Gun mount: trunnion 0.88 m ahead of the ring, gun axis 0.36 m above it, on the front plate (the face is 1 cm behind the trunnion at
axis height, ~1.08 m wide there): every Allied light, medium and autocannon gun of T0-T4 seats (see [Checks](#checks)); only the
wide comet mantlet is narrowed (k 0.85), the m4_75 75 and the 76 slide back 7 / 5 cm.

### Light gun T4 (`gx_al_light4` `Gun` = variants `Gun_gx_lg_al4`)

A long tube (ring -> muzzle 3.80 m on its own turret, T3 `m24` gun 2.85) with a **bore-evacuator bulge** (r 0.104, 0.34 m long,
at three quarters of the length) and a **T-shaped blast deflector** (a 0.46 m cross body at the muzzle, dark ports at its ends), in a
narrow rounded mantlet (+-0.34 m) with a thick collar, coax and sight ports. Tube r 0.078 -> 0.062 (as the passing m24 / m4_75 75s).
Muzzle 2.65-3.14 m ahead of the turret front on every tested turret / casemate.

### Autocannon T4 (`gx_al_light4_variants.glb` `Gun_gx_ac_al4`)

One long heavy autocannon (ring -> muzzle 3.35 m on its own turret, 3.24 m on the stuart; T3 2.63, T2 2.53): a cast rotor mount
(+-0.40 m), an armoured receiver housing ahead of it carrying a **large flat pan magazine (0.76 m disc, 0.165 m high, dark gunmetal
with a pale worn rim; round 2: +23 % diameter, +4 cm, dark instead of olive)**, a spare-belt box, a thick
recoil sleeve, a **slotted cooling jacket** and a **multi-baffle muzzle brake** (light rings, dark gaps). Read: one long line with a
dark round disc at the gun root and a heavy end blob (the disc is what T2 / T3 lack, at every heading); T3 is two ribbed lines with flank boxes, T2 one shorter ribbed line with a small box
magazine, T1 two thin MG lines. Same gun frame as the base `Gun` (origin on the trunnion, barrel +y).

## Designed parts

Everything is designed (no reference drawing); the overlay check does not apply. Borrowed builder pieces: the m24 running-gear
part types and disc / sprocket / idler profiles (`specs/m24.json`, rescaled), the welded-plate and cast-mantlet methods of
`gx_al_scout` / `gx_stuart_patrol` (rounded-rectangle mantlet sections, the US paint and star decals).

## Paint

Baked directly in the US olive (`bake/gx_al_light4.json` = the `gx_al_scout` / m24 look, no camo by default, camo option the m4_75
patches); cast grain on the Gun nodes (mantlet, rotor mount) only; canvas in `british_green` toned (140, 132, 96) as on the scout.
Deck 1.76 m: the default mud / dust heights; round 2: `weather.rubber_max` 0.1 (default 0.3) so the rubber cells stay dark: the tyres and
the autocannon's pan-magazine top (painted in the `rubber` cell for its dust cap: steel_dark or black tops baked mid grey under the top
dust; atlas texels now (58, 53, 46) against the olive roof). The pale rim is `metal_worn`. **Atlas median RGB (76, 70, 39)** vs m4_75 (77, 71, 40) and gx_al_scout (79, 72, 43).
One 2048 atlas, 137 px/m, 16.0 MB VRAM (21.3 MB with the camo albedo).

## Budgets

| Node | round 1 baked | **round 2 baked** |
|---|---|---|
| Hull | 4,360 | 4,360 |
| Turret | 1,792 | 1,888 (side-wall vision blocks, tie-downs) |
| Gun (light gun T4) | 734 | 734 |
| TrackL / R | 1,320 each | 1,320 each |
| WheelsL / R | 2,864 each | **2,320 each** |
| **Total** | 15,254 | **14,262** (gx_al_scout 14.4k, m4_75 14.3k) |
| `Gun_gx_ac_al4` | 1,246 | 1,266 |

Round 2 triangle cut (outlines unchanged): no outer face on the inner road-wheel discs (hidden between the discs), one hub ring
less on the outer discs, return rollers 8 -> 6 segments, idler 14 -> 10, sprocket hub 16 -> 10, drive housing 14 -> 10, arm pivot
housings 8 -> 6, shock absorbers on the first and last wheels only (were four). At the bar (garage only). Assemblies
9,992-15,192 triangles (largest: own hull + turret with the T3 twin autocannon).

## Checks

All on the final (round 2) baked glbs in the worktree, 2026-12-16:

- Builder CHECK lines: ring_y / ring_z / gun_axis_z / muzzle_y / hull_roof_z / turret_height all `ok` against `data_fallback`
  (expected `WARN data file ... missing`).
- Determinism (round 2): two builds of `gx_al_light4.glb` and `gx_al_light4_variants.glb` byte-identical (sha256).
- `check_textures.gd -- gx_al_light4`: 0 failures (assembled check skipped: no data file).
- `check_weathering.gd`: Hull mean alpha 0.79, Turret 0.94, Gun 0.93, `Gun_gx_ac_al4` 0.87, tracks 0.35, wheels 0.56.
- Garage assembly (round 1 and round 2 reruns, scratch `tools/garage_check.gd`, `GarageBuilder.build_parts` + GarageFit, the seam test's measures): **46 combos,
  0 failures** (every gap 0, whole gun within 2.0 cm, muzzle margin >= 1.19 m, nothing capped, no fallbacks, burial <= 0.28 m):
  own build and own + autocannon; the hull with the m24, `Turret_m10`, patrol, stuart, comet, pershing and T4 medium turrets; the turret
  on the stuart, patrol, m24, scout, comet and pershing hulls; the turret with the stuart, matilda2, crusader, m24, m4_75, comet,
  76 mm, T4 medium, twin MG, autocannon T2 / T3 guns; the light gun on the stuart, patrol, m24, `Turret_m10`, crusader, m4_75, comet,
  T4 medium, matilda2, churchill, pershing, T4 heavy turrets and the crusader / pershing / T4 medium / T4 heavy casemates; the
  autocannon on the stuart, patrol, m24 and `Turret_m10`. Fit moves: comet mantlet narrowed k 0.85; m4_75 75 slid 0.07 m, 76 mm
  0.05 m; no drops.

## Rebuild

```bash
python3 /data/art/work/panzer_lanes/garage_t4/gx_t4_allied_light/tools/make_light4.py    # optional: regenerate both specs
blender -b --factory-startup -P assets/source/tanks/build_m24.py -- --spec assets/source/tanks/specs/gx_al_light4.json \
    --out assets/models/tanks/gx_al_light4.glb
blender -b --factory-startup -P assets/source/tanks/build_m24.py -- --spec assets/source/tanks/specs/gx_al_light4.json \
    --variants assets/source/tanks/specs/gx_al_light4_variants.json --out assets/models/tanks/gx_al_light4_variants.glb
blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank gx_al_light4   # round 2: --device CPU (GPU was full)
tools/tank_texture_imports.sh gx_al_light4 && godot --headless --path . --import
```

`build_m24.py` is unchanged (no new builder module was needed). A fresh-checkout re-bake rebuilds the input itself (`builder` key).

## Renders

Model-only renders here (Blender Cycles, approval light, baked glb): `light4_front34.png`, `light4_rear34.png`,
`autocannon_t4.png`, `hull_row.png`. Round sheets: `/data/art/work/panzer_lanes/garage_t4/gx_t4_allied_light/round1/sheets/`.

## Critique log

- **Round 1** (modeller, 2026-12-16): built, baked, checked. Self-checks before handing over: the glacis spare-track shoes were
  dropped (read as a louvre, the patrol's round 1 fault), the headlight brush guards simplified to a cage (read as loose wires in
  the side view), the deck star moved clear of the basket seen from above, the turret side plates made one flat plane so the bustle
  stars sit on one facet, the mantlet / rotor mount rear moved 4 cm back (a sliver showed at the top of the leaning front plate).
- **Critic round 1** (`/data/art/work/panzer_lanes/garage_t4/critic_r1_gx_t4_allied_light.md`): hull, turret, light gun ready for
  David; autocannon fix round. Fix-now: [S3] the autocannon T4's olive pan vanishes into the turret, T2 / T4 / stand-in one stub at
  heading 150; [S4] 15,254 triangles over the bar.
- **Round 2** (modeller, 2026-12-16): pan magazine 0.62 -> 0.76 m, +4 cm, dark gunmetal top (rubber cell, `rubber_max` 0.1 in the
  bake) with a pale `metal_worn` rim, moved 4 cm forward; triangles 15,254 -> 14,262 (running gear only, list in [Budgets](#budgets));
  backlog item done: vision block housing and tie-down hooks on each turret side wall. Proof sheet: `round2/sheets/01_autocannon_T2_T3_T4_game.png`
  (the same T4 hull with the T4 and the stuart turrets, T2 / T3 / T4, default / far, headings -35 / 150). In the Blender renders the
  disc reads mid grey against the olive (sky light on the 512 px preview material); the atlas texels are dark (58, 53, 46).

## Known gaps / leftovers

- Garage-only, no data file and no team plate.
- The T4 turret is big on the small hulls (stuart, patrol): intended size contrast (ADR 0066, no scaling).
- Gun elevation / traverse clearance over the basket and deck not scripted (the garage shows guns at 0 deg).
- Critic backlog (proposed BUGS rows): art S4 turret T4 mantlet small for the long gun (0.55 m box on a ~2.2 m face); art S4 road
  wheels faceted / plain hubs; art S4 rear-fender exhaust guards read as a dark slab; art S4 hull T4 vs m24 at heading 150 told
  mainly by size. Taste for David: near-vertical turret walls vs a sloped post-war wedge; the pale basket tarps are the brightest
  thing at game zoom.

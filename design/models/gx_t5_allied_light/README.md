# gx_t5_allied_light: Allied light garage pieces T5 "Kestrel" (hull, turret, light gun, autocannon)

- Date: 2026-12-22
- Made by: modeller group `gx_t5_allied_light` (task garage-t5)
- What: garage-only "designed by the game" pieces for the tier 5 slots of the modular garage
  ([spec](../../specs/modular_garage.md), [ADR 0067](../../decisions/0067-garage-only-game-design-models.md),
  [ADR 0071](../../decisions/0071-garage-t4-game-design-models.md)); David's selection 04 **A**, 2026-12-22.
- Status: final critic passed (round 2, 2026-12-22); live in the garage, David's look pending (A72). Garage only: no data, sim, roster, match or existing model change.

| Slot | Model | Part | Suggested name |
|---|---|---|---|
| Light hull T5 | `gx_al_light5` | `Hull`, tracks, wheels | Kestrel light (game design) |
| Light turret T5 | `gx_al_light5` | `Turret` | Kestrel light (game design) |
| Light gun T5 | `gx_al_light5` | `Gun` (= variants `Gun_gx_lg_al5`) | Kestrel long gun (game design) |
| Autocannon T5 | `gx_al_light5_variants` | `Gun_gx_ac_al5` | Kestrel autocannon (game design) |

## Theme and sources

Silhouette inspiration: the T92 light tank, a US prototype of the 1950s (not the 1945 howitzer carriage of the same name). It is a stylised
game model from our own scripted builder, not a replica: no mesh, trace or photo is in the repo. The photos were looked at only:

| Photo | Page | Author | Licence |
|---|---|---|---|
| front 3/4 from the right | <https://commons.wikimedia.org/wiki/File:T92.jpg> | not named on the page | public domain (per the page) |
| front 3/4 from the left | <https://commons.wikimedia.org/wiki/File:T92_via_TACOM.png> | TACOM LCMC History Office | public domain (per the page) |

Sizes: published 4.8 m hull, 6.27 m with gun, 3.15 m wide, 2.26 m high over the periscopes; everything else was read off the right photo with a
solved camera (hull length, width and track symmetry as constraints), accuracy about +-5-10 cm. No drawing, side, rear or top photo exists in
the reference set, so there is no overlay-distance number; the check is the render from the photo's own camera (critic sheet 01).

## Sizes

| Item | Photo / published | Model |
|---|---|---|
| Hull length over fenders | 4.80 | 4.80 (tow shackles to 4.80, track 4.80) |
| Width over tracks | 3.15 | 3.15 (3.17 over the track end connectors) |
| Height over periscopes | 2.26 | 2.26 |
| Gun muzzle ahead of the hull centre | 3.87 | 3.87 (ring -> muzzle 4.43) |
| Deck / ring height | 1.36-1.37 | 1.36 |
| Ground clearance | 0.43 (nose bottom read 0.38-0.40) | 0.385 at the nose, 0.42 behind |
| Glacis | from y 1.0-1.2 to 2.2 | 65 deg from the vertical, y 1.05 .. 2.16, then the rounded nose |
| Slab side / chamfer | x 1.55 z 0.95-1.13, to x 1.2 z 1.36 | same |
| Road wheels | dia 0.52, y 1.31 / 0.43 / -0.44 / -1.49 | **dia 0.56**, same places |
| Raised rear wheel | y -2.06 z 0.57, same size | same |
| Arm bosses | r 0.16 z 0.53 | r 0.156 z 0.545 |
| Sprocket | y 2.13 z 0.59 r 0.31 | y 2.055 (so that the track stays inside 4.80) z 0.60 r 0.318 |
| Turret skirt lip | z 1.62, 0.98-1.0 m out | z 1.59-1.61, x +-1.09, y -1.68; the front apron ends in a 4.6 cm vertical lip over a dark joint |
| Gun axis | ~1.75 | 1.75 |

Game-camera exaggerations: road wheels +8 %, engine grille 0.36 m deep (photo about 0.25), light gun tube radius 0.094 -> 0.071 m
(photo a little thinner at the muzzle), periscope heads and MG barrels a little thick.

## The 15 recognition features

Very low hull; long shallow glacis over a rounded cast nose; front sprocket with a dished hub; four spaced road wheels plus the raised rear wheel;
round bolted arm bosses between them; two small return rollers; track exposed all round with tapered guide teeth; small turret with a flared,
undercut skirt; two tall domes; the gun cradle sunk in the cleft between them under canvas; heavy MG on the right dome (light MG on the left); ribbed
recoil cradle; long barrel with an evacuator drum and a brake with round side openings; two hooped headlights; travel lock; louvred grille on the
right of the glacis with the driver's hood (vision blocks under a flat lid) on the left.

## Designed parts

- **Unseen sides** (no photo): the rear (two crew doors, sill plate, lamps, tow points), the rear deck (ventilator, reel, lifting rings), the turret
  rear (bridge, ejection hatch, two bins), the tools and tow cable on the left chamfer. The right chamfer carries only the photo's thin rod, with the low dark
  slots at the deck edge beside the turret (round 1 had an exhaust duct there; the photo shows none).
- **Travel lock** folded back on the glacis (photo: raised to the barrel), so that every garage gun clears it.
- **Turret mount**: the canvas-covered cradle block in the cleft (front face 0.88 m ahead of the ring, +-0.24 m) is the seat of every gun; the two
  sight hoods beside it carry the wide mantlets.
- **Autocannon T5**: an arcade invention (no real weapon or mechanism): three barrels, one on top and two below, in a short round ventilated shroud
  with a feed box on its right side, on a cast mount block. Told apart by outline: T4 is one long line with a dark disc on top, T3 two ribbed lines, the
  Axis T5 two long parallel barrels, this one a short thick bundle with a box beside it.

## Paint

Unified garage olive baked directly (`bake/gx_al_light5.json` = the gx_al_light4 look), canvas in the `british_green` cell toned (116, 108, 74),
cast grain on the turret, the gun and the mount, mud / dust heights lowered for the 1.36 m deck. Three spare palette cells are re-toned in the bake config and take
almost no dust and no edge wear: `soviet_green` = the turret casting (olive, so it separates from the dusty deck), `uk_scc2_light` = dark wheel dishes, `uk_scc2_dark` =
near-black openings (bore, brake, shroud vents, deck slots, turret joint). The optional camo albedo therefore leaves the turret's lower casting plain. Stars: one flat on the left of the
glacis panel (the one that reads from above), one flat on each rear chamfer plate.

## Budgets

| Node | Triangles (builder output) |
|---|---|
| Hull | 3,328 |
| Turret | 3,064 |
| Gun (light gun T5) | 1,468 |
| TrackL / R | 1,260 each |
| WheelsL / R | 3,252 each |
| **Total** | **16,884** (T4 14,262; over the ~15k target, under the 17k ceiling: ten full 16-sided wheels, eight bolted bosses) |
| `Gun_gx_ac_al5` | 1,334 |

One 2048 atlas, 151 px/m, 16.0 MB VRAM (21.3 MB with the camo albedo).

## Checks

On the final geometry:

- Two builds byte-identical (`cmp`, both glbs).
- `check_loose_parts.py`: exit 0: 0 hanging groups, track parts or gear pieces, 0 `NEAR` (gaps of 0.3-6 mm), 0 `RIM`. Six `END` notes are free tips (two aerials, the
  light MG, the three autocannon barrels); 35 surface marks (such as brake ports and shroud vents) lie 0.7-2 mm off their plate.
- Track feet: 0 of 340 cleats and connectors have a foot corner more than 5 mm off the belt (round 1 build: 87 per track, up to 1.8 cm).
- `check_attached.py`: 217 parts, **0 FAIL, 0 FREE**, 24 WARN, 16 declared stand-offs, markings OK.
- Turret sweep: free of the hull at every traverse. Lowest free gun elevation: -10 deg almost all round; light gun -6 deg over the driver's hood (15 deg left) and -7
  over the rear deck (150 deg); autocannon -3 / -4 deg at 15 / 30 deg left and -7 to -9 at 135-165 deg.
- Travel lock clearance: 38 cm to the light gun, 27 cm to the autocannon.
- Garage assembly (`GarageBuilder.build_parts` + `GarageFit`, the seam test's limits): **67 combinations, 0 failures**: own set, hull with all 13 T0-T4 turrets, turret on all 13 hulls and with all 13 compatible guns, light gun on 13
  turrets and 8 casemates, autocannon on the 5 light turrets. No drops, nothing capped. Moves: T3 autocannon slides 5 cm on the T5 turret, comet mantlet
  narrowed to k 0.76, autocannon T5 mount narrowed to k 0.82 on the stuart turret (slide 0).

On the final bake (2026-12-22 evening, no out-of-memory line, `bake_health.py` ok, bake input byte-identical to the checked build):

- `check_bake_uv.py` OK for the base and the variants glb; `check_textures.gd` 0 failures.
- `check_weathering.gd` mean alpha Hull 0.77, Turret 0.92, Gun 0.95, autocannon 0.94, wheels 0.62.
- Atlas median RGB (73, 67, 36) against m4_75 (77, 71, 40).

## Rebuild

```bash
python3 assets/source/tanks/make_gx_t5_allied_light.py          # writes both specs (tracked generator, the source of truth)
B="blender -b --factory-startup -P assets/source/tanks/build_gx_t5_allied_light.py -- --spec assets/source/tanks/specs/gx_al_light5.json"
$B --out assets/models/tanks/gx_al_light5.glb
$B --variants assets/source/tanks/specs/gx_al_light5_variants.json --out assets/models/tanks/gx_al_light5_variants.glb
flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank gx_al_light5
tools/tank_texture_imports.sh gx_al_light5 && godot --headless --path . --import
```

`build_gx_t5_allied_light.py` runs `build_m24.py` / `build_stuart.py` unchanged and adds, for its own process, the running gear with arm bosses and a
raised rear wheel, guide teeth, and the part types `tube`, `plate`, `slots` and `ports`.

## Critique log

- **Round 1** (modeller, 2026-12-22): built from the photo solve, drafts compared with the photo by a 50 % blend. Fixed before handing over: the slab
  side ended too far back, the turret skirt was too small and not undercut enough, the domes too round, evacuator and brake too thick, end-curve
  grousers floated off the belt, the glacis panel's top face was missing, 70 loose detail seats found by `check_attached`. A first "final" bake (10:45) was
  discarded: the GPU ran out of memory in the AO pass and the tank came out brown. Found in its close-ups and fixed: a jagged wear line on the cast apron's
  sharp corners, thorn-like boss bolts, the turret brushing the exhaust duct and the ventilator when it traverses right.

- **Critic round 1**: identity yes (tank and autocannon), style mostly, fix round. **Round 2** (modeller, 2026-12-22), every fix-now done: apron with a vertical lip
  over a dark joint and no deck dust; exhaust duct and its red outlet removed (dark deck-edge slots instead); olive end ring round a sunk near-black bore, big flush
  brake openings; straight shoes with cleats, connectors and guide teeth seated along the whole foot, sprocket teeth inside the belt; flat ledge and thin raised rim under the domes;
  flush near-black shroud vents, no white line, closed collar. Cheap backlog done: glacis star clear of the lamp guard from the game camera, dark wheel dishes and tyres. Also: rear tow shackles on pins (they hung 0.9 cm beside their lugs), rod ends seated deeper, an inner neck behind both guns, no edge wear
  inside the castings.
- **Attachment pass** (modeller, 2026-12-22, after round 2, second bake): every last air gap closed by lengthening the part into its support, outer faces unchanged:
  fuel cap (0.8 mm), ejection hatch (5.5 mm), cupola rings (up to 5.8 cm at the back of the domes), four swing arms per side (2.5 cm short of the hull), 24 boss
  bolts per side (1.1-1.4 mm).

## Known gaps / leftovers

- On the `stuart` turret a slit stays open in the top 2-3 cm behind the mantlet: light gun 2.2-2.4 cm wide, 5.6 cm in the topmost centimetre; autocannon up to 2.2 cm.
- 16.9k triangles, over the ~15k target, close to the 17k ceiling.
- The barrels of the two dome MGs run through the upper edge of wide mantlets (comet, 76 mm).
- The guns can't depress fully over the driver's hood (see Checks); the garage shows guns at 0 deg.
- Critic backlog left: the thin black ring round the sprocket dish (geometry: hub and toothed plate share a face there), plain wheel hubs, tall four-legged lamp guards, boxy canvas over the cradle, pale pattern on the track shoes (shared `track.png`).
- Bore, brake ports and shroud vents have a near-black albedo (20, 17, 12) but read dark grey in full sun.
- From a low front view the left lamp guard still covers part of the glacis star. The cupola hinge blocks stand about 1 cm proud of their ring at the back.
- Garage-only, no data file and no team plate.

# gx_t5_allied_medium: Allied medium T5 garage pieces (round-cast medium hull, turret, gun; medium casemate)

- Date: 2026-12-22 (round 1)
- Made by: modeller group `gx_t5_allied_medium`, task garage-t5
- What: two garage-only models for the [modular garage](../../specs/modular_garage.md) tier 5, designed by the game
  ([ADR 0017](../../decisions/0017-reference-driven-tank-models.md), [ADR 0067](../../decisions/0067-garage-only-game-design-models.md),
  naming [ADR 0071](../../decisions/0071-garage-t4-game-design-models.md)). No sim, data, roster or match change; no existing model, texture, spec or builder changed.
- Look: David's selection of 2026-12-22, sheet 05 **B** (tank) and sheet 09 **A** (casemate). The inspiration is the early M48 Patton; the
  tank is a freer version of it, the casemate is fiction on the same hull.
- Source / licence: own scripted geometry (CC BY 4.0 like the other tank models). Photos were eyes-only references, see [Sources](#sources).
- Status: final critic passed for both (2026-12-22); live in the garage, David's look pending (A72).

| Id | Garage slot (Allies, T5) | Display name | Files |
|---|---|---|---|
| `gx_al_medium5` | hull medium + turret medium + gun medium (its `Gun`) | "Sentinel medium (game design)"; gun "Sentinel long gun (game design)" | `assets/models/tanks/gx_al_medium5.glb` |
| `gx_al_medium5_cm` | casemate medium | "Sentinel casemate (game design)" | `assets/models/tanks/gx_al_medium5_cm.glb` |

Per id: spec `assets/source/tanks/specs/<id>.json`, bake config `bake/<id>.json`, textures `assets/textures/tanks/<id>/`. No `_variants.glb`.
Builder `assets/source/tanks/build_gx_t5_allied_medium.py`; both specs are **generated** by `assets/source/tanks/gen_gx_t5_allied_medium.py`
(plain python3): edit the generator, not the JSON.

## How the castings are made

The bow, the turret, the casemate shell, its gun housing and the gun shield are part type `casting`: a closed loft through superellipse
sections (points spread half by length, half by curvature), smooth shaded. Details are placed by ray casts on the same surface, so they sit
on it. **Each star lies on a flat pad**: a plane cut 0.2-2.7 cm into the casting and closed with one face (`flats`), so no star bends (B443 / B444).
Part type `tube` makes the round bars.

## Measures (m; hull frame, y forward of the hull centre)

| Item | Real vehicle | Model |
|---|---|---|
| Hull length | 6.97 | 6.97 (hull casting to rear plate; 7.02 with the rear box and shackles) |
| Width | 3.63 | 3.63 over the fenders (3.68 over the skirt bolts) |
| Road wheels | 6 paired, evenly spaced | 6, r 0.34, 0.79 apart |
| Idler / sprocket / rollers | large raised front idler, small rear sprocket, 5 rollers | r 0.33 at z 0.90 / r 0.355, 13 teeth / 5, r 0.14, midway between the wheels |
| Height over the machine gun | 3.24 | about 3.0 (B is lower by choice); casemate about 2.9 |
| Ring | | y +0.10, z 1.68 |
| Gun axis / trunnion / muzzle (tank) | | z 2.07 / y 1.49 / y 5.83 |
| Gun axis / trunnion / muzzle (casemate) | | z 1.95 / y 2.23 / y 6.57 |

Deviations from the real vehicle, on purpose: thick gun tube (r 0.116 to 0.096, reads from the game camera), lower and wider turret, gun
bulge and two-baffle brake, searchlight, short skirts, long basket (all from selection B). Deviations from the illustration, towards the photos: narrower,
more pointed bow, blunter and steeper turret front with the shield flush on it, steeper turret sides, bustle underside rising to the rear,
gun bulge further forward, rollers midway between the wheels, lamps behind round hoops. The casemate carries the T5 medium gun (two-part brake) instead of the
illustration's T-shaped muzzle, because the garage mounts whichever gun is chosen.

## Designed parts

Each carries `DESIGNED` in its spec `_doc`.

- Tank: the lower turret, gun with bulge and brake, wide gun shield with the cradle behind it and its flat mount rim, searchlight, skirts, basket and load, spare links, machine
  gun box. Seen on photos: bow, running gear, fenders, stowage boxes, lamp hoops, rangefinder eyes, hand rails, lifting rings, low cupola,
  shield bolts, plain rear plate with box and lamps. **Not seen on any reference photo**: deck grille layout, driver's hatch outline, roof hatch layout.
- Casemate: everything above the hull (shell, gun housing, travel lock, rear rack, flank links and box).

## Sources

Looked at only, nothing traced or projected; sizes from `facts.md` of the reference pack (afvdatabase.com/usa/m48patton.html).

| Photo | Author | Licence | Used for |
|---|---|---|---|
| [Fort Greely, 1955](https://commons.wikimedia.org/wiki/File:M48_Medium_Tank_Patton_at_Fort_Greely_Alaska,_14th_April_1955.jpg) | unknown | public domain (file page) | bow, running gear, turret, cupola |
| [M48A1 museum tank](https://commons.wikimedia.org/wiki/File:M48A1_-_1_(50602645223).jpg) | National Guard Militia Museum | public domain | gun shield, bolts, fenders, rollers |
| [Thun museum tank](https://commons.wikimedia.org/wiki/File:M48_Patton_Thun.jpg) | TheBernFiles | public domain | turret front, idler, wheels |
| [Ulm, 1957](https://commons.wikimedia.org/wiki/File:M48A1_in_Ulm_(Germany)_1957-1.jpg) | US Army | public domain | side proportions |
| [Berlin, 1961](https://commons.wikimedia.org/wiki/File:U._S._Tank_-_Flickr_-_The_Central_Intelligence_Agency_(1).jpg) | The Central Intelligence Agency | public domain | rear plate, basket |

## Checks (last batch)

All on the shipped, baked glbs (bakes of 2026-12-22, tank 18:24, casemate 18:50).

| Check | `gx_al_medium5` | `gx_al_medium5_cm` |
|---|---|---|
| Builder CHECK lines | all `ok` | all `ok` |
| Two builds, `cmp` | byte-identical | byte-identical |
| Triangles (builder) | **16,950**: Hull 4,698, Turret 3,916, Gun 1,170, tracks 2 x 782, wheels 2 x 2,801 | **16,303**: 3,822 / 3,401 / 1,170 / 2 x 1,144 / 2 x 2,811 |
| Bake log, `bake_health.py` | no memory error, `ok` | no memory error, `ok` |
| `check_bake_uv.py` | exit 0 | exit 0 |
| Atlas | 2,389 islands, 112 px/m | 1,891 islands, 124 px/m |
| `check_textures` / VRAM | 0 failures / 16.0 MB | 0 failures / 16.0 MB |
| `check_weathering` mean alpha (Hull / Turret / Gun / wheels / tracks) | 0.80 / 0.95 / 0.95 / 0.72 / 0.31 | 0.79 / 0.93 / 0.95 / 0.72 / 0.36 |
| `check_loose_parts.py` | exit 0, 0 hanging, 0 near; 3 free ends: 2 antennas, machine gun barrel | the same |
| Track cleats: largest gap to the belt | 0.0 cm (round 1: 3.4) | 0.0 cm (round 1: 1.4) |
| `check_attached --focus` | 0 FAIL, 0 FREE, 23 WARN, 45 declared stand-offs | 0 FAIL, 0 FREE, 15 WARN, 28 declared stand-offs |
| Markings | 4, 0 FAIL | 3, 0 FAIL |
| Atlas median RGB (`m4_75`: 77, 71, 40) | 72, 67, 33 | 74, 69, 35 |

Triangles are over the ~15k target and under the 17k ceiling: the round castings (hull about 1,100, turret 1,050, shell 970) and 24 dual wheel discs.
The olive median is 3-7 % under `m4_75` in red and green and 13-18 % in blue (the T4 medium, 70, 64, 36: 9-10 %).

**GarageFit** (headless `GarageBuilder` + `GarageFit`, the seam test's measures): **80 combinations, 0 failures**, nothing capped, no turret drop. The
T5 hull with 13 Allied turrets T0-T4; the T5 turret on 11 hulls and with 14 light, medium and heavy guns; the T5 gun on 13 turrets and 8 casemates;
the T5 casemate with 19 guns including five howitzers (own gun included each time). The T5 gun slides back 4.4 cm on the two T0 / T1 light turrets; its wide shield is narrowed on
the smaller turrets and casemates (factor 0.59 on `stuart`, at the 0.50 floor on `gx_crusader_cm`, 2.2 cm overhang left, allowed). No gun is recorded as buried.

## Critique log

- Round 1: built, baked, checked. After my own look at the first bake the models were changed and baked again before any critic saw them: no edge
  wear on casting facets, darker tyres, less red wood, bow sections rounded, fender edge without coplanar faces, rangefinder eye seated deeper, painted
  muzzle rim, and a gun cradle behind the shield (it closes a see-through wedge on small sloped turrets).
- Critic round 1: tank ready for David (S4 points only); casemate one S3 (the travel lock's cradle touched neither leg) plus S4 points. A mesh scan then
  found hanging pieces on both, and track cleats standing off the belt at the bends.
- Round 2, both models:
  - **Seated** (measured on the triangles): tank basket load on real floor bars (five cross bars, 1.3-2.0 cm deep; it had 0.7-2.6 cm of air), small roll wedged
    between bustle and big roll, straps closed onto their rolls, bars and brackets run into shell and rails, searchlight held by its fork; casemate rear
    roll and box on the deck, rack posts into the deck; front wheel arms and roller brackets reach the hull; tools lie on the fender; every track
    cleat sits on the belt.
  - **Travel lock**: both legs run 5.5 cm into the cradle bar; the cradle is wider (bar radius 0.33), because three howitzers cut the old one. Air at 0
    degrees: T5 gun 18 cm, T4 heavy 14 cm, T4 howitzer 2.3 cm (the tightest of 13 guns).
  - **Casemate fillet**: about 7 cm along the seam of gun housing and shell, fading out on the roof.
  - **S4 points**: nose as one clean blunt point, stepped hubs with a painted bolt ring, open dark bore, matt paint chips (the metallic ones mirrored the sky as a
    white ring), thinner lamp brackets. Hidden bevels were dropped to pay for it.

- Critic round 2: tank ready for David (S4 backlog only, see Known gaps).
- Last batch, both models baked once more:
  - **Casemate fillet joined**: it was a sheet laid on the two castings; its front edge stood up to 9 mm off the roof behind the star, and shell texels hidden under it
    left a pale line along its edge in the bake. Now both castings are cut along its outline, the hidden strips dropped and the edges shared
    (`stitch` in the builder); its lower ends run out to a point on the seam. The first bake of it was thrown away: the joined skin unwrapped over itself
    (brown bands on the roof, `check_bake_uv` failed). The sheet's corner normals now differ by 1e-4 at its outline, so the bake unwraps it as its own island.
  - **Driver's hatch handle** on both: it hung 3 mm over the lid, now 7 mm in it. Nothing else moved.

## Known gaps

- The painted bolt ring on the wheel hubs is faint.
- Casemate: close up, a soft darker smudge where the fillet runs out at its lower ends.
- The T4 howitzer's mantlet covers half of the casemate's roof star.
- S4 left from critic round 2 (tank): the lower ends of the searchlight yoke are baked black, a short black slit between hull casting and left fender beside the lamp
  bracket, a pale streak on the left turret side under the star.
- S4 left from critic round 1: coarse outline of the rim round the gun shield (tank, no triangles left), track side without end connectors, return rollers
  nine-sided.
- On the two T0 / T1 light turrets a small notch stays open at the very top behind the gun shield (the garage check passes).
- The raised travel lock is as in illustration 09 A (a folded one is a question for David).
- The machine gun and searchlight stay on the turret whatever gun is mounted.

## Rebuild

```bash
python3 assets/source/tanks/gen_gx_t5_allied_medium.py          # writes both specs
for id in gx_al_medium5 gx_al_medium5_cm; do
  blender -b --factory-startup -P assets/source/tanks/build_gx_t5_allied_medium.py -- --spec assets/source/tanks/specs/$id.json \
      --out <scratch>/$id.glb                                   # unbaked; the bake below runs the builder itself
  blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank $id --device CUDA --rebuild-input --gpu-lock
  tools/tank_texture_imports.sh $id
done
godot --headless --path . --import
```

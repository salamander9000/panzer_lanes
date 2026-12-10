# m10
- Date: 2026-12-01
- Made by: modeller for models-t2 (round 1)
- What: M10 3-inch GMC (late production, "duckbill" counterweights) as a conversion in the Sherman family:
  `Hull_m10`, `Turret_m10`, `Gun_m7_3in` (+ `Muzzle_m7_3in`) in `assets/models/tanks/m4_75_variants.glb`
  ([ADR 0038](../../decisions/0038-conversion-models-as-family-variants.md)); configuration `m10` of
  `data/tanks/allies/m4_75.json`
- Since 2026-12-01 its own family `m10` ([ADR 0026 amendment 2026-12-01](../../decisions/0026-roster-families-configurations.md#amendment-2026-12-01-david-own-role-conversions-are-their-own-tanks)); `data/view/models.json` draws it from `m4_75.glb` + `m4_75_variants.glb`
- Source / licence: own work; references linked only, never committed
- Status: round 1 for the critic; pending David

Renders here (model only; the repo is public, so no third-party image is embedded): `game_view_default.png` (game
camera, 4 headings, M10 next to the M4 75 / 76 / 105 at the same scale), `game_view_far.png`, `closeup_front34.png`,
`closeup_rear34.png`, `from_above.png`, `ortho_side_top_front.png`, `compare_photos.png` (the model at the four photo
angles), `poses.png`. Side by side with the photos and over the drawing: critic pack
`/data/art/work/panzer_lanes/models_t2/m10/critic_r1/` (scratch).

## Variant

**Late-production M10 (GMC M10, GM 6046 twin diesel)** on the M4A2 lower hull, with the **late "duckbill"
counterweights** (the drawing and most survivors: Aberdeen, Overlord, Fyns, Hukou). The early wedge counterweights
are not built (a look question for David). Wartime 3-inch M7 without muzzle brake (the Fyns and Les Meloures
survivors carry postwar brakes; not modelled). No crew, no .50 cal AA MG, no field-fitted overhead cover.

## References

All files in `/data/art/cache/m10/` (outside git, `sources.txt`). Proportions only; never traced or shipped.

- **Drawing**: drawingdatabase.com "M10 tank destroyer", `blueprints/m10-wolverine.gif`, 1521x2371 4-view (front,
  rear, side, top); <https://drawingdatabase.com/m10-tank-destroyer/>; author and licence: unknown, check. It draws a
  late M10 with duckbill counterweights and, on top of the turret, the raised frames of the folding overhead cover
  (a field / late kit; left off: the brief asks for the open top).
- **Photos** (Wikimedia Commons): Aberdeen, BonesBrigade, CC BY-SA 3.0,
  <https://commons.wikimedia.org/wiki/File:Aberdean_proving_grounds_036.JPG>; Les Meloures, CC BY-SA 3.0,
  <https://commons.wikimedia.org/wiki/File:M10_Tank_Destroyer_(1).jpg>; Fyns Militærhistoriske Museum 01-03, Leif
  Jørgensen, CC BY-SA 4.0, <https://commons.wikimedia.org/wiki/File:M10_Tank_Destroyer_at_Fyns_Milit%C3%A6rhistoriske_Museum_02.jpg>;
  Hukou Camp, 玄史生, CC BY-SA 3.0, <https://commons.wikimedia.org/wiki/File:M10_Tank_Destroyer_Right_View_in_Hukou_Camp_20111105.jpg>;
  Overlord Museum, Dave osm, CC BY-SA 4.0, <https://commons.wikimedia.org/wiki/File:Tank_Destroyer-1-OverlordMuseum.jpg>;
  more in `sources.txt`.
- Published data: the data file's refs (afvdatabase after Hunnicutt: hull 597.2 cm, width 305 cm, fire height 211 cm,
  ring 175 cm, gun overhang 85.6 cm; Wikipedia: glacis 55 deg, sides / rear 38 deg, turret sides 15 deg).

**Drawing scale**: one scale fits all three views within ~1 %: 208 px/m side and front, 207 top (hull length 5.94-5.97
from the front mudguard tip to the rear plate, ground contact 3.73 m between the first and last wheel centre, track
gauge 2.11, track width 0.42, ground clearance 0.44). The drawing's road-wheel pairs are spaced 0.83 m (VVSS: 0.76):
the base running gear stays as built. The front / rear views draw the turret ~10 cm taller than the side view; the side
view draws the gun axis 2.17 (front view 2.105, published 2.11). Heights follow the side view, the gun axis the
published value.

## Measured dimensions

x right, y forward of the hull centre (midpoint of the drawn 5.95 m), h above ground; reading accuracy ~2 cm.
The M10 hull centre is the m4_75's: first / last road wheel drawn at y +2.05 / -1.69 (base +2.04 / -1.69).

| Item | Value (m) |
|---|---|
| Hull length | 5.95: front mudguard tip +3.00 to the rear plate crease -2.93 (published 5.97) |
| Width over the upper hull | 2.96 (crease x +-1.48, h 1.29; published 3.05) |
| Hull roof | h 1.79, x +-1.12, from y +1.63 (glacis top) to -2.60 |
| Glacis | from (y 1.63, h 1.79) to (2.31, 1.29): 53.7 deg from vertical (published 55) |
| Upper sides | +-1.12 at h 1.79 to +-1.48 at h 1.29: 35.8 deg (published 38); undercut band to the sponson floor +-1.38 at h 1.16 (drawn 1.10; 1.16 clears the base track) |
| Upper rear plate | (y -2.60, h 1.79) to (-2.93, 1.29): 33.4 deg (published 38); undercut to (-2.84, 1.16) |
| Nose | M4A2 cast sharp-nose cover, raised to the glacis foot: top h 1.29, front y +2.71 (top view 2.72); B363 (2026-12-10): final-drive ends forward of the crease face, drums r 0.33 coaxial with the final drive (y 2.50, h 0.72) to 2.82, tapering inboard from x 0.64 to 0.52 (top view: 2.85 at x 0.6..0.75 with a diagonal from the 2.72 face at x 0.45) |
| Front mudguards | x 0.80..1.48, y 2.30..3.00, top h 1.29, lip to h 1.07-1.12 |
| Turret ring | centre (0, 0), h 1.80 (data). The drawing has no ring; the race arcs drawn outside the narrow turret front (top view) fit a circle of R 1.11 centred at y +0.01 |
| Turret | floor plates h 1.88 (side view 1.875) from y +0.56 (front plate) to -1.07; crease (widest) h 2.06, rear corners (-0.66, +-1.10); top h 2.57 (side view 2.565-2.575), rear corners (-0.78, +-0.80) (top / rear view; front view 0.95): upper sides lean ~31 deg in the drawing (published 15 deg) |
| Duckbill | top flush with the turret top to the tip y -1.86 (tail flat +-0.51); lip h 2.49..2.57 from -1.60; underside from (-1.44, 2.22) to (-1.60, 2.49); rear lower wall from (-1.07, 1.88) to (-1.32, 2.21) |
| Gun shield | block x +-0.56, y 0.52..1.10, h 1.90..2.52; wedge to the front face y 1.355 (x +-0.50, h 2.02..2.36); prow round the tube to y 1.60 |
| Gun | axis h 2.11, trunnion y 0.80 (centre of the shield's rear arc in the side view); muzzle y 3.84 (side view 3.86, top 3.81): ring-to-muzzle 3.84, overhang 0.84 |
| Turret box | length 3.46 (prow +1.60 to tail -1.86), width 2.20, height 0.77 above the ring, centre -0.13 |

## Modelling method (blueprint planes, ADR 0017)

1. Views cut and mapped to metres (`/data/art/work/panzer_lanes/models_t2/m10/tools/views.py`: origin, scale and
   axes per view), metric grid crops (`grid.py`, `grid/`) for every reading.
2. Coordinates in the generator `tools/make_m10_spec.py` (scratch), which adds `hulls.m10`, `turrets.m10`,
   `guns.m7_3in`, `gun_turret.m7_3in` and `data_proposal.m10_shape` to `assets/source/tanks/specs/m4_75_variants.json`
   and leaves every other entry untouched (same JSON layout). Part types as the Sherman variants: `convex` upper hull
   (6 points a side), the M4A2 lower hull and nose copied from `Hull_m4a2` (nose raised 6 cm and pushed 8 cm
   forward), `loft_rings` turret (5 outer + 5 inner rings of 6 points: one closed shell with the open compartment),
   `convex` gun shield, lathes for the bosses, tube, lights.
3. `build_m4_75.py --variants` builds it (headless, deterministic: two builds byte-identical). Additive builder keys
   (only the M10 uses them; every existing node is unchanged, compared per node):
   - turret variant `ring` [x, y, z]: the turret node's origin and pose (the M10 ring is h 1.80, the base 1.92);
   - gun `axis_z` and `data_proposal.guns.<id>.barrel_length_m`, applied only to a gun whose turret has its own
     `ring` (M10: axis 2.11; the data barrel 3.84 already matches);
   - part key `inner_paint` (+ `inner_floor_paint`, `inner_center`, `inner_z_max`): faces of a closed shell that look
     into it take the interior paint (open turret: `olive_drab_dark` walls / bustle, `grille` floor).
4. Overlay check (`tools/overlay_m10.py`): orthographic silhouettes at 208 px/m over the drawing, distance from every
   model edge pixel to the nearest drawn line: **side p50 0.5 / p95 6.2 cm, top 1.0 / 4.3, front 1.4 / 7.7**. The
   p95 / max come from the gun drawn 6 cm lower than the side view (published axis), the base running gear (pair
   spacing, track teeth), the turret top corners in the front view (0.80 vs the front view's 0.95) and parts the
   drawing shows differently (mudguard lips, rear stowage). Limit: the top-view silhouette is the hull outline only,
   and the metric is blind to missing parts (round 1 first had the duckbill 0.4 m short with an equally good number;
   found by looking at the overlay, fixed).

## Designed parts

None: every part follows the drawing or a photo. Game abstractions (not designs): the M10 shares the base M4's
VVSS running gear and track (the drawn pair spacing differs, see above); the interior is a stand-in (floor, breech,
recoil guard rails, radio box, six ready rounds in the bustle) kept dark and cheap, not a reconstruction.

## Readability (game camera) and look choices

- Open top: inner walls and bustle `olive_drab_dark`, floor `grille`, the rim and the front roof plate olive drab:
  from the game camera the turret reads as an open dark well, the six light ready rounds and the breech show in it.
- Gun: the exposed M7 tube is `olive_drab_dark` (a value step under the hull's olive drab; the Sherman tubes are
  base olive drab x0.92) and ~5 % fuller than drawn, so the long thin gun reads as a dark line over the deck and the
  ground, apart from the 75 / 76 (game-camera exception, `_paints` in the spec).
- Bosses for the appliqué armour (12 a side on the hull, 6 a turret side, 6 on the glacis) as 6-sided low domes; the
  turret's many small welded lugs are left off.
- Worn edges: the family recipe; the long straight hull and turret edges break 35 % of the worn faces (family 15 %)
  so the crease lines don't read as trim; no pale rim on the gun shield (as the M4 shields).
- Paint: m4_75 olive drab, weathering on (family settings), white stars on both side plates (0.42 m) and on the engine
  access plate (0.72 m; partly under the duckbill from some headings).

## Triangles

| Node | Triangles (Blender) |
|---|---|
| `Hull_m10` | 3,040 (Hull_m4a2 4,288); B363 nose: 3,248 (Hull_m4a2 4,476) |
| `Turret_m10` | 1,116 |
| `Gun_m7_3in` | 548 |
| M10 loadout (with the base tracks and wheels) | 13,048 (Godot, `check_variants.gd`); B363: 13,183 |

## Checks (round 1)

- Godot `--import`, `check_variants.gd -- m4_75 --proposal <m10-only proposal>` (the m10 configuration with
  `model` {hull m10, turret m10} and its measured shape as the tank's): `m10/m7_3in no kits hull m10 turret m10 tris
  13048 muzzle 3.840 (data 3.840) ok`. With today's data (`--proposal specs/m4_75_variants.json`) the m10 rows fail
  "Gun_m7_3in is posed for turret 'm10', the loadout uses 'm34a1'" until the configuration gets its `model` key; with the
  `model` key the family run fails the m10 rows on "Turret origin (1.800) not on the data ring (h 1.920)":
  `check_variants.gd` reads the ring from the tank's top-level `shape`, not the configuration's, and it also tries the
  excluded Sherman kits on the m10 (code change, see the report).
- `check_weathering.gd -- m4_75_variants`: Hull_m10 alpha mean 0.732 (Hull_m4a2 0.742), Turret_m10 0.936, Gun 0.946.
- Base `m4_75.glb` not rebuilt (sha256 unchanged); in `m4_75_variants.glb` every existing node equals the committed one.
- Gun clearance: elevation +30 / -10 clear at the front and sides; over the rear arc the tube touches the rear deck
  edge below about -6.8 deg (180 deg / -10: the tube runs 9 cm into the deck edge), like B135.

## Data proposal (measured; `data_proposal.m10_shape` in the variants spec, not applied)

Configuration `m10` `shape`: hull length 5.95 (5.97), width **2.96** (3.05), height **1.79** (1.8),
`front_inset_from_m` **1.29** (0.85), `front_top_inset_m` **1.345** (1.3), `rear_inset_from_m` **1.29** (0.8),
`rear_top_inset_m` **0.375** (0.7); turret length **3.46** (2.9), width **2.20** (2.4), height 0.77, pivot 0.0,
`box_offset_m` **-0.13** (-0.45), ring height 1.80; muzzle barrel 3.84, height 2.11 (unchanged). Plus `"model":
{"hull": "m10", "turret": "m10"}`. Team plate: the base's turret-roof position falls over the open compartment;
for the M10 the plate belongs on the front roof plate, turret-local (Godot) [0.0, 0.79, -0.28], size ~[0.7, 0.45]
(needs a per-configuration team plate in the view).

## Rebuild

```bash
python3 /data/art/work/panzer_lanes/models_t2/m10/tools/make_m10_spec.py   # (scratch) writes the m10 entries
blender -b --factory-startup -P assets/source/tanks/build_m4_75.py -- --spec assets/source/tanks/specs/m4_75.json \
    --variants assets/source/tanks/specs/m4_75_variants.json --out assets/models/tanks/m4_75_variants.glb
godot --headless --path . --import
blender -b --factory-startup -P assets/source/tanks/render_variants.py -- --id m4_75 --out <dir> \
    --combos "M10=m7_3in+hull:m10" --views game,front34,rear34,ortho,poses
```

## Known gaps / questions for David

- Counterweights: late duckbill built; the early wedge type would be a second turret variant (look question).
- No .50 cal AA MG on the turret rear, no overhead-cover kit, no spare track links on the glacis / upper sides (common
  in photos), no turret lugs; drawn side-plate stowage is reduced to a crowbar and a box.
- Turret side lean: the top and rear views give ~31 deg, the published value is 15 deg and the front view ~25 deg; the
  model follows the top / rear views.
- Rear-arc depression (above).

## Critique log

- Round 1 (modeller, 2026-12-01): first build; awaiting the critic.
- **B363 nose round 1** (modeller, task sherman-nose, 2026-12-10; family fix, David A58): the sharp cover's crease
  already sat where the drawing has it (2.71), but its final-drive ends were missing: the drawing's top view has them
  at 2.85 outboard of the crease face, the model only the 2.68 drive stub (Overloon photo: the ends reach about the
  track front). Added drums r 0.33 with an inboard taper (front 2.82 at x 0.64..0.835; at x 0.6: 2.61 -> 2.78); crease,
  top joint, flange, bolts, rib, shackles and every other part unchanged (geometry diff: only the nose box).
  Top-view nose overlay p50 / p95 1.0 / 9.0 -> 1.5 / 11.5 cm (the taper is 3 cm short of the drawn diagonal); side
  unchanged. Gun at -10 over the nose: >= 0.44 m (15 deg), whole-hull depression table unchanged. `check_variants --
  m10`: gun_3in/m7_3in ok (13,183 tris); the "no Gun_qf17" FAIL is pre-existing. Family re-bake;
  `closeup_front34.png` re-rendered. Pack `/data/art/work/panzer_lanes/sherman_nose/round1/index.md`.
  **Critic** (fresh, family, `/data/art/work/panzer_lanes/sherman_nose/critic_r1_family.md`): **ready for David**, no
  fix-now. Backlog: from above a ~4 cm V notch between the crease face and the final-drive drum, drum ~4-5 cm ahead of
  the drawn corner line (invisible at the game camera; BUGS B368).

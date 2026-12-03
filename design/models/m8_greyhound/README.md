# m8_greyhound
- Date: 2026-11-30
- Made by: gpt-artist for wave-units
- What: M8 Greyhound, open turret and 37 mm
- Source / licence: own scripted geometry, project palette. Drawings and photographs are proportion references only; not shipped.
- Status: pending David

**Fresh final critic (R2): ready.** Clipped nose, six wheels and open turret sell the M8.
Palette and bevel highlights match the tanks. Two fresh critic rounds with one intervening fix round.
Rear corners and turret-facet close-view polish remain [B096](../../BUGS.md).

## Round 2 — submitted for fresh critique

The front fenders now narrow from 1.26 m off centre at the shoulder to 0.89 m at the tips. The plan overlay follows the cut-off corners rather than drawing a rectangle around the nose. Same wheel stance, turret opening and side bins. Rear plan corners are still squared.

Final views: `closeup_front34.jpg` and `inspection.jpg` (side, top, wreck; opposing traverse/elevation for armed units). Placement footprint unchanged at 2.54 × 5.00 m. Measured neutral live envelope including marker **2.536 wide × 4.950 long × 1.969 high**. **6,204 intact triangles; 1,172 wreck triangles.** SHA-256 both fresh builds: `5f4f0fd43fe7b13abf4bef4a464c0ee62ee37a22699994132fa389573f707653`. Godot import checker passed; no simulation or integration change.

## Round 1 — historical record

`closeup_front34.jpg` is the exported GLB in the tank approval light. `inspection.jpg` shows side, plan, replacement wreck and, for armed models, opposing traverse/elevation samples. All live views explicitly hide Wreck. The wreck is deliberately squat and charred; the half-track chassis siblings use the same collapsed silhouette. The lineup uses both unmodified approved tanks in a matched default perspective camera; no vehicle here is registered in the game yet.

Placement footprint **2.54 × 5.00 m** (width × depth; excludes moving gun). Neutral complete live bounds: 2.536 m wide × 4.950 m long × 1.969 m high (TeamMarker included). Actual neutral muzzle is inside the nominal front bound where a gun exists. **6,164 intact triangles** including marker; **1,172 wreck triangles** counted separately. Both builds SHA-256: `1fe49662011241ff22ca42d6b64be955c06601d0b09feac1a70f0dbb337b075b`.

## Round 1 drawing and overlay

- [The-Blueprints sheet 79779](https://www.the-blueprints.com/blueprints/tanks/tanks-m/79779/view/m8_greyhound/) — artist / licence unknown, check; cached `79779.jpg` (public preview).

Top/side/front cuts are mounted on scaled planes in scratch `m8_greyhound_planes.blend`; per-axis crop registration and explicit geometry coordinates are in [the spec](../../../assets/source/units/specs/m8_greyhound.json). After reimport, every live triangle except TeamMarker is projected back onto those views (`m8_greyhound_overlay.png`, local only). On the side preview the centre of the foremost wheel is approximately u=60 px, corresponding to +1.63 m forward of body centre; the model axle is +1.61 m (signed horizontal difference +1.0 px). This is a check of **one landmark**, not an error bound for the whole mesh. The drawn width/height are normalized to the art footprint, not independently surveyed.

Three axles, glacis height, bare turret shell and 37 mm muzzle follow the side. No accessory MG or aerial as in the drawing. The overlay shows square fender corners extending beyond the clipped corners of the plan; front upper turret is boxier. Deck grilles and open turret read from above; interior is sparse.

## Photographic reference

- [M8 at the Museum of Military History, Vienna.jpg](https://commons.wikimedia.org/wiki/File:M8_at_the_Museum_of_Military_History,_Vienna.jpg) — LeviJr00, CC BY 4.0. Cached `m8_greyhound.jpg`, never committed.

[Rebuild, import contract and review commands](../../../assets/source/units/README.md).

## Texture bake (2026-12-03, task map-assets)

Baked look of the tanks via `assets/source/units/bake/bake_group.py` (group atlas, wreck baked too; geometry and
triangles unchanged). US olive drab. Critic R1: yes / mostly; non-default (red) marker went dark plum, ~5 px (fixed: white base, plate 0.60 × 0.30 m, ~10 × 7 px at default zoom); OD (fixed). Fix round: TeamMarker on the shared white `assets/textures/team_marker.tres`, so the runtime
tint is the true team colour. Critique log and commands: [units README "Texture bake"](../../../assets/source/units/README.md#texture-bake-2026-12-03-task-map-assets).

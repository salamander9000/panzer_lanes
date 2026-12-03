# gmc_cckw
- Date: 2026-11-30
- Made by: gpt-artist for wave-units
- What: GMC CCKW-353, canvas cargo / open cab
- Source / licence: own scripted geometry, project palette. Drawings and photographs are proportion references only; not shipped.
- Status: pending David

**Fresh final critic (R2): ready.** Tandem axles and winch identify it close up; hood star and blue roof marker survive
at native size. Palette and bevel highlights match the tanks. Two fresh critic rounds with one intervening fix round.
Canvas/wreck polish remains [B096](../../BUGS.md); check team swapping when integrated.

## Round 2 — submitted for fresh critique

Deeper tension sags across the four cargo-tilt bays; unchanged tandem, winch, hood star and cab. A 0.74 × 0.70 m blue panel follows the centre bow over the tilt. Its front-facing silhouette and cloth sides remain more squared than the Opel model.

Final views: `closeup_front34.jpg` and `inspection.jpg` (side, top, wreck; opposing traverse/elevation for armed units). Placement footprint unchanged at 2.35 × 6.92 m. Measured neutral live envelope including marker **2.359 wide × 6.920 long × 2.976 high**. **7,560 intact triangles; 1,480 wreck triangles.** SHA-256 both fresh builds: `4aeb66a2f660aa2dbfe2e63a081c9ec0ae137c298e9d2195d5b7d0ee1dd16077`. Godot import checker passed; no simulation or integration change.

## Round 1 — historical record

`closeup_front34.jpg` is the exported GLB in the tank approval light. `inspection.jpg` shows side, plan, replacement wreck and, for armed models, opposing traverse/elevation samples. All live views explicitly hide Wreck. The wreck is deliberately squat and charred; the half-track chassis siblings use the same collapsed silhouette. The lineup uses both unmodified approved tanks in a matched default perspective camera; no vehicle here is registered in the game yet.

Placement footprint **2.35 × 6.92 m** (width × depth; excludes moving gun). Neutral complete live bounds: 2.359 m wide × 6.920 m long × 2.980 m high (TeamMarker included). Actual neutral muzzle is inside the nominal front bound where a gun exists. **7,556 intact triangles** including marker; **1,480 wreck triangles** counted separately. Both builds SHA-256: `16df2ef3f0e5d49bad69d526bee92c4a74f9b17c3ea27849d63e769b5389c4bd`.

## Round 1 drawing and overlay

- [The-Blueprints sheet 43092](https://www.the-blueprints.com/blueprints/trucks/gmc/43092/view/gmc_cckw_353_cargo_truck/) — artist / licence unknown, check; cached `43092.jpg` (public preview).
- [The-Blueprints sheet 21392](https://www.the-blueprints.com/blueprints/trucks/gmc/21392/view/gmc_cckw_353_2_5ton_6x6__1941_/) — artist / licence unknown, check; cached `21392.jpg` (public preview).

Top/side/front cuts are mounted on scaled planes in scratch `gmc_cckw_planes.blend`; per-axis crop registration and explicit geometry coordinates are in [the spec](../../../assets/source/units/specs/gmc_cckw.json). After reimport, every live triangle except TeamMarker is projected back onto those views (`gmc_cckw_overlay.png`, local only). On the side preview the centre of the foremost wheel is approximately u=87 px, corresponding to +2.30 m forward of body centre; the model axle is +2.30 m (signed horizontal difference -0.2 px). This is a check of **one landmark**, not an error bound for the whole mesh. The drawn width/height are normalized to the art footprint, not independently surveyed.

Side: forward wheel, rear tandem and top of the cargo tilt register with sheet 43092; the bumper winch is a different shape. Plan: bumper sits forward of the drawing. Front: radiator/axle comparison only — sheet 21392 has no tall canvas curtain. The Planes of Fame truck has the closed cab and its bed is uncovered. The star, tandem and winch distinguish it from the Blitz; canvas folds are shallow and regular.

## Photographic reference

- [GMC CCKW 1941 closed cab LWB Planes of Fame Air Museum (8262696031).jpg](https://commons.wikimedia.org/wiki/File:GMC_CCKW_1941_closed_cab_LWB_Planes_of_Fame_Air_Museum_(8262696031).jpg) — Tomás Del Coro from Las Vegas, Nevada, USA, CC BY-SA 2.0. Cached `gmc_cckw.jpg`, never committed.

[Rebuild, import contract and review commands](../../../assets/source/units/README.md).

## Texture bake (2026-12-03, task map-assets)

Baked look of the tanks via `assets/source/units/bake/bake_group.py` (group atlas, wreck baked too; geometry and
triangles unchanged). US olive drab, canvas in OD; stars kept as builder geometry. Critic R1: yes / mostly; OD yellower than m4_75 (fixed); four dark canvas rectangles read as windows (backlog); olive canvas instead of tan (taste for David). Fix round: TeamMarker on the shared white `assets/textures/team_marker.tres`, so the runtime
tint is the true team colour. Critique log and commands: [units README "Texture bake"](../../../assets/source/units/README.md#texture-bake-2026-12-03-task-map-assets).

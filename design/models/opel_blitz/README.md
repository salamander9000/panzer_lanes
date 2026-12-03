# opel_blitz
- Date: 2026-11-30
- Made by: gpt-artist for wave-units
- What: Opel Blitz 3-ton 4×2 S, steel cab and canvas tilt
- Source / licence: own scripted geometry, project palette. Drawings and photographs are proportion references only; not shipped.
- Status: pending David

**Fresh final critic (R2): ready.** Bonnet and grille identify it close up; the red roof marker is clear at native size.
Palette and bevel highlights match the tanks. Two fresh critic rounds with one intervening fix round.
Canvas/wreck polish remains [B096](../../BUGS.md); check team swapping when integrated.

## Round 2 — submitted for fresh critique

Narrower grille-end bonnet with curved shoulders lofted through four stations from front to cowl. Three broad canvas bays sag between rounded bows; the maximum crown and bed length remain unchanged. A 0.74 × 0.70 m red patch follows the cloth across a bow instead of hovering over it. The neutral tilt now reads separately from the steel cab; the drawn tall arch is still softer than the miniature.

Final views: `closeup_front34.jpg` and `inspection.jpg` (side, top, wreck; opposing traverse/elevation for armed units). Placement footprint unchanged at 2.27 × 6.10 m. Measured neutral live envelope including marker **2.279 wide × 6.100 long × 2.876 high**. **5,892 intact triangles; 1,152 wreck triangles.** SHA-256 both fresh builds: `16aee51a6250f17de3f9ec4e867904deede437231f43a6ca8c418cc3975a0c7f`. Godot import checker passed; no simulation or integration change.

## Round 1 — historical record

`closeup_front34.jpg` is the exported GLB in the tank approval light. `inspection.jpg` shows side, plan, replacement wreck and, for armed models, opposing traverse/elevation samples. All live views explicitly hide Wreck. The wreck is deliberately squat and charred; the half-track chassis siblings use the same collapsed silhouette. The lineup uses both unmodified approved tanks in a matched default perspective camera; no vehicle here is registered in the game yet.

Placement footprint **2.27 × 6.10 m** (width × depth; excludes moving gun). Neutral complete live bounds: 2.279 m wide × 6.100 m long × 2.880 m high (TeamMarker included). Actual neutral muzzle is inside the nominal front bound where a gun exists. **6,040 intact triangles** including marker; **1,152 wreck triangles** counted separately. Both builds SHA-256: `cad59fba3cd3eeeb72f9af89a1a9a1ac91ac523ea3dbda0e7612ae3f8bfa6e01`.

## Round 1 drawing and overlay

- [The-Blueprints sheet 43130](https://www.the-blueprints.com/blueprints/trucks/opel/43130/view/opel_blitz_3t/) — artist / licence unknown, check; cached `43130.jpg` (public preview).

Top/side/front cuts are mounted on scaled planes in scratch `opel_blitz_planes.blend`; per-axis crop registration and explicit geometry coordinates are in [the spec](../../../assets/source/units/specs/opel_blitz.json). After reimport, every live triangle except TeamMarker is projected back onto those views (`opel_blitz_overlay.png`, local only). On the side preview the centre of the foremost wheel is approximately u=61 px, corresponding to +2.17 m forward of body centre; the model axle is +2.18 m (signed horizontal difference -0.3 px). This is a check of **one landmark**, not an error bound for the whole mesh. The drawn width/height are normalized to the art footprint, not independently surveyed.

The front axle, length of cab and bed, and top of the tilt align in side view. The rear drawn wheel arch is not modelled separately. Plan: ours has a straight grille/bumper, the sheet tapers. Front: our square upper tilt corners are higher than the drawn arch. Overloon truck has an uncovered rear body. Cab roof and bonnet are more angular than the rounded museum truck.

## Photographic reference

- [Opel Blitz at Overloon.JPG](https://commons.wikimedia.org/wiki/File:Opel_Blitz_at_Overloon.JPG) — Alf van Beem, CC0. Cached `opel_blitz.jpg`, never committed.

[Rebuild, import contract and review commands](../../../assets/source/units/README.md).

## Texture bake (2026-12-03, task map-assets)

Baked look of the tanks via `assets/source/units/bake/bake_group.py` (group atlas, wreck baked too; geometry and
triangles unchanged). Dunkelgelb cab, tarp in the tank greens, cross kept. Critic R1: yes / mostly; dark canvas rectangles (backlog); truck panel unchanged in size, now true team colour. Fix round: TeamMarker on the shared white `assets/textures/team_marker.tres`, so the runtime
tint is the true team colour. Critique log and commands: [units README "Texture bake"](../../../assets/source/units/README.md#texture-bake-2026-12-03-task-map-assets).

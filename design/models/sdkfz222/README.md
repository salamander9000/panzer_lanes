# sdkfz222
- Date: 2026-11-30
- Made by: gpt-artist for wave-units
- What: Sd.Kfz. 222, 20 mm KwK 30 and wire grenade screen
- Source / licence: own scripted geometry, project palette. Drawings and photographs are proportion references only; not shipped.
- Status: pending David

**Fresh final critic (R2): ready.** Four-wheel stance and screened turret identify it; compact German scout at native
size. Palette and bevel highlights match the tanks. Two fresh critic rounds with one intervening fix round;
this unit's GLB is unchanged from R1. Shared wreck-polish backlog: [B096](../../BUGS.md).

## Round 2 — submitted for fresh critique

No shape or material change requested. The lattice remains the fine, dark top cue. GLB is byte-identical to R1.

Final views: `closeup_front34.jpg` and `inspection.jpg` (side, top, wreck; opposing traverse/elevation for armed units). Placement footprint unchanged at 2.00 × 4.80 m. Measured neutral live envelope including marker **2.015 wide × 4.720 long × 2.100 high**. **6,248 intact triangles; 844 wreck triangles.** SHA-256 both fresh builds: `697c9639eb0bd1ccaa5c0adf85d0f3e9822042587bb876a1ad5eca78c72a0b5e`. Godot import checker passed; no simulation or integration change.

## Round 1 — historical record

`closeup_front34.jpg` is the exported GLB in the tank approval light. `inspection.jpg` shows side, plan, replacement wreck and, for armed models, opposing traverse/elevation samples. All live views explicitly hide Wreck. The wreck is deliberately squat and charred; the half-track chassis siblings use the same collapsed silhouette. The lineup uses both unmodified approved tanks in a matched default perspective camera; no vehicle here is registered in the game yet.

Placement footprint **2.00 × 4.80 m** (width × depth; excludes moving gun). Neutral complete live bounds: 2.015 m wide × 4.720 m long × 2.100 m high (TeamMarker included). Actual neutral muzzle is inside the nominal front bound where a gun exists. **6,248 intact triangles** including marker; **844 wreck triangles** counted separately. Both builds SHA-256: `697c9639eb0bd1ccaa5c0adf85d0f3e9822042587bb876a1ad5eca78c72a0b5e`.

## Round 1 drawing and overlay

- [The-Blueprints sheet 69983](https://www.the-blueprints.com/blueprints/tanks/ww2-tanks-germany-2/69983/view/sd_kfz__222/) — artist / licence unknown, check; cached `69983.jpg` (public preview).

Top/side/front cuts are mounted on scaled planes in scratch `sdkfz222_planes.blend`; per-axis crop registration and explicit geometry coordinates are in [the spec](../../../assets/source/units/specs/sdkfz222.json). After reimport, every live triangle except TeamMarker is projected back onto those views (`sdkfz222_overlay.png`, local only). On the side preview the centre of the foremost wheel is approximately u=90 px, corresponding to +1.61 m forward of body centre; the model axle is +1.62 m (signed horizontal difference -1.0 px). This is a check of **one landmark**, not an error bound for the whole mesh. The drawn width/height are normalized to the art footprint, not independently surveyed.

Side: wheelbase, belly, deck shoulder, gun and screen crest follow the drawing. Front: model screen has a higher open centre slit and the front armour lacks the brush guards. Plan: rear fenders stop shorter than on the drawing. Lattice reads close up, mainly as a dark band at play scale. Kubinka paint is grey rather than the shared late German palette.

## Photographic reference

- [Sd.Kfz. 222, Kubinka tank museum.jpg](https://commons.wikimedia.org/wiki/File:Sd.Kfz._222,_Kubinka_tank_museum.jpg) — Msgevans00, CC BY-SA 4.0. Cached `sdkfz222.jpg`, never committed.

[Rebuild, import contract and review commands](../../../assets/source/units/README.md).

## Texture bake (2026-12-03, task map-assets)

Baked look of the tanks via `assets/source/units/bake/bake_group.py` (group atlas, wreck baked too; geometry and
triangles unchanged). Dunkelgelb + ger_late patches re-toned as pz4g. Critic R1: yes / yes; chalky edge lines on the hull steps (taste for David); plate 0.50 × 0.30 m. Fix round: TeamMarker on the shared white `assets/textures/team_marker.tres`, so the runtime
tint is the true team colour. Critique log and commands: [units README "Texture bake"](../../../assets/source/units/README.md#texture-bake-2026-12-03-task-map-assets).

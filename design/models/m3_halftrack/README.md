# m3_halftrack
- Date: 2026-11-30
- Made by: gpt-artist for wave-units
- What: M3A1 half-track, .50 cal on the open pulpit ring
- Source / licence: own scripted geometry, project palette. Drawings and photographs are proportion references only; not shipped.
- Status: pending David

**Fresh final critic (R2): ready.** Off-centre MG ring and open troop bed distinguish it without resolving the MG.
Palette and bevel highlights match the tanks. Two fresh critic rounds with one intervening fix round;
this unit's GLB is unchanged from R1. Shared wreck-polish backlog: [B096](../../BUGS.md).

## Round 2 — submitted for fresh critique

No shape or material change requested. The open offset ring is the comparator for the T48. GLB is byte-identical to R1.

Final views: `closeup_front34.jpg` and `inspection.jpg` (side, top, wreck; opposing traverse/elevation for armed units). Placement footprint unchanged at 2.22 × 6.18 m. Measured neutral live envelope including marker **2.250 wide × 6.180 long × 2.752 high**. **7,576 intact triangles; 1,940 wreck triangles.** SHA-256 both fresh builds: `1bef5f74deaad26615abd352b3a905a4fefd13bac12a5887e7450e25ef673315`. Godot import checker passed; no simulation or integration change.

## Round 1 — historical record

`closeup_front34.jpg` is the exported GLB in the tank approval light. `inspection.jpg` shows side, plan, replacement wreck and, for armed models, opposing traverse/elevation samples. All live views explicitly hide Wreck. The wreck is deliberately squat and charred; the half-track chassis siblings use the same collapsed silhouette. The lineup uses both unmodified approved tanks in a matched default perspective camera; no vehicle here is registered in the game yet.

Placement footprint **2.22 × 6.18 m** (width × depth; excludes moving gun). Neutral complete live bounds: 2.250 m wide × 6.180 m long × 2.752 m high (TeamMarker included). Actual neutral muzzle is inside the nominal front bound where a gun exists. **7,576 intact triangles** including marker; **1,940 wreck triangles** counted separately. Both builds SHA-256: `1bef5f74deaad26615abd352b3a905a4fefd13bac12a5887e7450e25ef673315`.

## Round 1 drawing and overlay

- [The-Blueprints sheet 42700](https://www.the-blueprints.com/blueprints/tanks/ww2-tanks-us/42700/view/m3a1_halftrack/) — artist / licence unknown, check; cached `42700.jpg` (public preview).

Top/side/front cuts are mounted on scaled planes in scratch `m3_halftrack_planes.blend`; per-axis crop registration and explicit geometry coordinates are in [the spec](../../../assets/source/units/specs/m3_halftrack.json). After reimport, every live triangle except TeamMarker is projected back onto those views (`m3_halftrack_overlay.png`, local only). On the side preview the centre of the foremost wheel is approximately u=80 px, corresponding to +1.93 m forward of body centre; the model axle is +1.93 m (signed horizontal difference -0.1 px). This is a check of **one landmark**, not an error bound for the whole mesh. The drawn width/height are normalized to the art footprint, not independently surveyed.

Top: off-centre ring and long rectangular troop bay. Side and front: the drawing shows canvas over the bay. This model omits it to expose the ring and benches, so the upper contour intentionally differs. The front wheel lines up well; front bumper on sheet 42700 differs from the model roller. In close-up the split windshield and horizontal shutters read; the ring assembly is simplified.

## Photographic reference

- [M3A1 Half-Track ‘U.S.A.874651’ at the Swabian Farmers and Technology Museum. 23-4-2023 (54930965934).jpg](https://commons.wikimedia.org/wiki/File:M3A1_Half-Track_%E2%80%98U.S.A.874651%E2%80%99_at_the_Swabian_Farmers_and_Technology_Museum._23-4-2023_(54930965934).jpg) — Alan Wilson from Peterborough, Cambs, UK, CC BY-SA 4.0. Cached `m3_halftrack.jpg`, never committed.

[Rebuild, import contract and review commands](../../../assets/source/units/README.md).

## Texture bake (2026-12-03, task map-assets)

Baked look of the tanks via `assets/source/units/bake/bake_group.py` (group atlas, wreck baked too; geometry and
triangles unchanged). US olive drab, half-track tracks keep `tank_track`. Critic R1: yes / mostly; OD yellower than m4_75 (fixed); plate 0.40 × 0.30 m. Fix round: TeamMarker on the shared white `assets/textures/team_marker.tres`, so the runtime
tint is the true team colour. Critique log and commands: [units README "Texture bake"](../../../assets/source/units/README.md#texture-bake-2026-12-03-task-map-assets).

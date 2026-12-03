# sdkfz251_1
- Date: 2026-11-30
- Made by: gpt-artist for wave-units
- What: Sd.Kfz. 251/1 Ausf. D, MG carrier
- Source / licence: own scripted geometry, project palette. Drawings and photographs are proportion references only; not shipped.
- Status: pending David

**Fresh final critic (R2): ready.** Plain bonnet and open bed read as the MG carrier; flank camo no longer distracts.
Palette and bevel highlights match the tanks. Two fresh critic rounds with one intervening fix round.
Shared wreck-polish backlog: [B096](../../BUGS.md).

## Round 2 — submitted for fresh critique

Cab, fenders and bonnet now use the plain yellow base entry; the troop bay and flanks retain the existing three-colour pattern. The small pale MG shield separates from the dark opening without a repaint of the full chassis. The common bay floor now stops at the lower end of the inclined doors rather than projecting horizontally through the tail.

Final views: `closeup_front34.jpg` and `inspection.jpg` (side, top, wreck; opposing traverse/elevation for armed units). Placement footprint unchanged at 2.10 × 5.80 m. Measured neutral live envelope including marker **2.108 wide × 5.822 long × 2.039 high**. **7,644 intact triangles; 2,596 wreck triangles.** SHA-256 both fresh builds: `66038ec3b8c9826b4f364f14ebb20d34493eb3219386574021ee7e5d056fdb17`. Godot import checker passed; no simulation or integration change.

## Round 1 — historical record

`closeup_front34.jpg` is the exported GLB in the tank approval light. `inspection.jpg` shows side, plan, replacement wreck and, for armed models, opposing traverse/elevation samples. All live views explicitly hide Wreck. The wreck is deliberately squat and charred; the half-track chassis siblings use the same collapsed silhouette. The lineup uses both unmodified approved tanks in a matched default perspective camera; no vehicle here is registered in the game yet.

Placement footprint **2.10 × 5.80 m** (width × depth; excludes moving gun). Neutral complete live bounds: 2.108 m wide × 5.822 m long × 2.039 m high (TeamMarker included). Actual neutral muzzle is inside the nominal front bound where a gun exists. **7,644 intact triangles** including marker; **2,596 wreck triangles** counted separately. Both builds SHA-256: `06f6f9953016a5dd6b6869e596929053e2b7ba39f3928a2a00f44faa7fe231eb`.

## Round 1 drawing and overlay

- [The-Blueprints sheet 72568](https://www.the-blueprints.com/blueprints/tanks/ww2-tanks-germany-2/72568/view/sd_kfz__251_ausf_d/) — artist / licence unknown, check; cached `72568.jpg` (public preview).

Top/side/front cuts are mounted on scaled planes in scratch `sdkfz251_1_planes.blend`; per-axis crop registration and explicit geometry coordinates are in [the spec](../../../assets/source/units/specs/sdkfz251_1.json). After reimport, every live triangle except TeamMarker is projected back onto those views (`sdkfz251_1_overlay.png`, local only). On the side preview the centre of the foremost wheel is approximately u=51 px, corresponding to +2.33 m forward of body centre; the model axle is +2.32 m (signed horizontal difference +1.2 px). This is a check of **one landmark**, not an error bound for the whole mesh. The drawn width/height are normalized to the art footprint, not independently surveyed.

Side: the bonnet-to-driver break and track contact follow the line. The storage boxes and bay floor extend into the sloping rear outline; the MG shield and forward vision slots are simplified. Front: deck opening is open in place of the rear AA mount drawn. Distinct open bay and MG; benches and plate interiors are quite clean.

## Photographic reference

- [Sd.Kfz.251-1 Ausf.D, Germany, registration WH-1785098, 1943 - Collings Foundation - Massachusetts - DSC06802.jpg](https://commons.wikimedia.org/wiki/File:Sd.Kfz.251-1_Ausf.D,_Germany,_registration_WH-1785098,_1943_-_Collings_Foundation_-_Massachusetts_-_DSC06802.jpg) — Daderot, CC0. Cached `sdkfz251_1.jpg`, never committed.

[Rebuild, import contract and review commands](../../../assets/source/units/README.md).

## Texture bake (2026-12-03, task map-assets)

Baked look of the tanks via `assets/source/units/bake/bake_group.py` (group atlas, wreck baked too; geometry and
triangles unchanged). Dunkelgelb + patches. Critic R1: yes / yes; non-default (blue) marker went dark navy (fixed: white base, plate 0.50 × 0.36 m, ~9 × 6 px); dark speckled bay (pre-existing). Fix round: TeamMarker on the shared white `assets/textures/team_marker.tres`, so the runtime
tint is the true team colour. Critique log and commands: [units README "Texture bake"](../../../assets/source/units/README.md#texture-bake-2026-12-03-task-map-assets).

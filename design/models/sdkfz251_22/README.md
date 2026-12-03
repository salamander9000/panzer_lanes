# sdkfz251_22
- Date: 2026-11-30
- Made by: gpt-artist for wave-units
- What: Sd.Kfz. 251/22 Ausf. D, 7.5 cm PaK 40
- Source / licence: own scripted geometry, project palette. Drawings and photographs are proportion references only; not shipped.
- Status: pending David

**Fresh final critic (R2): ready.** The dark PaK 40 barrel is traceable against the yellow bonnet at native size.
Palette and bevel highlights match the tanks. Two fresh critic rounds with one intervening fix round.
The comparison is labelled wartime evidence plus a museum gun inset, not an intact museum vehicle.
Shared wreck-polish backlog: [B096](../../BUGS.md).

## Round 2 — submitted for fresh critique

Same bonnet/cab and floor change as the /1. A subdued olive shaft now crosses a continuous yellow bonnet, instead of a yellow shaft disappearing into camo. The PaK shield is a single quiet base-yellow colour with its existing bevel outline. Gun geometry and neutral muzzle are unchanged; no extra barrel reach.

Final views: `closeup_front34.jpg` and `inspection.jpg` (side, top, wreck; opposing traverse/elevation for armed units). Placement footprint unchanged at 2.10 × 5.80 m. Measured neutral live envelope including marker **2.108 wide × 5.822 long × 2.139 high**. **7,888 intact triangles; 2,596 wreck triangles.** SHA-256 both fresh builds: `a6c7877e8cd12e0d0662aa24edfa31d8c34c9efd60822188742fc545a2d61dc6`. Godot import checker passed; no simulation or integration change.

## Round 1 — historical record

`closeup_front34.jpg` is the exported GLB in the tank approval light. `inspection.jpg` shows side, plan, replacement wreck and, for armed models, opposing traverse/elevation samples. All live views explicitly hide Wreck. The wreck is deliberately squat and charred; the half-track chassis siblings use the same collapsed silhouette. The lineup uses both unmodified approved tanks in a matched default perspective camera; no vehicle here is registered in the game yet.

Placement footprint **2.10 × 5.80 m** (width × depth; excludes moving gun). Neutral complete live bounds: 2.108 m wide × 5.822 m long × 2.139 m high (TeamMarker included). Actual neutral muzzle is inside the nominal front bound where a gun exists. **7,888 intact triangles** including marker; **2,596 wreck triangles** counted separately. Both builds SHA-256: `77691541b3c530c7415b7c3158f9442ae54b859abab2d32c27f6e608caa45ae1`.

## Round 1 drawing and overlay

- [The-Blueprints sheet 72580](https://www.the-blueprints.com/blueprints/tanks/ww2-tanks-germany-2/72580/view/sd_kfz__251_22_ausf_d_7_5cm_pak_40_l46/) — artist / licence unknown, check; cached `72580.jpg` (public preview).

Top/side/front cuts are mounted on scaled planes in scratch `sdkfz251_22_planes.blend`; per-axis crop registration and explicit geometry coordinates are in [the spec](../../../assets/source/units/specs/sdkfz251_22.json). After reimport, every live triangle except TeamMarker is projected back onto those views (`sdkfz251_22_overlay.png`, local only). On the side preview the centre of the foremost wheel is approximately u=57 px, corresponding to +2.33 m forward of body centre; the model axle is +2.32 m (signed horizontal difference +0.6 px). This is a check of **one landmark**, not an error bound for the whole mesh. The drawn width/height are normalized to the art footprint, not independently surveyed.

The /1 and /22 share chassis station coordinates, changing the gun, mount and shield. Side: barrel tip and roadwheel run register with /22 drawing; shield slope is steeper and the rear storage boxes stick outside the tail line. Front: simplified shield halves, mouth and bridge, without the real vision slots. No verified preserved exact /22 museum vehicle found. Exact wartime image plus real museum gun inset in sheet 04: neither the gun alone nor the /1 photo is labelled a surviving /22.

## Photographic reference

- [7,5-cm-Pak 40 Museum Raverside Belgien.jpg](https://commons.wikimedia.org/wiki/File:7,5-cm-Pak_40_Museum_Raverside_Belgien.jpg) — Reisender.ab, CC BY-SA 4.0. Cached `sdkfz251_22.jpg`, never committed.
- [Exact vehicle, ETO Report 308](https://commons.wikimedia.org/wiki/File:ETO_Report_308,_Sd._Kfz._251-22.png) — Office of the Chief Ordnance Officer, public domain, `eto308.png`. Period record, not a photograph of a museum installation. [Collings Ausf. D chassis](https://commons.wikimedia.org/wiki/File:Sd.Kfz.251-1_Ausf.D,_Germany,_registration_WH-1785098,_1943_-_Collings_Foundation_-_Massachusetts_-_DSC06802.jpg) — Daderot, CC0.

[Rebuild, import contract and review commands](../../../assets/source/units/README.md).

## Texture bake (2026-12-03, task map-assets)

Baked look of the tanks via `assets/source/units/bake/bake_group.py` (group atlas, wreck baked too; geometry and
triangles unchanged). Dunkelgelb + patches, olive gun shaft kept. Critic R1: yes / yes; plate 0.50 × 0.36 m. Fix round: TeamMarker on the shared white `assets/textures/team_marker.tres`, so the runtime
tint is the true team colour. Critique log and commands: [units README "Texture bake"](../../../assets/source/units/README.md#texture-bake-2026-12-03-task-map-assets).

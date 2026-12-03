# t48_gmc
- Date: 2026-11-30
- Made by: gpt-artist for wave-units
- What: T48 57 mm Gun Motor Carriage, M3 chassis
- Source / licence: own scripted geometry, project palette. Drawings and photographs are proportion references only; not shipped.
- Status: pending David

**Fresh final critic (R2): ready with caveat.** Convincing gun carrier close up; at native size the widened shield
reads before the barrel. Palette and bevel highlights match the tanks. Two fresh critic rounds with one intervening
fix round. Unlabelled moving-wave identification and recessed marker visibility from both headings await integration
([B095](../../BUGS.md)); shared wreck polish [B096](../../BUGS.md).

## Round 2 — submitted for fresh critique

Broadened the rear ends of the swept shield to 2.174 m nominal width (approximately 160 px at 72.5 px/m in the calibrated front drawing), not the whole hull. The plan narrows to a front centre face, with bevelled wings returning aft, following sheet 75675. Shared worn olive on shield and tube stands above the darker drab bonnet. The small blue marker moves from the hood to the right rear bench. In the front overlay the tips now register near the outer shield corners; the unclosed central crest sits lower than the silhouette on the sheet. No change to tip or trunnion.

Final views: `closeup_front34.jpg` and `inspection.jpg` (side, top, wreck; opposing traverse/elevation for armed units). Placement footprint unchanged at 2.22 × 6.18 m. Measured neutral live envelope including marker **2.250 wide × 6.180 long × 2.284 high**. **7,492 intact triangles; 1,940 wreck triangles.** SHA-256 both fresh builds: `4f292c6461ddf64169464c5abe3227d00bd0d8373bd7a313c87e98e5343f6e6a`. Godot import checker passed; no simulation or integration change.

## Round 1 — historical record

`closeup_front34.jpg` is the exported GLB in the tank approval light. `inspection.jpg` shows side, plan, replacement wreck and, for armed models, opposing traverse/elevation samples. All live views explicitly hide Wreck. The wreck is deliberately squat and charred; the half-track chassis siblings use the same collapsed silhouette. The lineup uses both unmodified approved tanks in a matched default perspective camera; no vehicle here is registered in the game yet.

Placement footprint **2.22 × 6.18 m** (width × depth; excludes moving gun). Neutral complete live bounds: 2.250 m wide × 6.180 m long × 2.279 m high (TeamMarker included). Actual neutral muzzle is inside the nominal front bound where a gun exists. **7,444 intact triangles** including marker; **1,940 wreck triangles** counted separately. Both builds SHA-256: `304f591d946ca0b015a6a3b13302f3b6f05878e4ddb580c96937d4fafb1a89ef`.

## Round 1 drawing and overlay

- [The-Blueprints sheet 75675](https://www.the-blueprints.com/blueprints/tanks/tanks-t/75675/view/t48_57mm_gun_motor_carriage/) — artist / licence unknown, check; cached `75675.jpg` (public preview).

Top/side/front cuts are mounted on scaled planes in scratch `t48_gmc_planes.blend`; per-axis crop registration and explicit geometry coordinates are in [the spec](../../../assets/source/units/specs/t48_gmc.json). After reimport, every live triangle except TeamMarker is projected back onto those views (`t48_gmc_overlay.png`, local only). On the side preview the centre of the foremost wheel is approximately u=85 px, corresponding to +2.07 m forward of body centre; the model axle is +1.93 m (signed horizontal difference +11.3 px). This is a check of **one landmark**, not an error bound for the whole mesh. The drawn width/height are normalized to the art footprint, not independently surveyed.

Side: mule wheels/roller on the leading end, four small bogie wheels and the short forward projection agree broadly; roofless bay follows the side plate rather than the shield top. The front silhouette exposes a smaller shield than the line drawing; gun mount sits further aft relative to the windscreen. The ring and .50 are absent. Kubinka comparison shows the high shield is a key recognition cue.

## Photographic reference

- [SU-57 ‘39’ - Patriot Museum, Kubinka (24524066328).jpg](https://commons.wikimedia.org/wiki/File:SU-57_%E2%80%9839%E2%80%99_-_Patriot_Museum,_Kubinka_(24524066328).jpg) — Alan Wilson from Stilton, Peterborough, Cambs, UK, CC BY-SA 2.0. Cached `t48_gmc.jpg`, never committed.

[Rebuild, import contract and review commands](../../../assets/source/units/README.md).

## Texture bake (2026-12-03, task map-assets)

Baked look of the tanks via `assets/source/units/bake/bake_group.py` (group atlas, wreck baked too; geometry and
triangles unchanged). US olive drab. Critic R1: yes / mostly; OD yellower than m4_75 (fixed); plate 0.40 × 0.30 m. Fix round: TeamMarker on the shared white `assets/textures/team_marker.tres`, so the runtime
tint is the true team colour. Critique log and commands: [units README "Texture bake"](../../../assets/source/units/README.md#texture-bake-2026-12-03-task-map-assets).

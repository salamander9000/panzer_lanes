# Wave vehicle miniatures
- Date: 2026-11-30
- Made by: gpt-artist for wave-units
- What: eight own scripted GLBs; round 2 for final independent critique
- Source / licence: own work; reference photographs and blueprint previews are local only
- Status: pending David

From the repository root:

```sh
/data/hotf/tools/blender.sh -b --factory-startup --python-exit-code 1 -P assets/source/units/build_units.py
# second fresh build: append -- --out /data/art/work/panzer_lanes/wave_units/round2/build2
godot --headless --path . --import
godot --headless --path . --script res://assets/source/units/check_units.gd
/data/hotf/tools/blender.sh -b --factory-startup -P assets/source/units/render_units.py
python3 assets/source/units/compose_review.py
```

Only `specs/*.json`, this builder, the existing tank helper modules and the shared palette/track PNGs are needed to rebuild the GLBs. No third-party models or image dependencies. Meshes made with `build_tank.Node`, `finalize`, `Palette`, M4's canonical ordering and sorted bevels, Pz IV's loft, track UV and GLB helpers. The builder reads the tank palette and track images, never runs the tank builds. Units import onto the existing `tank_palette.tres` and `tank_track.tres`.

## Modelling and audit

The sheet links in the eight model READMEs refer to **public previews of orthographic drawings**, not measurements taken from surviving hulls. Drawings/photos, including licence-unknown previews, are for proportion reference only and must not be published. Local sources: `/data/art/cache/wave_units/`; tool logs, overlays and R1 copies: `/data/art/work/panzer_lanes/wave_units/`. `reference_planes.py` creates an aligned Blender workspace per ID, with an actual textured mesh plane for each view: top on z=-0.01, side x=1.6, front y=-4. The `views` entries in each spec record source sheet id, crop pixel rectangle, crop-local origin and separate px/m. These register drawing body endpoints to an **approximate art-scale** envelope and tire contact to ground; they are not metrology of tracks, weapons or operators. Coordinates are authored in metres: plan extent first, add side height stations and wheel centres, then use the front to set transverse shoulders and width. `sections` rows run nose to tail: `[longitudinal_y, lower_halfwidth, lower_z, shoulder_halfwidth, shoulder_z, top_halfwidth, top_z]`. `bay`, turret polygon, axes and deck/cab coordinates share that frame. Shared chassis functions for each half-track pair; different weapon furniture. Interior details, stencils and wheel/tread relief are simplified. No operator, internal mechanisms or functional weapon parts.

To repeat the drawing check with cached reference cuts installed:

```sh
/data/hotf/tools/blender.sh -b --factory-startup -P assets/source/units/reference_planes.py -- --overlay
python3 assets/source/units/overlay.py
```

This saves scratch `*_planes.blend` with the GLB and the three textured planes. The overlay projects every re-imported intact polygon except TeamMarker through the plane calibration. The red contour in `*_overlay.png` is the projected silhouette, not hand-drawn evidence. Inspect at native sheet resolution: no numerical registration accuracy is claimed. The reference setup without `--overlay` needs no GLBs. Review boards go only to `/data/panzer_lanes/review/2026-11-30_wave_units/`; individual model-only views under `design/models/<id>/` are safe to publish.

## Scene contract

Raw glTF: one named identity root with children `Body`, `TeamMarker`, `Wreck`; both root and Body carry `unit_id: string`, `footprint_m: [width,depth]` (m, excludes the moving weapon), `units: "metres"`, `origin: "footprint_center_ground"`, `front_axis: "-Z"`. Dimensions are nominal placement envelopes within the checker's 5 cm visual-detail tolerance. Blender +Y forward becomes Godot -Z. Armoured cars: Body > Turret > Gun > Muzzle. Half-tracks: Body > Gun > Muzzle. Trucks have none. `WheelsL/R` are grouped meshes, not independently spinnable wheel nodes. Half-tracks also have `TrackL/R` UV-scroll meshes and `Body.track_link_pitch_m`. Later view code must duplicate materials per instance for scroll/team colours. The marker is a separate solid default red/blue mesh, not an allegiance rule.

**Visibility:** each `.glb.import` uses `import_units.gd`; Godot 4.7 wraps the asset in an extra identity Node3D. The hook removes that redundant level, transfers metadata, preserves direct siblings and sets Wreck invisible. Live = Body and TeamMarker; destroyed = Wreck alone. Raw glTF has no portable hidden state; hide Wreck yourself in any third-party viewer. Import is not gameplay integration. Art test poses are illustrative: cars yaw ±95°, half-tracks ±14°, all elevate +13° / depress −5°. These are not weapon-operation or historical firing limits.

## R1 submission (historical)

| ID | Footprint X × Z (m) | Intact triangles | Wreck triangles |
|---|---|---:|---:|
| `gmc_cckw` | 2.35 × 6.92 | 7556 | 1480 |
| `m3_halftrack` | 2.22 × 6.18 | 7576 | 1940 |
| `m8_greyhound` | 2.54 × 5.00 | 6164 | 1172 |
| `opel_blitz` | 2.27 × 6.10 | 6040 | 1152 |
| `sdkfz222` | 2.00 × 4.80 | 6248 | 844 |
| `sdkfz251_1` | 2.10 × 5.80 | 7644 | 2596 |
| `sdkfz251_22` | 2.10 × 5.80 | 7888 | 2596 |
| `t48_gmc` | 2.22 × 6.18 | 7444 | 1940 |

Two fresh headless builds, all eight pairs byte-identical (SHA-256 and measured neutral bounds in `round1_manifest.json`). Godot checker: eight scenes, zero failures, zero warnings. No game code, balance or collision representation is implied.

## Final R2 fix round

The R1 critic identified two gun carriers whose gun was lost against the hood and two truck team marks that read as pinpricks at default scale. R2 gives the T48 the broad swept shield of sheet 75675, keeps a lighter OD shaft against drab, and moves its marker off the hood. Both 251s keep three-colour flanks but have a plain yellow bonnet/cowl; the /22 gets an olive shaft and a quiet shield. Both truck cloth patches span 0.74 × 0.70 m and conform to bow and sag. The Opel has a narrower-crowned bonnet and three broad cargo-canvas bays; the GMC retains four. The M8's forward fender corners follow the clipped plan. No new palette cells, reference images, gameplay changes or different camera. No change in the nominal footprints, gun pivot or muzzle transforms, and no changes to wrecks. The 222 and M3A1 GLBs exactly match R1.

| ID | Placement W × D (m) | Measured live W × D × H (m) | Live tris | Wreck tris |
|---|---|---|---:|---:|
| `gmc_cckw` | 2.35 × 6.92 | 2.359 × 6.920 × 2.976 | 7560 | 1480 |
| `m3_halftrack` | 2.22 × 6.18 | 2.250 × 6.180 × 2.752 | 7576 | 1940 |
| `m8_greyhound` | 2.54 × 5.00 | 2.536 × 4.950 × 1.969 | 6204 | 1172 |
| `opel_blitz` | 2.27 × 6.10 | 2.279 × 6.100 × 2.876 | 5892 | 1152 |
| `sdkfz222` | 2.00 × 4.80 | 2.015 × 4.720 × 2.100 | 6248 | 844 |
| `sdkfz251_1` | 2.10 × 5.80 | 2.108 × 5.822 × 2.039 | 7644 | 2596 |
| `sdkfz251_22` | 2.10 × 5.80 | 2.108 × 5.822 × 2.139 | 7888 | 2596 |
| `t48_gmc` | 2.22 × 6.18 | 2.250 × 6.180 × 2.284 | 7492 | 1940 |

All eight pairs byte-identical, hashes and neutral AABBs in `round2_manifest.json`, previous builds retained in `round1_manifest.json`. `--import` then `check_units.gd`: **8 assets, 0 failures, 0 warnings**. R2 audit in `/data/art/work/panzer_lanes/wave_units/round2/`, including both SHA lines per GLB, checker and import logs, overlays, marked-up and unlabelled crops. `05_native_wave_comparison.png` in the central review directory compares R1/R2 native pixels for the carriers and supply vehicles (supplementary only; the four main sheets retain their R1 dimensions and cameras). One geometry/material pass completed; remaining issues go to review, not another builder iteration.

Native crop check: largest contiguous red/blue patch (4-connected, R−G and R−B >22 for red; B−G and B−R >16 for blue) grows from 5×5 px to 16×13 px on the Blitz and from 5×4 px to 16×13 px on the CCKW. These are axis-aligned pixel bounds for this angle/light, not a guarantee on other terrain. The T48 shield is a much broader V in plan; its lighter shaft is still less pronounced against olive paint than the German gun is against yellow. The import hook clears each hoisted child owner before reparenting and restores it afterwards; all eight scenes reimported without warnings.

## Fresh final critic

Two independent fresh GPT critic sessions, one intervening geometry/material fix round. All eight ready to show
David; historical types and palette/bevel-highlight style match the tanks. The T48 has a caveat: its widened shield
distinguishes it from the M3A1 at native size, but the barrel takes a second look. Check unlabelled identification in
a moving wave and its recessed marker from both headings after integration. Minor leftovers: generic wreck-family
identity, regular truck canvas folds, M8 rear corners/turret facets. Recorded in design/BUGS.md B095-B096.
Critic reports (scratch): `/data/art/work/panzer_lanes/wave_units/critic_round1.md` and `critic_round2.md`.
No further geometry round recommended. This is camera-matched render evidence, not a live gameplay test.

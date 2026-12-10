# cckw_rocket
- Date: 2026-12-10
- Made by: modeller (US side) for task wave-models (ADR 0063 heavy siege slot)
- What: GMC CCKW-353 2.5 ton 6x6 with a 4.5 in rocket launcher (3 x 8 tubes) on a low turntable in the open bed
- Source / licence: own scripted geometry (`assets/source/units/wave2_us.py`, spec `specs/cckw_rocket.json`), tank
  palette; drawings and photos are proportion references only, never shipped
- Status: round 2 (fix round) submitted; pending David

## Look at these first

Model-only renders here: `closeup_front34.jpg` (baked, approval light), `inspection.jpg` (side, plan, wreck, rear 3/4, weapon poses at the data arc). Critic packs (scratch): round 1 `/data/art/work/panzer_lanes/wave_models/us/r1/INDEX.md`, round 2 `.../us/r2/INDEX.md`.

## Variant modelled and why

The truck is the gmc_cckw (same cab, bonnet, chassis, bed and wheel numbers; module copy of `build_units.trucks`, US
branch) without the canvas and bows, so the bed and the launcher read from above and it is not the supply truck.
Wartime use: T27 "Xylophone" launchers were carried in CCKW beds (photo `t27_01`, two launchers in one bed; their tubes
appear to rise toward the rear). The forward-facing rest pose here is a designed game choice (the slot fires ahead).
Contract Body > Gun > Muzzle, no tracks; Muzzle at the centre of the tube mouths.

## References

| File (local cache) | What | URL | Author | Licence |
|---|---|---|---|---|
| `/data/art/cache/wave_models/cckw_rocket/t27_01.jpg` .. `t27_07.jpg` | wartime photos and TM 9-394 figures 3 / 4 (T27, its tubular mount) | https://alternathistory.ru/yurij-pasholok-4-5-inch-multiple-rocket-launcher-t27-kak-mini-katyushi-v-amerikanskom-ispolnenii/ | unknown, check (likely US Army / TM) | unknown, check |
| `/data/art/cache/wave_units/gmc_cckw/{side,top,front}.png` | the gmc_cckw cuts (sheets 43092, 21392) | see `design/models/gmc_cckw/README.md` | | unknown, check |
| TM 9-394 text (tube 7.5 ft, 4.5 in, -5..+45 deg, no traverse; T27E2 = 24 tubes in three rows of eight) | https://djvu.online/file/YA6K4zsSf5e8K | War Department | public domain |

## Designed parts (ADR 0017: small, plausible, labelled)

- **The launcher fit.** Rack after the T27E2 (24 tubes, three rows of eight, tubes 2.29 m long, 4.5 in bore, real
  tube r 0.062 m, 0.15 m pitch) with T27-style spacer bands and side rails, on a T27-style tubular A-frame (TM 9-394 fig.
  4) and an elevating hand wheel. **Designed:** the low turntable in the bed (r 0.62 m, at y -1.75 m) that gives the data
  arc 120 (the T27 had no traverse) and the forward-facing pose. Rest elevation 25 deg, trunnion 2.00 m, 55 % from the
  mouth: the lowest row's line of fire passes ~0.4 m over the cab back and clears the whole cab roof (round 2). Borrowed: tube, rack layout and mount from TM 9-394 / the T27E2 description.
- Rocket crates (M8 rockets) at the tailgate: one row of three generic wooden boxes.

The overlay covers the truck only (the launcher has no drawing).

## Measured dimensions (model)

| Item | Value | Data | Notes |
|---|---|---|---|
| Length x width x height (live) | 6.92 x 2.36 x 2.72 m | shape 6.5 x 2.2 x 2.5 | as gmc_cckw (6.92 x 2.36 x 2.98 with canvas) |
| Traverse axis (Gun) | (0, -1.75), mouth centre z 2.53 | | |
| Muzzle | z 2.53, y -0.61 | muzzle_height_m 2.2, muzzle_offset_m 1.0 | proposal: 2.5 / -0.6 (the mouths are behind the centre) |
| Triangles | live 7,936 (Body 3,016, Gun 1,412, wheels 2 x 1,732, plate 44), wreck 1,412 | | |

## Clearance

At rest the lowest tube end is ~1.38 m, bed sides 1.56 m (inside the bed). At the +-60 deg data arc the rear tube
corners come within ~1 cm of the bed side slats. The mouths sit 1.04 m behind the cab back; the lowest row's line of
fire is at ~2.85 m over the cab back and rises over the roof (2.46-2.48 m).

## Team plate

0.60 x 0.45 m on the cab roof (marker [0, 0.85, 2.492]): the roof stays clear of the rack at every traverse.

## Known gaps

No firing cables, sight or generator; crates generic; cab, bed and wheels as gmc_cckw (its known gaps apply).

## Texture bake and checks

Group bake `units_us2` (`assets/source/units/bake/units_us2.json`, a copy of the units_us paint, weathering and wreck
config except `olive_drab_worn`, kept and toned pale 130/124/88 for the weapon parts (round 2); one 2048 atlas for the four US wave2 units, 72 px/m) and the super paint `units_us2_super` (copy of
units_us_super, brown_black_r2). Materials: `units_us2_body` (`assets/textures/units/units_us2/units_us2_body.tres`),
super `units_us2_super_body.tres`; TeamMarker on the shared white `team_marker.tres`. `check_units.gd` and
`check_baked.gd` pass for this id. Builder glb SHA-256 (two fresh builds identical, before the bake):
`8df6ac575fb53405b1120956bcba1770a7eed90e59f875e4d4a13e5fe3c1edc9 (round 2)`.

## Critique log

- Round 1 (2026-12-10): submitted; truck overlay (gmc_cckw cuts, launcher excluded) side p50 1.6 / p95 17.4 cm,
  plan p50 1.5 / p95 20.7 cm, front p50 1.7 / p95 6.3 cm.
- Critic R1: identity yes, the strongest slot read; fix now S3: the designed fit could not fire (lower rows through the
  cab roof). Round 2: turntable 0.9 m rearward, rest elevation 25 deg, trunnion 2.00 m (rack area from above about the
  same), crates one row at the tailgate; README / spec no longer cite `t27_01` for forward fire. Backlog (S4): rear tube
  ends near the bed slats at +-60 deg. Taste for David: crate colour. Cab canvas now painted `olive_drab` explicitly
  (same baked tone as before; units_us2 keeps `olive_drab_worn` as a pale tone for the weapons).

# m3_75_hmc
- Date: 2026-12-10
- Made by: modeller (US side) for task wave-models (ADR 0063 light siege slot)
- What: 75 mm Howitzer Motor Carriage T30 (game name M3 75 mm HMC): M3 half-track with the 75 mm pack howitzer M1A1
  on mount T10 behind the cab and the tall wedge shield
- Source / licence: own scripted geometry (`assets/source/units/wave2_us.py`, spec `specs/m3_75_hmc.json`), tank
  palette; drawings and photos are proportion references only, never shipped
- Status: round 2 (fix round) submitted; pending David

## Look at these first

Model-only renders here: `closeup_front34.jpg` (baked, approval light), `inspection.jpg` (side, plan, wreck, rear 3/4, weapon poses at the data arc). Critic packs (scratch): round 1 `/data/art/work/panzer_lanes/wave_models/us/r1/INDEX.md`, round 2 `.../us/r2/INDEX.md`.

## Variant modelled and why

Production T30 with the full shield (the unshielded pilots never fought): M3 fighting compartment, windscreen armour
hinged at its foot and folded forward onto the bonnet (afvdatabase / TM 9-710 fig. 13), howitzer firing forward over
the cab, rear .50 on its pedestal (TM 9-2800). The shield traverses with the howitzer (`Gun` node; the real traverse
is 22.5 deg each way, data arc 90). Body > Gun > Muzzle.

## References

| File (local cache `/data/art/cache/wave_models/m3_75_hmc/`) | What | URL | Author | Licence |
|---|---|---|---|---|
| `75670.jpg` | side / front / rear / plan preview | https://www.the-blueprints.com/blueprints/tanks/tanks-t/75670/view/t30_75mm_gun_motor_carriage/ | Dr Dan Saranga (per site) | unknown, check |
| `england_1943.jpg` | T30, England 17 March 1943 | https://commons.wikimedia.org/wiki/File:75mm-HMC-T30-England-19430317-usasc-1.jpg | US Army Signal Corps | public domain |
| `tm9710.jpg` | TM 9-710 fig. 13 | https://commons.wikimedia.org/wiki/File:TM-9-710-75mm-HMC-T30-1.jpg | US War Department | public domain |
| `sicily_1943.jpg` | 82nd Recon, Sicily 1943 | https://commons.wikimedia.org/wiki/File:75mm-HMC-T30-82Recon-2ADiv-Ribera-Sicily-19430725-usasc-1.jpg | US Army Signal Corps | public domain |
| `tm9_2800.png` | TM 9-2800 data sheet | https://commons.wikimedia.org/wiki/File:TM_9-2800,_Carriage,_Motor,_75-mm_Howitzer,_T30_(G-102).png | War Department | public domain |

Chassis numbers: `specs/m3_halftrack.json`.

## Scale check

Published (afvdatabase, wardrawings): length 6.10 m, width over the side armour 1.96 m, height over the shield 2.30 m,
fire height 2.08 m, howitzer 1.50 m with breech (TM 9-710: 59.1 in). Sheet 75670 at 74.4 px/m (6.18 m model length):
hull top 1.86 m, fire height 2.07 m (agrees), shield top 2.65 m (the published 2.30 is probably the early, lower
shield: Tank Encyclopedia tells of the shield being cut and then restored and extended). Model: 2.60 m.

## Measured dimensions (model)

| Item | Value | Data | Notes |
|---|---|---|---|
| Length x width x height (live) | 6.18 x 2.25 x 2.62 m | shape 6.0 x 2.15 x 2.2 | shield top 2.60 m |
| Trunnion (Gun) | (0, -0.50, 2.07) | | |
| Muzzle | z 2.07, y +0.76 | muzzle_height_m 2.0, muzzle_offset_m 1.2 | proposal: offset 0.8 |
| Shield | 1.80 m wide, z 1.92-2.60, sloped front 37 deg from vertical (published 35), open at the back | | |
| Triangles | live 7,976 (Body 2,580, Gun 640, wheels 2 x 1,716, tracks 2 x 640, plate 44), wreck 2,012 | | |

## Designed parts

None. Read exaggeration (spec `_doc`, round 2): tube radius 0.10 (real ~0.055-0.06, ~1.7x) with a dark 0.15 m muzzle
band and open bore; tube, recuperator, the housing on the tube and a 0.16 m cap on the shield crest in the pale worn
olive drab (`olive_drab_worn`, toned 130/124/88 by the units_us2 bake): from above a light bar across the hull and a
fat stub, a "T".

## Clearance

At the data arc (+-45 deg, twice the real traverse) the shield wings reach the hull side tops; at the real +-22.5 deg
they stay inside. Because the shield is in `Gun`, the art elevation pose tilts it with the tube; the game only yaws.

## Team plate

0.40 x 0.30 m on the bonnet ahead of the folded windscreen (marker [0, 1.85, 1.35]).

## Known gaps

Rear .50 points forward (the drawing shows it to the rear; to the rear it would leave the footprint). Fighting
compartment interior is the M3 bay of `build_units.bay` plus a howitzer table, ammunition bins and the rear fuel tanks
in simple boxes. No sights, trails or spades.

## Texture bake and checks

Group bake `units_us2` (`assets/source/units/bake/units_us2.json`, a copy of the units_us paint, weathering and wreck
config except `olive_drab_worn`, kept and toned pale 130/124/88 for the weapon parts (round 2); one 2048 atlas for the four US wave2 units, 72 px/m) and the super paint `units_us2_super` (copy of
units_us_super, brown_black_r2). Materials: `units_us2_body` (`assets/textures/units/units_us2/units_us2_body.tres`),
super `units_us2_super_body.tres`; TeamMarker on the shared white `team_marker.tres`. `check_units.gd` and
`check_baked.gd` pass for this id. Builder glb SHA-256 (two fresh builds identical, before the bake):
`2add01b33bf51a061a6b363bc67e288eb3795da73802fb11a5ed1a692d3c98ca (round 2)`.

## Critique log

- Round 1 (2026-12-10): submitted; overlay (75670) side p50 1.3 / p95 16.2 cm (rear MG direction, the shield crest),
  plan p50 4.1 / p95 12.3 cm.
- Critic R1: identity mostly; fix now S3: from above (h0 / h150) the howitzer is invisible and the T30 is the T48 at far
  zoom. Round 2: tube r 0.072 -> 0.10 with a dark muzzle band, pale crest cap and pale tube / housing (a "T" from above).
  Backlog (S4): shield wings touch the hull side tops at the +-45 deg data arc; shield tilts in the art elevation pose.
  Taste for David: rear .50 parked forward. Round 2 result: at default zoom the pale crest bar + pale stub read as a "T"
  at h0 / h35 / h150 / h320 (r2 `03_slot_default_*`); at far zoom the T30 shows only a faint pale bar (~2 px) and
  is barely apart from the T48: a geometry limit, for David (non-geometry remedy: HUD / slot icon).

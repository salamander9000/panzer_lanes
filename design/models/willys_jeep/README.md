# willys_jeep
- Date: 2026-12-10
- Made by: modeller (US side) for task wave-models (ADR 0063 fast slot)
- What: Willys MB / Ford GPW 1/4 ton 4x4 with the M31 pedestal and a .50 cal M2 HB
- Source / licence: own scripted geometry (`assets/source/units/wave2_us.py`, spec `specs/willys_jeep.json`), tank palette;
  drawings and photos are proportion references only, never shipped
- Status: round 2 (fix round) submitted; pending David

## Look at these first

Model-only renders here: `closeup_front34.jpg` (baked, approval light), `inspection.jpg` (side, plan, wreck, rear 3/4, weapon poses at the data arc). Critic packs (scratch): round 1 `/data/art/work/panzer_lanes/wave_models/us/r1/INDEX.md`, round 2 `.../us/r2/INDEX.md`; the slot sheet at the game
camera (`03_*`) is the one that matters.

## Variant / mark modelled and why

A late-war MB / GPW (slotted grille, flat wings, rear spare and jerrycan) with the M31 pedestal behind the front seats
and the M2 HB on top, the common ETO .50 jeep (photo Mayen 1945). Windscreen folded forward onto the bonnet so the MG
reads from the game camera (brief); the photo shows it up. Contract Body > Turret (pedestal yaw, data arc 360) > Gun >
Muzzle.

## References

| File (local cache `/data/art/cache/wave_models/willys_jeep/`) | What | URL | Author | Licence |
|---|---|---|---|---|
| `83092.jpg` | 4-view preview (side x2, front, rear, plan) | https://www.the-blueprints.com/blueprints/cars/willys/83092/view/willys_jeep_mb/ | Dr Dan Saranga (per site) | unknown, check |
| `84070.jpg` | side / front / rear with a 1 m bar | https://www.the-blueprints.com/blueprints/cars/willys/84070/view/willys_jeep_mb_1942/ | Dr Dan Saranga (per site) | unknown, check |
| `77405.jpg` | side + plan | https://www.the-blueprints.com/blueprints/cars/willys/77405/view/willys_jeep_mb_1942/ | Dr Dan Saranga (per site) | unknown, check |
| `mayen_1945.jpg` | .50 on the pedestal, Mayen 16 March 1945 | https://commons.wikimedia.org/wiki/File:Jeep_at_Mayen,_Germany,_16_March_1945_(176250400).jpg | Belfer, U.S. Army 111-SC-360964 | public domain |
| `rockville.jpg` | restored MB | https://commons.wikimedia.org/wiki/File:1943_Willys_MB_US_Army_Jeep_at_2015_Rockville_Show_3of3.jpg | Christopher Ziemnowicz | CC BY-SA 4.0 |

## Scale check

Published: length 3.36 m, width 1.57 m, wheelbase 2.032 m, track 1.245 m, height 1.32 m (windscreen folded, to the
steering wheel). Sheet 84070: its 1 m bar gives 143 px/m, the wheelbase 146.8 px/m (bar 2.5 % off; wheelbase used);
length then 3.37 m, steering wheel top 1.31 m. Sheet 83092: wheelbase 72.4 px/m, length 70.2 px/m (3 % apart, the
drawn spare is thick). Its plan puts the cowl ~0.4 m further back than both side views: the side views win.

## Measured dimensions (model)

| Item | Value | Data | Notes |
|---|---|---|---|
| Length x width x height (live, gun at rest) | 3.36 x 1.60 x 1.58 m | shape 3.5 x 1.6 x 1.7 | width over the tool on the left side; body 1.46 m high |
| Axles / wheel r | +1.155 / -0.875 m, r 0.37 | | 84070 |
| Pedestal (Turret origin) | (0, -0.50, 0.50) | | behind the front seat backs, Mayen photo |
| Gun pivot / Muzzle | z 1.48, muzzle y +0.70 | muzzle_height_m 1.5, muzzle_offset_m 0.9 | proposal: offset 0.7 |
| Triangles | live 5,636 (Body 3,264, Turret 80, Gun 376, wheels 2 x 936, plate 44), wreck 944 | | |

## Designed parts

None. Read exaggeration (spec `_doc`): M2 barrel radius 0.045 m (real ~0.016, round 2), barrel support sleeve x1.55;
barrel, receiver and ammo can in the pale worn olive drab (`olive_drab_worn`, toned 130/124/88 by the units_us2 bake)
so the gun reads over the dark tub.

## Team plate

0.42 x 0.30 m on the bonnet in front of the folded windscreen (marker [0, 1.22, 1.08]).

## Known gaps

No canvas top, bows, radio, rifle rack or blackout details; hood and tub panels flat; wheels share the wave-unit
running gear (single tyre, 16 segments). The interior stations (seats, steering wheel, pedestal) are from the side
views and one photo, not a measured interior. The pedestal post height is read from the photo.

## Rebuild

`assets/source/units/README.md` commands with `--only willys_jeep`; renders `render_wave2_us.py`, overlay
`overlay_wave2_us.py` (local drawings).

## Texture bake and checks

Group bake `units_us2` (`assets/source/units/bake/units_us2.json`, a copy of the units_us paint, weathering and wreck
config except `olive_drab_worn`, kept and toned pale 130/124/88 for the weapon parts (round 2); one 2048 atlas for the four US wave2 units, 72 px/m) and the super paint `units_us2_super` (copy of
units_us_super, brown_black_r2). Materials: `units_us2_body` (`assets/textures/units/units_us2/units_us2_body.tres`),
super `units_us2_super_body.tres`; TeamMarker on the shared white `team_marker.tres`. `check_units.gd` and
`check_baked.gd` pass for this id. Builder glb SHA-256 (two fresh builds identical, before the bake):
`90c521ba6d0fb603ba136dd1632fafd7ecf4204fe57caa88a32b454a7846a8f2 (round 2)`.

## Critique log

- Round 1 (2026-12-10): submitted; overlay side p50 2.8 / p95 9.7 cm, plan p50 3.4 / p95 13.1 cm (sheet 83092, gun
  and pedestal excluded: not drawn).
- Critic R1 (`/data/art/work/panzer_lanes/wave_models/us/critic_round1.md`): identity yes; fix now S3: the .50 does not
  show from above at any heading. Round 2: barrel r 0.033 -> 0.045, barrel / receiver / ammo can (now 0.30 m) in the
  pale worn OD. Taste for David: windscreen folded for the read (the Mayen photo shows it up). Triangles unchanged.

# comet
- Date: 2026-12-03
- Made by: modeller for tier3-tanks (ROADMAP 4.1)
- What: Tank, Cruiser, Comet I (A34), Type A (1945), with the QF 77 mm HV; reference-driven model (ADR 0017):
  `assets/models/tanks/comet.glb`, `comet_variants.glb` (`Gun_qf77_hv` only: one gun, no kits)
- Source / licence: own work; references linked only, never committed
- Status: final (round 3). Critic round 1 and critic-expert round 2: ready for David; round 3 closed three S4 close-up
  items. Data applied (`data/tanks/allies/comet.json`, `data/view/models.json` `comet`). Baked textures 2026-12-03 (section Texture).

Critic pack and the sheets with drawing / photo pixels: `/data/art/work/panzer_lanes/comet/round2/pack.md` (round 1: `round1/`).

## Look at these first (model only; the repo is public, so no third-party image is embedded)

1. `game_view_default.png`: Godot game camera (tank shader, duel light, 2560x1440; round 3 on Xvfb), 103 m, headings
   0 / 35 / 90 / 150 / 180 / 270 / 320, turret 0, native pixels (hull 93-114 px).
2. `game_view_far.png`: 154.5 m (hull 62-76 px).
3. `lineup_game.png`: crusader, churchill, m4_75, **comet**, pz4g, panther, pershing at one scale in Godot (headings 150 / 35
   / 270, default and far).
4. `closeup_front34.png`, `closeup_rear34.png` (Blender, approval light), `closeup_side.png` (side with the
   published / measured boxes), `closeup_top.png`, `blueprint_ortho.png` (orthographic model views at the drawing
   scale), `poses.png` (turret / gun extremes).
5. `team_plate.png`: the proposed team plate in Godot.

## Mark modelled and why

**Comet I Type A**, the wartime build (11th Armoured Division from December 1944): exhaust venting through the top
rear of the engine deck under the **two split exhaust cowls** (quarter-round hoods, 0.20 m over the deck at the rear lip, open to the rear) (IWM BU 4976, May 1945, rear view; the SA "Comet Type
A" photo). Type B (fishtail exhausts through the rear plate) is post-war (Wikipedia "Comet (tank)", variants) and is
what Bovington, Duxford and Hong Kong show; their rear plates were not used.

Modelled: lower hull with the angled lower nose plate, the glacis shelf (~17 deg) and the vertical 76 mm driver's plate
(round visor door right, Besa ball mount left), flat roof and engine deck; full-length track guards at 1.30 m with the
curved front guards over the idlers and the angled rear mud flaps; three stowage bins on each guard (sloped tops up to
the hull side, handle rail, latches); driver's / hull gunner's hatches and periscopes; raised deck plate behind the
turret, engine lids, folded gun travel lock, the deck outlet louvre with the two cowls; rear plate with tail-lamp boxes,
access plate, tow bar and shackles; headlamps, glacis box, lifting brackets, tow shackles, tow cable. Turret: welded
flat sides with the cast front, sloped front roof plate, chamfered roof edges, angled rear side plates with spare track
links (2 x 4 a side), rear stowage bin with two canisters on its rear face, commander's cupola (left) with six
periscope heads, loader's double hatch (right), roof periscope, vent, lifting eyes, aerial, signal lamp on its bracket
(left side). Gun: broad cast mantlet with rounded edges, recessed gun ring, coax hole, sight box; recoil sleeve, tapered
tube, collar and the double-baffle muzzle brake with two round ports a side. Christie running gear: five big twin road wheels per side (unevenly
spaced), **four return rollers** (the top run lies on them), front idler, rear sprocket. Allied white stars (deck,
turret sides).

**Deviations / choices**:
- **Muzzle brake modelled.** The brief said "no muzzle brake on the wartime 77 mm"; the 1945 photos show the brake
  (IWM BU 3202 April 1945, BU 3617, BU 4976) as do the drawings and every museum tank, so it is on the model.
- **Road wheels d 0.80**, not the drawn 0.745: the two side photos (Duxford right side, the 11th Armd Div tank's left
  side) put the tyres at ~0.80 m with small gaps between the close pairs; the drawing's wheels are the one dimension
  that disagrees with its own scale (length, width, height agree to 1-3 %). Wheel centres kept on the drawing (y);
  height raised so the tyre stands on the track.
- **Turret rear**: the top view draws the bin to y -1.31, three side views (71903 / 62790 / 79460) to -1.01 / -1.09 /
  -1.21; the 71903 side view (-1.01) is built. The angled rear side plates start at y +0.10 (top view bend +0.36, side
  view corner line -0.15): a compromise, in the turret-only overlay it lies on the drawn plan.
- **Gun on the centre line** (top view, front view, photos). Gun tube kept at the drawn diameter (thicker is taste for David).
- Plain SCC 2 brown from `specs/uk_scheme.json` (the only British scheme; a 1945 Comet wore SCC 15 olive drab, see
  Taste for David).
- Rivets, bolt rows, tool clamps, the tarpaulins and the crew stowage of the wartime photos left out (style rule).

## References

All files in `/data/art/cache/comet/` (outside git, `sources.md` there: URL, author, licence). Proportions only;
never traced mesh-for-mesh or shipped; no CREDITS rows (nothing shipped).

**Primary drawing**: `blueprints/tb_71903.png`, 2066x2756 4-view (left side, front, rear, top), the-blueprints.com
71903 "A34 Comet"; author and licence: unknown, check.
<https://www.the-blueprints.com/blueprints/tanks/tanks-a/71903/view/a34_comet/>. It draws a Comet I with the bare deck
outlet louvre (Type A, no cowls), the muzzle brake and the four return rollers.

- Cross-checks: `tb_79460.png` (4-view, Type B exhausts in its top view; turret plan), `tb_62790.png` (colour side
  profile), `tb_58690.png` (Victor T335227 sheet); the-blueprints.com, unknown, check.
- Published (Wikipedia "Comet (tank)" after Chamberlain & Ellis; `data/tanks/allies/comet.json`): hull 21 ft (6.40 m;
  onwar 6.55), 25 ft 1.5 in (7.66 m) with the gun forward, 9 ft 10.25 in (3.00 m) over the tracks, 8 ft 9.5 in (2.68 m)
  high; track 18 in.
- Photos (`photos/`, Wikimedia Commons): Bovington Comet I "Adamant" `bov_fr_2017.jpg`, `bov_rr_2017.jpg` (Morio, CC
  BY-SA 4.0), `bov_2017.jpg` (Paul Hermans, CC BY-SA 4.0), `bov_spud.jpg` (Alan Wilson, CC BY-SA 2.0),
  `bov_23773157795.jpg` (Hugh Llewelyn, CC BY-SA 2.0), `bov_4536012613.jpg` (Simon Q, CC BY 2.0); Duxford
  `dux_side.jpg` (Geni, CC BY-SA 4.0); 11th Armd Div marked tank (probably Overloon) `m11_1..5.jpg`, `victor1.jpg`
  (AlfvanBeem, CC0); Hong Kong `hk_front.jpg`, `hk_rear.jpg`, `hk_rearside.jpg` (BrokenSphere, CC BY-SA 3.0); AHM
  `ahm_front.jpg` (Joshbaumgartner, CC BY-SA 4.0); SA `type_a.jpg`, `type_b_rear.jpg` (GCHurley, CC BY-SA 4.0);
  wartime IWM `iwm_bu3202.jpg`, `iwm_bu3617.jpg`, `iwm_bu4976.jpg` (No 5 AFPU, public domain).

## Scale check

The sheet has no bar. At **254 px/m** (side, front, rear at their native size):

| Dimension | Drawing | Published | Diff |
|---|---|---|---|
| over the tracks (front view 110 .. 881 px; rear 1006 .. 1773) | 3.035 / 3.02 m | 3.00 | +1 % |
| muzzle tip .. rear flap tip (side view 78 .. 2016 px) | 7.63 m | 7.66 | -0.4 % |
| front guard tip .. rear flap tip (420 .. 2016 px) | 6.28 m | 6.40 (Wikipedia) / 6.55 (onwar) | -2 / -4 % |
| ground .. cupola top (826 .. 160 px; front view 670 px) | 2.62 / 2.64 m | 2.68 | -2 % |
| track width (front view 116-121 px) | 0.46-0.48 m | 0.457 (18 in) | +1-4 % |

The front and side views agree on every height to 1-2 cm. The **top view is 5 % narrow** (guards 763 px against the
front view's 805 px; its length matches the side view to 0.5 %): resampled across at 240.8 px/m. Views:
`blueprints/views/{side,top,front,rear}.png` + `views.json` (tool `/data/art/work/panzer_lanes/comet/tools/views.py`,
whose docstring holds the evidence).

## Measured dimensions

Drawing at 254 px/m unless noted; y = metres forward of the hull centre (midpoint of the 6.28 m), h above ground;
reading accuracy +-2-3 cm; "est." = not drawn directly. Shape values read off the built mesh (`tools/measure.py`).

| Item | Value | Data key | Notes |
|---|---|---|---|
| Hull length overall (front guard tip .. rear flap tip) | **6.28** | `shape.hull.length_m` | data 6.55 (onwar); over the tracks 5.99 |
| Width: guards (front view 3.17; built 3.16), tracks 3.035 | **3.16** | `shape.hull.width_m` | the guards stand ~7 cm outside the tracks (HK / Bovington photos); data 3.05 |
| Hull roof at the ring (front / rear views 1.60-1.62, side view hull top edge) | **1.61** | `height_m` = `ring_height_m` | data 1.65 |
| Front: lean-back height / inset at the roof (guard tip y 3.14 at h 1.00, driver's plate y 2.22-2.26 at the roof) | **1.00 / 0.90** | `front_inset_from_m` / `front_top_inset_m` | data 0.95 / 0.55 |
| Rear: the same pair (flap tip -3.14 at h 0.80-0.85, rear plate -2.90 at the roof) | **0.85 / 0.24** | `rear_inset_from_m` / `rear_top_inset_m` | data none (vertical) |
| Ring centre y (ring not drawn: midpoint of the turret base, cast front 1.20 .. side plates' rear corner -0.15) | **+0.48** | `shape.turret.pivot_offset_m` | +-5 cm; data 0.0 |
| Ring lateral offset x | 0 | none | |
| Turret box: mantlet front 1.558 .. bin rear -1.015; width over the side plates (lamp excluded); roof 2.445 | **2.57 x 2.28 x 0.84** | `length_m` / `width_m` / `height_m` | cupola 2.60 (0.99 over the ring); data 3.0 x 2.4 x 0.8 |
| Turret box centre from the pivot (mantlet included, B148) | **-0.21** | `box_offset_m` | data -0.2 |
| Gun axis height (side view trunnion boss and tube centre 1.95-1.97) | **1.96** | `shape.muzzle.height_m` | data 2.0 |
| Trunnion y; muzzle tip y | 1.29; **4.49** | spec `trunnion_y` | brake y 4.29..4.49 d 0.24 |
| Ring -> muzzle | **4.01** | configuration `gun_77` `shape.muzzle.barrel_length_m` | data 4.4 (tank shape; `qf77_hv.json` has none) |
| Elevation | -12 / +20 | gun file | clearance table below |
| Road wheels: centres y 1.902 / 1.047 / 0.083 / -0.886 / -1.740, h 0.468, d 0.80 (drawn 0.745) | | spec | pitch 0.855 / 0.964 / 0.969 / 0.854 |
| Return rollers y 1.457 / 0.528 / -0.409 / -1.327, h 0.968, r 0.157; idler (2.63, 0.63) r 0.28; sprocket (-2.58, 0.63) wrap r 0.30, tips 0.34, 16 teeth | | spec | |
| Track 0.46 wide (x 1.057 .. 1.517), 0.068 thick, pitch 0.112 (est.), top run h 1.19 on the rollers | | spec | |

## Drawing vs data (the drawing wins; data follow-up for the orchestrator)

CHECK lines of the build against `data/tanks/allies/comet.json` (all estimated there): ring y 0.48 vs 0.0, ring /
roof 1.61 vs 1.65, gun axis 1.96 vs 2.0, barrel 4.01 vs 4.4, hull length 6.28 vs 6.55, width 3.16 vs 3.05, turret 2.44
(Turret node: chin 1.32 .. bin canisters -1.12; 2.57 mantlet front .. bin) x 2.53 (node incl. the lamp; 2.28 over the
plates) x 0.835 vs 3.0 x 2.4 x 0.8, box offset -0.38 (node) vs -0.2. The proposal (`specs/comet_variants.json` `data_proposal`, model-measured, the
table above):

```json
"shape": {
  "hull": {"length_m": 6.28, "width_m": 3.16, "height_m": 1.61, "front_inset_from_m": 1.0, "front_top_inset_m": 0.9,
           "rear_inset_from_m": 0.85, "rear_top_inset_m": 0.24},
  "turret": {"length_m": 2.57, "width_m": 2.28, "height_m": 0.84, "pivot_offset_m": 0.48, "box_offset_m": -0.21,
             "ring_height_m": 1.61},
  "muzzle": {"barrel_length_m": 4.01, "height_m": 1.96}},
"configurations": [ ... gun_77 as in the data file, plus "shape": {"muzzle": {"barrel_length_m": 4.01}} ]
```

## Method as applied

1. The 4-view cut into views at 254 px/m (`views.py`, top view resampled across); metric grid crops (`grid.py`), dark
   runs and pixel crops for the wheel / roller centres.
2. Parts placed top view first, then side, front / rear, written by the scratch generator
   `/data/art/work/panzer_lanes/comet/tools/make_spec.py` into `specs/comet.json` / `comet_variants.json` (the JSON is the
   source of truth). Builder `assets/source/tanks/build_comet.py`: the British build path of `build_matilda2.py` +
   `uk_common.py` (as `build_crusader.py`); the return rollers are one more `wheels` lathe entry and four more
   `loop_circles`, so no builder code changed and matilda2 / crusader rebuild as before.
3. Overlay check every round (`render_ortho.py` + `overlay.py`; blue = drawing, red = model edge, magenta > 5 cm).
   **Round 2, whole model: side p50 0.8 / p95 7.9 cm (max 23.6), top 1.2 / 11.0, front 1.6 / 9.8, rear 2.8 / 7.9** (round 1 side 0.8 / 9.1, max 30.3). Turret + gun
   only (`ONLY=Turret,Gun`): side 0.8 / 11.0, top 1.2 / 8.7, front 1.6 / 10.2, rear 1.2 / 7.5. Off by more than 5 cm:
   the exhaust cowls (photos, not drawn: 20 cm over the deck since round 2), the road wheels (d 0.80 vs
   drawn 0.745, from the photos), the bin rear in the top view (drawn 0.28 m longer, side views kept), the aerial and
   lamp positions, the drawn track sag and guide teeth (the model's runs are straight), the guard's drawn rivet strip.
   Not covered by the drawing: the cowls (IWM BU 4976, SA Type A photo).

## Designed parts

None (a real vehicle and its one real gun).

## Variants / kits

One configuration (`gun_77`), one gun, no kits: `comet_variants.glb` holds `Gun_qf77_hv` (+ `Muzzle_qf77_hv`,
extras slot gun, variant qf77_hv, attach Turret, turret base, base true), built by the same step as the base `Gun`
(mantlet, coax hole and sight box included). Gun id mapped once in `specs/comet.json` `gun_ids`.

## Gun clearance over the hull (`tools/clearance.py`: vertical gap from the gun surface, sampled every 5 cm, to the hull)

| Turret yaw | 0 | +-30 | +-60 | +-90 | +-120 | +-150 | 180 |
|---|---|---|---|---|---|---|---|
| min gap 0 .. -12 deg (m) | 0.09 | 0.03 | 0.11 | 0.14 | 0.04 | touches the rear bin corner from **-11** | touches the rear deck from **-7** (the tube passes between the cowls) |

Data / game follow-up (B135 pattern): over the rear arc depression should stop at about -6 deg (yaw 165-195) and -10
(yaw 150); data -12 for every arc. Front arc and the sides clear -12 by 3-14 cm. Not drawn today (the view never
depresses the gun).

## Godot check

`godot --headless --path . --import`, then `check_variants.gd -- comet`:
- with the data file (the proposal applied, round 3): **1 / 1 ok** (node contract, ring 1.61 / 0.48, muzzle 4.010);
  the build's CHECK lines are ok on ring, gun axis, barrel, hull length / width / roof and turret height; turret length /
  width / box offset WARN only because the builder measures the Turret node (chin, lamp, bin canisters, no mantlet)
  while the data box is the mantlet-to-bin box (README "Measured dimensions");
- (rounds 1-2, before the data landed: 1 FAIL on ring / barrel against the old estimates; 1 / 1 ok with `--proposal`).
- `check_weathering.gd -- comet comet_variants`: Hull mean alpha 0.76, Turret 0.93, Gun 0.94, tracks 0.34 / 0.35,
  wheels 0.73 (round 2: factor 0.45; round 1 0.6 gave 0.64). Round 3 unchanged (Hull 0.76, Gun 0.94).

Node contract: Hull > Turret (ring 1.61, y 0.48 -> Godot z -0.48) > Gun (trunnion y 1.29, h 1.96) > Muzzle (y 4.49);
TrackL / TrackR (`tank_track`), WheelsL / WheelsR under Hull. The `.glb.import` files map `tank_palette` /
`tank_track` to the shared materials as `crusader.glb.import`; no extracted palette / track png. Two builds are
byte-identical (base and variants).

## Triangles

| Node | Round 3 |
|---|---|
| Hull | 2,438 (round 2: guard filler; round 3: thinner deck plate, cowl profile) |
| Turret | 1,688 |
| Gun (base) / Gun_qf77_hv | 844 (round 3: two round brake ports a side) |
| TrackL / TrackR | 1,672 each |
| WheelsL / WheelsR | 2,420 each: outer twin of each road wheel 18 segments (disc + tyre, the face the camera sees), inner twin tyre 12 segments one band, 4 twin return rollers 10 segments, idler 18, 16-tooth sprocket (round 1: 2,900, all 18 / rollers 14) |
| **Total** | **13,154** (round 2 13,110, round 1 14,046; budget 10-14.3k) |

## Paint and readability

- **British scheme from `specs/uk_scheme.json`**: plain SCC 2 brown (`uk:dark` hatches, periscopes, ports, ring
  gaps; `uk:worn` edges on the mantlet and cowls), edge wear on the bevels (15 % broken), Allied white stars on the
  left engine lid (reads from above; round 2: 0.52 m, 0.14 m clear of the travel lock, inside the lid), both turret side plates.
- Vertex-colour steps (rule 13 recipe): dark collar at the turret base (x0.40) and a dark ring band / collar in the hull
  and turret, turret walls x0.86 vs roof, hull sides x0.84 vs tops, **hull roof / deck x0.78 against the turret roof**,
  running gear full value since round 2 (x0.84 in round 1) so the discs stay lighter than the rubber. The brief's note "turret roof slightly darker than the deck" was not followed: the session's
  pershing / tiger1 / panther specs all keep the deck darker (x0.8), and so does this one; from above the turret
  separates by its lighter roof and its shadow line at default and far zoom (`game_view_*.png`).
- **Gun**: tube in `uk:light` (dusty, as the crusader / matilda2) over the brown hull: a pale line at every heading
  incl. 150 at default and far zoom; tube r 0.068 -> 0.062 = the drawn tube (>= the 0.06 game-camera minimum, ~2 px at
  default zoom), brake r 0.122 with dark ports.
- Weathering: `paint.weathering` opted in, the high mud band ends at **1.20 m** (the guards sit at 1.24-1.30; 1.05 as
  on the matilda2 / crusader / churchill would have stopped below the guard lip), running gear factor 0.45 (round 2;
  0.6 in round 1 merged the wheels into one dark band under the guard at 90 / 270). In Godot the tyres read dark
  brown-grey against the lighter discs; at 90 / 270 the five wheels read apart (`game_view_default.png`).
- Detail density (`lineup_game.png`): at the level of the crusader / churchill (also unbaked SCC 2), below the baked
  pz4g / panther; the bins, cowls, links and the cupola give the hull and turret their texture at the game camera.

## Team plate (proposal for `data/view/models.json`)

Turret roof: cupola (x -0.45, y 0.20, r 0.34), loader's hatch (x 0.38..0.76, y -0.03..0.47), periscope (0.55, 0.62),
vent (0.25, -0.12), aerial (0.66, -0.30): no clear 0.6 x 0.4 area on the roof. The **rear bin lid** is flat and clear:
x +-0.74, hull y -0.385 .. -1.015 at h 2.37 (lid seam at y -0.43 left outside the plate). Plate 1.0 x 0.5 at hull
y -0.70, 1.7 cm over the lid (`team_plate.png`):

```json
"comet": {"scene": "res://assets/models/tanks/comet.glb", "offset_m": [0.0, 0.0, 0.0],
          "team_plate_position_m": [0.0, 0.777, 1.18], "team_plate_size_m": [1.0, 0.5]}
```

## Known gaps (round 1)

- Wheel faces are lathes (no bolt ring / spoke holes), the idler has no spokes (critic backlog, not done in round 2); the track's guide horns and the drawn
  track sag are not modelled.
- The bins are three plain boxes per side (no lids / hinges); tools on the guards, the tow cable's loops and shackles,
  the headlamp brush guards, the turret's smoke bomb thrower and pistol port are left out.
- The deck plate behind the turret is 1.63 high (drawn 1.72) since round 3, so the turret walls (bottom 1.64) clear it
  at every traverse (critic-expert: they cut 5-7 cm into it at 30-150 / 210-330 deg).
- The exhaust cowls are built from two photos (no drawing). Round 3 reshaped them as quarter-round hoods, highest at
  the rear lip and open (dark) over the whole rear face, per BU 4976 (round 2 had a vertical front wall, the crown
  mid-depth and a 0.10 m mouth). Round 2 checked them on IWM BU 4976: the cowl rises ~70 px
  over the rear plate's top edge with the plate ~595 px wide (1.84 m -> ~323 px/m across) and the camera ~30 deg down
  (rear plate 0.75 m tall = 210 px), i.e. ~0.20-0.22 m apparent including the hood's depth: built 0.20 m over the deck
  (top 1.815), 0.42 deep (y -2.48 .. -2.90), mouth 0.13 high (round 1: 0.28 / 0.50 deep, too big).
- Two side photos (Duxford, Overloon) suggest a shorter turret than all three drawings; the drawing is kept (the
  photos' turrets may be traversed / wide-angle).
- Not baked (flat palette); a bake would follow the TEXTURE_GUIDE.
- Drawing licences "unknown, check": the overlays stay in scratch.

Proposed `design/BUGS.md` rows (critic-expert round 2 backlog still open after round 3; the three other items were
fixed):

- `art | S4 | comet road wheel faces are flat lathes (no dished disc, bolt ring; idler without spokes), track a plain strip without guide horns, guard bins plain boxes; close-up only (design/models/comet/closeup_side.png)`
- `art | S3 | comet gun touches the rear bin at +-150 from -11 deg and the rear deck at 180 from -7 deg; limit depression over the rear arc (B135 pattern; README clearance table)`
- `art | S4 | comet drawing (the-blueprints.com 71903) licence unknown: overlays kept out of git (B133 / B144 pattern)`
- `art | S4 | uk_scheme.json has no 1945 SCC 15 scheme (palette only a british_green placeholder): per-tank scheme key or a switch for all British tanks (taste for David)`

## Texture

Baked 2026-12-03 (ADR 0039, `design/process/TEXTURE_GUIDE.md`), config `assets/source/tanks/bake/comet.json`: the
British recipe of `bake/crusader.json` / `churchill.json` on main (SCC 2 tones 110,82,52 / dark 76,56,36 / light
164,142,106, lighter-tan thin edge wear, SCC 14 blue-black patches as the off-by-default camo option), weather heights
as the churchill (deck 1.61 m), cast grain on the turret's cast front (`Turret`, front 0.35 m). The cast mantlet is in
the `Gun` node with the tube, so it has no grain (as tiger1 / pershing). Gun tube 14 segments: default edge angle.
SCC 15 olive drab stays a question for David (Taste for David), the scheme is unchanged.

- `baked_close.png`: Godot close view, Xvfb (`look_shots.tscn --view=close`), front.
- `baked_game.png`: Godot game camera, native-pixel crop: comet, crusader, churchill, m4_75 (the crusader / churchill
  are the unbaked palette models in this branch; their bakes are on main).

Bake: one family, 1040 islands, 144 px/m, 236 s wall (Cycles 111 s, composite 114 s), GPU. check_textures 0 failures
(7 draw calls, 16.0 MB / 21.3 MB with the camo albedo); check_variants 0 failures (13,124 tris, was 13,154: marking
geometry removed); check_weathering Turret 0.94 / Gun 0.95 / Hull 0.77 / tracks 0.35. Rebake:
`flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank comet
--rebuild-input`, then `tools/tank_texture_imports.sh comet` and `godot --headless --path . --import`. Any builder rerun
needs a rebake.

## Rebuild

```bash
python3 /data/art/work/panzer_lanes/comet/tools/make_spec.py      # scratch generator -> specs (optional; specs are the source)
blender -b --factory-startup -P assets/source/tanks/build_comet.py -- --spec assets/source/tanks/specs/comet.json \
    --out assets/models/tanks/comet.glb [--blend x.blend] [--strict] [--data <tank data json>]
blender -b --factory-startup -P assets/source/tanks/build_comet.py -- --spec assets/source/tanks/specs/comet.json \
    --variants assets/source/tanks/specs/comet_variants.json --out assets/models/tanks/comet_variants.glb
godot --headless --path . --import
godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- comet \
    --proposal res://assets/source/tanks/specs/comet_variants.json
godot --headless --path . --script res://assets/source/tanks/check_weathering.gd -- comet comet_variants
```

Round script and tools: `/data/art/work/panzer_lanes/comet/tools/` (`round.sh`, `views.py`, `grid.py`, `pxcrop.py`,
`render_ortho.py`, `overlay.py`, `measure.py`, `clearance.py`, `capture_game.gd` (Godot captures into a 2560x1440
SubViewport, also on the desktop), `crops.py`, `game_sheet.py`, `cams.py`, `sheet_photos.py`, `fetch_commons.py`).

## Critique log

- **Round 1** (modeller, 2026-12-03): first build from the 71903 drawing (Comet I Type A, 77 mm HV with the brake).
  Overlay side 0.8 / 9.1, top 1.2 / 11.0, front 1.6 / 9.8, rear 2.8 / 7.9 cm; check_variants --proposal 1 / 1 ok;
  check_weathering ok; two builds byte-identical; 14,046 triangles.
- **Critic round 1** (intermediate, `/data/art/work/panzer_lanes/comet/critic_round1.md`): **ready for David**, identity
  yes, style mostly (at the crusader / churchill level), proportions very good, no fix-now. Backlog: triangles 14,046;
  no bolt rings / idler spokes / track detail; deck star partly under the travel lock; wheels one dark band at 90 / 270;
  plain bins and the cowl size by eye; a dark slot under the front guard beside the glacis. Taste: SCC 2 vs SCC 15,
  stars, deck darker than the turret roof, gun slim (thicken 10-15 %?).
- **Round 2** (modeller, the cheap backlog): road wheels split into the outer twin (18 segments) and the hidden inner
  twin tyre (12 segments, one band), return rollers 14 -> 10 segments: 14,046 -> **13,110** triangles; deck star
  0.52 m at (-0.56, -2.08), 0.14 m clear of the travel lock; wheels full value and weathering factor 0.45 (wheels
  mean alpha 0.64 -> 0.73): discs lighter than the rubber, the wheels read apart at 90 / 270; a hull side filler plate
  between the glacis edge and the guard (y 2.20..2.75) closes the dark slot; cowls checked on BU 4976 and lowered to
  0.20 m over the deck (0.42 deep). Kept (taste for David): SCC 2, stars, deck / turret tones, gun thickness. Overlay
  side 0.8 / 7.9, top 1.2 / 11.0, front 1.6 / 9.8, rear 2.8 / 7.9 cm; check_variants --proposal 1 / 1 ok; two builds
  byte-identical.
- **Critic-expert round 2** (final, `/data/art/work/panzer_lanes/comet/critic_round2.md`): **ready for David**;
  proportions on the drawing, cowl height holds up. New S4: turret walls cut into the raised deck plate at traverse.
  Backlog: deck plate, brake ports (one square port vs two round), cowl profile, plain wheel faces / bins (carried).
- **Round 3** (modeller, last, before the bake): deck plate top 1.71 -> 1.63 (turret clears it at every traverse);
  two round brake ports (r 0.04) a side instead of one square slot; cowls reshaped as quarter-round hoods highest at
  the rear lip with a dark mouth over the whole rear face (~0.19 m), same block size. Measurements unchanged; data
  applied: check_variants against data 1 / 1 ok; check_weathering ok; 13,154 triangles; two builds byte-identical.

## Taste for David

- **Paint**: SCC 2 brown (the shared British scheme today) or **SCC 15 olive drab**, the British colour from 1944 that
  a 1945 Comet wore. `uk_scheme.json` has one scheme for all British tanks; SCC 15 needs swatches (palette.json has only
  a placeholder `british_green`) and either a scheme switch for all British tanks or a per-tank scheme key in
  `uk_common.setup`.
- **Allied white stars** on a 1945 British tank (shared British `mark`), and where.
- **Exhaust cowls** (Type A wartime fit, from photos) vs the bare deck louvre the drawing shows.
- **Road wheels** at the photos' 0.80 m (built) or the drawing's 0.745 m.

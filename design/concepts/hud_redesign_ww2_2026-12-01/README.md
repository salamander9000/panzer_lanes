# HUD redesign round 2: four WW2 directions (2026-12-01)

This round continues [round 1](../hud_redesign_2026-12-01/README.md) (A27). David's answer to A / B was: "I lean towards
more WW2 style, but it still isn't it." This round has four distinct WW2 themes on the **same layout and
information as round 1** ([section 2 there](../hud_redesign_2026-12-01/README.md#2-layout-proposal-shared-by-a-and-b)).
The aim is to find the theme that clicks, not to polish one.

These are mockups only. Images for David are in `/data/panzer_lanes/review/hud_mockups_ww2_2026-12-01/`, outside git;
open `01_overview_C_D_E_F.png` first. Approval: A28.

Swatches: [C](swatches_C_tank_interior.png), [D](swatches_D_field_manual.png), [E](swatches_E_map_table.png),
[F](swatches_F_faction.png).

## Directions

- **C. Tank interior / instruments**
  - Bakelite dials with steel bezels and needles for HP and reload. The HP number is 56 px next to the dial, with a
    slim flat HP bar under it.
  - Ammo-rack shells for the magazine. Q and E are toggle switches with a ready lamp and a cooldown window, and a
    guard cover when locked.
  - Riveted steel and stencil labels. The odometer gold readout is the only gold.
  - A subtle periscope vignette: the corners darken to about 45 %, with thin vision-slit bands at the top and
    bottom.
- **D. Field manual / technical drawing**
  - Small panels of greyed tan paper with a double ink rule. Numbers sit in dark inner fields.
  - Typewriter and serif captions ("Fig. 3"). One faded brown "RESTRICTED" stamp.
  - The minimap is an ordnance sheet with an A-F / 1-3 grid and ink marks.
  - Red is kept for enemy and no-pen only.
- **E. Command map table / radio**
  - A crackle-paint radio set with knobs, and a backlit dial window for the clock and next wave.
  - Depots are wooden counters.
  - The minimap is map paper in a wooden frame, with tin tokens and black grease-pencil marks.
  - The kill feed and messages are telegram slips.
  - Q / E are tin counters.
- **F. Faction-styled**: the same frame in two skins.
  - German: panzer grey, white stencil bars, black number blocks, a plain Balkenkreuz (nothing else), and a "421"
    tactical number.
  - Allied: olive drab, plank seams, crate-stencil brackets, white star plates, and an "A-12" bumper code.

All four keep the round-1 rules for the world layer: a 3 px aim line with a dark halo, the prediction as the only
coloured line at the reticle, a neutral hit marker with a coloured tick, and the colour rule.

**Shops** (the critic's picks): D as a requisition form / catalogue, and C as an instrument panel. Each has the
Tanks tab and an Items inset.

## Always-on tank info plate (David's input this round)

David: show basic information without Alt. Every visible tank, enemy and ally, gets a small plate. Alt still opens
the full cards. Shown in all four themes and on `08_tank_info_plates.png`.

What the plate shows:
- the name;
- HP as team-neutral grey segments (one per 100 HP) plus the number;
- the row `F / S / R` (nominal armour, mm);
- the row `PEN` (AP mm at 100 m) and `DMG`.

Team is shown by a 2 px top line and a tint on the name.

Optional armour colouring:
- Each face is green / lemon / red for pen / partial / no pen with your own gun.
- It is judged at the current range, quantised to 25 m bands so it doesn't flicker.
- No-pen also gets a strike-through, a cue that does not rely on colour.
- Allies stay plain.
- The mockups show both coloured and plain plates.

Size at 1440p:
- Full plate: about 120-139 x 56 px (name 13 px, numbers 14 px).
- Compact plate: 80-110 x 19 px.
- Far zoom: the HP number stays at 12 px or more. Tanks above 800 HP use one segment per 200 HP.

Proposed rule (no distance fade):
1. Default zoom shows full plates.
2. Far zoom shows compact plates (HP only).
3. The aimed target always shows the full plate, drawn on top.
4. A plate that would cover your own tank flips below its tank.
5. When two plates overlap, the one farther from the reticle collapses to compact, then stacks upward.

Mockup values come from `data/tanks/*` and `data/guns/*`: Stuart, Pz II F, Pz III L, Pz IV H, Matilda II,
Crusader III and Sherman 75.

## Fonts and textures (candidates, licences)

Every font comes from Google Fonts. Each needs a `CREDITS.md` line when the build task adds it.

| Font | Used in | Licence | Source |
|---|---|---|---|
| Oswald | C, E, F numbers / labels | SIL OFL 1.1 | <https://github.com/google/fonts/tree/main/ofl/oswald> |
| Big Shoulders Stencil | C labels | SIL OFL 1.1 | <https://github.com/google/fonts/tree/main/ofl/bigshouldersstencil> |
| Courier Prime | D body | SIL OFL 1.1 | <https://github.com/google/fonts/tree/main/ofl/courierprime> |
| Old Standard TT | D captions | SIL OFL 1.1 | <https://github.com/google/fonts/tree/main/ofl/oldstandardtt> |
| Black Ops One | D stamp | SIL OFL 1.1 | <https://github.com/google/fonts/tree/main/ofl/blackopsone> |
| Allerta Stencil | F German | SIL OFL 1.1 | <https://github.com/google/fonts/tree/main/ofl/allertastencil> |
| Stardos Stencil | F Allied | SIL OFL 1.1 | <https://github.com/google/fonts/tree/main/ofl/stardosstencil> |
| Special Elite | D labels, E slips | Apache 2.0 | <https://github.com/google/fonts/tree/main/apache/specialelite> |
| Permanent Marker | E grease pencil | Apache 2.0 | <https://github.com/google/fonts/tree/main/apache/permanentmarker> |

Apache 2.0 is fine for the public repo, but it needs the licence file shipped alongside. Each font is cached with its
licence file in `/data/art/cache/fonts/<family>/`.

Textures:
- All textures are our own numpy noise from `make_textures2.py`, with nothing downloaded and no imagegen:
  - steel, brass and bakelite (C);
  - greyed paper (D);
  - walnut, map paper, calm crackle paint and telegram slip (E);
  - panzer grey and olive drab (F).
- The fallback for a build is CC0 Poly Haven or ambientCG.

Nothing is copied from CoH2, Hell Let Loose, Foxhole, Enlisted, Steel Division or Gates of Hell.

The mockup sources are outside git, in `/data/art/work/panzer_lanes/hud_mockups_ww2/src/`. They are HTML/CSS/SVG
rendered by headless Chromium (`render3.sh`, `hud3.html?dir=C|D|E|Fg|Fa`), plus `sheets.py`.

## Critic

One fresh `critic` round, then one fix round by the artist. The critic did not re-check after the fix round.

Round 1 verdict: every direction needs a fix round, and none is ready as is.

**Picks for the shops: D and C.**
- D has the clearest WW2 identity, the most distance from round-1 B, and the best-reading numbers (dark block on
  cream). It extends naturally into a requisition-form shop.
- C is the strongest dark option, and its reload dial and ammo rack are theme that carries real information. C and D
  are also far apart (dark instruments vs light paper).
- E overlaps D (paper map, typewriter, red ink).
- F reads best but is mostly tint and emblems. It works better as a faction layer than as a base.

Faults found and fixed in the fix round:
- **C:** brass everywhere clashed with "gold only for gold", so bezels and badges are now steel. The red dial arc is
  dropped. The ready lamp was weak.
- **D:**
  - The bright paper blocks pulled the eye.
  - The feed was 700 px wide.
  - Decorative red shared the enemy hue.
  - The aim line was dashed.
  - Captions were too small.
  - The minimap read weakly.
- **E:**
  - Camo texture sat behind numbers.
  - Slips overlapped the minimap.
  - The grease pencil was red.
  - The cluster had no theme.
- **F:**
  - Own-tank tags floated on bare terrain.
  - The German aim line was not coloured by result.
  - The two skins differed only by tint.
  - There was ghost text.
- **Plates:**
  - Red no-pen numbers sat on a red enemy frame, so team is now only a top line, with a strike-through for no-pen.
  - The plates were too big (about 200 px).
  - Colour and PEN used mixed ranges.
  - The far-zoom number was too small.
  - Names did not match the models.

Left to David as taste:
- dial HP (C) or a flat bar;
- bright paper (D, E) or dark plates (C, F);
- the telegraph "STOP";
- how much texture.

Not judged:
- animation;
- a real far-zoom shot (it was simulated by scaling);
- the crowd case with real tanks (stand-ins are labelled, [B180](../../BUGS.md)).

# 0048. HUD round 2: HP bars only, stats on Alt, leashed aim, own damage only, crew picks on C
- Status: Accepted
- Date: 2026-12-02
- Decided by: David
- Area: game

## Context
David played the 3v3 match with light waves at the short scale ([ADR 0045](0045-short-range-is-the-game-scale-flat-penetration.md)):
"promising, much better than before, less chaos, more tactical ... overall it feels good again", with a list of
adjustments. Direction: less on screen by default, detail only on request.

## Decision
- **Over tanks, always on: only a fixed-size HP bar** with a divider every 100 HP (as in Dota 2); no name, no numbers.
  It stays fully visible while aimed at.
- **Alt (held), on every visible tank:** the bar plus front / side / rear armour, PEN and DMG, the tank's name and its
  speed. The detailed stat card (gun names etc.) goes.
- **Own stats** (armour, PEN, DMG, speed) sit under the own HP bar in the bottom cluster; **gold** moves into the
  bottom cluster too (no top-left bar).
- **Hit numbers: only damage you deal and damage you take** (floating texts and the hit log); other tanks' hits show
  only as HP bars dropping.
- **Aim: the cursor is leashed** to a circle of the gun's range + 10 % around the own tank (free in menus and the
  shop); to see further, zoom out. The +10 % is data and may come down.
- **Aimed target:** its contour is drawn **red**. The same pen / damage prediction shows when aiming at wave units and
  structures.
- **Reload ring:** thinner, **green when ready**; a magazine shows as a number ("7/10"), no pips.
- **Own tank:** no blue disc under it and no ring around it.
- **Threat arrowheads and the coloured hull outline** each get a toggle in the Esc menu, default off.
- **Crew picks wait for the player** (no auto-pick, no timeout): **C** opens a small menu, pick with the mouse or a
  number (C then 2); a marker shows pending picks.
- **Wave units never block on a tank:** they steer round it and, when held up for about a second, pass through; no
  one can body-block a lane.
- **Theme:** Faction is the default and gets a pixel-level polish round; Map table stays as it is.
- **A first "you got hit" cue** (direction flash, small camera kick, sound). The full effects / sound pass and the
  maps come later (David).
- Kept for testing (David): the Waves option, spawn protection. Bot matches not ending (B202) and the lanes_01 drive
  time are left as they are for now.

## Alternatives
Keep the always-on info plates of [ADR 0043](0043-small-fights-first-fight-fits-the-screen.md) (too big, fade under the
reticle); only cap the drawn aim dot (dead mouse travel).

## Consequences
Tasks `hud-round2` (view / HUD) and `aim-creeps-crew` (input, sim). Amends [ADR 0044](0044-hud-themes-map-table-and-faction.md)
(default theme) and [ADR 0021](0021-crew-levels-abilities.md) (pick timing).

## Amendment (2026-12-03, David): spread preview is the band only
"Spread preview make only band, drop %." The band (coloured by the predicted result) is the only spread preview; the
"Line + %" variant and its menu switch go, and the percent readout at the reticle is no longer shown by default.
Architect's extra (David may veto): the readout stays available while Alt is held, like the other detail.

Corrected 2026-12-03 (David): the readout at the cursor stays always on; only the Line + % variant was meant. The
reticle readout (penetration % and damage, coloured by the result) is shown without Alt again (`hud.json`
`spread_preview.readout` = `always`, the default; `alt` and `off` remain as options). The band stays the only spread
preview, the Line + % variant and its menu switch stay removed.

## Amendment (2026-12-04, David): the cursor readout is three short rows
The one-line readout (`PEN 103 % · 120 · 19 % bounce`) "is too long": it becomes three rows at the cursor,
**penetration, damage, bounce**, in that order. Always shown, coloured by the predicted result as before.

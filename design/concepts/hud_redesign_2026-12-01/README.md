# HUD and HQ shop redesign: mockups (2026-12-01)

David (2026-12-01): "The HUD is messy overall and too cartoony for my taste." Mockups only, so David can pick a
direction; a later task builds the chosen one. **The gameplay information stays the same** (David approved it, see
[controls_camera screen feedback](../../specs/controls_camera.md#screen-feedback-2026-11-30-davids-sandbox-feedback-approvals-a10---a11),
[progression as built](../../specs/progression.md#as-built), [crew_abilities as built](../../specs/crew_abilities.md#as-built));
only presentation and grouping change.

Two directions David chose:

- **A. Clean military:** muted greys / olive, thin lines, small sans-serif, flat translucent panels, colour only for
  team and damage cues. Feel: Steel Division / Hell Let Loose.
- **B. WW2 period:** stencil and typewriter type, canvas / paper and riveted-plate textures, field-manual icons.
  Feel: Company of Heroes 2.

Mockups for David are in `/data/panzer_lanes/review/hud_mockups_2026-12-01/`. That folder is not in git, and the
base screenshots are in its `raw/` subfolder.

The mockup values are plausible rather than from one exact frame: the Crusader shown as owned, HP 352 and the "Steady
Aim" skill.
Swatch sheets: [swatches_A_clean_military.png](swatches_A_clean_military.png), [swatches_B_ww2_period.png](swatches_B_ww2_period.png).

## 1. Inventory of today's HUD (Mode Match 5v5)

How often a player needs it: **always** / **fight** (only while shooting or being shot) / **demand** (key held or menu) / **event** (pops up, fades).

| Group | Element (today) | Job | Need |
|---|---|---|---|
| Own tank | HP bar `HP 1200 / 1200  AP` (bottom centre) | health, next shell kind | always |
| Own tank | Reload ring at the cursor, `3/5` magazine | when the gun is ready | always |
| Own tank | Q / E circles (cooldown pie, seconds, lock level, key, name) + refusal flash | abilities | always |
| Own tank | Crew line `Crew Lv 3` + XP bar on the HP bar | crew progress | always (glance) |
| Own tank | Status icon row, AMBUSH label | running effects | event |
| Own tank | Item bar, 4 slots today, **6 planned** ([ADR 0040](../../decisions/0040-stat-items-and-recipes.md)) | consumables / stat items, keys 1-6 | always |
| Economy | `Gold 250`, `Bounty on you`, `Pz III T1 medium` (top left) | gold, risk, own tank | always |
| Economy | Gold popups (world `+30`, line `+110 bounty`), `B: Shop` hint, `Tier 2 unlocked` banner | income, shop prompt | event |
| Match | Clock + `Next wave 0:18`, own / enemy HQ bars, depot discs with capture arcs (top centre) | match state | always |
| Match | Respawn countdown, super-wave and HQ-immune toasts, end banner | match events | event |
| Map | Minimap (bottom right, M toggles): lanes, depots, units, SUPER tag, fountain | where everyone is | always |
| Aim | Reticle ring + range `85 m`, aim line coloured by predicted result, landing ring / X, spread ellipse | where the shell goes | always |
| Aim | Predicted result `PEN 118 % · 96` / `CHIP · 6` / `RICOCHET` + `clear 80 %` | will it pen | fight |
| Aim | Armour outline ring on the own hull, forward chevron | own angling | always (world) |
| Hits | Hit marker at impact `PEN 120`, `PARTIAL 62 % · 54`, `CHIP · 6`, `RICOCHET`, `HIT` | result of a shot | event |
| Hits | Hit log right side `You -> Pz IV G  hull front  PARTIAL ...` (5 lines, 9 s) | detail of recent hits | demand (proposed) |
| Hits | Kill feed right top `X destroyed Y (+110 gold)` | kills | event |
| Others | Enemy bar + name, bot name tags, BLINDED tag, far-zoom team squares, unit / structure bars | who is who | always / fight |
| Others | Edge arrows with distance, hit-direction arc | threats off screen | fight |
| Overlays | ALT stat cards (name, HP, config, armour F/S/R coloured by your pen, gun pen @ range, magazine / casemate) | compare tanks | demand (Alt) |
| Overlays | Crew level-up cards (2-3 cards, 12 s timer, keys 1-3) | pick a skill | event |
| Overlays | BLINDED full-screen overlay | own tank blinded | event |
| Debug | Controls indicator line (bottom left), F3 bot debug, F4 hit boxes | developer | demand |
| Shop | 1300x760 centred panel: `HQ SHOP`, gold, tabs Tanks / Upgrades / Items; Tanks = tier rows x role columns of 214x54 buttons (driving / owned / price / lock reason); Upgrades = configuration, guns, kit, engine; Items = list + Buy, inventory with Sell | spend gold at the HQ | demand (B) |

Clutter found in today's code and shots: the centre-top stack (banner, depots, crew title, toast, tier banner) overlaps;
the bottom row is misaligned (HP / Q-E / items / minimap on different baselines, items run into the minimap at 6
slots); an off-screen arrow sat on item slot 1; three text feeds on the right (kills, hit log) repeat the hit marker;
body text uses eight sizes (13-19 px) and the built-in default font; colours are reused for unrelated meanings
(green = ready / pen / shop hint; orange = pen / cooldown / blinded; gold = gold / own HQ / super wave); the
developer indicator line is always on.

## 2. Layout proposal (shared by A and B)

Positions in the 1920x1080 base (the canvas stretches; on 3440x1440 the base is ~2580x1080).

1. **One HUD frame.** Corner panels sit in a centred **16:9 frame** (2560 px wide on David's 3440x1440), not at the
   far screen edges. The fair-view rule already shows the same rectangle on every screen, so the ultrawide side
   strips are scenery; keeping the panels inside the frame cuts eye travel by ~440 px per side. (Question 3: frame
   or true edges.)
2. **Bottom centre: the tank cluster**, one panel on one baseline, 24 px from the bottom:
   `[status row above] | HP bar (big, number inside) + shell kind | Q  E | items 1-6`, the crew level + XP as a
   2 px line along the top edge of the cluster. Same key-badge rule everywhere (key in the top-left corner, name on
   hover / small below).
3. **Top centre: the match strip**, one bar: `own HQ bar | clock + next wave | enemy HQ bar`, depot markers in a row
   under it. One **message slot** under the strip for every toast / banner (tier unlocked, super wave, HQ immune,
   refusals, respawn), queued instead of replacing each other.
4. **Top left: economy**: gold (large), bounty, own tank `Pz III · T1 · Medium` in one small panel; gold gains
   appear as a short line to its right and fade.
5. **Bottom right: minimap**, same size, on the cluster's baseline; **right side above it: one event feed** (kills,
   depots, own kills with gold), 4 lines, small.
6. **Aim**: thin reticle, the reload as an arc **around the reticle** plus magazine pips; the predicted result as
   one compact line next to the reticle (`PEN 118 % · 96`, colour = result); the aim-line colours unchanged.
   Hit markers at the impact smaller (about 18 px), condensed caps, one line, fade faster.
7. **On demand (Alt)**: the ALT stat cards and the **hit log** (moves from always-on to Alt, as a panel beside
   the event feed); crew skills overview on Alt too. Level-up cards: slimmer, top third, same 12 s rule.
8. **Off**: the developer indicator line leaves the match HUD (pause menu / F1 help); F3 / F4 debug unchanged.
9. **One colour rule**: team blue / red only for teams; the result scale (green chip-ricochet-safe / yellow partial
   / red pen on you, and the aim-line scale) only for armour results; gold only for gold; ready / cooldown in
   neutral white / grey; warnings amber.
10. **Shop**: a panel that keeps the own tank visible (you can drive while it is open): header (gold, tabs Tanks /
    Upgrades / Items, close), Tanks as tier rows x role columns of cards (name, price or state, lock reason), a
    detail pane for the hovered card (the numbers today's tooltip carries), Items with the 6-slot inventory strip
    mirroring the HUD bar and room for the ADR 0040 recipe tree.

## 3. Fonts and textures (candidates, licences)

Used in the mockups. All are SIL Open Font License fonts from Google Fonts, which may be bundled in the public repo.
Each one needs a `CREDITS.md` line when the build task adds it. Nothing comes from the reference games.

| Direction | Use | Family | Licence | Source |
|---|---|---|---|---|
| A | labels, body | Barlow Condensed (Regular / Medium / SemiBold) | SIL OFL 1.1 | <https://github.com/google/fonts/tree/main/ofl/barlowcondensed> |
| A | (dropped in the fix round: A is Barlow Condensed only, with tabular numbers) | IBM Plex Mono | SIL OFL 1.1 | <https://github.com/google/fonts/tree/main/ofl/ibmplexmono> |
| B | headings | Stardos Stencil Bold | SIL OFL 1.1 | <https://github.com/google/fonts/tree/main/ofl/stardosstencil> |
| B | body | Courier Prime | SIL OFL 1.1 | <https://github.com/google/fonts/tree/main/ofl/courierprime> |
| B | numbers, small labels | Oswald | SIL OFL 1.1 | <https://github.com/google/fonts/tree/main/ofl/oswald> |

Alternatives we considered but did not use:
- A: IBM Plex Sans Condensed or Rajdhani (both OFL).
- B: Big Shoulders Stencil or Allerta Stencil (both OFL), Special Elite (Apache-2.0).

Type scale: four sizes per direction in the 1440p output. A uses 40 / 28 / 22 / 18 px. B uses 40 / 28 / 20 / 16 px, smaller because Courier is wide.

Textures:
- A has no textures, only flat translucent panels with 1 px lines.
- B's steel plate, paper and canvas are our own, generated from numpy noise. No download is needed.
- If B is picked, CC0 Poly Haven or ambientCG fabric and metal textures are a fallback.

Icons are our own SVG line icons in both directions. The mockup sources are outside git, in
`/data/art/work/panzer_lanes/hud_mockups/src/`: an HTML/CSS/SVG page rendered at 3440x1440 by headless Chromium, plus
`render.sh` and `make_textures.py`. The build task can reuse the icons and colours from there.

## 4. Critic

One fresh `critic` round, then one fix round by the artist.

**Round 1 verdict:** fix round for both. A was close; B needed more work.

These fix-now findings were applied:
- The aim line now has a dark halo and is 3 px.
- Every world tag sits on a dark plate with an outline.
- The hit marker is neutral text with a result tick, so it no longer looks like the prediction. The prediction is the only coloured line.
- Partial is now lemon (A #D6E04E, B #C8D05A) and warning is orange (A #EE7F2D, B #E07A2E). Gold stays #D8B45C (A) / #CFA64A (B).
- Bounty text is neutral.
- Shop cards have three rows: title, state, and a right-aligned price. They show "need N more" when you can't afford a tank, and the lock icon with "3:12" when it is still locked.
- State and price use one format, with one font per row. A now uses Barlow Condensed only.
- The shop is at least 92 % opaque.
- Upgrades now has an Engine section. The Stuart has only its stock engine.
- B's combat panels are now riveted steel plate with stencil key badges.
- B's paper is only a header strip, with ink at about 7:1 contrast.
- B's Alt cards are dark with leader lines and keep clear of the tanks.

**Glance read:** A reads better in combat. B's shop has more character.

**Left to David as taste:**
- the 18 px label size in A;
- how much stencil B should use;
- the wide Courier text in B.

**Not judged:**
- animation and timing;
- the minimap, which is a simplified redraw;
- the 3D team plates and depot rings, which stay in today's look.

The critic did not re-check the fix round; the fix round was the last round the brief allowed.

## 5. Taking clean screenshots for mockups

The game has no key to hide the HUD yet ([B178](../../BUGS.md)), so the clean plates were made through the Godot MCP:

1. Launch the match:
   `PL_DISPLAY=desktop tools/godot.sh --path . --resolution 3440x1440 -- --autostart --mode=match --teams=5v5 --map=lanes_01 --opponent=normal --seed=1`
   Leave out `PL_DISPLAY` to run on Xvfb. Attach the MCP with `run_project` set to `attach: true`. Don't pass
   `--ff`, because it blocks attaching.
2. Use `run_script` on the Duel scene:
   - Fast-forward with `duel._step_once()` in a loop.
   - Set `duel.cursor_override` and `duel._player.fire_held` to aim and fire.
   - Freeze the frame with `Engine.time_scale = 0`.
3. To hide the HUD:
   - Set `visible = false` on every `CanvasLayer`. For a pure plate, also hide every `Label3D` and `duel._outline`.
   - Wait 3 frames, then save `root.get_texture().get_image()`.
4. For the shop: call `duel._shop.select_tab(0, n)`, then `duel._open_shop()`. The player must be near its HQ.

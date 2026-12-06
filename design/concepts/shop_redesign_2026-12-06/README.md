# Shop and match UI redesign: three mockup directions (2026-12-06)

Step 1 of the `shop-redesign` task: mockups for David to pick (approval row A50 in [APPROVALS](../../APPROVALS.md)).
The scope grew on the same day from the shop to the **whole match UI** (shop + combat HUD + minimap as one look, a smaller
bottom cluster); see "Added 2026-12-06 (b)" below. Step 2 (the build) starts after David picks.

## Purpose

David ([ADR 0057](../../decisions/0057-david-answers-2026-12-06.md)): "the shop is big enough, but the whole menu needs a new UI, make it much nicer",
and it must be **viewable away from the base**, so prices and the tree can be read in the field. Reading to confirm with these mockups:
in the field the shop is **view only**; buying, equipping, loading and selling stay at the HQ.

These are pictures only. No game code was changed. Three directions, each with four views (Upgrades, Tanks, Items, Field view),
at 1920x1080 and on the 3440x1440 ultrawide. David picks one (or mixes), then it becomes a task.

**What is shown (all real, nothing invented):** names, numbers, XP costs, fees, prices, sell values and states come from the live
data through the sim's own shop calls (`Shop.upgrade_offers`, `tank_offers`, `item_offers`, `inventory`, `UpgradeTree.rows`, `ShopModel`).
State: German **Pz IV Ausf. G**, tank XP 45, gold 1250, hull step 2 owned (fitted), HEAT bought for the short 75, items in slots 1-3
(Sandbags, Hot loads, Repair kit x2), owns Pz II (free starter) and Pz III (sells for 540). Allied skin: **M4A1 Sherman (75 mm)**,
XP 45, gold 1050, same pattern (hull step 2, Crusader owned). The "field" state is the sim's `Shop.check(..., remote=true)` answer
(what the tank could buy at its HQ), so no new rule is needed. Look: the Faction HUD theme (ADR 0044 / 0048): the real nine-patch textures of
`assets/ui/faction_german` and `faction_allied`, the theme fonts (Oswald, Allerta Stencil, Stardos Stencil), gold for gold, team colours unchanged;
tank pictures are transparent renders of the shipped `.glb` files.

## The three directions

| | A. Requisition catalogue | B. Workshop bay | C. Field ledger / side drawer |
|---|---|---|---|
| What | Full-screen sheet over a dimmed game. Tab rail on the left. Upgrades is a real **node tree** left to right: hull line as one row, configurations branching, gun nodes with their rounds as chips under them, lines between nodes. Click a node: detail card with before -> after and the cost. Tanks: tier x role grid of cards with a render. | Garage. The active tank large in the middle (3/4 render), callout cards with leader lines (Gun and rounds, Hull, Configuration, Fitted now), each an open list; six item sockets below. Tanks: shelves per tier with big cards; a side panel for the selected tank. Items: rack of six slots + parts shelf. | A drawer on the right, same at the HQ and in the field; the battlefield and HUD stay visible. Dense two-line ledger rows with green/red compare deltas against what is fitted, number badges and a key hint bar (up/down, Enter, Tab, Esc). Ultrawide: list + detail column. |
| Strengths | Whole tree at once, best overview of "what leads where" and of what is missing (XP bars on nodes). Biggest readable text. Ultrawide gets a third column (current build) and the item slots. | Most "much nicer" and most game-like; the tank is the hero, so it reads as "my tank". Tank cards with big renders. | Best for a quick look mid-fight: the game stays on screen. Every row shows what it changes **against the fitted part** (compare deltas), cheapest keyboard use. Smallest change to how the shop behaves. |
| Weaknesses | Covers the whole game: weak for a quick peek in the field (a stamp helps, not enough). The tree needs a scale of its own when a tank has many configurations (the Sherman row is the tallest). Most layout work (tree geometry). | Shows less at once: only open lists, the rest is behind cards. Items tab is a normal grid again. Needs a tank render per tank and anchor points for the leader lines. | Least "wow". Long lists scroll (the Items tab does; shown with a scroll bar). The drawer covers the right third incl. the minimap and kill feed. |
| Field view | Same sheet; amber stamp "VIEW ONLY - return to your HQ to buy" in the header, all Buy / Equip / Sell buttons drawn disabled, the detail card says "You could buy this at the HQ now" (gold frame) or why not. Nodes and cards that are buyable at the HQ keep the gold frame and a "buy at HQ" mark; ones short of XP or gold stay grey with the salmon "need N more". | Stamp over the bay, buttons disabled, "Buy at HQ" marks on rows. The hero tank and lists stay readable. | A stamp strip at the top of the drawer, Enter hint changes to "buy - HQ only", buy buttons disabled; the gold mark on rows that the HQ would allow. The battlefield stays alive. |
| Ultrawide | 2580 x 1080 logical (3440 px): the sheet widens to three columns (current build / tree / detail card), item slots strip below; tree stays at 1:1 text size. | Hero tank bigger; hull list opens as well as gun and configuration; callouts spread to both sides. | Drawer 1120 px wide: ledger list left, detail card and the fitted build right; the 16:9 HUD stays visible on the left. |

## Current shop vs the mockups

**No new mechanic is invented.** New things are marked **extra**; each is only a display of data that already exists.

| | Current shop | A | B | C |
|---|---|---|---|---|
| Drops | The single grey list as the only form; the 55 % wide panel on the ultrawide. | The flat per-row list; "Guns and rounds" as a plain section. | The full tree at once (only open lists are shown). | The big picture of the whole tree; the tier grid for tanks (a ledger instead). |
| Keeps | Three tabs (Tanks, Upgrades, Items), all sim reasons in words, state colours (blue fitted, gold buyable, grey locked), two-click sell with confirm, recipe rows `part + part -> kit -> II`, six slots with sell at half price. | same | same | same |
| Adds (extras) | - | **Detail card** with before -> after numbers and the cost (XP and gold have / need, bars). **XP bars** on nodes. **Preview** of the stock gun and round of the configurations you do not have (data of the gun files). **Selected tank strip** (its configurations, sell). **HQ distance** in the field stamp (mock value 212 m, sim has `Shop.hq_distance`). **Toast** "Now driving ...". **Item slots strip**. | **Callout cards** and leader lines, **hero render**, selected tank panel with its configurations, **HQ distance**, **toast**. | **Compare deltas** (green better, red worse, against the fitted hull / configuration / gun / loaded round), **number badges and key hint bar** (keyboard nav), **HQ distance**, inline sell confirm, **toast**, detail + build panel on the ultrawide. |

Not shown / unchanged: a "role full" reason (the sim has it; not triggered in the example state), the artillery "pack up first" refusal.

## B295 polish points

| Point | Current | A | B | C |
|---|---|---|---|---|
| 1. Configuration names with `->` ("3.7 cm KwK 36 -> 5 cm KwK 39 L/60") | One long name | The name is split at the arrow: title = first gun, and a second line "Guns: 3.7 cm KwK 36, 5 cm KwK 39 L/60" in the selected-tank strip (Pz III, shown in the Tanks view). Role goes into a chip. | Same split in the selected-tank panel. | Same split, one line "guns: ..." under the tank row (Pz III expanded). |
| 2. Buying a tank switches without a message | None | Toast banner "NOW DRIVING <tank> - loadout restored, hull points kept" (Tanks view) | Same toast | Same toast over the battlefield |
| 3. Panel stays at 1920 scale on the ultrawide | 55 % of the width | Sheet fills the width, three columns | Layout opens up (more lists open), hero larger | Two columns in the drawer (list + detail) |

The arrow comes from the **data names** (`data/tanks/**`: Pz III, Luchs, Jagdpanther, Crusader, Pershing, M36). The mockups only change the display; a data
rename (for example "Gun line: 3.7 cm KwK 36, 5 cm KwK 39 L/60") would solve it for every direction and the sandbox, and is the cleaner fix.
Points 4 (sandbox `Gun:` line repeats the round) and 5 (missing duel-CLI test) are not shop UI and are out of scope.

## Rough build effort

| File | A | B | C |
|---|---|---|---|
| `game/ui/shop_panel.gd` | large (new layout code: node canvas with lines, card grid, detail card, rail) | large (callout layout, shelves, hero render panel) | medium (one drawer, rows; most of the controls exist) |
| `game/ui/shop_model.gd` | small (before -> after pairs, XP progress) | small | medium (compare deltas) |
| `game/ui/upgrade_tree.gd` | medium (graph model: nodes, parents, selected node) | medium (group the rows by callout) | small (rows stay rows, deltas added) |
| `data/view/hud.json` `shop` | medium (new sizes, node geometry) | medium (anchors per tank, render paths) | small |
| `game/duel/duel.gd` | small-medium: open the shop away from the HQ in view-only mode (`_open_shop` refuses today when `Shop.in_range` is false); pass a "view only" flag to the panel; panel uses `Shop.check(..., remote=true)` for the states and disables every action | same | same, plus the drawer must not take mouse focus away from the game |
| New assets | none (tank cards: transparent renders of the `.glb` files, small) | tank renders (hero + cards, one per tank) | none (small tank thumbnails optional) |
| Overall | large | large | medium (smallest) |

The view-only part is the same for all three: the sim already answers `check(..., remote=true)`; the UI only needs one flag and a stamp.

## Images and sources

- Images for David (outside git): `/data/panzer_lanes/review/shop_redesign_2026-12-06/` (start with `01_overview.png`; per direction `10_A_sheet.png`,
  `20_B_sheet.png`, `30_C_sheet.jpg`, then the single renders at 3440x1440 and 1920x1080).
- Sources and generator (outside git): `/data/art/work/panzer_lanes/shop_redesign_2026-12-06/` (`dump_shop.gd` pulls the real data, `render_cutouts.py` the tank renders,
  `common.py`, `dirA.py`, `dirB.py`, `dirC.py` the HTML mockups, `build.py` and `sheets.py` the renders and sheets).
- Honest limits: the ultrawide backdrop is the 2560x1440 HUD shot extended at the sides (blurred, mirrored), not a real wide shot; the "HQ 212 m" is a mock value;
  backdrops show a Pz II / Stuart fight whatever the tank; fonts and nine-patch textures are the game's, but spacing is CSS, so the real build will differ by a few pixels.

## Added 2026-12-06 (a): B288, how a refused buy explains itself

BUGS B288: a refused buy is only a disabled button. All three directions show one example each of the three refusals, with the sim's own reason in the
words of `data/view/hud.json` `shop.reasons` (`xp` "need %d more XP", `gold` "need %d more", `out_of_range` "go back to your HQ") plus what is missing. No new
reason or rule: the panel already has `reason` from `Shop.check` (the card colours in the field view come from `remote=true`; the click itself is checked without it, so the sim answers `out_of_range`).

| Refusal | A. Catalogue (pop-over at the cursor) | B. Workshop (reason band in the card) | C. Ledger (footer line + red outline on the row) |
|---|---|---|---|
| not enough tank XP (Upgrades, German, hull step 3 "Ausf. H") | "Can't buy: need 15 more XP", "Tank XP 45 / 60, 15 short, fee 180 g is fine" next to the node (`11_A`, `12_A`) | orange band under the XP bar of the Hull card: "Can't buy need 15 more XP - Tank XP 45 / 60" (`21_B`, `22_B`) | row 3 outlined, footer: "Can't buy  Ausf. H, track links + Schürzen: need 15 more XP - Tank XP 45 / 60" (`31_C`, `32_C`) |
| not enough gold (Tanks, German, Pz II Luchs, price 1300, gold 1250) | pop-over under the Luchs card: "need 50 more", "Gold 1250 / 1300 - 50 short" (`13_A`, `17_A`) | the card's price line becomes the band "need 50 more - gold 1250 / 1300" (`23_B`, `27_B`) | Luchs row outlined, footer "Pz II Luchs: need 50 more - gold 1250 / 1300" (`33_C`, `37_C`) |
| not at the HQ (field view, Allied, HVAP T45) | under the disabled "Buy at HQ" button: "go back to your HQ - HQ 212 m away (shop radius 40 m)" (`15_A`, `16_A`) | band under the HVAP row: "Can't buy go back to your HQ - HQ 212 m away" (`25_B`, `26_B`) | footer: "HVAP T45: go back to your HQ - HQ 212 m away" (`35_C`, `36_C`) |

How each one works as a UI: A shows it on hover or click of a refused node or card (one pop-over, gone when the mouse leaves). B writes the reason **into the
card or list row** so it is always visible without hovering (the card keeps the red/orange outline until the next click). C is built for the keyboard: Enter on a
refused row (or a click) shows the reason in the footer line and outlines the row; the key hint comes back after a few seconds. The shop radius (40 m) is
`economy.json` `shop_radius_m`; the HQ distance (212 m) is the mock value, the sim has `Shop.hq_distance` (extra, as before).

## Added 2026-12-06 (b): the whole match UI per direction (HUD)

David: "generally it feels like the bottom HUD is taking a lot of space" and "HUD + map seem like they do not even belong together". Each direction is now one look for
the shop **and** the combat screen: bottom cluster, top strip, minimap, event feed, hint message, reticle readout, Alt plates. Mock only: it shows a real moment on
`lanes_03` (3v3, 90 s in, own Pz IV Ausf. G on the north lane with two Pz II allies, an aimed Stuart at 33 m; the backdrop is a real in-game shot with the corner HUD hidden
by a scratch wrapper, not a code change; the tank positions were set by that wrapper so that allies and an enemy are in view). All numbers are the real ones of the shop
state (HP 480 / 600 with hull step 2, HEAT loaded, F 80 S 30 R 20, PEN 90, DMG 95, items Sandbags / Hot loads / Repair kit x2, gold 1250, tank XP 45).
Not mocked on purpose: the hit log (leaves the Alt overlay, debug only) and the HUD toggles (move to a Settings sub-page): other tasks.

Images (same folder): `41-43_A_*`, `44-46_B_*`, `47-49_C_*` (combat 3440x1440 as JPG, 1920x1080, Alt held at 1080), `40_hud_today_vs_new.png`, `02_overview_hud.png`.

### Area, today vs new (how it was measured)

Method: today's bottom cluster measured on `hud_round2_2026-12-02/01_combat_faction_german.png` (2560x1440): panel edge to edge **1106 x 190 px** (x 727..1833, y 1218..1408),
i.e. **830 x 142** at the 1080 base = **118,200 px** (5.70 % of a 1920x1080 screen; the UI scales with the height, so on 3440x1440 the same panel is **4.24 %** of the
screen). The mock boxes are the pixel rectangles of the layout code (union of every piece of the own-tank HUD: HP, reload, Q / E, items, gold, XP, stats). The top strip
includes the depot icons. Today's strip (743 x 72 + depots) and minimap (325 x 175) measured on the same shot.

| | Cluster 16:9 (1920x1080) | Cluster 21:9 (3440x1440) | share of today's cluster | Top strip 16:9 | Minimap 16:9 | Cluster + strip + minimap |
|---|---|---|---|---|---|---|
| Today | 5.70 % | 4.24 % | 100 % | 2.77 % | 2.74 % | 11.2 % |
| A sheet strip | **2.82 %** | **2.10 %** | 49 % | 2.09 % | 2.32 % | 7.2 % |
| B workshop dock | **3.04 %** | **2.26 %** | 53 % | 1.92 % | 2.14 % | 7.1 % |
| C ledger column | **2.90 %** | **2.16 %** | 51 % | 2.16 % | 1.87 % | 6.9 % |

Each cluster is about half of today's (49 / 53 / 51 %), with the 14 px text floor of the fix round applied (before it: 47 / 53 / 55 %). B frees the whole bottom centre; C frees the whole bottom of the screen (the cluster moves to the right edge, under the minimap).
Honest limit: B and C spread the cluster over several pieces (B: dock + gold tab + Q/E + item rail; C: one column), so the **bottom strip** is clearly smaller but
the total is only about half, not a third.

### A. Requisition catalogue: "sheet strip"

Layout: one small plate, bottom centre (664 x 88): emblem, HP bar with 100 HP dividers and the number, a thin **reload bar** under it, own stats under the HP bar, Q / E, six item slots
(4-letter names), second row right: gold, tank XP, crew level. Top: one plate (HQ left / clock / HQ right), depot icons under the clock, the hint message under that.
Minimap bottom-right in the same nine-patch frame (smaller), feed above it. Reticle readout: three rows in a small plate. Alt plates: nine-patch cards over each tank.
Look: the same plates, dashed stencil bars (German) or corner brackets (Allied), number blocks and key badges as the sheet of the shop; the shop sheet and the HUD plates are
one family. Frame width (the 16:9 band) on the ultrawide, as today.

### B. Workshop bay: "workshop dock"

Layout: **dock bottom-left** (392 x 96: the tank's own render, HP bar, reload bar, stats), the **gold / XP tab** on top of it, **Q / E** beside it, the **six item slots as a
vertical rail** above it on the left edge. Top: HQ plates in the two corners, the clock plate alone in the middle with depots under it. Minimap bottom-right, feed above it.
The whole bottom centre is free. Reticle readout and Alt plates are gold-outlined callouts with a leader dot (same callout language as the workshop). Uses the screen edges on the ultrawide
(`hud_themes.json` `width: edges`, an existing option).

### C. Field ledger: "ledger column"

Layout: **minimap on top of one column at the right edge** (292 wide), under it a ledger plate (rows: HP, reload with the shell kind, F / S / R and speed, PEN / DMG and crew level, gold and tank XP, Q and E **with names**, six
item slots), the feed under that. Top: a slim ticker (HQ, clock, HQ) with depots. The bottom of the screen is empty. Same ledger rows as the shop drawer (the drawer opens
over the same column). Alt plates and the reticle readout are ledger rows with a coloured left edge.

### What moved, what was dropped (every one, all three unless named)

| Item | Today | New |
|---|---|---|
| HP bar, 100 HP dividers, number | cluster, 340 x 44 | kept, smaller (A 220 x 28, B 268 x 28, C 216 x 26 with the reload bar under it) |
| Reload | ring at the reticle (and "AP" shell kind in the header) | ring stays; **added** a thin reload bar under the HP bar (green when ready); shell kind next to it (C) or on the reticle |
| Q / E | 64 px slots with names | 40-46 px slots, key badges; **names dropped** from the default screen (A, B: shown on Alt; C keeps them) |
| Items 1-6 | 56 px slots, 11 px names | 42 px slots, 4-letter names at 16 px (SAND, HOT, REP) and the count as a separate gold badge (x2); B: vertical rail on the left edge; C: one row in the column |
| Gold | under the items | A: second row right of the plate; B: tab above the dock; C: ledger row |
| Tank XP | in the cluster header ("TANK 15") | with the gold (all three) |
| Crew XP "LV 1 24 / 100 XP" text | header text | **dropped as text**: the thin line on the plate edge stays (A, B, C), "Lv 1" next to XP (A, C); the full line is in the Alt crew-skills list |
| Own stats F S R PEN DMG km/h | row under the HP bar | kept (one row; C splits it over two ledger rows) |
| "ITEMS", "SPRINT / STABIL" labels, "HP" tag | header text | **dropped** (the number badges and the glyphs say it); C keeps a short "HP" label |
| Status icons above the cluster | row above the plate | **unchanged** (not mocked, nothing active): sit above the Q / E block |
| Top strip | one 743 x 72 plate, 270 px HQ blocks, dial, depots under | A: one narrower plate; B: three pieces (corner HQ plates + clock); C: one-line ticker. Depot icons: same, smaller (30 px) |
| Hint "N upgrades ready ... fit them at your HQ (B)" | under the strip | kept under the depots; text changes to "B opens the shop (view only away from the HQ)" (follows ADR 0057) |
| Minimap | 325 x 175 bottom-right | A 304 x 158, B 292 x 152, C 292 x 133 (C: top-right; docked to the drawer's left edge while the shop is open). Same drawing code and data, new frame; the theme minimap colours |
| Event feed | bottom-right | above the minimap (A, B) / under the column (C) |
| Reticle readout (PEN, DMG, BNC) | three rows | same rows, restyled per direction |
| Alt plates | bar, F/S/R, PEN/DMG, name, speed | same content; style per direction; item bonuses list stays on Alt |
| Hit log | Alt overlay | not mocked (leaves, other task) |
| HUD toggles | pause menu | not mocked (move to Settings, other task) |

### How the minimap, the HUD and the shop share one look

All three use the Faction theme's own parts (nine-patch panels, number blocks, key badges, dash bars / brackets, Oswald + stencil fonts, pen-result colours only for pen results, gold for gold, team colours
unchanged). The minimap gets the same frame as the cluster plate (A: sheet frame; B: dock frame with the corner ticks; C: the top of the ledger column). The shop opens in the same
language: A as a sheet, B as callouts round the tank (the dock's tank card is the same render), C as the drawer over the same right column.

## Build effort, step 2: shop + HUD

Files likely touched: `game/ui/*` (`shop_panel.gd`, `shop_model.gd`, `upgrade_tree.gd`, `tank_cluster.gd`, `match_hud.gd`, `minimap.gd`, `event_feed.gd`, `message_slot.gd`, `info_plates.gd`, `alt_panel.gd`, `hud.gd` for the readout),
`data/view/hud_layout.json`, `hud.json`, `hud_themes.json`, `minimap.json`, `assets/ui/faction_german` / `faction_allied` (small: a slot frame and a corner tick at most; the rest reuses the textures), `game/duel/duel.gd`
(view-only shop; B288 reason line), tests (`test_ui_pixels`, layout tests for the cluster).

| | Shop | HUD | B288 | Overall |
|---|---|---|---|---|
| A sheet strip | large (node tree, grid, detail card) | medium (one smaller plate: `tank_cluster.gd` rewritten to one plate, strip slimmer, numbers in `hud_layout.json`, reload bar added) | small (pop-over near the node / card) | large |
| B workshop dock | large (callouts, shelves, hero renders) | large (new pieces: dock, item rail, corner HQ plates, tank render in the dock; `tank_cluster.gd` and `match_hud.gd` split; new `edges` default) | small (band inside the card / row) | large |
| C ledger column | medium (drawer; rows exist) | medium-large (right column with minimap on top, ledger rows, ticker strip; cluster becomes a vertical layout) | small (footer line, row outline; the footer is also the key-hint line) | medium to large |

Cheapest to most expensive for the HUD alone: A, C, B. A keeps today's structure (one plate), so the change is mostly numbers and removed labels. C moves the cluster to a new place and layout.
B splits it into five pieces. The B288 line is small everywhere because the reason already exists as text in `hud.json`.

## Fix round 1 (critic), 2026-12-06: what changed

- **C's shop over C's own HUD.** All C shop views (31-38) are now drawn over the lanes_03 combat backdrop with C's HUD. While the drawer is open it **replaces the ledger column**: its header carries HP, reload bar,
  shell kind, speed, gold and tank XP; the **minimap docks to the drawer's left edge (bottom)**, the feed sits above it, the ticker moves left, the hint stays under the depots, the reticle readout stays at the aimed enemy.
  The backdrop is shifted left (170 px at 1080, 300 px at 3440) so the fight stays in the part of the screen the drawer leaves free. C's field views (35, 36) use an **Allied** combat backdrop (own M4A1 Sherman, two Stuarts, Pz II enemies; same match setup), so the Allied skin sits on a matching battlefield.
- **View-only is consistent.** Every buy / equip / sell button is greyed in the field in all three (A as before; B "Buy" greyed, no tick; C "Buy" greyed). C gives the reason **only in the footer line** (A's pop-over no longer appears in C's pane). The gold frame still says "buyable at the HQ".
- **Short gun.** The Pz IV (and the Pz III card) are re-rendered with the barrel the game draws (Pz IV: `Gun_kwk37_l24` from `pz4g_variants.glb`; the Pz III 3.7 cm has no model of its own, the game falls back to the shortest barrel of its variants, `Gun_kwk37_l24`). B's leader dots moved to the new muzzle.
- **Clipping.** Item slot count is its own badge (no "REP" / "x2" overlap); B's hull / config rows wrap instead of truncating, B's lists are wider on the ultrawide, the item sockets are taller; C's rows grow with their content (the HVAP delta line is no longer cut); "Pz V Panther Ausf. G" keeps "Ausf. G" together (non-breaking space); A's pop-over no longer covers a tag (shorter, to the right).
- **Text floor.** Nothing a player reads is below 14 px at 1080: labels and tags 14-16 px, second lines and legends 16-17 px, HUD stats row 16 px, item names 16 px, "Lv" 17 px, Q / E key badges 15 px. The floor is the CSS font size at the 1080 base; Oswald's cap height is about 0.8 of it, so a 16 px line shows capitals about 13 px high. This made the clusters slightly bigger than in round 0 (A 47 -> 49 %, B 53 -> 53 %, C 55 -> 51 % after the C column was re-packed).
- **Backlog items.** The 40 table and its captions now read the same number; "Workshop bay" on every B tab; the role of a configuration is a chip (no "Engineer (game conversion) (support)"); a "Composite: several momentary states shown at once" caption on 13_A, 23_B, 33_C; C's ticker has the next-wave timer; every comparison is against what is fitted / loaded now (the detail card of A says "Damage 95 -> 120, Penetration 90 -> 105" with HEAT loaded; C's rows, rounds against the loaded round); B's Alt view shows the item bonuses and the Q / E names; C's Alt ability label no longer touches its frame; A's ultrawide has its item-slot grid under the detail card in the HQ and the field view.
- **File types.** The 3440 combat shots and the C shop views at 3440 are JPG (q92, a real-scene backdrop would be over 3 MB as PNG); `30_C_sheet` too.

## Critic rounds and leftovers

Two critic rounds (fresh sessions): round 1 "fix round" (five fix-now findings, all fixed above), round 2 "ready for David".
Leftovers of the mockups (not worth another round; to watch in step 2, BUGS B321): "10.5 cm howitzer (game fit)" wraps inside
its brackets (12_A, 22_B); B shows the gun's stock-shell numbers as current while HEAT is loaded, A and C compare against the
loaded round (step 2: always the loaded round); the smallest HUD letters (B's Q / E badges, C's item names and "Lv") have
~11-12 px capitals at 1080, check them on a real Remote Play stream before the build is done. Taste for David: with C's drawer
open, Q / E and the item slots are not on screen (the drawer replaces the column).

## Step 2 (after David picks)

Builds the chosen shop + HUD in this worktree (`task/shop-redesign`): view-only shop away from the HQ (B anywhere,
`Shop.check(..., remote=true)` for the states, one flag in the panel), B288 (refused buy explains itself), the shop part of
B295 (configuration display, "Now driving" message, ultrawide layout), the new HUD layout. Files and size per direction:
"Build effort, step 2" above. Verification: Feature check at least (playtester on 1080 and the ultrawide, Remote Play read).

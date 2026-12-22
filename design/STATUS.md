# Status

Where the project stands (updated 2026-12-04, **architect handover**). New agent: read this, then
[AGENTS.md](../AGENTS.md), [ROADMAP.md](ROADMAP.md), [WORKFLOW](process/WORKFLOW.md), [GDD](GDD.md) and the
[ADR index](decisions/README.md). The history of each task is in git (`git log`), in the specs' "As built" sections
and in [APPROVALS](APPROVALS.md).

**Nothing of this session is running.** Everything below is on `main` (`dafc400` + this handover); no task worktree
of this session is open, no Godot process is left.

## Handover in short

In two days (2026-12-03 / 04) this session built, on David's "go" and his play feedback, without any new model:
the **progression overhaul** (ADR 0050: upgrade trees with tank XP, selling, gun power by tier, farm income, stat
items, ricochet chance), **artillery mode** (ADR 0051), the map **`lanes_03`** (ADR 0055 / 0056) and a row of feedback
fixes. All features are in; **the numbers are first guesses and visibly off** (see "Balance").

David split the next work (2026-12-04):

| Work | Who | Start here |
|---|---|---|
| **Balance** | another agent, with David | section "Balance" below |
| **`lanes_03` feedback, maps** | another agent | section "Maps" below |
| Everything else (his answers to the open questions, the backlog) | whoever David asks | "Waiting on David", "Backlog" |

## Direction (David)

- **Game:** an arcade WW2 tank MOBA. WASD drives the hull, the mouse aims the turret, **manual aiming stays**
  ([ADR 0043](decisions/0043-small-fights-first-fight-fits-the-screen.md)). Germany vs US / UK, tiers 0-5.
- **Scale:** short range is the game's scale: sight ~50 m, gun ranges 35-50 m by class, **flat penetration**, the
  default camera fits the sight ([ADR 0045](decisions/0045-short-range-is-the-game-scale-flat-penetration.md),
  [0047](decisions/0047-data-at-game-scale-presets-as-multipliers.md)). Only a deployed howitzer reaches past sight
  ([ADR 0016 amendment](decisions/0016-fair-view-vision-range.md)).
- **Small fights first:** one gameplay layer per play check; 3v3 with light waves is what he plays.
- **Screen:** less by default, detail on Alt ([ADR 0048](decisions/0048-hud-round-2-minimal-plates-alt-overlay-leashed-aim.md));
  Faction HUD theme is the default.
- **Look:** painted, weathered, realistic colours at about Steel Division level. **No new models for now**
  (2026-12-03): new guns and hulls use stand-ins (B292). Exception: the 8 new wave units of [ADR 0063](decisions/0063-wave-roles-siege-autocannons.md)
  have their own baked models since 2026-12-10 (David chose models before his play check; A60 approved 2026-12-13, taste points and super weapon paint left as they are).
- **Waves (ADR 0063, built 2026-12-10, A57):** roles per slot (fast car, armoured car, autocannon half-track, AT
  half-track, light siege, rocket heavy siege from 7 min), identical numbers on both sides (validator `identical_slots`),
  siege outranges pillboxes only with team vision, HE splash + `structure_damage_mult`; **own models** (A60, task
  `wave-models`); `tools/batch.sh waves` (lane vs lane, mirror check per lane). Numbers: [progression "Wave roles"](specs/progression.md#wave-roles-adr-0063).
  Mirror waves 48-50 % (CI ok), unescorted waves never take a front pillbox, a light siege + spotter does; **3v3 bot
  matches on lanes_03 still don't end** (0 of 24, first front pillbox fall median 764-847 s): the block is the front-line
  rule / bots (decision A-E in Maps), not wave stats.
- **Roster:** chassis families per tier; own-role conversions are their own tanks ([ADR 0026](decisions/0026-roster-families-configurations.md)).
- **Working rules David set:**
  - **No balancing while features are being built**; balance is its own task (now: the other agent).
  - **Build what he asked for, and read him literally.** Extras must be named as extras so he can veto them. This
    session hid the cursor readout behind Alt after "spread preview make only band, drop %" and he was angry; when a
    short instruction can mean two things, ask one question first.
  - **He wants to see things in the game fast.** Land visible pieces first, groundwork behind them ("why is that not
    in main"). When he says "I need to see it first", build the first guess and let him play.
  - **Everything he looks at goes in** `/data/panzer_lanes/review/` ([ASSETS](process/ASSETS.md#where-things-go)); tell
    him the exact file to open first.
  - **GPU, CPU, Blender and real-desktop runs at full power any time**; MCPs without confirmation prompts.
  - **GPT twins** (`gpt-*`) only when he asks for GPT.
  - He plays over **Steam Remote Play** on a 3440x1440 virtual monitor and says what he thinks bluntly; ask before
    redesigning, he wants to "refine ideas first".

## What exists (on main)

How he starts it: `tools/play.sh` or the Steam entry "Panzer Lanes (dev)"; Mode **Match** (defaults 3v3, **Lanes 02**,
Range Short, Waves Light; Lanes 03 and Lanes 01 selectable) or Mode **Skirmish** / Sandbox. **F5** shows fps.

| Area | State | Where |
|------|-------|-------|
| Design | GDD, 56 ADRs, 9 specs, model / texture / critic guides, proposals | `design/` |
| Sim | deterministic 30 Hz command sim: ballistic shells, one armour set per tank, damage curve, **damage by face 100 / 120 / 150 % (roof 115 %)**, HE floor, flat pen with +-10 % spread, **front bounce chance by class**, sight 50 m + fog, abilities / statuses / crew, magazine guns, **artillery mode** (Deploy: high arc to ~100 m, splash, reveal), spawn protection | `sim/`, [tank_combat](specs/tank_combat.md#as-built), [artillery](specs/artillery.md) |
| Progression | **tiers by gold, no timers**; per tank a tree of hull steps, guns and rounds bought with **tank XP + a gold fee**; sell a tank for 60 %; **stat items** (6 slots, recipes, levels, caps); bounty from worth; depots give income and super waves but **do not heal** | [progression_overhaul](specs/progression_overhaul.md) (rules + "As built" per step), [ADR 0050](decisions/0050-progression-overhaul.md), 0052-0054 |
| Garage | **modular progression playground (Phase A, ADR 0064, 2026-12-13)**: standalone, five tiered slots, capacity, gold, saves, not in the match; the old free-mix demo stays reachable from it; **gun families follow-up (2026-12-14)**: autocannon (light turret only) and howitzer (heavy turret / casemate only), experimental compatibility shown before purchase; **one starter per slot and live T0-T3 component art (2026-12-14, ADR 0065)**: families branch at T1, each slot shows its own existing base / variant art, Axis medium casemates StuG III / Jagdpanzer IV / Jagdpanther, garage-only Allied olive; **visual joins (2026-12-15, ADR 0066)**: parts fitted by mesh contact, no floating guns; **T1-T3 art complete (2026-12-15, ADR 0067)**: all 22 placeholders replaced by garage-only `gx_*` game-design models (light Patrols and scouts, Axis early heavies, autocannons, Axis heavy and Allied casemates), cosmetic kits drawn; **T4 art complete (2026-12-17, ADR 0071)**: ten garage-only `gx_*4` models on David's approved themes fill all 26 T4 slots (per faction 3 hulls, 3 turrets, 5 guns, 2 casemates), tested not to be recolours of T3; **T5 art complete (2026-12-22, ADR 0073)**: ten `gx_*5` models on looks David picked next to real photos fill the last 26 slots; 0 of 136 T0-T5 assignments are placeholders | [modular_garage](specs/modular_garage.md#phase-a-modular-progression-playground-as-built), [live art](specs/modular_garage.md#single-starter-and-live-component-art-2026-12-14), `sim/garage/`, `game/garage/` |
| Modes | duel / sandbox; skirmish NvN; match on lane maps: waves, depots, bunkers, HQ (shop, respawn, heal; on `lanes_03` a heal point behind the HQ), super waves in their own paint | [progression](specs/progression.md#as-built) |
| Bots | duel, wave, match and skirmish brains; buy tanks, upgrades (hull / gun / round policy per role) and items; weigh the bounce chance; never deploy but leave shelled ground and hunt a revealed gun; 3v3 teams split 2 + 1 over the lanes | `sim/ai/`, [ai_and_balance](specs/ai_and_balance.md#as-built) |
| Game | start panel, fair-view camera (widens for a deployed gun), leashed aim, spread **band** + cursor readout in **three rows (pen / damage / bounce)**, HP bars + Alt plates, shop (Tanks with sell, Upgrades tree, Items), six item slots, tank XP readout, minimap, crew menu (C); camera kick only from tank hits | `game/`, [controls_camera](specs/controls_camera.md#as-built) |
| Data | tiers 0-3, 20 tank families with trees, 28 guns, stat items; **draft numbers, not balanced**; maps duel_arena, skirmish_01, lanes_01, lanes_02, **lanes_03 (v2, Match default)**, front_01 (1v1 only) | `data/`, [data/README](../data/README.md) |
| Art / audio | own Blender builders; every tank baked; wave vehicles with a second "super" paint; world kit; **map look: weathered cliffs + HD ground with worn roads on every map (A53, 2026-12-08; splat baked per map, ADR 0060; `--look=today` = the old look)**; shot sounds: `fire_20`, `fire_37` (new), `fire_75`, `fire_88`; opt-in **AI sound set** (`--audio-profile=ai` or Esc -> Settings -> Sound set; [ADR 0059](decisions/0059-opt-in-audio-profiles.md)); volume sliders (Master / Guns / Engines / Impacts / Crew voices, dB, live, saved) in Esc -> Settings -> Sound; **crew voice lines** of the own crew (Esc -> Settings -> Sound -> Crew voices: Ours intercom default / radio, RO2 / War Thunder references local only on blackbird; [ADR 0061](decisions/0061-crew-voices-local-reference-sets.md)); its Stable Audio files need the free Stability registration before any commercial release ([CREDITS](../CREDITS.md)) | `assets/`, [art_style](specs/art_style.md#as-built) |
| Tools | validate_data, test (2440 GUT tests), check_doc_links, worktree, shot, play, batch (duel with `--jitter` / `--pairs` / `--loadout-a full`; match with XP, gold by source, unspent gold; skirmish), perf_match, map generator (fair skeleton + per-side detail), `progression_convert.py` (history) | `tools/` |

Old paths are gone (kits, engines, gold-priced gun lines, tier timers, old Brace): the validator rejects their keys
with a "retired" message ([as built](specs/progression_overhaul.md#cleanup-of-the-old-paths-cleanup-old-paths-2026-12-04)).
Rule tests run on the frozen copy `tests/fixtures/data_snapshot/` (data at `62d5982`; **never refresh it from retuned
data**), so rebalancing live data breaks only `PINNED_HASH` in `tests/sim/test_match_bot.gd`: re-pin it in the same
commit as the data change, with the reason.

## David's answers 2026-12-06

He answered the open questions below and approved A36, A39, A40 / A46 (for now), A41, A43-A45, A47, A48 "in
principle" (costs and balance still change): [ADR 0057](decisions/0057-david-answers-2026-12-06.md). Questions 1-5,
8, 9 and 11 are settled there; 6 (items) goes to a separate items agent of David's; 7 (super paint) became a wave
make-up idea ([IDEAS](IDEAS.md)); 10 became a shop redesign. Tasks started the same day: `ui-leftovers` (backlog 2
without the shop, plus B296 / B297), `shop-redesign` (mockups first, then a nicer shop viewable in the field),
`bug-triage` (BUGS.md only).
`shop-redesign` step 1 is done: three directions for the shop **and** the combat HUD as one look (scope grown the same day:
"the bottom HUD is taking a lot of space", "HUD + map do not belong together"), waiting on David's pick (A50,
[design note](concepts/shop_redesign_2026-12-06/README.md)); step 2 builds it in the kept worktree `pl-shop-redesign`.
David picked on 2026-12-06 ([ADR 0058](decisions/0058-match-ui-side-drawer-shop-dock-hud.md)): C's drawer shop, B's dock HUD.
Step 2 lands in three pieces (ROADMAP 3.19, A51): (a) the drawer shop, view-only in the field, (b) the dock HUD and (c) the compact Alt item-bonus block
landed 2026-12-07; waiting on David's play (A51).

## Waiting on David (as of 2026-12-04; see above)

He has played builds up to the evening of 2026-12-03 and commented in the conversation; **no approval row was signed
off**. Each row in [APPROVALS](APPROVALS.md) has the first file to open and the questions.

| Row | What | First file in `review/` |
|-----|------|------|
| A72 | Garage T5 art complete (ADR 0073): 10 new models fill all 26 T5 slots; the Allied heavy's hull redesigned from photos as you asked. No picture folder (you said you don't need one): look in the game, main screen -> Modular garage (Sandbox), tier T5 | in game; notes `design/models/gx_t5_*/README.md` |
| A70 | Attached details (ADR 0072): Pz IV G turret doors seated (side plate folds ahead of the door as drawn: please confirm the new turret outline), Panther number / hooks, fittings on 6 more tanks; rule + `check_attached.py`; audit backlog B442-B447 | `attached-details_2026-12-21/README.md` |
| A69 | Garage T4 art complete (ADR 0071): 10 new garage-only game-design models fill all 26 T4 slots (Luchs II / E 50- / Tiger II-inspired Axis, Walker Bulldog- / Centurion- / T29-inspired Allies, 4 casemates, T4 autocannons + howitzers); tier read + taste questions | `garage_t4/README.md`, then `00_overview.png` |
| A67 | Village kit r2 (ADR 0069): own Normandy houses / barns / walls / fences / yard props with gable-end broken states, **in the game on lanes_03 since the 2026-12-15 merge** (A66) | `island_villages_2026-12-14/kit/README.md`, in game `island_villages_2026-12-14/42_kit_intact_vs_broken_sheet.jpg` |
| A66 | **lanes_03 round 2, merged to main 2026-12-15 for your performance test (not a final taste sign-off):** broad cross-map road + three N-S crossings, road hierarchy, two Normandy villages with the new kit, destructible trees / fences / walls / houses (ADR 0068); Match, Lanes 03 | `island_villages_2026-12-14/README.md`, `10`, `29`, `42` |
| A65 | Garage T1-T3 art complete (ADR 0067): 15 new garage-only game-design models fill all 22 placeholder slots (Patrols, scouts, early heavies, autocannons, casemates); tier read + taste questions | `garage_art_complete/README.md`, then `00_overview.png` |
| A64 | Garage visual joins (ADR 0066): no more floating guns / turrets in mixed builds, overwide mantlets narrowed (B383) | `garage_seams/README.md`, then `00_before_after_sheet.png` |
| A63 | Garage live component art + one starter per slot (ADR 0065): T0-T3 art per slot on both factions, Axis medium casemates, unified Allied olive; families branch at T1; main screen -> Modular garage | `garage_art_live/README.md`, then `04`, `02`, `06` |
| A62 | Garage gun families (follow-up to A61): autocannon (light turret only), howitzer (heavy turret / casemate only), medium turret carries all three conventional guns; compatibility and cost shown before Apply; same launch as A61 | `modular_families/README.md`, then `02`, `03`, `04` |
| A61 | Play the modular progression playground (Phase A, ADR 0064): standalone garage, five tiered slots, capacity, gold, saves; `tools/play.sh res://game/garage/playground.tscn` | `modular_playground/README.md`, then `01`, `02`, `05` |
| A60 | Wave unit models (8 new, normal + super paint): slots apart at the game camera? far-zoom 251/17 vs 251/22 and T30 vs T48; super paint over weapon parts | `wave_models_2026-12-10/README.md`, `01`, `04`, in game `17`-`24` |
| A59 | Shadow speckle fix (PCSS -> PCF sun shadow): dots / well checker gone; taste: crisper long shadows of cliffs / trees | `shadow_speckle_2026-12-10/01_before_after_sheet.png`, then `13`-`16` |
| A57 | Play the reworked waves (ADR 0063): slots read apart? which earn a real model? autocannon / siege threat, shot cues | `wave_roles_2026-12-10/README.md` |
| A58 | M7 Priest re-look (model only): bows + stowed tarp + rear baskets, Sherman-family nose deepened on M4 / M10 / M36 / M7 (B363); 3 short questions (bows up or off, bows darker, tarp bundle or roll) | `spg_models_2026-12-09/priest_r2/README.md`, then `priest_r2/01_noses_game_camera_before_after_x2.png` |
| A56 | Wespe SPG model (model only, not in the game yet): look, 4 questions (well speckle B121, gun tube, team plate, edge chips) | `spg_models_2026-12-09/wespe/README.md`, then `wespe/01_lineup_game_camera.png` |
| A55 | Play lanes_03 v2 (Match default): flank loops, forest edges, front pillboxes lock the depot; bot matches don't end yet: pick A-E after playing | `lanes03_v2_live_2026-12-09/README.md` |
| A54 | Crew voices: Esc -> Settings -> Sound -> Crew voices, compare Ours (intercom / radio) with Red Orchestra 2 and War Thunder in play; default Ours (intercom) | `crew_voices_ingame_2026-12-08/`, `crew_voices_2026-12-06/03_listen_round3.html` |
| A52 | AI sound set: play with `tools/play.sh -- --audio-profile=ai` (or Esc -> Settings -> Sound set), compare with Original; pick a ricochet; new: volume sliders in Esc -> Settings -> Sound, tell us the dB values you like | `ai_sound_set_2026-12-06/`, `ricochet_ai_2026-12-06/01_listen.html`, `audio_levels_2026-12-06/` |
| A48 | Small-gun shot sounds (nobody here could listen): level, 37 mm pitch, the tail cut to 1.2 s, MG half-track too? | `small_gun_sounds_2026-12-04/01_listen.html` |
| A47 | Play `lanes_03` | `lanes03_2026-12-03/README.md` |
| A46 / A40 | Artillery mode, five carriers, bot reactions | `arty_mode_2026-12-03/README.md` |
| A45 | Ricochet chance, Brace, ricochet items | `ricochet_2026-12-03/README.md` |
| A44 | Upgrade tree, tank XP, selling | `progression_overhaul_2026-12-03/README.md` |
| A43 | Stat items | `items_2026-12-03/README.md` |
| A41 | No tier timers | `timers_off_2026-12-03/` |
| A39 | Feedback fixes of 2026-12-03 (popup, face damage, depots, super paint) | `feedback_2026-12-03/README.md` |
| A14 / A36 | Readout rows (2026-12-04), spread band, hit kick only from tanks: dated notes on the rows | `readout_rows_2026-12-04/`, `spread_band_2026-12-03/` |
| A34-A38, A21-A23 | Older: aim leash over the stream (B213), HUD round 2, textures, tier 3 looks, world kit | see the rows |

**Questions he has not answered** (asked in the conversation; ask again when the topic comes up, do not decide):
1. **Tier 3 howitzer options** (Panther 105, Pershing 105, Comet 95): should they deploy too? Today mobile only.
2. **Bots vs artillery:** a light / medium bot hunts instead of leaving (hunt comes first). The order he wants?
3. **Enemy Alt plate** shows *your* bounce chance against its front, not its class number. Right one?
4. **Brace** no longer reduces splash, so it does nothing against artillery. Fine?
5. **Bounce chance** is not shown in the armour outline / threat cue (B296); an enemy's Brace has no cue on the tank
   (B297). Wanted?
6. **Items:** each item held once; a combined item stacks with its own components bought again; Spall liner prices
   (400 / +700 / +1000) are the architect's.
7. **US super wave paint:** keep darker olive with brown / black, or earth yellow + black
   (`feedback_2026-12-03/04_super_paint_candidates.jpg` row B)? A half-track MG now chips 1 HP on a tank's rear.
8. **Cursor readout:** the grey `clear N %` line is a small fourth line: keep or drop?
9. **Artillery feel** (A40): the 100 m view, deploy / reload / flight times, is the reveal a fair answer.
10. **Shop panel** fills ~55 % of the ultrawide (B295): bigger?
11. [QUESTIONS](QUESTIONS.md): Q1 asymmetry model, Q3 fog / spotting. Third-person camera (F2): keep?

**Decided, to build later:** sight by role is parked, vision stays a balance lever ([IDEAS](IDEAS.md)); the Stabilizer
"is weak" and E abilities are to be redone as immobilising / blinding / slowing shots
([progression_overhaul §7](specs/progression_overhaul.md#7-abilities)); dedicated SPG tanks (Wespe, Hummel, Priest,
Sexton) when models are built again (ADR 0051); models started 2026-12-09 (David: Wespe and Priest, model only): Wespe done
([design/models/wespe](models/wespe/README.md), A56), M7 Priest done ([design/models/m7_priest](models/m7_priest/README.md), A58; A58 changes built 2026-12-10: cover bows, baskets, deeper Sherman-family nose B363), integration into the game is a later task.

## Balance (the other agent)

- **Targets:** [progression_overhaul "Balance targets"](specs/progression_overhaul.md#balance-targets-step-4-the-batch-tool-of-step-0-first)
  (all first guesses). Draft numbers and where they came from: the spec's "Draft numbers"; the live data is the truth.
- **Tools:** `tools/batch.sh duel --a X --b Y --jitter on --pairs on --runs 100 [--loadout-a full]` (win share with a
  95 % interval, result by face, ricochet by cause); `tools/batch.sh match --map lanes_03 --bots 3v3 --waves light
  --range short --minutes 20 --runs 12 --jobs 2` (tier times, XP per tank, gold by source, unspent gold, splash
  counted). Bot matches ended on the old `lanes_03` (9 of 12); on lanes_03 v2 (2026-12-09) they don't end yet (open decision,
  section Maps), on `lanes_01` / `lanes_02` mostly not (B202).
- **What the first batches showed** (nothing was tuned):
  - **Germany never wins** = numbers, not a bug ([report](reviews/germany_never_wins_2026-12-03/README.md), B274): the
    wave armoured car (Sd.Kfz. 222 pen 26 / damage 20 vs M8 48 / 40), Pz II vs Stuart at tier 0 (0 of 100), German
    TDs and tier 3 trades. Allies won all 9 decided bot matches on `lanes_03`.
  - **After the data flip** (B290, B291): the stock Pz IV G (short 7.5 cm HE) wins 0 % against a fresh Sherman; tier 2
    at ~12.4 min (target 8-9), tier 3 reached by 5 of 36 seats; the Pz II earns 5.4 tank XP / min vs the Stuart's 22;
    gold is 51 % waves + kills, a third depots, 16 % passive; ~970 gold unspent at minute 20; fresh Panther beats
    fresh Pershing 100 %, full Panther loses 88 %; Tiger vs Churchill stalls; full vs fresh of one tank is 100 %.
  - **Ricochet chance** met its target (heavies ~19 % of front hits, no fight more than 1.14x longer).
  - **Bots and items** (B286): with the reserve rule on, bots buy almost no stat items; without it 6 of 24 never
    reach tier 2. **Artillery siege numbers** B280. Bot item plans lack the ricochet items
    (B298).
- **Levers David named:** penetration / armour, and **vision** ("when we do not want to play with penetration / armour
  numbers, we can adjust vision").
- **Data rules now:** never re-add `tier_unlock_min`, kits / engines, `upgrades` or gold-only gun entries (validator
  errors). Leftovers in live files for whoever edits them: stale notes (B315), the unread `price` keys (B316),
  muzzle lengths the schema cannot express per gun (B293).

## Maps (the other agent)

- **`lanes_03` v2 is live and the Match default** (merged 2026-12-09 for David's playtest, A55; [ADR 0062](decisions/0062-front-line-pillboxes-structure-scaling-lanes03-v2.md),
  [proposal](proposals/map_lanes_03_v2.md)): 900 x 460 m, island chain + forest blocks + clearings, closed HQ corners, winding flank tracks
  with loops (sight lines < 70 m), 2 x 2 m tree hit boxes on every generated map, a front line of 4 pillboxes per team that locks the
  depots of its half, `tank_damage_mult`, structure scaling every 5 min, bot group siege, forest view, lock / step HUD. `lanes_02` stays selectable.
- **Open decision (David, after playing): bot matches on lanes_03 don't end.** Live 3v3 batches ([balance report](proposals/maps/lanes_03v2_balance_live.md)):
  at front pillbox hp 1750 / 1200 none fell in 25 min; the interim hp 600 + bot `gate_group_min` 1 gives a first fall at 7.9-15.4 min
  (median 11.3), depots rarely unlock, no match ended in 25 min. Why: the dominant waves park ~47 m past the centre, just outside the lane
  pillbox's range (old map: they reached the HQ bunkers); only the AT half-track hurts a pillbox; tier 1 guns only chip armour 60, tier 2
  arrives at ~7.7 min; bots spend 8-59 % of their time on shop / recall trips. 13 of 14 unlocked depots were German (Allied siege advantage).
  Options: **A** the lane pillbox alone unlocks its depot (inner one is cover only); **B** front pillbox armour ~45 so tier 1 guns hurt it;
  **C** the HQ becomes damageable once a front pillbox of a half falls, or lower HQ hp; **D** bots: a siege "stay" rule (no shop trips /
  later recall during a siege); **E** keep as is. Recommendation: **A + D**, then re-batch (rows B345-B351).
- **lanes_03 island villages (task `island-villages`, merged to main 2026-12-15 for David's performance test, taste sign-off open, A66):** David's feedback (centre hard to drive, empty ground above / below the lanes, wants a village and destructible cover, lone trees a big box): centre opened, two villages, opt-in `breakable` trees / wall spans / houses with authored ruin remnants ([ADR 0068](decisions/0068-destructible-scenery-villages-lanes03.md), [spec](specs/destructible_scenery.md)). **Round 1 rejected 2026-12-14**; round 2 (same branch): centre rebuilt around a broad cross-map road + three N-S crossings, road hierarchy, villages rebuilt kit-ready, fences yield, `tools/route_drive.sh` acceptance (191/192 baseline); village kit `8059c07` cherry-picked and wired (0 fallback); route drive 228/228 current cases, 84/192 original baseline driven-pass with 108 removed (roads rebuilt), 0 fail; David plays next. Rows B392-B407.
- **lanes_03 round 3 (task `island-town-crushing`, merged to main 2026-12-16 at David's request, taste sign-off open, A68, [ADR 0070](decisions/0070-crushing-forest-trees-town-lanes03.md)):** forests are 5838 individual destructible trees (trunk colliders, canopy sight / shell blockers, spatial obstacle index); hulls crush by weight x impact speed (fences / small trees yield, large trees medium+, walls by class, houses solid to rams, chips, dozer blade item); animated destruction (tree falls, fence splinters, wall collapses, roof cave-ins into the gable ruins), debris, sounds, hull kick; central town with a 60 x 40 m market square (church, town hall, shops, workshop). Full verification passed (tester, reviewer + fix round, playtester, look critic + fix round, real-GPU perf equal to main after the fog fix). Rows B414-B432. Play: Steam "Panzer Lanes (dev)" / `tools/play.sh`, Match, lanes_03.
- **Village kit r2 (task `village-kit-r2`, ADR 0069, A67):** own Normandy village props; cherry-picked alone (`706f152`) into `island-villages` and wired there (manifest `data/view/village_kit.json`, `kit: village props drawn 51, fallback 0, skipped 0` on lanes_03); kit backlog B408-B413.
- **Open rows:** B345-B351 (lanes_03 v2), B301 bots stuck at the HQ stems, B307 stutter when a wave spawns, B308 rock look, B309 void past
  the edge (the closed forest corners help), B310 heal ring looks like the HQ ring, B311 own tanks wedge each other, B304 bot artillery leftovers.
- Options B and C of the first rework proposal stay as candidates in `design/proposals/`.

## Backlog (suggested order, after his answers)

1. **Fix round on what he says after playing** the overhaul, items, artillery and `lanes_03`.
2. **UI leftovers of the new features:** round 1 landed 2026-12-06 (`ui-leftovers`, A49: B287, B289, B296, B297,
   B302, B303, B305, B313); round 2 (David's play feedback of 2026-12-06: arrow under the HUD, hit log debug-only, Settings page,
   leash ring stutter, coloured damage numbers) landed the same day; shop panel (B295) and the
   refusal toast (B288) in `shop-redesign`.
3. **E abilities redesign** (David: Stabilizer weak; crippling / blinding / slowing shots; E per role).
4. **Model stand-ins** (B292: 15 guns, 5 hull steps, the Luchs tungsten 2 cm; B065 Pz IV 105 turret) when models are
   allowed again; modeller scripts still loop over kits (B314).
5. **Match loop:** B202 on the older maps, respawn growth / super waves / fountain at this scale, `front_01` seats
   (B262), spawn camping (B193).
6. **Effects and sound pass** (David: hits and kills need satisfaction). The audio session's research is in its
   worktrees; no voice cap on shot cues (B312); the splash camera kick was never seen in play (B306).
7. **Performance:** late-match 1 % low (B208), wave-spawn stutter on `lanes_03` (B307), fps on a quiet machine.
8. **Controls:** leash over the stream (B213), leash after F2 (B214), third-person camera (B182).
9. **Art leftovers:** Balkenkreuz arm ends (B227), super paint rows B270-B272, HUD polish rows.
10. **Content:** support builds (ROADMAP 3.5), tier 3 extras, tiers 4-5 (four planned tanks lost their E with
    Demolition shot), call-ins (4.3; reuse the splash path), SPG tanks, LAN (Phase 6).
11. **Housekeeping:** [BUGS](BUGS.md) triaged 2026-12-06 (bug-triage): 69 rows closed (12 fixed, 30 obsolete or by
    design, 24 duplicates, 3 moved to [IDEAS](IDEAS.md)), 191 open (2 S2, 26 S3, 163 S4; 69 of them art polish
    waiting on "no new models"). Open S2: B202, B213 (B103 obsolete, B193 down to S3). Cheap ones: B229, B210, B013,
    B230, B314, B315-B317, B227. The duel scene loads `res://data` itself (B268).

## Not ours / leave alone

Other sessions of David work in parallel:
- **Audio research** (and earlier `lanes_02`): worktrees `pl-ai-sounds`, `pl-audio-page-fix-gpt`,
  `pl-audio-research-gpt`, `pl-audio-trial-gpt`, `pl-autocannon-trial-gpt`, `pl-gun-audio-pass-gpt`,
  `pl-roster-proposal`, all with uncommitted work. This session copied one approved sound out of
  `pl-autocannon-trial-gpt` (the OGsoundFX autocannon shot, CC BY 4.0) onto main as `fire_20` / `fire_37`; the
  worktree itself was not touched.
- **`pl-qwen-fun`** (a Qwen experiment, `review/qwen_experiment_2026-12-04/`): not this session's.
- **`/data/panzer_lanes/review/README.md` is never committed with other sessions' rows:** several sessions add
  uncommitted rows; pull with `git pull --ff-only --autostash`, add only your own row, restore the others by hand if a
  pull conflicts.

## Process notes for the next agent

- **One task = one orchestrator brief** ([BRIEF_TEMPLATE](process/BRIEF_TEMPLATE.md)) in its own worktree; split
  parallel tasks by folder and tell each one which files the others own. `game/duel/duel.gd`, `game/ui/hud.gd`,
  `game/ui/shop_panel.gd`, `sim/data/data_db.gd`, `sim/ai/match_bot.gd`, `data/view/hud.json` and `data/README.md` are
  touched by almost every task: expect rebases.
- **Land in small pushes, visible pieces first**, and have every report say what was not verified (software
  rendering at ~1 fps on Xvfb, no audio, scripted input, numbers under load).
- **Re-import after every rebase** (`godot --headless --path <wt> --import`) and run the full suite only as
  `timeout 1500 tools/test.sh > out/full.log 2>&1`: a stale class cache once made a suite crawl two hours at 100 % CPU
  and write ~750 MB of errors to Godot's user log on the system disk (`~/.local/share/godot/app_userdata/Panzer
  Lanes/logs/`; the system disk is 88 % full). If an orchestrator reports "waiting for the suite" for more than ~20
  minutes, look (`pgrep -af gut_cmdln`, the log) instead of relaying it.
- **Blender MCP: keep the Python `blender` server.** Rust Blender MCP trial (2026-12-07, 20 modeller runs): rust-blender-mcp 0.5.0 was a tie on tokens (+2 %) and wall time (-12 %), with quality no worse and no blockers, so **don't adopt** under the 25 % rule. David decided 2026-12-08: `blender_rs` removed (entry, binaries, extension, prefs restored); its three findings are fixed: B326 first-call drop (hotf proxy warm-up), B327 MCP export extras, B328 `render_views` game camera now fitted like the game (147.7 m, was 103 m: review game views showed tanks ~40 % too big); follow-ups B329-B331 closed 2026-12-08 (look_shots frames the sight-fitted default zoom, camera.json hull px per preset, barrels accepted by David). Numbers: [report](reviews/blender_rs_trial_2026-12-07/README.md).
- **A session can go idle without a report** (it happened once): check its worktree and resume it through its
  session id.
- **Prove refactors with an invariant:** the cleanup recorded seeded duel / match batches and the pinned hashes
  first and compared after every step; data held fixed in a scratch worktree while another agent edits live data.
- **Hashes:** `GOLDEN_SPREAD_ZERO_HASH` (fixture) and the two stagger hashes (snapshot) move only with code;
  `PINNED_HASH` (live data) moves with data or bot changes: re-pin once per landing, with the reason in the message.
  New sim state is hashed only when set, so old seeds stay valid.
- **Machine load:** 8 threads. About 3 heavy processes per task, batches `--jobs 2`, one desktop Godot, one Cycles
  bake at a time, light previews in pairs ([GPU lock](process/TEXTURE_GUIDE.md#gpu-lock-bakes-and-previews)); never loosen a timing test because of load.
- **Stray processes and scratch worktrees:** check `pgrep -af Godot` and `git worktree list` when a task closes.
- **Numbering:** BUGS ids, ADR numbers and APPROVALS ids collide when tasks run in parallel; take the next free
  number on `origin/main` at rebase. Next free now: ADR 0059, A49, B318.
- **Check the critics on history** (one wanted a flared Balkenkreuz; the WW2 vehicle cross has straight arms).
- **Doc-only commits** by the lead agent happen in `/data/panzer_lanes` on `main` with explicit paths; David's
  decisions go into an ADR or amendment at once.

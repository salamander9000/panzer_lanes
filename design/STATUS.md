# Status

Where the project stands (updated 2026-12-03, wave 1 of arty + progression started). New architect session: read this, then
[AGENTS.md](../AGENTS.md), [ROADMAP.md](ROADMAP.md), [WORKFLOW](process/WORKFLOW.md), [GDD](GDD.md) and the
[ADR index](decisions/README.md). The history of each task is in git (`git log`), in the specs' "As built" sections
and in [APPROVALS](APPROVALS.md).

**Running (started 2026-12-03, David: "go"):** two features in parallel, no new models for either.
- **Artillery mode** ([ADR 0051](decisions/0051-artillery-mode-on-howitzer-tanks.md), [spec](specs/artillery.md)): `arty-core` done (A40), `arty-match` done 2026-12-04 (A46: Deploy on all five howitzer tanks, bots leave shelled ground and hunt a revealed gun, [as built](specs/artillery.md#step-2-arty-match-2026-12-04)).
- **Progression overhaul** ([ADR 0050](decisions/0050-progression-overhaul.md), [spec](specs/progression_overhaul.md#build-order)): `batch-tools` done (step 0 tools; Germany never wins = numbers, [report](reviews/germany_never_wins_2026-12-03/README.md)); `pin-tests` done (rule tests run on the frozen `tests/fixtures/data_snapshot/`, since `cleanup-old-paths` a copy of the new-format data at 62d5982, [as built](specs/progression_overhaul.md#step-10-pin-tests-2026-12-03)).

| Wave | Tasks | David plays after it |
|---|---|---|
| 1 (running) | `arty-core` (done, A40), `batch-tools` (done: Germany never wins = numbers, B274), `pin-tests` (done); `feedback-1203` (done, A39) (David's play feedback, [ADR 0052](decisions/0052-face-damage-reduction-item-depots-super-wave-paint.md): gold popup outline bug, damage by face 100 / 120 / 150 %, depots do not heal, super waves by paint) | arty mode on the Brummbär in the sandbox; the feedback fixes in a match |
| 1b (running) | `timers-off` (tier timers out of live data now), `hit-kick` (done: camera kick only from enemy tanks), `lanes-rework` proposal (done, A42: three layouts, [proposal](proposals/map_lanes_rework.md), [ADR 0055](decisions/0055-heal-point-behind-hq-kick-from-tanks-lanes-rework.md)) | no tank timers; then picks a map layout from `review/lanes_rework_2026-12-03/` |
| 2 | `tu-schema` (done, [Data schema](specs/progression_overhaul.md#data-schema), converter `tools/progression_convert.py`), `timers-off` (done, A41: no tier timers in live data, [as built](specs/progression_overhaul.md#tier-timers-off-in-live-data-timers-off-2026-12-03)) , `tu-sim` (done, sim only: tank XP, hull steps, rounds, XP + fee upgrades, sell tank, [as built](specs/progression_overhaul.md#steps-1b-1d-tu-sim-2026-12-03)) -> `tu-flip` (done, = `tu-view-bots` + `tu-content`) | a 3v3 match with the new shop tree |
| 2b (running since 2026-12-03 evening) | `tu-flip` (done 2026-12-03, A44: the planned `tu-view-bots` + `tu-content` in one landing: live data on the upgrade trees and draft numbers, shop Upgrades tree, sell, bots buy upgrades, [as built](specs/progression_overhaul.md#steps-1e-1h-tu-flip-data-flip-shop-tree-bots-loadouts-2026-12-03)) and `match-items` (done 2026-12-03, A43: stat items, 6 slots, recipes, the three-level damage-reduction item, shop Items tab, HUD, bots; moved forward for David), side by side; `spread-band` (band-only spread preview) | a 3v3 match with the shop tree and items |
| 3 | `ricochet-chance` (done 2026-12-04, A45: front bounce chance by class, readouts, bots, Brace +25 points, Deflector plates / Better gunsight optics / Hardened steel / Gun crew drill, [as built](specs/progression_overhaul.md#step-2-ricochet-chance-2026-12-03)), then `arty-match` (done 2026-12-04, A46: the other four howitzer tanks, bot reactions, a camera kick for splash hits) | each |
| 4 | `cleanup-old-paths` (done 2026-12-04: kits, engines, gold gun lines, tier timer code, old Brace and the `retires with` tests removed, rule-test snapshot renewed at 62d5982, live data plays byte-identical, [as built](specs/progression_overhaul.md#cleanup-of-the-old-paths-cleanup-old-paths-2026-12-04)); `lanes03` (done 2026-12-04, A47: option A built as `lanes_03`) | the new map |
| 5 | `balance-overhaul` (incl. the arty numbers; vision is a lever too) | when he asks |

Worktrees: `/data/worktrees/pl-<task>/`. Shared files to watch: `sim/data/data_db.gd` (`tu-schema` owns all step 1
edits), `sim/combat/shells.gd` and `sim/ai/duel_bot.gd` (`ricochet-chance` and `arty-match` land one after the other),
the gun and tank files (`arty-match` after `tu-content`).

**2026-12-04, David's split of the work:**
- **Balance: another agent, with David** (not this session). What it needs: targets in
  [progression_overhaul "Balance targets"](specs/progression_overhaul.md#balance-targets-step-4-the-batch-tool-of-step-0-first);
  tools `tools/batch.sh duel --jitter on --pairs on [--loadout-a full]` and `match` (XP per tank, gold by source, unspent
  gold); findings so far: [Germany never wins](reviews/germany_never_wins_2026-12-03/README.md) (B274: wave armoured
  car, Pz II vs Stuart, German TDs), first numbers after the data flip (B290 stock Pz IV G cannot hurt a Sherman, B291
  tier 2 at ~12 min, tank XP of the Pz II), B286 (bots barely buy stat items), B280 (artillery siege numbers); vision is
  a lever too. Live-data hashes (`PINNED_HASH`) are re-pinned by whoever changes the data.
- **`lanes_03` feedback and the maps: another agent** (A47; open rows B301, B307-B311; proposal
  [map_lanes_rework](proposals/map_lanes_rework.md), ADR 0055 / 0056).
- **This session:** `feedback-1204` and `cleanup-old-paths` (ROADMAP 3.18); both leave live numbers and maps alone. `feedback-1204` piece B is in: own shot cues `fire_20` / `fire_37` for the 12.7-40 mm guns (A48 pending, nobody here could listen); piece A is in too: the cursor readout is three rows pen / damage / bounce (notes on A14 / A36, `review/readout_rows_2026-12-04/`). `feedback-1204` done. `cleanup-old-paths` done (refactor, nothing for David to see; live-file note leftovers for the balance task: B315, B316).

## Direction (David)

- **Game:** an arcade WW2 tank MOBA. WASD drives the hull, the mouse aims the turret, **manual aiming stays**
  ([ADR 0043](decisions/0043-small-fights-first-fight-fits-the-screen.md)). Germany vs US / UK, tiers 0-5.
- **Scale:** short range is the game's scale: sight ~50 m, gun ranges 35-50 m by class, **flat penetration**, the
  default camera fits the sight, so nothing shoots you from off screen
  ([ADR 0045](decisions/0045-short-range-is-the-game-scale-flat-penetration.md), [0047](decisions/0047-data-at-game-scale-presets-as-multipliers.md)).
- **Small fights first:** grow one gameplay layer per play check. David rejected the first 5v5 ("whole gameplay is
  bad"), then liked the 2v2 / 3v3 skirmish and the 3v3 match with light waves ("overall it feels good again").
- **Screen:** less by default, detail on request ([ADR 0048](decisions/0048-hud-round-2-minimal-plates-alt-overlay-leashed-aim.md));
  Faction HUD theme is the default ([ADR 0044](decisions/0044-hud-themes-map-table-and-faction.md)).
- **Look:** painted, weathered, realistic colours at about Steel Division level
  ([ADR 0010 amendment](decisions/0010-stylised-low-poly-own-builder.md), [0039](decisions/0039-baked-tank-textures.md),
  [0049](decisions/0049-world-kit-blocking-look-and-fair-view.md)).
- **Roster:** chassis families per tier; every own-role conversion (StuG, Jagdpanzer IV, Brummbär, M10, M36,
  Jagdpanther, ...) is its own tank ([ADR 0026](decisions/0026-roster-families-configurations.md) + amendments).
- **Working rules David set:**
  - **No balancing while features are being built**; balance is its own task, when he asks.
  - **Build what he asked for.** Extras the architect adds must be named as extras so he can veto them (a new map
    he had not asked for was withdrawn).
  - **Everything he looks at goes in** `/data/panzer_lanes/review/` ([ASSETS](process/ASSETS.md#where-things-go)); tell
    him the exact file to open first.
  - **GPU, CPU, Blender and real-desktop runs at full power any time**; MCPs without confirmation prompts.
  - **GPT twins** (`gpt-*`) only when he asks for GPT.
  - He plays over **Steam Remote Play** on a 3440x1440 virtual monitor and says what he thinks bluntly; ask before
    redesigning, he wants to "refine ideas first".

## Where we are

**Phase 2b / 3** ([ROADMAP](ROADMAP.md) 3.10-3.12). David played the build below on 2026-12-03 ("I played it") and
gave no comments on it yet: the approval rows stay pending until he says something. What that build added:

1. HUD round 2 (A36): HP bars only, stats on Alt, bottom cluster with own stats and gold, own damage only, red
   contour on the aimed target, thin green reload ring, polished Faction theme, a first "you got hit" cue.
2. Aim leash, wave units passing a blocking tank, crew picks on **C** without timeout (A34). **The leash is not
   verified over Steam streaming (B213): ask him to check it first; Esc -> "Aim leash" turns it off.**
3. Baked texture look on every tier 0-2 tank, Pz II turret bin removed (A35).
4. Six tier 3 tanks with data, models and textures (A37): Tiger I, Panther, Jagdpanther, Comet, Pershing, M36.
5. World asset kit on every map, baked wave units and structures (A38).
6. Model guides in `design/process/` (MODEL_GUIDE, TEXTURE_GUIDE, CRITIC_GUIDE, MODEL_BRIEF_TEMPLATE).

How he starts it: `tools/play.sh` or the Steam entry "Panzer Lanes (dev)"; Mode **Match** (defaults 3v3, Lanes 02
(parallel lanes; Lanes 01 stays selectable), Range Short, Waves Light) or Mode **Skirmish** (2v2 / 3v3, Tier 0-3). **F5** shows fps. Errors show on screen.

## What exists (on main)

| Area | State | Where |
|------|-------|-------|
| Design | GDD, 49 ADRs, 8 specs, model / texture / critic guides, proposals | `design/` |
| Sim | deterministic 30 Hz command sim: ballistic shells, one armour set per tank, sloped hull hit volume, damage curve 100 / 90 / 80 / 70 % + chip, HE floor, flat pen per gun with +-10 % spread, sight 50 m + fog, abilities / statuses / crew (picks wait for the player), magazine guns, families and configurations, no friendly fire, wrecks block movement only, spawn protection | `sim/`, [tank_combat](specs/tank_combat.md#as-built), [architecture](specs/architecture.md#as-built) |
| Modes | duel / sandbox; **skirmish** NvN without waves (kill score); **match** on lane maps: waves (off / light / normal), depots, bunkers, HQ, respawn growing with time, super waves, HQ fountain, gold, bounty, HQ shop with caps, 2 items | [progression](specs/progression.md#as-built) |
| Bots | duel brain (cover, arcs, abilities), wave brain (steers round tanks), match brain (lanes, depots, shop plans), skirmish team behaviour; think stagger built but off ([ADR 0046](decisions/0046-bot-think-phase-stagger-and-frame-budget.md)) | `sim/ai/`, [ai_and_balance](specs/ai_and_balance.md#as-built) |
| Game | start panel (Mode, Map, Teams, Tier, Range, Waves), fair-view camera whose default zoom fits the sight, third-person camera (F2), leashed aim cursor, HUD with themes (Faction default, Map table), spread band + always-on reticle readout (3.16), HP bars + Alt plates, bottom cluster, minimap, shop (B), crew menu (C), F5 fps overlay, textured world | `game/`, [controls_camera](specs/controls_camera.md#as-built) |
| Data | tiers 0-3, 20 tank families, first-guess numbers, **not balanced**; maps duel_arena, skirmish_01, lanes_01, lanes_02, front_01 (1v1 only) | `data/`, [data/README](../data/README.md) |
| Art | own Blender builders, reference-driven; every tank has a model with variants and baked textures; 8 wave vehicles, 4 structures and 28 world props baked; CC0 ground textures | `assets/`, [art_style](specs/art_style.md#as-built), [MODEL_GUIDE](process/MODEL_GUIDE.md) |
| Tools | validate_data, test (~1790 GUT tests), check_doc_links, worktree, shot, play, batch (duel / match / skirmish, `--jobs`), perf_match (headless ticks/s, `--desktop` fps), perf_tanks, texture bake, map generator | `tools/` |

Performance (quiet machine, 3440x1440, before the world kit): 3v3 skirmish 117 fps / 1 % low 91; 3v3 match 89-114 /
44-81; 5v5 88-111 / 45-69 ([results](reviews/perf_60fps_2026-12-02/README.md)). The world kit adds ~10 % GPU time;
uncapped fps with it on a quiet machine is not measured.

## Waiting on David

Each row in [APPROVALS](APPROVALS.md) has the first file to open and the questions.

| Row | What | Ask him first |
|-----|------|---------------|
| A44 | Progression overhaul in the game: tank XP, Upgrades tree at the HQ, sell tank, bots upgrade (`review/progression_overhaul_2026-12-03/README.md`) | is the tree readable and buying clear; does earning XP in a tank feel right; every number is a first guess (balance waits for him) |
| A47 | Play `lanes_03` (island chain, option A built; heal point behind the HQ, bots split 2 + 1) | the island web: fun or empty; size and heal trips; denser / more open islands; the global cliff variety (B308); crushable small obstacles, a side objective (A42 questions 5-7) |
| A46 | Artillery step 2: Deploy on StuG / Pz IV / Sherman / Churchill howitzers, bots leave and hunt (`review/arty_mode_2026-12-03/README.md`) | do the four new carriers feel distinct; is a bot hunting the gun a fair answer; should the tier 3 howitzer options (Panther 105, Pershing 105, Comet 95) deploy too |
| A40 | Artillery mode on the Brummbär (deploy, shell, reveal, camera at 100 m) | is the 100 m view readable; do the deploy / reload / flight times feel right; does the reveal give the victim a fair answer |
| A39 | Play feedback fixes (popup, face damage, no depot heal, super paint) | do super units read in play without the ring (US M3 / T48 quietest) |
| A34 | Aim leash, creeps pass tanks, crew menu on C | does the leash work over the stream; is +10 % right |
| A36 | HUD round 2 | hit cue (flash, kick, sound levels: nobody has heard them), Alt plate, bounty only on Alt |
| A35 | Textures on all tier 0-2 tanks | early German tanks panzer grey or Dunkelgelb; British SCC 2; camo on / off; weathering strength |
| A37 | Tier 3 tanks | Comet colour, M36 muzzle brake, Tiger camo, the data notes (Comet front, PaK 43) |
| A38 | World kit, baked creeps and bunkers | fog darker over the textured ground, roof colours, the fade around tanks, slab cliffs |
| A21-A23 | Tier 0-2 model looks (shapes) | mostly covered by A35; their listed look questions are still open |
| A30 | `lanes_02` map (built by the other session) | not ours |

**Open decisions:**
- **Items:** decided as part of the progression overhaul ([ADR 0050](decisions/0050-progression-overhaul.md); 0040 accepted with changes).
- [QUESTIONS](QUESTIONS.md): Q1 asymmetry model, Q3 fog / spotting, Q4 tank XP for upgrades (parked until he has played more).
- Kept "for testing" by David: the Waves option, spawn protection. Left as they are for now: bot matches not ending
  (B202), the lanes_01 drive time ("maybe we will do the map even bigger").
- Third-person camera (F2): works, he has not said whether to keep it.
- **Sight by role** ([IDEAS](IDEAS.md)): parked by David 2026-12-03 ("later"); he keeps vision as a balance lever
  instead of only penetration / armour numbers.
- **Order changed for David (2026-12-03, "why is that not in main"):** visible pieces first: tier timers off now;
  `match-items` starts when `tu-sim` is done (beside the shop tree), the two ricochet items follow with
  `ricochet-chance`.
- **`lanes_02` is ours now:** David asked this session to rework the parallel-lanes map (ADR 0055).
- **E abilities:** the Stabilizer "is weak" and is to be replaced by an immobilising / blinding / slowing shot (David
  2026-12-03); E per role is open ([progression_overhaul §7](specs/progression_overhaul.md#7-abilities)).

## What is left (backlog, suggested order)

1. **His feedback on the build he played 2026-12-03** (list above), when he gives it: one fix round, as before.
1a. **Artillery mode**: `arty-core` done (A40), `arty-match` done (A46); next only the balance pass and his answers.
1b. **Progression overhaul** (running, see the top) (David 2026-12-03, [ADR 0050](decisions/0050-progression-overhaul.md), ready to build:
   [progression_overhaul](specs/progression_overhaul.md) with draft numbers, build order steps 0-4 and tests; David's
   page `review/progression_overhaul_2026-12-03/01_techtree.html`; baseline in
   [progression_baseline_2026-12-03](reviews/progression_baseline_2026-12-03/README.md)). Step 0 absorbs item 2 below,
   step 3 is item 6, step 4 is item 3. Every number in it is a first guess for balancing.
2. **Why Germany never wins:** answered 2026-12-03 (`batch-tools`, [report](reviews/germany_never_wins_2026-12-03/README.md)): numbers, not a bug. No seat,
   team-index, tick-order or map-side bias; the gap comes from the wave armoured car (Sd.Kfz. 222 vs M8), tier 0
   Pz II vs Stuart and the tier 3 / German TD trades (B274, for step 4 `balance-overhaul`). Bot findings: 3v3 teams
   use one lane (B275, options there), lanes_02 stuck spot (B277).
3. **Balance pass** (ROADMAP 3.8), when David asks: duels inside each tier, upgraded tier N vs stock N+1, B103
   (Churchill front), Comet front, Jagdpanther gun, gold pacing (B123), early snowball (B172), B058 / B100.
4. **Match loop at the short scale:** bot matches do not end with light waves (B202; options listed there); recheck
   respawn growth, super waves and the fountain at this scale; `front_01` seats one tank per team (B262).
5. **Maps** (David: "need a lot of work", later): layout, size, cliffs that read as slabs (B259), house heights.
6. **Items** after his ADR 0040 review: 6 slots (the HUD has 4), stat modifiers, recipes, bots buying.
7. **HQ shop layout** in the new HUD (it only got the skin; B126).
8. **Effects and sound pass** (David: hits and kills need satisfaction, explosions, better sounds). Audio is being
   worked on by the other session (see below): coordinate before touching it.
9. **Performance:** late-match 1 % low (B208, ~0.5-1 day), fps with the world kit on a quiet machine, sim on a
   worker thread only if needed (B209), fog colour (B260).
10. **Controls:** leash over the stream (B213), leash after F2 (B214), wave / leash follow-ups (B215), third-person
    camera clipping (B182).
11. **Art leftovers:** Balkenkreuz with closed arm ends on the German tank textures (B227, needs a re-bake), British
    track ends and near-black wrecks, camo patterns on small tanks, gun variants hard to tell apart at the game
    camera, the Pz IV 10.5 cm turret model (B065), atlas space (B171), HUD polish rows (B228-B231, B194-B199).
12. **Model tooling** proposals P1-P7 in [MODEL_GUIDE §8](process/MODEL_GUIDE.md) (one-command round, measurement
    export, scaffold, shared builder module).
13. **Content:** tier 3 leftovers (Panther 105, Bergepanther, Pershing engineer, Avenger, Tiger preset); support
    builds (ROADMAP 3.5) with the engineer / M32 / Scorpion configurations; tiers 4-5 (4.1); call-ins (4.3);
    LAN (Phase 6).
14. **Housekeeping:** [BUGS](BUGS.md) has ~200 open rows, almost all S4 (art, UI, tools): a triage pass would help.
    Open S2: B103, B193 (spawn camping, check after spawn protection), B202, B213.

## Not ours / leave alone

**Another session** (David with a different agent) works in parallel on **audio** and on the **`lanes_02`** map:
- Its worktrees: `pl-ai-sounds`, `pl-audio-page-fix-gpt`, `pl-audio-research-gpt`, `pl-audio-trial-gpt`,
  `pl-autocannon-trial-gpt`, `pl-gun-audio-pass-gpt`, `pl-roster-proposal`.
- Its uncommitted rows in `review/README.md` of `/data/panzer_lanes` (audio and lanes_02 folders): do not commit or
  revert them; pull with `git pull --ff-only --autostash`.
- A30 and the `lanes_02_*` review folders. David once asked to stop its runs; its processes were killed, the work
  was left.

## Process notes for the next architect

- **One task = one orchestrator brief** ([BRIEF_TEMPLATE](process/BRIEF_TEMPLATE.md), models:
  [MODEL_BRIEF_TEMPLATE](process/MODEL_BRIEF_TEMPLATE.md)) in its own worktree; split parallel tasks by folder and tell
  each one which files the others own. `game/duel/duel.gd`, `game/ui/hud.gd`, `sim/data/data_db.gd` and
  `data/README.md` are touched by almost every task: expect rebases.
- **One gameplay layer between two of David's play checks.** The match loop, economy, bots and pacing were stacked
  overnight and the result had to be parked.
- **Ask tasks to land in small pushes** and to say what was not verified (software rendering, no audio, scripted
  input, numbers taken under load).
- **Machine load:** 8 threads. Four or five art / test tasks at once drove the load to 30+, which broke timing tests
  and made software-rendered captures crawl. Cap heavy processes per task (about 3), render previews on the GPU,
  one Cycles bake at a time (`flock /tmp/opencode/pl-bake.lock ...`), one desktop Godot at a time, full test suite
  only before a push. Compare performance back to back at the same load or on a quiet machine; never loosen a
  timing test because of load.
- **Stale class cache after a rebase** (2026-12-03): `arty-core`'s suite ran 2 hours at 100 % CPU and wrote ~750 MB of
  errors to Godot's user log on the system disk, because the rebase brought a new `class_name` and the worktree was
  not re-imported. Tell every task: `godot --headless --path <wt> --import` after each rebase, and a `timeout` plus a
  log file on full suite runs ([WORKFLOW](process/WORKFLOW.md#worktree-per-task)).
- **Stray processes:** playtests and batches sometimes leave a Godot running in a deleted worktree. Check with
  `pgrep -af Godot` when a task closes.
- **Numbering:** BUGS ids, ADR numbers and APPROVALS ids collide when tasks run in parallel; tell orchestrators to
  take the next free number on `origin/main` at rebase and to commit only their own `review/README.md` row.
- **Rate limits** happen; a stopped orchestrator keeps its worktree and children, resume it through its session.
- **Check the critics on history** (one wanted a flared Balkenkreuz; the WW2 vehicle cross has straight arms).
- **Architect's own commits:** doc-only commits in `/data/panzer_lanes` on `main` with explicit paths; David's
  decisions go into an ADR or amendment at once.

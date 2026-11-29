# Status

Where the project stands (updated 2026-11-28). Orchestrators update the area table and "In progress" at the end of
each task. New architect session: read this, then [ROADMAP.md](ROADMAP.md) and [AGENTS.md](../AGENTS.md).

**Direction (David, 2026-11-28):** arcade WW2 tank MOBA, WASD + mouse turret, armour angling, roles with tiers,
tier up + modules + inventory + call-ins, Allies (US, UK, USSR) vs Germany. David vs AI first, AI-vs-AI for balance,
LAN later. Greybox first; stylised low-poly ("not too low") art later. [GDD](GDD.md).

**Current phase: Phase 0, setup** ([ROADMAP](ROADMAP.md)).

## Areas

| Area | State | Where |
|------|-------|-------|
| Design | GDD, 13 ADRs, 7 specs written (Phase 1 specs ready to build) | `design/` |
| Agent setup | 8 agents + gpt twins adapted from hotf, `opencode.json` (MCP servers shared with hotf) | `.opencode/agents/`, `opencode.json` |
| Godot project | Godot 4.7 Forward+, GUT 9.7.1; main scene = greybox duel `game/duel/duel.tscn` vs still target or duel bot (fair-view camera fitting one world rectangle on every screen with wide zoom, sight ring, edge arrows, hit-direction arc (ADR 0016), controls A/B, HUD, hit feedback, armour outline, audio; [controls_camera as built](specs/controls_camera.md#as-built)); feel numbers in `data/view/` | `project.godot`, `game/`, `data/view/`, `addons/gut/` |
| Tools | validate_data, test, check_doc_links, worktree, shot, play (David's launcher: fullscreen, sound, log `out/play.log`; **Steam launcher ready**: desktop entry "Panzer Lanes (dev)" for Steam Remote Play, 2026-11-29; mouse aiming over remote play / RDP fixed with a visible dot cursor, B017), godot, sync_agent_twins; `batch.sh duel` (bot vs bot headless, metrics, [ai_and_balance as built](specs/ai_and_balance.md#as-built)) | `tools/` |
| Sim, game, data | `DataDB` loader + validator (45 tests), `data/rules/sim.json` + `armour.json` (estimated); tanks Pz IV H, M4A1 (75), Tiger I + their 3 guns ([tank_combat as built](specs/tank_combat.md#as-built)); deterministic combat sim (tick loop, movement, collision, turret, gun, shells, armour; ~8000 ticks/s headless) + `duel_arena` greybox map ([architecture as built](specs/architecture.md#sim-core-roadmap-11-13)); duel bot `sim/ai/` with easy / normal / hard in `data/ai/difficulty.json` ([ai_and_balance as built](specs/ai_and_balance.md#as-built)); hull-is-main-target hit height (ADR 0015); sight rule `sim/world/vision.gd` (ADR 0016); 369 tests | `sim/`, `data/`, `tests/` |
| Assets | First credited greybox duel audio set ready to wire in the duel view; Poly Haven textures deferred to Phase 4 | [Audio cue list](../assets/audio/README.md), [credits](../CREDITS.md) |
| Tank models | Pz IV H (`build_tank.py`) rejected by David; Pz IV G (`build_pz4g.py`, blueprint-plane coordinates in `specs/pz4g.json`, 12.1k tris, 4 critique rounds + polish: flat turret front, generic edge highlights, recommended in-game light in art_style) pending David's final look (A4); data `pz4g.json` matches the model; **in the duel** since 2026-11-30 (default German tank, motion, wreck, new scene light; A5) | [art_style as built](specs/art_style.md#as-built), [pz4g renders](models/pz4g/README.md) |

## In progress

Plan (David, 2026-11-28; all Claude agents except audio on GPT):

1. Wave 1, in parallel: `setup` (0.2-0.4, **done** 2026-11-28) and `tank-data` (1.4, **done** 2026-11-28).
2. Wave 2: `sim-core` (1.1-1.3, **done** 2026-11-28, Full verification: tester PASS, reviewer findings fixed).
3. Wave 3: `duel-view` (1.5) with a stationary target tank (**done** 2026-11-28, Feature check; -> **David plays target practice**, APPROVALS A2); `audio` (0.5, GPT,
   **done**, assets only).
4. `duel-bot` (1.6-1.7, **done** 2026-11-29, Full verification minus playtest: bot not yet wired into `game/duel`; tester PASS, reviewer fixes applied; [first duel batch](reviews/2026-11-28_first_duel_batch/README.md): Pz IV vs M4 head-on on target, turret shadows the hull so angling barely matters, map seat bias, M4 never beats the Tiger -> architect). 
5. `bot-wiring` (1.5 finish, **done** 2026-11-29, Feature check; playtest scripted/headless only): duel vs still target or bot easy / normal / hard (start panel + pause menu), F3 bot debug overlay, B2 map fix (`wall_mid` removed). -> **David plays a bot duel** (APPROVALS A2). Next: camera test (1.8).
6. `hull-target` (ADR 0015, **done** 2026-11-29, Full verification: tester PASS, reviewer fixes applied, playtest OK, balancer 200/100-run batches): per-shell hit height, hull is the main target, turret when hull-down. Angling now matters (M4 victims ricochet 14-23 %, hull 60-99 % of hits) but Pz IV beats M4 81-85 % head-on (M3 pen vs Pz IV hull front), the map gives only the north seat a hull-down wall, and hull-down shows a weak turret ([hull-target batch](reviews/2026-11-29_hull_target_batch/README.md)) -> architect (proposals P2, P3, P7).
7. `fair-view` (ADR 0016, **done** 2026-11-29, Full verification: tester PASS, reviewer and playtester findings fixed in
   one round, balancer ~5000 duels): sight 100 m as a sim rule (`Vision`, symmetric), guns 110 m, bots engage 52-65 m
   and fire up to 60-90 m, camera fits one world rectangle on every screen (close 85 x 57 m, default 130 x 88, far
   310 x 210), sight ring, edge arrows, hit-direction arc; point-symmetric arena (P3), P4 flank, M3 +12 % pen (P2):
   Pz IV vs M4 50.5 % head-on, 55 % flank ([fair-view review](reviews/2026-11-29_fair_view/README.md)). -> **David
   plays a bot duel** (A2). Open: P7 hull-down design, pen cliff, ricochets (B027-B035).
8. `pz4g-in-game` (4.1 / 4.4 first piece, **done** 2026-11-30, Feature check + look check): the Pz IV G model replaces the
   greybox in the duel (`data/view/models.json`; other tanks stay greybox), default German tank `pz4g`; turret yaw,
   recoil, per-side track scroll, pitch / bob, muzzle flash at Muzzle, dust trail, charred wreck pose; art_style light
   (sun, sky ambient, AgX, SSAO, camera-following 4-split shadows); far-zoom outline switch off. pz4g vs m4_75 53 %
   head-on; ~173-181 fps at 3440x1440 ([review](reviews/2026-11-30_pz4g_in_game/README.md)). -> **David looks** (A5).

Shared contracts written first: data schemas ([data/README](../data/README.md#schemas-phase-1)), sim API
([architecture](specs/architecture.md#sim-api)).

## Waiting on David

- Tank model look: Pz IV G, reference-driven; A4 changes done (flat turret front, edge highlights, plate-separating light): `/data/art/work/panzer_lanes/pz4g/polish/01_before_after.png` first ([APPROVALS](APPROVALS.md) A4).
- Pz IV G in game + new scene lighting: play the duel or see [the review](reviews/2026-11-30_pz4g_in_game/README.md) ([APPROVALS](APPROVALS.md) A5).
- Play target practice: `tools/play.sh`, or from Steam: Games -> Add a Non-Steam Game -> "Panzer Lanes (dev)" ([APPROVALS](APPROVALS.md) A2).

- Asymmetry model (decide after Phase 2): [QUESTIONS](QUESTIONS.md).

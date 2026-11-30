# Status

Where the project stands (updated 2026-11-30). Orchestrators update the area table and "In progress" at the end of
each task. New architect session: read this, then [ROADMAP.md](ROADMAP.md) and [AGENTS.md](../AGENTS.md).

**Direction (David, 2026-11-28):** arcade WW2 tank MOBA, WASD + mouse turret, armour angling, roles with tiers,
tier up + modules + inventory + call-ins, Allies (US, UK, USSR) vs Germany. David vs AI first, AI-vs-AI for balance,
LAN later. Greybox first; stylised low-poly ("not too low") art later. [GDD](GDD.md).

**Progression (David, 2026-11-30):** tiers 0-5 (1940-45), everyone starts light, buy any unlocked tier (skip allowed)
within team role caps; upgrades inside each tank (gun line + sidegrades, armour kit front or side, engine); arcing
HEAT guns by real ballistics; crew levels with skill picks; Q role + E tank abilities (smoke, vision-port blind);
support role builds emplacements ([ADRs 0019-0022](decisions/README.md)).

**Current phase: Phase 1 exit** (David plays the bot duel, A2) and **Phase 2, tier 2 tank sandbox** (2.5 sandbox view done, A10; 2.6 bot behaviour done, balance after David plays; 2.7 David plays) ([ROADMAP](ROADMAP.md)).

## Areas

| Area | State | Where |
|------|-------|-------|
| Design | GDD, 28 ADRs, 8 specs; Phase 2 (sandbox) and Phase 3 (match loop) specs ready: [progression](specs/progression.md), [crew_abilities](specs/crew_abilities.md), [tank_combat ballistics](specs/tank_combat.md#ballistics-and-heat) | `design/` |
| Agent setup | 8 agents + gpt twins adapted from hotf; GPT twins use GPT-6.1 Sol with high reasoning (David, 2026-11-29), except `gpt-artist`: GPT-6.2 Astra high (David, 2026-11-30); maintained by `tools/sync_agent_twins.sh`; `opencode.json` (MCP servers shared with hotf) | `.opencode/agents/`, `opencode.json` |
| Godot project | Godot 4.7 Forward+, GUT 9.7.1; main scene = greybox duel `game/duel/duel.tscn` vs still target or duel bot (fair-view camera fitting one world rectangle on every screen with wide zoom, sight ring, edge arrows, hit-direction arc (ADR 0016; enemies outside the shared rectangle only as arrows, HULL-DOWN tag, ADR 0018), controls A/B, HUD, hit feedback, armour outline, audio; [controls_camera as built](specs/controls_camera.md#as-built)); feel numbers in `data/view/` | `project.godot`, `game/`, `data/view/`, `addons/gut/` |
| Tools | validate_data, test, check_doc_links, worktree, shot, play (David's launcher: fullscreen, sound, log `out/play.log`; **Steam launcher ready**: desktop entry "Panzer Lanes (dev)" for Steam Remote Play, 2026-11-29; mouse aiming over remote play / RDP fixed with a visible dot cursor, B017), godot, sync_agent_twins; `batch.sh duel` (bot vs bot headless, metrics, [ai_and_balance as built](specs/ai_and_balance.md#as-built)) | `tools/` |
| Sim, game, data | `DataDB` loader + validator (87 tests), `data/rules/sim.json` + `armour.json` (estimated); tanks Pz IV H, Pz IV G, M4A1 (75), Tiger I; 8 guns (incl. tier 2 lines with HEAT and the Pz IV 105 game fit), 4 armour kits, 2 engines; **families with configurations** (ADR 0026 / 0028: pz4g short 75 / long 75 / 105, m4_75 75 / 76 T23 / 105, E per configuration, planned conversions), rosters tiers 0-5 from the roster proposal (Germany vs US/UK; only pz4g and m4_75 built) ([progression as built](specs/progression.md#as-built)) ([tank_combat as built](specs/tank_combat.md#as-built)); deterministic combat sim (tick loop, movement, collision, turret, gun, shells, armour; ~8000 ticks/s headless) + `duel_arena` greybox map ([architecture as built](specs/architecture.md#sim-core-roadmap-11-13)); duel bot `sim/ai/` with easy / normal / hard in `data/ai/difficulty.json` ([ai_and_balance as built](specs/ai_and_balance.md#as-built)); hull-is-main-target hit height (ADR 0015), hull-down = smaller target (ADR 0018); sight rule `sim/world/vision.gd` (ADR 0016); **ballistic 3D shells** for every gun (`Ballistics`, `ShotPreview`; arcing HEAT guns, obstacle heights, roof hits, ADR 0020 / 0027), one armour set per tank (ADR 0023), face damage multiplier, loadouts {configuration, gun, kit, engine} + `TankDef.compose`, spread knobs (default 0); **abilities, statuses and crew** (2.4: Q per role, E per configuration, blinded personal / smoke / ambush in `Vision`, crew XP / levels / skill picks as `TankDef` modifiers, bot ability use, batch `--abilities` / `--crew-level` / `--crew-xp`; [crew_abilities as built](specs/crew_abilities.md#as-built)); 690 tests | `sim/`, `data/`, `tests/` |
| Assets | First credited greybox duel audio set ready to wire in the duel view; Poly Haven textures deferred to Phase 5 (world art) | [Audio cue list](../assets/audio/README.md), [credits](../CREDITS.md) |
| Tank models | Pz IV H (`build_tank.py`) rejected by David; Pz IV G (`build_pz4g.py`, blueprint-plane coordinates in `specs/pz4g.json`, 12.1k tris, 4 critique rounds + polish: flat turret front, generic edge highlights, recommended in-game light in art_style) pending David's final look (A4); data `pz4g.json` matches the model; **in the duel** since 2026-11-30 (default German tank, motion, wreck, new scene light; A5); M4A1 Sherman (75) `m4_75` (`build_m4_75.py`, PSC Aug 1943, 13.9k tris, 5 critique rounds: reads as an M4A1, style "mostly" at the pz4g bar) pending David (A6), in the duel since 2.5 (sandbox-view); upgrade variants (ADR 0025 `<id>_variants.glb`: Pz IV L/24 / L/43 / L/48, front kit, Schürzen; M4 T23 76 mm, 105, M4A2 hull, side plates; 2 critic rounds each) pending David (A7), drawn per loadout in the duel (2.5) | [art_style as built](specs/art_style.md#as-built), [pz4g renders](models/pz4g/README.md), [m4_75 renders](models/m4_75/README.md) |
| Structures | First AT gun bunker, pillbox, sandbag wall and Czech hedgehog tank traps; own scripted models reusing tank helpers, real-scale footprints and wreck variants; pending David A9. Drawn at the bunker, pillbox, sandbag and tank-trap sites of the front_01 / lanes_01 maps (view only, no gameplay); optional HQ building deferred. | [structures as built](specs/art_style.md#structures-2026-11-30) |
| Wave models | Eight own reference-driven vehicle models: 222, 251/1 D, 251/22, Opel Blitz; M8, M3A1, T48, CCKW. Shared hull builders for each half-track pair; grouped wheels, track-scroll materials, weapon pivots, team markers and hidden wrecks. Assets only, pending David A13; wave data / sim / view integration still pending (3.2). | [wave units as built](specs/art_style.md#wave-units-2026-11-30) |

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
   plays a bot duel** (A2). Open: pen cliff, ricochets (B027-B035).
8. `pz4g-in-game` (4.1 / 4.4 first piece, **done** 2026-11-30, Feature check + look check): the Pz IV G model replaces the
   greybox in the duel (`data/view/models.json`; other tanks stay greybox), default German tank `pz4g`; turret yaw,
   recoil, per-side track scroll, pitch / bob, muzzle flash at Muzzle, dust trail, charred wreck pose; art_style light
   (sun, sky ambient, AgX, SSAO, camera-following 4-split shadows); far-zoom outline switch off. pz4g vs m4_75 53 %
   head-on; ~173-181 fps at 3440x1440 ([review](reviews/2026-11-30_pz4g_in_game/README.md)). -> **David looks** (A5).
9. `m4-model` (2.3 first piece, **done** 2026-11-29, Smoke + 5 fresh-critic rounds): M4A1 Sherman (75) model
   `m4_75.glb` (PSC Aug 1943, blueprint-plane method, 13.9k tris; data shape aligned to the drawing: hull roof /
   ring 1.92 m, turret 2.05 x 2.0 x 0.725, ring-to-muzzle 2.80). Critic R4/R5: reads as an M4A1 (75), pz4g style
   "mostly" (leftovers B046). -> **David looks** (A6). Not yet wired into the duel (`data/view/models.json`).
10. `view-fairness` (B031, ADR 0018, **done** 2026-11-30, Full verification: tester PASS, reviewer fixes applied,
   playtest OK, balancer 200/100/40-run batches): enemies outside the shared camera rectangle are edge arrows only (no
   extra enemies on wide screens); hull-down = smaller target (vertical spread x `shells.hull_down_vertical_mult` 3.0,
   one `ShellAim.hit_chance` helper), HULL-DOWN tag, bots back in cover and closing in on hull-down; YOU WIN / YOU LOSE
   banner near the top; data/view validator. Pz IV G vs M4 51 % head-on, 53 % flank; ladder holds; bots rarely get
   hull-down in the arena (B050) ([review](reviews/2026-11-30_view_fairness/README.md)). -> **David plays** (A2).
11. `model-variants` (2.3, **done** 2026-11-30, Smoke + contract check of every loadout + 2 fresh-critic rounds per
   tank): `pz4g_variants.glb`, `m4_75_variants.glb` ([ADR 0025](decisions/0025-model-variants-parts-glb.md)); bases unchanged.
   -> **David looks** (A7). Next: wire `model.hull` / `model.turret` / shape overrides into data and the view (B057).
12. `ballistics` (2.2, **done** 2026-11-30, Full verification, functional per David "doesn't have to be balanced"): ballistic arcs for every gun (gravity 20 + per-gun `gravity_mult`, [ADR 0027](decisions/0027-arc-gravity-per-gun.md)), obstacle `height_m`, roof hits, HEAT flat pen, one armour set per tank, face damage mult, loadouts (pz4g stock gun now the L/24; the duel keeps the L/48 via `data/view/duel.json default_loadouts`), spread knobs, bots aim through the ballistic helper, HUD aim line / blocked X / landing ring / spread ellipse. Balance left for 2.6 ([review](reviews/2026-11-30_ballistics/README.md)). -> David can try the L/24: `tools/play.sh -- --loadout-player=gun=kwk37_l24` (APPROVALS A8).
13. `structures` (5.2 / 5.3 first piece, **done** 2026-11-30, Smoke + four GLB import-contract checks,
    byte-identical rebuilds + two fresh GPT critic rounds with one polish round): AT gun bunker, pillbox, sandbag wall
    and tank traps, own builder reusing tank helpers. Real-scale footprints, team-marker nodes and separate collapsed
    wrecks; no scene / sim integration. -> **David looks** (A9), `/data/panzer_lanes/review/2026-11-30_structures/01_lineup_with_tanks.png`.
    Final critic: all four ready for David; remaining S4 polish B063. Post-rebase Smoke: 540/540 tests, data / doc links,
    all four import contracts and three headless duels passed.
14. `roster-families` (2.1b, **done** 2026-11-30, Smoke + function check, no balancing): families and configurations
    inside the tank file ([ADR 0028](decisions/0028-configurations-inside-the-tank-file.md)), loadout = {configuration,
    gun, kit, engine}, `TankConfigs`; pz4g `short_75` (quick_lay) / `long_75` L/48 (vision_port_shot) /
    `howitzer_105` (new `kwk_105_pz4`, demo_shot), m4_75 `gun_75` (stabilizer) / `gun_76` T23 (hvap) / `howitzer_105`
    (demo_shot); B057 hit boxes; rosters rewritten from the proposal (US/UK). 3-run duels for all 6 configurations,
    byte-identical rerun. Art follow-ups B064 (check_variants reads configurations), B065 (pz4_105 turret, conversions).

15. `abilities-crew` (2.4, **done** 2026-11-30, Full verification functional, no balancing: tester PASS, reviewer
    no must-fix, one fix round): ability framework `sim/abilities/` (5 Q, 11 E implemented, 4 E data-only),
    statuses (blinded personal with immunity, smoke areas, ambush, buffs, prepared shots), `Vision.visible_enemies_for`,
    crew `sim/crew/` (XP, levels 1-10, 3 seeded offers, pick / timeout, 8 skills as def modifiers), bots use abilities
    from `data/ai/abilities.json` and pick from `data/ai/builds.json`; batch options. No UI yet (2.5). Leftovers B068-B070.
16. `view-fixes` (B066 / B067, **done** 2026-11-30, Smoke + Claude playtest at 3440x1440): B031 shared-rectangle hiding removed (ADR 0016 amendment), every in-sight enemy on screen is drawn, arrows only off screen; F4 hit-box overlay (`--hitboxes`) and `tools/hitbox_compare.gd`. Pz IV G boxes match the base model within 7 cm (no data change); the visible mismatches are unwired variants (B071, roadmap 2.5) (shots: `review/2026-11-30_view_fixes/`).
17. `sandbox-view` (2.5, **done** 2026-11-30, Feature check: Claude playtest all 6 steps pass, reviewer no must-fix, one fix round): the **tank sandbox**. Loadout panel in the start panel and pause menu (player and bot: family, configuration, gun, kit, engine, crew level + skill ranks, switches abilities / bot abilities / pen spread; numbers from data; Apply restarts; `SandboxSettings`), the view draws every loadout variant from `<id>_variants.glb` (drawn muzzle == sim muzzle), the **m4_75 model is in the duel**, Q/E ability HUD (cooldown, locked, blocked, refusal flash), smoke clouds, blinded overlay + personal view (`Vision.visible_enemies_for`), BLINDED tag, ambush shimmer, status row, crew level / XP bar / level-up cards, bots use abilities. ~164-176 fps at 3440x1440 on the real GPU with variants and two smoke clouds. B057 / B059 / B064 / B071 / B072 / B073 fixed; leftovers B060, B074-B080. -> **David plays the sandbox** (A10, roadmap 2.7), shots `review/2026-11-30_sandbox/`.
18. `feedback-sim` (A10 feedback, sim half, **done** 2026-11-30, Full verification functional: tester PASS, reviewer blocker fixed in one round, 20-run sanity batches): side / rear damage bonus only below 45 deg impact (roof always), steeper partial curve (r 0.5..1, power 2, chip 0.03), pen spread +-10 % on by default, 105 howitzers fire HE (pen 50, armour-reduced non-pen damage), Pz IV long 75 = L/48 only, hull hit volume follows the glacis (measured insets m4_75 / pz4g / pz4h, [ADR 0030](decisions/0030-sloped-hull-hit-volume.md)), batch metric damage per hit by result ([tank_combat as built](specs/tank_combat.md#as-built)). Leftovers B081-B083.
19. `feedback-view` (A10 feedback, screen half, **done** 2026-11-30, Feature check + reviewer, Claude playtest, one fix round): forward chevron, hit numbers ("PARTIAL 62 % · 54") + hit log, ALT stat cards (armour square-on coloured by your pen), smaller reticle / reload ring, four spread-preview variants switchable in the pause menu (default risk + clear %), darker fog of war (`VisionShape` + `FogView`, sight ring hidden with fog; 118-120 fps at 3440x1440), B081 / B082 fixed; leftovers B084-B088. -> **David picks a spread variant** (A11), shots `review/2026-11-30_feedback_view/`.
20. `maps` (3.1 / 3.1b greybox, **doing**: map built for a look, match loop pending; Feature check: Claude playtest (river, fords, bridge, canyon, repair heal, minimap all work, no errors), reviewer, one fix round; duel_arena batches byte-identical to before): `front_01` (900 x 600 m: 3 lanes, river + bridge + 2 fords, canyons / ridges / outcrops, 6 depots, HQs with AT bunkers, supply / repair / observation pairs) and `lanes_01` (600 x 300 m + a ridge per half), generated point-symmetric (`tools/maps/`); map terrain water / cliff, lanes, objectives ([ADR 0031](decisions/0031-map-terrain-objectives-schema.md), [progression as built](specs/progression.md#maps-31--31b-greybox-2026-11-30)); repair yard heals, the other objectives are drawn only; start panel Map + Opponent Nobody, minimap (M), structure glbs at bunker sites. 111-120 fps with the fog at 3440x1440 after culling the HUD spread preview's obstacles (`PreviewCull`, B092). Leftovers B089-B094. -> **David drives the maps** (A12), shots `review/2026-11-30_maps/`.

21. `wave-units` (3.2 art prerequisite, **done** 2026-11-30, Smoke + eight headless import-contract checks,
    byte-identical paired builds + two fresh GPT critic rounds, one fix round): 222, 251/1 D, 251/22, Opel Blitz;
    M8, M3A1, T48, CCKW. Own coordinate specs and shared half-track hull functions, no gameplay files changed.
    All eight ready to show David; T48 barrel/marker integration checks and minor polish remain B095-B096.
    935/935 tests, data / doc links, eight contracts and three sanity duels passed. -> **David looks** (A13),
    `/data/panzer_lanes/review/2026-11-30_wave_units/01_lineup_with_tanks.png` first, then 05 for R1/R2 native comparison.
22. `spread-pen` (A11 answer, **done** 2026-11-30, Feature check: smoke + short Claude playtest, screenshots skipped at David's request): spread preview reduced to "Line + %" (default) and "Band"; line / band colour and reticle number = predicted armour result with base pen on the visible enemy hit (`ShotPreview.predict_hit`), obstruction as a warm-white ring + dashes (follow-up `spread-mark`: was magenta "!") and `clear N %`, red X when blocked; `ShotPreview.ray` in sim/ closes B085. Waits on David (A14).

22. `sandbox-bots` (2.6 behaviour only, **done** 2026-11-30, Feature check + reviewer + Claude playtest, one fix round): duel bots use the sandbox tanks. Cover when > 60 % of the own reload is left and a wall is within reach (B058); a `hull_down` behaviour holds a wall spot at fight range while loaded (B050); arc guns (L/24, 105 HE) lob over low walls, stand in a data sweet spot, take a wall spot before trading with a faster gun, rarely flank; `push` after 8-12 s of a passive enemy in range (B014); ability rules per ability (B069, new `when`s); 4 mirrored low walls in the `duel_arena` fight band; batch `--map` / `--start NAME` + metrics; bots drive and fight on `front_01` / `lanes_01` duel starts. 988/988 tests, determinism cmp identical. Behaviour table: [ai_and_balance as built](specs/ai_and_balance.md#as-built). No balancing: win rates moved (105 vs L/48 now 16/20) and wait for David's play. -> David meets the new bot in the sandbox (A15), shots `review/2026-11-30_sandbox_bots/`.
23. `damage-curve` (ADR 0032, **done** 2026-11-30, Full verification functional: tester PASS, reviewer no must-fix, one fix round, 3-run batch twice byte-identical, 20-run sanity batches): piecewise-linear damage curve from data (100/90/80/70 % pen -> 100/90/70/40 %, chip 10 %), HE never ricochets / chips with a 30 % floor; **hull-down removed** (low walls block movement only, no HULL-DOWN tag, no hull-down event fields or bot behaviour; cover only behind houses / cliffs, plus a line sidestep when a house corner blocks the shot). Not balanced: bots spend 40-55 % in cover, Pz IV long 75 vs M4 75 now 3 / 16 (B100) ([ai_and_balance as built](specs/ai_and_balance.md#bots-without-hull-down-adr-0032-2026-11-30)). -> **David tries it** (A16).

Shared contracts written first: data schemas ([data/README](../data/README.md#schemas-phase-1)), sim API
([architecture](specs/architecture.md#sim-api)).


Next (architect plan, 2026-11-30, after David's progression decisions): Phase 2 sandbox. 2.1 `tier-data`
**done** 2026-11-30 (draft rosters 0-5, Pz IV / M4 gun lines incl. HEAT, kits, engines, upgrade schema + validator; Smoke); 2.2 `ballistics` next (`view-fairness` landed); 2.3 model
variants **done** 2026-11-30 (A7; data wired in 2.1b, view B057); 2.1b `roster-families` **done** 2026-11-30; 2.4 `abilities-crew` **done** 2026-11-30; 2.5 sandbox view; 2.6 bots + batches; 2.7 David plays.

## Waiting on David

- Damage curve + no hull-down: play the sandbox (`tools/play.sh`), watch the hit % and damage, HE always >= 30 % ([APPROVALS](APPROVALS.md) A16).
- Spread preview with pen colour: try it in game, Esc -> "Spread preview: Line + %" / "Band" ([APPROVALS](APPROVALS.md) A14; A11 answered).
- Maps front_01 + lanes_01 to drive around: `/data/panzer_lanes/review/2026-11-30_maps/00_front_01_layout.png` first ([APPROVALS](APPROVALS.md) A12).
- First structures (bunkers, sandbags, tank traps): `/data/panzer_lanes/review/2026-11-30_structures/01_lineup_with_tanks.png` first ([APPROVALS](APPROVALS.md) A9).
- Upgrade variants (Pz IV guns / kits, M4 T23 / 105 / M4A2 / side plates): `/data/panzer_lanes/review/2026-11-30_model_variants/01_pz4g_variants.png` first ([APPROVALS](APPROVALS.md) A7).
- Tank model look: Pz IV G, reference-driven; A4 changes done (flat turret front, edge highlights, plate-separating light): `/data/panzer_lanes/review/2026-11-30_pz4g_polish/01_before_after.png` first ([APPROVALS](APPROVALS.md) A4).
- Pz IV G in game + new scene lighting: play the duel or see [the review](reviews/2026-11-30_pz4g_in_game/README.md) ([APPROVALS](APPROVALS.md) A5).
- Play target practice: `tools/play.sh`, or from Steam: Games -> Add a Non-Steam Game -> "Panzer Lanes (dev)" ([APPROVALS](APPROVALS.md) A2).

- Asymmetry model (decide after Phase 2): [QUESTIONS](QUESTIONS.md).
- Wave vehicles: `/data/panzer_lanes/review/2026-11-30_wave_units/01_lineup_with_tanks.png` first, then German / US close-ups and photo comparisons ([APPROVALS](APPROVALS.md) A13). Assets only, not in the match yet.

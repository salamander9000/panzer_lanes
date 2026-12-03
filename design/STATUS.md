# Status

Where the project stands (updated 2026-11-30). New architect session: read this, then
[ROADMAP.md](ROADMAP.md), [AGENTS.md](../AGENTS.md), [GDD](GDD.md) and the [ADR index](decisions/README.md).
The history of each task is in git (`git log`) and in the specs' "As built" sections.

## Direction (David)

- **Game:** an arcade WW2 tank MOBA. WASD + mouse turret, the hull is the main target, angling and flanking matter,
  arcing guns, fog of war. Germany vs US/UK (the USSR maybe later). Tiers 0-5 (1940-45, labelled prototypes up to
  ~1955 at tiers 4-5).
- **Progression:**
  - Everyone starts light; you buy a chassis family per tier (skip allowed) within team role caps, and configurations
    inside it.
  - Each tank has a gun line, an armour kit (front or side) and an engine.
  - Crew levels with skill picks; Q per role and E per configuration.
  - Support builds emplacements.
  - ADRs [0019](decisions/0019-progression-tiers-upgrades-caps.md), [0021](decisions/0021-crew-levels-abilities.md),
    [0022](decisions/0022-support-role-builds.md), [0026](decisions/0026-roster-families-configurations.md).
- **Draft roster:** [ROSTER_PROPOSAL](ROSTER_PROPOSAL.md) ("first step, will be tuned").
- **Priorities ([ADR 0003](decisions/0003-numbers-in-data-history-then-fun.md) amendment):** balance, fun and
  readability first; simplified effective armour, "no metallurgy". Every number is a first guess.
- **Working rules David set:**
  - **No balancing while features are being built** ([DoD](process/DEFINITION_OF_DONE.md)). Balance is its own task,
    after he plays.
  - **Everything he looks at goes in one place**, `/data/panzer_lanes/review/` ([ASSETS](process/ASSETS.md#where-things-go)).
  - **GPU, Blender and real-desktop runs are allowed any time**, even while he plays.
  - **MCPs without confirmation prompts.**
  - **GPT twins** (`gpt-*`) when he asks for GPT: for proposals, art, research.
  - **Screenshots only when useful.** He often says "I will try it myself".
  - **Models: `modeller` builds, `critic` / `critic-expert` judge** ([WORKFLOW](process/WORKFLOW.md#team),
    [ADR 0017](decisions/0017-reference-driven-tank-models.md) amendment); `artist` keeps concepts and textures.

## Current phase

Machine: agents may use the GPU at full power any time (David 2026-12-01: nothing else runs on that PC).

**Direction change (David 2026-12-01, [ADR 0043](decisions/0043-small-fights-first-fight-fits-the-screen.md)):** David played the 5v5
and found it bad: ~15 fps, no idea what is going on, fights too far away to aim, no idea what to angle or shoot. The match loop is
**parked**. We go back to small fights and grow one step per play check: **2v2 without waves -> 3v3 without waves -> one small wave ->
gold and shop**. Manual aiming stays; the engagement range is scaled so the fight fits the screen.

**2026-12-01 evening:** David played the skirmish: "short range skirmish is actually promising". Next
([ADR 0045](decisions/0045-short-range-is-the-game-scale-flat-penetration.md)): short range becomes the game's scale (sight ~50 m, gun
ranges 35-50 m by class), flat penetration, and the match at this scale as a 3v3 with light waves (task `short-range-match`, done, A33 pending).

**2026-12-02:** David played the 3v3 match with light waves at short range: "overall it feels good again". Round of adjustments
([ADR 0048](decisions/0048-hud-round-2-minimal-plates-alt-overlay-leashed-aim.md)) in two tasks: `hud-round2` (HP bars only, Alt overlay,
bottom cluster with own stats and gold, own damage only, red contour, reload ring, Faction polish, hit cue) and `aim-creeps-crew`
(cursor leash, wave units pass a blocking tank, crew picks on C). Effects / sound pass and maps: later.

Also running (2026-12-02): `texture-rollout`, the baked texture look of pz4g / m4_75 ([ADR 0039](decisions/0039-baked-tank-textures.md)) for the other nine tank families. Landed 2026-12-03: stuart and tier 1 (pz3, stug3, matilda2, crusader; British SCC 2 with stars), the bake builds its own input (B171); tier 2 (luchs, m24, churchill) and pz2 (turret bin removed, David) too: every tank family is textured (A35 pending); fps unchanged with ten different families on screen (GPU 2.53 vs 2.59 ms), 176 MB VRAM for all 11. Done.

Also started 2026-12-02 (David): `map-assets` (world asset kit with real textures on the existing maps, baked look for wave units and structures, ROADMAP 5.2 / 5.3; done 2026-12-03, A38 pending).
**tier3-tanks done** (2026-12-03, ROADMAP 4.1 first round, A37 pending): six tier 3 tanks are playable with baked models (sandbox, skirmish Tier 3, shop at 12 min, bot plans): Tiger I, Panther (+ Schürzen), Jagdpanther, M26 Pershing, M36 Jackson, Comet, one gun each ([art_style as built](specs/art_style.md#tier-3-models-2026-12-03), [progression](specs/progression.md#tier-3-tanks-data-2026-12-02)). Not balanced (in 3-run duels the Allied tank won all three Allied vs German pairings; B241), leftovers B232-B257.
Model guides: [MODEL_GUIDE](process/MODEL_GUIDE.md), [TEXTURE_GUIDE](process/TEXTURE_GUIDE.md), [CRITIC_GUIDE](process/CRITIC_GUIDE.md).

Running now:

On hold until the fight is fun at team size: stat items (ADR 0040), texture rollout to the other tanks,
balance pass (incl. tier 3), tier 3 extras and tiers 4-5.

Done in this round (on main):
- **map-assets done** (2026-12-03, 5.2 / 5.3, A38 pending; [as built](specs/art_style.md#world-kit-2026-12-02)): the maps look like a place without layout or sim change (hashes equal to main): textured ground blended from the map data, water, procedural cliffs, 28 own props fitted to the obstacle boxes, HQ model (B113), baked wave units and structures; fair-view dither so props never hide a visible unit; 3v3 at 3440x1440 unchanged at the V-Sync cap, GPU +0.4 ms. Leftovers B258-B265 (fog reads darker over the new ground: B260).
- **tier3-tanks done** (2026-12-02/03, ROADMAP 4.1, A37 pending): data (`panther`, `tiger1` HP 950, `jagdpanther`, `comet`, `pershing`, `m36`; prices medium 2400, heavy / td 3200; Panther Schürzen kit; bot shop plans end with the tier 3 step) and six reference-driven models, all baked ([ADR 0039](decisions/0039-baked-tank-textures.md)), 13.1-14.6k triangles: Jagdpanther a conversion in `panther_variants.glb`, M36 in `m4_75_variants.glb` (M4 / M10 unchanged, family re-baked). Every tank "ready for David" at critic round 1 and at the critic-expert final; 2-3 modeller rounds each (first tanks 4-5). [Lessons](process/MODEL_GUIDE.md#9-lessons-from-tier-3-2026-12-03). Still planned: Panther 105, Tiger breakthrough, Pershing engineer, Bergepanther, Avenger. Info duels (3 runs each): the Allied tank won 3-0 in Pershing vs Tiger, Comet vs Panther and M36 vs Jagdpanther, and the Panther beat the Pz IV 3-0; a balancer pass comes first (A37 Q8).
- **hud-round2 done** (2026-12-03, 2b.6, A36 pending; [ADR 0048](decisions/0048-hud-round-2-minimal-plates-alt-overlay-leashed-aim.md)): less on screen, detail on Alt. Over other tanks only a fixed HP bar (divider per 100 HP); Alt shows compact plates (HP, F / S / R by your gun, PEN, DMG, name, km/h; the stat cards are gone); own stats and gold in the bottom cluster (top-left panel gone); hit numbers only for your own hits dealt / taken; green-when-ready thin reload ring, magazine "7/10"; red silhouette on the aimed tank / wave unit / structure (stencil shell, checked on the real GPU); pen / damage prediction on wave units and structures; threat cue and armour outline toggles default off (saved); Faction default, pixel-polished in two critic rounds (code-drawn, mirror-exact Balkenkreuz with straight arms and open ends, star, snapped panels); a first hit cue (edge flash, kick, sounds). Verified: GUT suite, gpt-playtester (match + skirmish), critic x2, real-GPU contour check. HUD cost (real GPU, 3440x1440, 3v3 minute 10, two before / after pairs back to back at load 17-26, so absolute ms are ~3-4x a quiet machine): info plates layer 0.82 -> 0.16 ms, economy panel 0.17 -> 0.11, cluster +0.04, `hud.gd` 9.2 -> 9.8 (noise; relative to the unchanged `match_hud` 7.4 -> 7.2), HUD total about equal (11.5 vs 11.5 ms; relative to `match_hud` ~8 % cheaper); measured on `bdadb28` (before the polish rounds); quiet-machine before figure: `hud.gd` 2.6, plates 0.38 ms (B208). Leftovers B227-B231 ([as built](specs/controls_camera.md#adr-0048-hud-round-2---hp-bars-only-stats-on-alt-own-damage-only-2026-12-02)).
- **aim-creeps-crew done** (2026-12-02, 2b.6, A34 pending; [ADR 0048](decisions/0048-hud-round-2-minimal-plates-alt-overlay-leashed-aim.md)): the aim cursor is leashed to the gun's max range x 1.10 (a virtual cursor moved by relative mouse motion in captured mode, freed in Esc / shop / crew menu / start panel; Esc -> "Aim leash" on / off, saved; `controls.json aim_leash`, `method: warp` as a fallback for streaming); wave units steer round any tank in their path and pass through it after 1 s held up (`match.json brain.avoid_* / pass_*`), tanks still never pushed; crew picks wait (no timeout, several can queue): **C** opens a small crew menu above the bottom cluster, pick with 1-3 or a click, "+n [C]" marker by the crew XP line, numbers are item keys while it is closed. Verified: 1672 GUT tests, real-desktop XTest check of the leash, Claude playtest (all three pass), reviewer (no must-fix), 4-run 3v3 batch clean. Not verified: a real Steam Remote Play stream (B213); leftovers B214-B215.
- **short-range-match done** (2026-12-02, 2b.5, A33 pending; [ADR 0045](decisions/0045-short-range-is-the-game-scale-flat-penetration.md), [0047](decisions/0047-data-at-game-scale-presets-as-multipliers.md)): the data is written at the game scale (sight 50 m; gun ranges long 50 / standard 45 / short 40 / autocannon-MG 35; bot distances x50/110); presets short / medium / long are multipliers 1 / 1.4 / 2.0, short is the default in every mode; flat penetration (`pen_mm` = old table at 25 m, one PEN number in every readout); wave units and bunkers at the scale (35-50 m); match distances scaled, map geometry kept; Waves option off / light / normal (light: armoured car + half-track per lane every 50 s); Match defaults 3v3 / lanes_01 / light / short; spawn protection after a respawn (5 s / 15 m / until firing; skirmish and match, B193). Real GPU (3440x1440, `tools/perf_match.sh --desktop --bots 3v3`, game defaults short / light, 4 min, load 3-5 from other batches): 102-108 fps, 1 % low 60-71. Open: bot-only matches don't end with waves at this scale (B202, options for a design call), Allies win the 3v3 skirmish 8 / 8 (B203) ([progression as built](specs/progression.md)).
- **perf-60fps done** (2026-12-02, 2b.1): the 15 fps came from one saturated main thread (fog re-casting every sight polygon ~33 % of frame time, HUD redraws, sim 5.5 ms per tick, catch-up ticks spiralling). Now on 3440x1440, V-Sync on: 5v5 lanes_01 111 / 97 / 88 / 88 fps at minutes 1 / 5 / 10 / 15 (was 91 / 55 / 52 / 64), 3v3 match 114 / 107 / 98 / 89, skirmish 3v3 117; headless 5v5 222 -> 310 ticks/s. Every sim hash unchanged; under overload the game slows down instead of freezing; **F5** shows fps / 1 % low / sim ms. Open: late-match 1 % low 44-46 (B208), bot think stagger built but off because it shifted outcomes (B211, [ADR 0046](decisions/0046-bot-think-phase-stagger-and-frame-budget.md)), sim worker thread (B209). Measure: `tools/perf_match.sh` ([results](reviews/perf_60fps_2026-12-02/README.md)).
- **hud-themes done** (2026-12-01, 2b.3b, A32 pending): HUD themes Map table (E) and Faction (F German / Allied, by your side), switched live in Esc -> HUD and saved in `user://settings.cfg` (the first persisted setting); regrouped layout (tank cluster, top strip + one message slot, economy top left, feed above the minimap, reload ring + prediction at the reticle, Alt-only hit log / crew, 16:9 frame on ultrawide); skirmish score in the strip; skinned start panel, pause menu, shop, info plates and threat cue. OFL / Apache fonts, own procedural textures. No measurable fps cost. Leftovers B194-B201 ([controls_camera as built](specs/controls_camera.md#adr-0044-hud-themes-and-the-regrouped-layout-2026-12-01)).
- **skirmish done** (2026-12-01, 2b.2, A31 pending): Mode Skirmish (1v1 / 2v2 / 3v3 / 5v5, Tier 0-2 bot tanks) on the new small map `skirmish_01` without waves, gold or shop, 5 s respawn, first to 6 / 9 kills; engagement-range presets short 45 / medium 70 / long (today) scale sight, guns, abilities and bot bands, the default zoom fits the sight circle; tank wrecks pass shells, wave vehicles cannot push a tank, no trucks in waves. 3v3 short holds 60 fps on the real GPU. Open: spawn camping (B193), tier-2 line-ups favour the Allies (B187) ([controls_camera as built](specs/controls_camera.md#as-built), [progression](specs/progression.md)).
- **lanes-02-inner done** (2026-12-02, ADR 0029 amendment follow-up, A30 pending): David: the land between the lanes holds a hidden route. lanes_02's solid ridge became two 15 m cliff walls (x ±175) with a ~40 m inner route between them (no waves; S bend, a clearing with low cover and a ruined barn), openings to both lanes at x = ±80 and a throat at each HQ end. Inner route end to end 41 s (a lane 52 s). 5 min bot smoke: 2 stuck events, none at the walls. Review `review/lanes_02_2026-12-02_inner_route/`.
- **lanes-02 done** (2026-12-01, ADR 0029 amendment, A30 pending): new 5v5 greybox map `lanes_02` with two parallel lanes (WC3 *Battleships* style) forking out of each HQ, a 60 m cliff ridge with two 20 m gaps at x = ±80, one depot per lane per half; the Mode Match default (lanes_01 kept, still the tests / batch default). Waves and bots run on both lanes (12 min smoke); the lanes_02 vs lanes_01 bot batch was stopped on David's word (B185). Review `review/lanes_02_2026-12-01/`.
- **fight-readability done** (2026-12-01, 2b.3 / 1.8, A29 pending): always-on info plates over every visible tank (HP in 100-HP segments, F / S / R coloured by your pen at the current 25 m band, PEN / DMG; compact at far zoom, aimed enemy full, overlap collapse), threat cue arrowheads around the own hull for visible enemy guns that bear on you (red pens / yellow partial / grey can't hurt), Esc settings + `--info-plates` / `--threat-cue`; third person (F2) works in a 3v3 (edge arrows / hit arcs behind the camera fixed). No measurable fps cost on the real GPU ([controls_camera as built](specs/controls_camera.md#as-built)).

History of the match-loop and content round (all on main):

**Phase 2 done for now, Phase 3 + tier 0-2 content under way** (David 2026-11-30: "feels much better now"; the
pending approvals A2-A16 are approved for now). No balancing until all tier 0-2 tanks are in and the first match
runs ([ADR 0026 amendment](decisions/0026-roster-families-configurations.md#amendment-2026-11-30-david-tiers-0-2-content-round)).

Running (one orchestrator each, own worktree):
- **match-economy done** (2026-12-01, ROADMAP 3.3 / 3.4, A20 pending; built on match-core, A18): in Mode Match you start in a tier 0
  light tank (Pz II / Stuart) with 250 gold, earn gold from waves near you, kills / assists (bounty), depots and passive income, crew XP
  from fighting; tiers unlock on the clock (T1 3:00, T2 7:00); B at the HQ opens the shop (tanks grid with caps, upgrades, items:
  repair kit, binoculars on keys 1-4); owned tanks stay usable ([ADR 0036](decisions/0036-match-economy-and-shop.md)). Next: match-bots
  (bots that shop with the same commands), then David plays a full match.
- **match-bots done** (2026-12-01, ROADMAP 3.7 + the 3.8 tool, A24 pending, [ADR 0041](decisions/0041-match-bots.md)): **the match loop is playable as 5v5**
  (you + 4 bot allies vs 5 bots on lanes_01; Teams 1v1 / 3v3 / 5v5 in the start panel). Bots pick lanes by role, follow waves, fight with the duel brain,
  shoot waves / structures, capture and defend depots, recall to heal at held depots, shop with the player's shop commands within the caps
  (tier 1 at ~3.5-4 min, tier 2 at ~8 min), respawn and go out again. **No friendly fire** built (ADR 0034 amendment, B112 fixed).
  `tools/batch.sh match` (+ `--jobs`) reports. **Open: matches stall** (12 / 12 bot runs time out, HQs untouched; B159): design levers for the architect / David.
  Next: David plays a 5v5 (A24).
- **tank-family-split done** (2026-12-01, 3.6 follow-up, [ADR 0026 amendment](decisions/0026-roster-families-configurations.md#amendment-2026-12-01-david-own-role-conversions-are-their-own-tanks)): Jagdpanzer IV (2200, td), Brummbär (2300, heavy) and M10 (2200, td) are tier 2 tanks of their own (`data/tanks/*/jagdpanzer_iv|brummbaer|m10.json`), same numbers as before; the Pz IV G / M4 keep their guns; models drawn from the parent glbs (`models.json` `scene`); bots buy them as tanks; M32, M36, Bergepanther, Jagdpanther, Jagdtiger, FV4005 are planned families. Info only (review `tank_family_split_2026-12-01/`).
- **match-pacing done** (2026-12-01, ROADMAP 3.7 / 3.8 follow-up, A26 pending, [ADR 0042](decisions/0042-match-pacing-respawn-super-waves-fountain.md)): **5v5 matches end now**:
  respawn grows with the match clock (+2 s / min after min 2, cap +30 s), super waves on the road while a team holds the enemy depot
  (+2 units, hp x2, damage x1.5; minimap SUPER lane, gold rings), HQ fountain (30 m ring, 8 %/s out of combat; bots heal there).
  Bot batch 12 runs: 10 / 12 HQ kills (median 20:47), 3 before 12 min; Allies won all 10 (B160). Next: David plays (A26).
- **model-realism done** (2026-12-01, 5.1, A19 pending): pz4g / m4_75 truer shapes (B053 / B054 fixed) and a shared tank surface shader with a baked weathering mask; new tank builders opt in with `paint.weathering` ([art_style](specs/art_style.md#realism-pass-2026-12-01)).
- **tank-texture-look done** (2026-12-01, 5.1 / 5.4, A25 pending, [ADR 0039](decisions/0039-baked-tank-textures.md)): pz4g and m4_75 (all variants and the Jagdpanzer IV / Brummbär / M10 parts) have baked, painted, weathered textures (AO, edge wear, dust / dried mud, streaks, period tones, crisp markings) from a generic bake post-process `texture_bake.py`, one camo option each; 3 critic-expert rounds, final **ready for David** (both); fps unchanged on the real GPU. Next: David picks camo / weathering / tones, then the rollout to the other tanks ([recipe](specs/art_style.md#texture-bake-2026-12-01), ~30-45 min per tank).
- **models-t0 done** (2026-12-01, 3.6 art, A21 pending): Pz II Ausf. F and M5A1 Stuart models with their designed gun variants, in the game; data `shape` / barrel lengths to correct from the drawings (B129). Next: T1, then T2 models.
- **models-t1 done** (2026-12-01, 3.6 art, A22 pending): Pz III Ausf. L (L/60, N L/24, Schürzen), StuG III Ausf. G (L/48, designed L/24 fit, StuH 42, Schürzen; casemate = gun mount as `Turret`, [ADR 0037](decisions/0037-casemate-model-gun-mount-as-turret.md)), Matilda II (2-pdr, 3-inch CS) and Crusader III (6-pdr, designed CS gun swap) in a plain SCC 2 British scheme, in the game; data `shape` / barrel lengths corrected from the drawings by **tank-data-fit** (2026-12-01): tier 0-1 hit boxes, rings and muzzles follow the models (`check_variants.gd` passes for all six), a configuration's barrel beats the shared gun file's (B105), Pz II 37 mm shows its mantlet; F4 evidence in `review/tank_data_fit_2026-12-01/`. Next: T2 models.
- **models-t2 done** (2026-12-01, 3.6 art, A23 pending): Jagdpanzer IV, Brummbär and M10 done as conversion parts in the family variants glbs ([ADR 0038](decisions/0038-conversion-models-as-family-variants.md)), M24 Chaffee, Churchill VII / VIII and Luchs (designed 5 cm turret) on their own builders; all in game, hit boxes fitted; tier 0-2 has no greybox left except the planned support configurations.
- **model-guides done** (2026-12-02, 5.1, info only): short how-tos distilled from the 25 models built so far: [MODEL_GUIDE](process/MODEL_GUIDE.md) (pipeline with commands, 18 round-1 rules, measurements for `shape`, budgets, reuse, proposals P1-P7), [TEXTURE_GUIDE](process/TEXTURE_GUIDE.md), [CRITIC_GUIDE](process/CRITIC_GUIDE.md), [MODEL_BRIEF_TEMPLATE](process/MODEL_BRIEF_TEMPLATE.md); modeller / critic / artist prompts point at them.

- **start-fixes done** (2026-12-01, urgent for A24): Start on front_01 + Match + 5v5 failed silently (front_01 has 1 HQ place per team).
  The start panel now caps Teams by the map's HQ places (front_01: 1v1 only, with the reason), start errors show on screen, allied bots
  get an ally ground marker (B179 fixed); choosing Mode Match moves the Map to lanes_01 when the map can't seat the Teams size. Play the
  5v5 on **lanes_01** (no args: Mode Match, Teams 5v5, Start).
- **hud-mockups-ww2 done** (2026-12-01, polish for Phase 2-3, A28 answered: E + F, ADR 0044): round 2 of the HUD mockups, four WW2 themes (C tank interior, D field manual, E map table / radio, F faction skin) on the round-1 layout, always-on tank info plates (HP segments, F / S / R, PEN / DMG), shops for D and C; [design note](concepts/hud_redesign_ww2_2026-12-01/README.md). Next: David picks a theme, then a build task.
- **hud-mockups done** (2026-12-01, polish for Phase 2-3, A27 pending): HUD + HQ shop redesign mockups in two directions (A clean military, B WW2 period) over real 5v5 shots; same info, regrouped (bottom tank cluster, top match strip, hit log / crew on Alt, 16:9 frame on ultrawide); [design note](concepts/hud_redesign_2026-12-01/README.md). Next: David picks a direction, then a build task.
- **wreck-vision done** (2026-12-01, polish 2.x / 3.x, David): wrecks no longer block sight or cast fog shadows (still block movement and low shells); the wreck smoke is a short faint wisp that stops after 6 s (structures too); closer camera zoom (close 45 x 30.5 m, a 6 m hull ~265 px at 1440p). Evidence `review/wreck_vision_2026-12-01/` (info).

## What exists (on main)

| Area | State | Where |
|------|-------|-------|
| Design | GDD, 35 ADRs, 8 specs (architecture, tank_combat, controls_camera, ai_and_balance, progression, crew_abilities, call_ins, art_style), proposals in `design/proposals/` (abilities / upgrades, maps) | `design/` |
| Sim | deterministic 30 Hz command sim. Core rules: ballistic 3D shells (arcs per gun), one armour set per tank, sloped hull hit volume, damage curve 100/90/80/70 % + chip 10 % ([ADR 0032](decisions/0032-readable-damage-curve-no-hull-down.md)), HE floor 30 %, face multiplier by angle, pen spread ±10 %. Also: sight 100 m + fog, abilities / statuses / crew, families and configurations, loadouts, map terrain (water, cliffs, objectives). No hull-down. | `sim/`, [tank_combat as built](specs/tank_combat.md#as-built), [architecture as built](specs/architecture.md#as-built) |
| Bots | duel bots (easy / normal / hard): cover behind high obstacles by reload fraction, arc lobs, abilities, push vs a passive player, line sidestep. Wave brain (move, stop and shoot, waves > bunkers > HQ > tanks). Match brain (`MatchBot`, ADR 0041): lanes by role, waves, depots, recall / heal, shop plans within caps; recall to the HQ fountain; matches end by HQ kill in 10 / 12 bot runs (ADR 0042). | `sim/ai/`, [ai_and_balance as built](specs/ai_and_balance.md#as-built) |
| Game | the duel / sandbox scene: loadout panel; maps duel_arena, front_01, lanes_01, lanes_02 (parallel lanes, the match default), skirmish_01; opponent none / still / bot; Mode Match (lanes_01: waves, depots, bunkers, HQ, respawn, match HUD; [ADR 0034](decisions/0034-match-units-in-the-sim.md); gold, bounty, HQ shop, items; [ADR 0036](decisions/0036-match-economy-and-shop.md)). Fair-view camera with wide zoom, fog, edge arrows. HUD themes Map table / Faction on the regrouped layout ([ADR 0044](decisions/0044-hud-themes-map-table-and-faction.md)): aim line + spread preview, reload ring + prediction at the reticle (tanks, wave units, structures), red contour on the aimed target, tank cluster with own stats and gold, top strip + message slot, feed, fixed HP bars over tanks, Alt plates + hit log, threat cue / armour outline (Esc, default off), F3 bot debug, F4 hit boxes, minimap (M). Models per loadout, scene light, audio. | `game/`, `data/view/`, [controls_camera as built](specs/controls_camera.md#as-built) |
| Data | tiers 0-3 built (first-guess numbers, not balanced): T0 pz2, stuart; T1 pz3, stug3, crusader, matilda2; T2 pz4g, m4_75, jagdpanzer_iv, brummbaer, m10 (own families since the 2026-12-01 split), luchs, m24, churchill, each with its configurations; T3 (2026-12-02) panther, tiger1, jagdpanther, comet, pershing, m36, one configuration each; magazine guns (20 mm, twin .50, [ADR 0033](decisions/0033-magazine-guns.md)); plus pz4h (not in the roster); guns, kits, engines, rosters 0-5, abilities (Smoke Shell built), crew, ai, maps, rules. Tanks without a model are greyboxes (exact hit boxes) until it lands | `data/`, [data/README](../data/README.md), [progression as built](specs/progression.md#as-built) |
| Art | own Blender builders, reference-driven (blueprint planes, fresh critics; [ADR 0017](decisions/0017-reference-driven-tank-models.md)): Pz IV G + M4A1 with upgrade variants, Pz II F + M5A1 Stuart (T0, A21 pending), tier 3 (2026-12-03, A37 pending; baked) (realism pass 2026-12-01: shared surface shader with grain / dust / mud, [ADR 0035](decisions/0035-shared-tank-surface-shader.md), A19 pending), 4 structures, 8 wave vehicles; audio set (CC0 / CC BY) | `assets/`, [art_style as built](specs/art_style.md#as-built) |
| Tools | validate_data, test (~1000 GUT tests), check_doc_links, worktree, shot, play (Steam entry "Panzer Lanes (dev)"), batch (duel, `--map`, loadouts, abilities, crew; match NvN with `--jobs`), `match_smoke --bots 5v5`, maps generator `tools/maps/gen_maps.py` | `tools/` |

## Open: waiting on David

- **A37** (pending): tier 3 tanks (Tiger I, Panther, Jagdpanther, Pershing, M36, Comet): try them in the sandbox and skirmish Tier 3; eight questions in the row (camo, exhausts, M36 brake / .50, Comet SCC 15, data, duels).
- **A36** (pending): HUD round 2: play a 3v3 match and a skirmish, check the 13 points; questions in the row (own Alt plate, hit flash for every hit, bounty on Alt, contour width, hit sound levels).
- **A17** (pending): tier 0-2 tanks as greyboxes in the sandbox, magazine guns, Smoke Shell
  ([APPROVALS](APPROVALS.md)).
- **A18** (pending): match core on lanes_01 (Mode Match): waves, depot capture, bunkers, HQ, respawn. A2-A16 approved for now (2026-11-30).
- **A24** (pending): play a 5v5 match on lanes_01 with bots; questions: the match stall levers, HQ heal.
- **A32** (pending): HUD themes E + F in the game; switch in Esc -> HUD; questions in `review/hud_themes_2026-12-01/README.md` (default theme, minimap brightness, threat-cue weight, HP colour, faction identity). A28 answered (ADR 0044).
- **A31** (pending): play the 2v2 skirmish (Mode Skirmish, short range), then 3v3 and medium; question: default zoom size.
- **A30** (pending): play lanes_02 (parallel lanes, hidden inner route since 2026-12-02), questions on gaps, width, the inner route, bots using gaps, front_01.
- **A20** (pending): match economy and HQ shop on lanes_01, with questions (refunds vs owned tanks, gold pacing).
- **Open questions:** [QUESTIONS](QUESTIONS.md) Q1 asymmetry, Q3 fog / spotting (fog now exists as a view of the sight
  rule).

## Likely next tasks (architect's view)

1. David plays the **2v2 skirmish** (short range first), then 3v3; his feedback decides the next step.
2. One small wave, then gold and shop, each as its own step with a play check ([ADR 0043](decisions/0043-small-fights-first-fight-fits-the-screen.md)).
3. On hold: stat items, balance pass (a tier 3 pass first), support builds, tier 3 extras and tiers 4-5.

## Not ours / leave alone

**Another session** (David with a different agent) works in parallel. These are not the architect's:
- **Its worktrees:** `pl-audio-research-gpt`, `pl-audio-trial-gpt`, `pl-roster-proposal`.

## Process notes for the next architect

- **One task = one orchestrator brief** ([BRIEF_TEMPLATE](process/BRIEF_TEMPLATE.md)) in its own worktree. Parallel
  tasks are split by folder; tell each one which files the others own.
- **Numbering:** BUGS ids, ADR numbers and APPROVALS ids collide when tasks run in parallel. Tell orchestrators to take
  the next free number at rebase and to commit only their own row in `review/README.md`.
- **Rate limits** (Anthropic / GPT) happen. A blocked task keeps its worktree, and you resume it via its session.
- **Architect's own commits:** doc-only commits in `/data/panzer_lanes` (ADRs, GDD, specs, STATUS, APPROVALS) on
  `main`, with explicit paths.

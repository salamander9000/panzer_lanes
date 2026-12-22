# Roadmap

Phases end with David playing; the exit is **fun**, not finished. Item states: `todo`, `doing`, `done`, `parked`.
Specs: [specs/README.md](specs/README.md).

## Phase 0: setup

| # | Item | State |
|---|------|-------|
| 0.1 | Docs, ADRs, specs, agent config (this commit) | done |
| 0.2 | Godot 4.7 project (`project.godot`, Forward+), folders per [architecture](specs/architecture.md#folders), GUT vendored in `addons/gut/` (copy from `/data/hotf/addons/gut/`) | done |
| 0.3 | Tools: `validate_data.sh` (+ `.gd`), `test.sh`, `worktree.sh` (`pl-` prefix, `/data/worktrees`), `shot.sh`, `play.sh`, `batch.sh` skeleton; adapt from hotf's | done |
| 0.4 | `DataDB` loading `data/` with validation of required keys; first rules files | done |
| 0.5 | Source and prepare a credited CC0 / CC BY [greybox audio set](../assets/audio/README.md): guns, impacts, explosion and engine loops. Poly Haven textures moved to 4.3 | done |

## Phase 1: greybox tank duel vs AI (current: David plays, A2)

Spec: [tank_combat](specs/tank_combat.md), [controls_camera](specs/controls_camera.md), [ai_and_balance](specs/ai_and_balance.md).

| # | Item | State |
|---|------|-------|
| 1.1 | Sim core: tick loop, commands, events, state hash, determinism test | done |
| 1.2 | Tank movement + collision, turret, gun, shells, hull/turret hits | done |
| 1.3 | Armour faces, effective armour, damage curve, ricochet, events | done |
| 1.4 | Data: Pz IV H and M4 (75) (historian: armour per face + slopes, gun pen tables; game values), Tiger I optional | done |
| 1.5 | Duel arena (data map), greybox view, camera, controls (scheme A + test scheme B), HUD, hit feedback, armour outline | done (target practice 2026-11-28; bot duel 2026-11-29) |
| 1.6 | Duel bot (engage / angle / flank / cover / retreat), difficulty levels | done |
| 1.7 | `tools/batch.sh duel` with metrics; first 200-run batch | done ([results](reviews/2026-11-28_first_duel_batch/README.md)) |
| 1.8 | Camera test: third person once; David picks control scheme | done, waits on David (third person checked in a 3v3 team fight, fight-readability 2026-12-01; A29) |

**Exit**: David vs bot is fun with boxes; angling visibly matters; driving "down the screen" isn't confusing.

Note (2026-11-29): [ADR 0015](decisions/0015-hull-is-the-main-target.md) (hull is the main target) is built; angling
now shows in the batches, but same-tier Pz IV vs M4 is 81-85 % and the arena favours one seat
([hull-target batch](reviews/2026-11-29_hull_target_batch/README.md), B020-B022).

Note (2026-11-29, 1.5 / 1.7 follow-up): [ADR 0016](decisions/0016-fair-view-vision-range.md) (fair view) is built:
sight 100 m in the sim, guns 110 m, bots fight at 40-70 m, the camera fits one world rectangle on every screen with
wide zoom, sight ring, edge arrows and a hit-direction arc; arena point-symmetric, M3 +12 % pen; Pz IV vs M4 now
50.5 % head-on / 55 % flank ([fair-view review](reviews/2026-11-29_fair_view/README.md)). -> David plays (A2).

Note (2026-11-30, view-fairness): B031 (wide screens show no extra enemies: edge arrows at the shared rectangle; withdrawn 2026-11-30, B066) and
[ADR 0018](decisions/0018-hull-down-smaller-target.md) (hull-down = smaller target, `shells.hull_down_vertical_mult`
3.0, HULL-DOWN tag, bots use cover) are built; Pz IV G vs M4 51 % head-on / 53 % flank; bots rarely hull-down in the
arena (B050) ([review](reviews/2026-11-30_view_fairness/README.md)). -> David plays (A2).

## Phase 2: tank sandbox (tier 2 duel with upgrades, crew, abilities)

Decided 2026-11-30 ([ADR 0019](decisions/0019-progression-tiers-upgrades-caps.md), [0020](decisions/0020-ballistic-shells-heat.md), [0021](decisions/0021-crew-levels-abilities.md)). Specs:
[progression](specs/progression.md#upgrades-inside-a-tank), [tank_combat "Ballistics"](specs/tank_combat.md#ballistics-and-heat), [crew_abilities](specs/crew_abilities.md).

| # | Item | State |
|---|------|-------|
| 2.1 | Historian: tier grid 0-5 both sides per role (rosters draft, sources); tier 2 sandbox data: Pz IV guns (L/24 HEAT, L/43, L/48), M4 guns (75 M3, 76 M1, 105 M4 HEAT), armour kits, engines | done (tier-data, 2026-11-30: [as built](specs/progression.md#data-21-tier-data-2026-11-30)) |
| 2.1b | Rosters from [ROSTER_PROPOSAL](ROSTER_PROPOSAL.md) ([ADR 0026](decisions/0026-roster-families-configurations.md)): families + configurations schema, `data/rosters/` rewritten (US/UK), tier 2 sandbox: E per configuration, Pz IV 105 game fit | done (roster-families, 2026-11-30: [as built](specs/progression.md#as-built), [ADR 0028](decisions/0028-configurations-inside-the-tank-file.md)) |
| 2.2 | Ballistics: arcs for every gun, numeric obstacle heights, roof hits, HEAT, prediction helper; tank composition from base + upgrades | done 2026-11-30 (functional; balance -> 2.6, [review](reviews/2026-11-30_ballistics/README.md)) |
| 2.3 | Models: M4 (75) (A6); gun and kit variants for Pz IV and M4 from the builder | doing (M4A1 (75) model `m4_75` done 2026-11-29, reference-driven like pz4g, 13.9k tris, 5 critic rounds, pending David (A6), [design/models/m4_75](models/m4_75/README.md); gun is a swappable spec block (`gun` / `gun_ref`) for the 76 / 105 variants; not yet in `data/view/models.json`; **variants done** 2026-11-30: `pz4g_variants.glb` (3 guns, front kit, Schürzen), `m4_75_variants.glb` (T23 76 mm, 105, M4A2 hull, side plates), [ADR 0025](decisions/0025-model-variants-parts-glb.md), pending David (A7); wiring into data / the view (`model.hull`, `model.turret`, shape overrides, B057) todo) |
| 2.4 | Crew levels and skill picks; abilities (smoke, ambush, brace, sprint, repair aura, vision-port shot, APCR burst); statuses (blinded, smoke) | done (sim + data + bots, no UI; [as built](specs/crew_abilities.md#as-built)) |
| 2.5 | Sandbox view: loadout panel, arc preview + landing marker, Q/E HUD, level-up picks, blinded overlay, smoke clouds, model swaps gun / kit | done 2026-11-30 (sandbox-view: loadout panel in start panel + pause menu, variant models, m4_75 model in the duel, Q/E HUD, overlays, crew panel; landing ring vs cursor left open B060; [controls_camera as built](specs/controls_camera.md#as-built), APPROVALS A10). A10 feedback, screen half done 2026-11-30 (feedback-view: forward marker, hit numbers + log, ALT cards, smaller reticle, spread-preview variants, fog of war; APPROVALS A11) |
| 2.6 | Bots: arc aiming, abilities, crew builds; batches stock vs elite, L/24 arc vs L/48 flat, front vs side kit; plus the 2.2 balance batches a-d (parity after the armour blend + face multiplier, stock vs elite, arc vs flat style, pen-spread knob on the B027 cliff, movement spread) and the L/24 stock gun weakness (B058) | behaviour done 2026-11-30 (sandbox-bots: cover by reload fraction, hull-down hold, arc lobs, push, ability rules, arena walls; [as built](specs/ai_and_balance.md#as-built)); balance batches after David plays |
| 2.7 | David plays the sandbox | done for now (2026-11-30: "feels much better now"; A2-A16 approved for now; balance waits until all tier 0-2 tanks are in, [ADR 0026 amendment](decisions/0026-roster-families-configurations.md#amendment-2026-11-30-david-tiers-0-2-content-round)) |

Note (2026-11-30, feedback-sim, David's sandbox feedback A10): face bonus only below 45 deg impact, steeper partial curve (chip 0.03), pen spread +-10 % on, 105 howitzers fire HE, Pz IV long 75 = L/48 only, hull hit volume follows the glacis ([ADR 0030](decisions/0030-sloped-hull-hit-volume.md)); [tank_combat as built](specs/tank_combat.md#as-built). Balance stays in 2.6.

Note (2026-11-30, damage-curve, [ADR 0032](decisions/0032-readable-damage-curve-no-hull-down.md)): readable piecewise-linear damage curve (chip 0.10), HE floor 30 %, hull-down removed (low walls block movement only; bots cover behind houses); functional, balance stays in 2.6 (B100). -> David tries it (A16).

**Exit**: every gun, kit and ability feels distinct and fun in the duel; arcing over cover works and reads.

## Phase 2b: fights at team size (current, [ADR 0043](decisions/0043-small-fights-first-fight-fits-the-screen.md))

David played the first 5v5 (2026-12-01) and found it bad; Phase 3 is parked until a small team fight is fun. One step per
play check.

| # | Item | State |
|---|------|-------|
| 2b.1 | 60 fps in a full match (profile, fix sim / bot / view cost) | done (perf-60fps 2026-12-02: 3440x1440 average 88-117 fps in every case to minute 15, skirmish 3v3 1 % low >= 89; late-match 1 % low 44-46 in 3v3 / 5v5 lane matches is B208; [results](reviews/perf_60fps_2026-12-02/README.md)) |
| 2b.2 | Skirmish mode 2v2 / 3v3 without waves on a small map; engagement-range presets so the fight fits the screen; wrecks do not stop shells, waves cannot push tanks, no trucks | done 2026-12-01 (A31 pending) |
| 2b.3 | Readability: threat cue, always-on info plates, third-person camera check (1.8) | done, waits on David (A29) |
| 2b.3b | HUD polish ([ADR 0044](decisions/0044-hud-themes-map-table-and-faction.md)): themes Map table (E) and Faction (F German / Allied) switchable in the Esc menu, regrouped layout (tank cluster, top strip + one message slot, feed above the minimap, Alt-only hit log, 16:9 frame on ultrawide); shop gets the skin only | done, waits on David (A32) |
| 2b.4 | David plays 2v2, then 3v3 | done (2026-12-01 / 02: skirmish "promising" (A31), 3v3 match with light waves "feels good again" (A33)) |
| 2b.5 | One small wave; then gold and shop; then bigger teams (each with a play check). Built at the short scale ([ADR 0045](decisions/0045-short-range-is-the-game-scale-flat-penetration.md)): 3v3 match on lanes_01 with light waves, gold and shop, spawn protection | done 2026-12-02, waves David's play check (A33) |
| 2b.6 | HUD round 2 ([ADR 0048](decisions/0048-hud-round-2-minimal-plates-alt-overlay-leashed-aim.md)): `hud-round2` (HP bars, Alt overlay, bottom cluster, reload ring, Faction polish, hit cue) and `aim-creeps-crew` (aim leash, wave units pass tanks, crew picks on C) | done: aim-creeps-crew 2026-12-02 (A34 pending), hud-round2 2026-12-03 (A36 pending) |

**Exit**: David wants to replay a 3v3 skirmish; he knows what to shoot and what to angle.

## Phase 3: match loop vs AI (parked 2026-12-01 as a 5v5; back in play as a 3v3 at the short scale, see Phase 2b and [STATUS](STATUS.md#backlog-suggested-order-after-his-answers))

Spec: [progression](specs/progression.md), [ai_and_balance](specs/ai_and_balance.md).

| # | Item | State |
|---|------|-------|
| 3.1 | Match map `lanes_01` (5v5, [ADR 0029](decisions/0029-maps-by-team-size.md), [proposal](proposals/map_lanes_01.md)): main lane + flank route, heights, depots, HQs with bunkers (greybox) | done for the match core (2026-12-01, match-core: Mode Match on lanes_01 - waves, depots capture / heal, AT bunkers, HQ gated by its depot, YOU WIN / LOSE, respawn; [ADR 0034](decisions/0034-match-units-in-the-sim.md), [as built](specs/progression.md#as-built), A18 pending); gold / shop / match bots next; **lanes_02** (two parallel lanes, the Mode Match default, ADR 0029 amendment 2026-12-01, A30 pending) |
| 3.1b | Large map `front_01` (8v8-10v10, [proposal](proposals/map_sizes.md)): 3 lanes, river crossings, 6 depots, supply / repair / observation objectives | doing (greybox map built for a look: lanes, river, cliffs / canyons, all objectives placed, repair yard heals; match loop pending) |
| 3.2 | Waves (armoured car, MG half-track, AT half-track, supply truck) with a simple brain | done, first guess (2026-12-01, match-core: `data/units/`, `data/rules/match.json`, wave brain in `sim/ai/wave_brain.gd`, the eight [vehicle models](specs/art_style.md#wave-units-2026-11-30) in game; not balanced, no later-war time bands yet, B110-B111) |
| 3.3 | Gold, bounty, assists, depot income, crew XP in matches, respawn | done (respawn: match-core; gold, bounty, assists, depot / passive income, wave and capture XP: match-economy 2026-12-01, [ADR 0036](decisions/0036-match-economy-and-shop.md), A20 pending; not tuned) |
| 3.4 | Shop: buy any unlocked tank (skip tiers), team role caps, upgrades, items | done (match-economy 2026-12-01: HQ shop B, tanks grid with lock reasons, upgrades, repair kit and binoculars, keys 1-4; owned tanks stay usable, no refunds; A20 pending) |
| 3.5 | Support role: builds (AT emplacement, sandbags, tank traps), repair aura ([ADR 0022](decisions/0022-support-role-builds.md)) | todo |
| 3.6 | Content tiers 0-2 per [ROSTER_PROPOSAL](ROSTER_PROPOSAL.md), data + models: Pz II, Stuart (T0); Pz III, StuG III, Crusader, Matilda (T1); Jagdpanzer IV, Brummbär, M10, Luchs, Churchill, Chaffee (T2). Greybox first, magazine guns for 20 mm / twin .50; engineers, M32, Scorpion wait for 3.5; no T40/M9, Jumbo, Firefly, M36 this round ([ADR 0026 amendment](decisions/0026-roster-families-configurations.md#amendment-2026-11-30-david-tiers-0-2-content-round)) | doing (data + greyboxes done 2026-12-01: all 12 families / their configurations playable in the sandbox, magazine guns ([ADR 0033](decisions/0033-magazine-guns.md)), Smoke Shell E, A17; models t0 done 2026-12-01: Pz II Ausf. F + M5A1 Stuart with designed 37 mm / twin .50 variants, in game, A21; models t1 done 2026-12-01: Pz III Ausf. L, StuG III Ausf. G, Matilda II, Crusader III with their gun variants and Schürzen kits, in game, A22; tier 0-1 data fit 2026-12-01: hit boxes / muzzles follow the models, barrel per configuration (B105); models t2: Jagdpanzer IV, Brummbär, M10 done 2026-12-01 as family variant parts (ADR 0038), M24 Chaffee, Churchill VII / VIII, Luchs (designed 5 cm turret), all in game, hit boxes fitted, A23; family split done 2026-12-01: Jagdpanzer IV, Brummbär, M10 are tanks of their own, ADR 0026 amendment) |
| 3.7 | Match bots (tank buys, upgrades, lanes, depots, builds), 2v2 / 3v3 | done (2026-12-01, match-bots: 5v5 / 3v3 / 1v1 with MatchBots, [ADR 0041](decisions/0041-match-bots.md), A24 pending; matches stall at the centre and rarely end, design levers open, B159; support builds wait for 3.5); match-pacing (2026-12-01, [ADR 0042](decisions/0042-match-pacing-respawn-super-waves-fountain.md), A26 pending): respawn growth, super waves, HQ fountain, bots heal at the fountain; 10 / 12 bot matches end by HQ kill |
| 3.8 | `tools/batch.sh match`; balance pass incl. elite tier N vs stock tier N+1 (after all tier 0-2 tanks are in and the first match runs) | tool done (2026-12-01, match-bots: `tools/batch.sh match`, `--jobs`, `match-summary`); balance pass todo (match stall fixed by match-pacing: 10 / 12 end; next: early snowball B172, Allies side B160); 2026-12-03 `batch-tools`: duel `--jitter` / `--pairs`, result by face, match XP / time per family and tier, gold by source and unspent per minute; Allied side lead = numbers (B274, [report](reviews/germany_never_wins_2026-12-03/README.md)) |
| 3.9 | Decide the asymmetry model ([ADR 0009](decisions/0009-sides-allies-vs-germany.md), Q1) | todo |
| 3.10 | Progression overhaul ([ADR 0050](decisions/0050-progression-overhaul.md), [spec](specs/progression_overhaul.md#build-order)): step 0 `batch-tools` (+ why Germany never wins); step 1 in sub-steps `pin-tests`, `tu-schema`, `tu-sim`, `tu-view-bots`, `tu-content`; step 2 `ricochet-chance`; step 3 `match-items`; step 4 `balance-overhaul` (when David asks). No new models: stand-ins | doing (2026-12-03: `batch-tools` done: batch tools for the balance targets, Germany never wins = numbers ([report](reviews/germany_never_wins_2026-12-03/README.md), [as built](specs/progression_overhaul.md#step-0-batch-tools-2026-12-03)); `pin-tests` done: rule tests on the frozen `tests/fixtures/data_snapshot/`, [as built](specs/progression_overhaul.md#step-10-pin-tests-2026-12-03); `tu-schema` done: keys, validator, converter, [as built](specs/progression_overhaul.md#step-1a-tu-schema-2026-12-03); `timers-off` done (an early piece of `tu-content`): no tier timers in live data, A41, [as built](specs/progression_overhaul.md#tier-timers-off-in-live-data-timers-off-2026-12-03); `tu-sim` done: tank XP, upgrades with XP + fee, hull steps, rounds, sell tank in the sim (live data unchanged), [as built](specs/progression_overhaul.md#steps-1b-1d-tu-sim-2026-12-03); step 3 `match-items` done (moved forward): stat items, recipes, levels, Spall liners I-III, 6 slots, shop Items tab, HUD, bots, A43, [as built](specs/progression_overhaul.md#step-3-match-items-sim-2026-12-03); the ricochet items follow with `ricochet-chance`; `tu-flip` done (= `tu-view-bots` + `tu-content`): live data on the upgrade trees and draft numbers, shop Upgrades tree, sell tank, bots buy upgrades, sandbox / batch hull and round loadouts, A44, [as built](specs/progression_overhaul.md#steps-1e-1h-tu-flip-data-flip-shop-tree-bots-loadouts-2026-12-03); step 1 done; step 2 `ricochet-chance` done: flat front bounce chance by class, shown at the reticle / Alt plates / cluster, weighed by the bots, Brace +25 points, the four ricochet items, A45, [as built](specs/progression_overhaul.md#step-2-ricochet-chance-2026-12-03); next: `arty-match`, the old-path cleanup, `balance-overhaul`) |
| 3.11 | Artillery mode ([ADR 0051](decisions/0051-artillery-mode-on-howitzer-tanks.md), [spec](specs/artillery.md#build-order)): `arty-core` (Deploy on the Brummbär: deployed gun, high arc, splash, reveal, camera), then `arty-match` (the other four howitzer tanks, bot reactions) | done (2026-12-04: `arty-core` A40, `arty-match` A46 pending) |
| 3.12 | `lanes_02` (parallel lanes) is the Mode Match default again (David 2026-12-03, [ADR 0029 amendment](decisions/0029-maps-by-team-size.md)) | done (2026-12-03: first in `duel.json` `maps`; 3v3 bot smoke on lanes_02 runs 5 min clean) |
| 3.13 | David's play feedback 2026-12-03 ([ADR 0052](decisions/0052-face-damage-reduction-item-depots-super-wave-paint.md)), task `feedback-1203`: gold popup outline stays after the fade (bug), damage by face 100 / 120 / 150 %, depots do not heal (only the HQ), super wave units by paint instead of the yellow ring; the damage-reduction item (10 / 20 / 30 %) comes with 3.10 step 3 | done 2026-12-03 (A39 pending; the item with 3.10) |
| 3.14 | David's play feedback 2026-12-03, second round ([ADR 0055](decisions/0055-heal-point-behind-hq-kick-from-tanks-lanes-rework.md)): task `hit-kick` (camera kick only for hits from enemy tanks); task `lanes-rework`: proposal with plans for the parallel-lanes map (bigger, bending lanes, more routes, heal point behind the HQ, no purposeless low obstacles, nicer look), David picks, then build | doing (2026-12-03: `hit-kick` done; `lanes-rework` [proposal](proposals/map_lanes_rework.md) done, waits for David's pick (A42); then build: `lanes03-map`, `heal-point`, `lanes03-bots`) |
| 3.15 | Tier timers off in live data ahead of the data flip (David: "timer for buying tank is still there"), task `timers-off` | doing |
| 3.16 | Spread preview: band only, the reticle readout stays always on (David 2026-12-03, corrected the same day: tasks `spread-band`, `readout-back`; [ADR 0048 amendment](decisions/0048-hud-round-2-minimal-plates-alt-overlay-leashed-aim.md)) | done |
| 3.17 | Map `lanes_03` = option A of the lanes rework (David 2026-12-03: "I need to see it first"; [ADR 0055](decisions/0055-heal-point-behind-hq-kick-from-tanks-lanes-rework.md), [proposal](proposals/map_lanes_rework.md)), task `lanes03`: the map from the generator (fair skeleton + per-side detail), the heal point behind the HQ in the sim, bots on it (lane split B275, stuck checks), world-kit look | done 2026-12-04 (A47 pending: David plays it; leftovers B301, B307-B311) |
| 3.18 | David 2026-12-04: task `feedback-1204` (cursor readout as three rows pen / damage / bounce, [ADR 0048 amendment](decisions/0048-hud-round-2-minimal-plates-alt-overlay-leashed-aim.md); own shot sounds for the 20 mm and 37 mm class: the autocannon shot he approved in the audio session was never on main); task `cleanup-old-paths` (kits, engines, gold gun lines, tier timer code, old Brace path, the tests tagged `retires with`, the old data snapshot); `feedback-1204` done 2026-12-04 (A48 pending, notes on A14 / A36); `cleanup-old-paths` done 2026-12-04 (refactor, nothing to play: [as built](specs/progression_overhaul.md#cleanup-of-the-old-paths-cleanup-old-paths-2026-12-04), new rule-test snapshot at 62d5982, B314-B317) | done |
| 3.19 | Match UI redesign ([ADR 0058](decisions/0058-match-ui-side-drawer-shop-dock-hud.md), task `shop-redesign` step 2): (a) the shop as a right-hand drawer that opens anywhere, view-only away from the HQ, refusals explained (B288) - landed 2026-12-06; (b) the HUD as a bottom-left dock (bottom centre free, items on the left edge, HQ plates in the top corners) - landed 2026-12-07; (c) a compact item-bonus block on Alt at the left edge above the item rail - landed 2026-12-07; (d) the HUD at the real screen corners by default on ultrawide (width setting `edges`, 16:9 frame kept as an option; David 2026-12-08) - landed 2026-12-08 | done |
| 3.20 | lanes_03 v2 (David's proposal answers 2026-12-07/08, [ADR 0062](decisions/0062-front-line-pillboxes-structure-scaling-lanes03-v2.md), [proposal](proposals/map_lanes_03_v2.md)), task `lanes03-v2-proposal`: the v2 map as `lanes_03` and the Match default, forest blocks and 2 x 2 m trees, front line of pillboxes locking the depots, `tank_damage_mult`, structure scaling, bot group siege, forest / lock / step view. Merged 2026-12-09 for David's playtest (A55); **bot matches don't end yet** (interim tuning; rule change A-E open in [STATUS](STATUS.md#maps-the-other-agent), B345-B351) | merged, tuning open |
| 3.21 | Wave roles ([ADR 0063](decisions/0063-wave-roles-siege-autocannons.md), task `wave-roles`): fast car, autocannon half-track, light and rocket siege, identical numbers per slot, siege reach with team vision, splash + bonus vs structures, `tools/batch.sh waves`, balancer pass, stand-in models; models after David's play check | stand-ins done, David plays (A57); models done 2026-12-10 (task `wave-models`, David chose models before his check), pending David (A60) |
| 3.22 | lanes_03 island villages + destructible scenery (David's play feedback 2026-12-13, [ADR 0068](decisions/0068-destructible-scenery-villages-lanes03.md), [spec](specs/destructible_scenery.md)), task `island-villages`: centre opened, two village clusters, breakable lone trees / wall spans / houses (direct hits, tree contact) | merged to main 2026-12-15 for David's performance test (round 2: roads, villages with the kit, route-drive acceptance); taste sign-off open (A66) |
| 3.22b | Village kit r2 (David 2026-12-14, [ADR 0069](decisions/0069-village-kit-r2-broken-state-convention.md)), task `village-kit-r2`: own Normandy houses, barns, walls, fences, yard props with gable-end broken states and a view-only manifest; wiring (view + lanes_03 layout) by the layout team | kit built (task `village-kit-r2`) and integrated in lanes_03 by `island-villages`, merged 2026-12-15 (A67) |
| 3.22c | lanes_03 round 3 (David "ok go" 2026-12-15, [ADR 0070](decisions/0070-crushing-forest-trees-town-lanes03.md), [spec](specs/destructible_scenery.md#round-3-2026-12-15-crushing-forests-as-trees-animated-destruction-town)), task `island-town-crushing`: forests as individual destructible trees, crushing by hull weight and impact speed (dozer blade item), animated destruction with sounds, a central town with a market square (town kit `vt_*`) | merged to main 2026-12-16 at David's request (A68, taste sign-off open) |

**Exit**: a 15-20 min match vs bots that David wants to replay.

## Phase 4: all tiers, call-ins, spotting

| # | Item | State |
|---|------|-------|
| 4.1 | Content tiers 3-5 (Tiger I, Panther, Comet, Pershing, M36, Tiger II, IS-2, Jagdtiger, ...) | doing: **tier 3 first round done 2026-12-03** (task tier3-tanks: Tiger I, Panther, Jagdpanther, Comet, Pershing, M36 Jackson; one gun each, data + models + baked textures; David's look A37 pending, balance pass not yet); tier 3 extras (Panther 105, Tiger breakthrough, Pershing engineer, Bergepanther, Avenger) and tiers 4-5 later |
| 4.2 | Spotting / fog of war decision (Q3) | todo |
| 4.3 | Call-ins: artillery, airstrike, AT-plane overwatch; AA emplacement and flak support ([spec](specs/call_ins.md)) | todo |
| 4.4 | Bots use call-ins; balance batches per role, side and tier; ~40 min matches | todo |

**Exit**: every role has a reason to be picked; no side above 55-60 % in bot batches; 40-min matches hold.

## Phase 5: art pass (world, effects, sound)

Tank models are made with each content item (ADR 0017); this phase is the world and the polish.

| # | Item | State |
|---|------|-------|
| 5.1 | Tank builder (spec -> glb) and the first 2 finished tanks; David approves the quality bar | doing (2026-11-30: A4 / A6 / A7 approved for now; realism pass on pz4g / m4_75 done 2026-12-01 (shapes, shared surface shader ADR 0035, B053 / B054 fixed; A19 changes); baked textures on pz4g / m4_75 done 2026-12-01 (texture bake post-process, [ADR 0039](decisions/0039-baked-tank-textures.md), A25 pending; rollout to the other tanks after David's pick); texture rollout 2026-12-02/03 (task texture-rollout): all 11 families baked, A35 pending; Pz IV H rejected by David; Pz IV G reference-driven model `pz4g`: A4 changes done 2026-11-30 (flat turret front, edge highlights, light recipe), pending David's final look, [ADR 0017](decisions/0017-reference-driven-tank-models.md); generalise the builder for M4 / Tiger after approval; 2026-12-02 model-guides: [MODEL_GUIDE](process/MODEL_GUIDE.md) + texture / critic guides and a model brief template, with tooling proposals (P1-P7, not decided) in MODEL_GUIDE section 8; `pz4g` in the duel since 2026-11-30 via `data/view/models.json`, A5) |
| 5.2 | Wave vehicles, emplacements, planes from the builder | doing (2026-12-03, map-assets: the 8 wave vehicles and 4 structures have the baked painted / weathered look with neutral team plates; pending David A38; 2026-12-10 wave-models: 8 more wave units of ADR 0063, A60 approved 2026-12-13; planes not started) |
| 5.3 | Terrain, houses, walls, hedges, trees in the same style; source or reuse credited CC0 Poly Haven textures from hotf as needed | done, pending David A38 (2026-12-03, map-assets: textured ground from the map data, water, procedural cliffs, 28-prop world kit with baked atlases on every map, HQ model; [as built](specs/art_style.md#world-kit-2026-12-02); leftovers B258-B265); 2026-12-08 look-cliffs-ground: weathered cliffs + HD ground / worn roads the default on every map (A53 approved), splat baked per map (ADR 0060) |
| 5.4 | Effects, lighting, grading, sound pass using the greybox set as a starting point | doing (first piece 2026-11-30, `pz4g-in-game`: art_style scene light in `data/view/world.json` `light` (sun, sky ambient, AgX, SSAO, camera-following shadows), soft round particle puffs, dust trail, model motion; pending David A5; 2026-12-01 tank-texture-look: a light test (sun 2.1 / ambient 0.42 / exposure 0.95) gave no gain for the tank look, light unchanged; 2026-12-06 `ai-sound-set`: first sound piece, an opt-in AI-generated sound set (profile `ai` / `ai_alt`, per-calibre gun shots 37 / 50 / 75 / 88 / 128, AI engines, tank destroyed, ricochet; [ADR 0059](decisions/0059-opt-in-audio-profiles.md), [assets/audio](../assets/audio/README.md#ai-sound-set-2026-12-06)), default bank unchanged, pending David A52; 2026-12-06 `audio-levels`: volume sliders Master / Guns / Engines / Impacts in Esc -> Settings (buses + Master limiter), AI guns +9 dB, AI engines -6..-8 dB, `ai_alt` = AI idle 6100 + alt drive 6702, engine load from pivot turning; 2026-12-08 `crew-voices`: own-crew voice lines, Esc -> Settings -> Sound -> Crew voices (Ours intercom default / radio; RO2 / War Thunder reference sets local only), Voice slider, [ADR 0061](decisions/0061-crew-voices-local-reference-sets.md), pending David A54; 2026-12-10 `shadow-speckle`: sun shadow PCSS -> PCF (angular 0, blur 0.5), fixes the shadow dither B121 / B352 / B365, pending David A59) |

**Exit**: screenshots that look intentional; every model from one pipeline.

## Phase 6: LAN

| # | Item | State |
|---|------|-------|
| 6.1 | Host-authoritative ENet: commands up, snapshots down, local prediction for own tank | todo |
| 6.2 | LAN lobby (host / join), teams, bots fill seats | todo |
| 6.3 | LAN test 2 PCs, 2v2 + bots | todo |

**Exit**: a LAN game without rubber-banding; then a LAN party.

## Later / ideas

Modular progression experiment ([ADR 0064](decisions/0064-modular-progression-playground.md), [spec](specs/modular_progression.md)):
**Phase A garage done 2026-12-13** (standalone playground, [as built](specs/modular_garage.md#phase-a-modular-progression-playground-as-built), David plays: A61); **gun families follow-up 2026-12-14** (autocannon on the light turret only, howitzer on heavy turret / casemate only, medium turret carries all three conventional guns; experimental, A62); **one starter per slot + live T0-T3 component art 2026-12-14** ([ADR 0065](decisions/0065-modular-visual-progression.md), [as built](specs/modular_garage.md#single-starter-and-live-component-art-2026-12-14), A63; T4-T5 art deferred); **T1-T3 garage art complete 2026-12-15** ([ADR 0067](decisions/0067-garage-only-game-design-models.md): 15 garage-only game-design models fill all 22 placeholders, cosmetic kits drawn, A65); **T4 garage art complete 2026-12-17** ([ADR 0071](decisions/0071-garage-t4-game-design-models.md): 10 garage-only game-design models fill all 26 T4 slots, A69); **T5 garage art complete 2026-12-22** ([ADR 0073](decisions/0073-garage-t5-game-design-models.md): 10 garage-only models on looks David picked next to real photos fill all 26 T5 slots, no placeholder left in T0-T5, A72);
phases B-F wait on his play check.

More maps (Italy, east, Normandy), track hits, more call-ins, artillery SPGs, depot shops, ranked bots. Inbox:
[IDEAS.md](IDEAS.md).

Artillery SPG models (David 2026-12-09, model only, [ADR 0051](decisions/0051-artillery-mode-on-howitzer-tanks.md)):
Wespe done 2026-12-09 ([design/models/wespe](models/wespe/README.md), pending David A56), M7 Priest done 2026-12-10
([design/models/m7_priest](models/m7_priest/README.md), A58 changes built 2026-12-10, re-look pending); data, sim and game
integration of SPG tanks is a later task David starts.

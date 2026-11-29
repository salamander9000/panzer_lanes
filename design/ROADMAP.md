# Roadmap

Phases end with David playing; the exit is **fun**, not finished. Item states: `todo`, `doing`, `done`, `parked`.
Specs: [specs/README.md](specs/README.md).

## Phase 0: setup (current)

| # | Item | State |
|---|------|-------|
| 0.1 | Docs, ADRs, specs, agent config (this commit) | done |
| 0.2 | Godot 4.7 project (`project.godot`, Forward+), folders per [architecture](specs/architecture.md#folders), GUT vendored in `addons/gut/` (copy from `/data/hotf/addons/gut/`) | done |
| 0.3 | Tools: `validate_data.sh` (+ `.gd`), `test.sh`, `worktree.sh` (`pl-` prefix, `/data/worktrees`), `shot.sh`, `play.sh`, `batch.sh` skeleton; adapt from hotf's | done |
| 0.4 | `DataDB` loading `data/` with validation of required keys; first rules files | done |
| 0.5 | Source and prepare a credited CC0 / CC BY [greybox audio set](../assets/audio/README.md): guns, impacts, explosion and engine loops. Poly Haven textures moved to 4.3 | done |

## Phase 1: greybox tank duel vs AI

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
| 1.8 | Camera test: third person once; David picks control scheme | todo |

**Exit**: David vs bot is fun with boxes; angling visibly matters; driving "down the screen" isn't confusing.

Note (2026-11-29): [ADR 0015](decisions/0015-hull-is-the-main-target.md) (hull is the main target) is built; angling
now shows in the batches, but same-tier Pz IV vs M4 is 81-85 % and the arena favours one seat
([hull-target batch](reviews/2026-11-29_hull_target_batch/README.md), B020-B022).

Note (2026-11-29, 1.5 / 1.7 follow-up): [ADR 0016](decisions/0016-fair-view-vision-range.md) (fair view) is built:
sight 100 m in the sim, guns 110 m, bots fight at 40-70 m, the camera fits one world rectangle on every screen with
wide zoom, sight ring, edge arrows and a hit-direction arc; arena point-symmetric, M3 +12 % pen; Pz IV vs M4 now
50.5 % head-on / 55 % flank ([fair-view review](reviews/2026-11-29_fair_view/README.md)). -> David plays (A2).

## Phase 2: mini-MOBA vs AI

Spec: [progression](specs/progression.md), [ai_and_balance](specs/ai_and_balance.md#match-brain-phase-2-3-draft).

| # | Item | State |
|---|------|-------|
| 2.1 | Match map: lane + flank route, depots, HQs with defences (greybox) | todo |
| 2.2 | Waves (armoured car, half-track, towed AT gun) with a simple brain | todo |
| 2.3 | Gold, bounty, assists, depot income, respawn | todo |
| 2.4 | Shop: tier up, modules, 4 inventory slots, first items (smoke, repair kit, binoculars) | todo |
| 2.5 | 2 roles (medium, TD) x 2 tiers per side (data + models): Pz IV G, Panther G, StuG III G, Jagdpanzer IV; M4 (75), M4A3 (76) W, M10, M36 | todo |
| 2.6 | Match bots (lanes, shop builds, depots), 2v2 / 3v3 | todo |
| 2.7 | `tools/batch.sh match`; balance pass | todo |
| 2.8 | Decide the asymmetry model ([ADR 0009](decisions/0009-sides-allies-vs-germany.md)) | todo |

**Exit**: a 15-20 min match vs bots that David wants to replay.

## Phase 3: roles, tiers, call-ins

| # | Item | State |
|---|------|-------|
| 3.1 | All 4 roles x 3 tiers per side, modules per tank, item list | todo |
| 3.2 | Spotting (and whether fog is in) | todo |
| 3.3 | Call-ins: artillery, airstrike, AT-plane overwatch; roof armour; AA item ([spec](specs/call_ins.md)) | todo |
| 3.4 | Bots use builds and call-ins; balance batches per role and side | todo |

**Exit**: every role has a reason to be picked; no side above 55-60 % in bot batches.

## Phase 4: art pass

| # | Item | State |
|---|------|-------|
| 4.1 | Tank builder (spec -> glb) and the first 2 finished tanks; David approves the quality bar | doing (Pz IV H rejected by David; Pz IV G reference-driven model `pz4g`: A4 changes done 2026-11-30 (flat turret front, edge highlights, light recipe), pending David's final look, [ADR 0017](decisions/0017-reference-driven-tank-models.md); generalise the builder for M4 / Tiger after approval; `pz4g` in the duel since 2026-11-30 via `data/view/models.json`, A5) |
| 4.2 | All tanks, wave vehicles, planes from the builder | todo |
| 4.3 | Terrain, houses, walls, hedges, trees in the same style; source or reuse credited CC0 Poly Haven textures from hotf as needed | todo |
| 4.4 | Effects, lighting, grading, sound pass using the greybox set as a starting point | doing (first piece 2026-11-30, `pz4g-in-game`: art_style scene light in `data/view/world.json` `light` (sun, sky ambient, AgX, SSAO, camera-following shadows), soft round particle puffs, dust trail, model motion; pending David A5) |

**Exit**: screenshots that look intentional; every model from one pipeline.

## Phase 5: LAN

| # | Item | State |
|---|------|-------|
| 5.1 | Host-authoritative ENet: commands up, snapshots down, local prediction for own tank | todo |
| 5.2 | LAN lobby (host / join), teams, bots fill seats | todo |
| 5.3 | LAN test 2 PCs, 2v2 + bots | todo |

**Exit**: a LAN game without rubber-banding; then a LAN party.

## Later / ideas

Longer matches (~40 min, 4-5 tiers), support role (artillery SPGs, flak), more maps (Italy, east, Normandy), track
hits, more call-ins, ranked bots. Inbox: [IDEAS.md](IDEAS.md).

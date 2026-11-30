# Status

Where the project stands (updated 2026-11-30, architect handover). New architect session: read this, then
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

**Phase 2: tier 2 tank sandbox.** Items 2.1-2.6 are built (2.6 is behaviour only); 2.7 "David plays" is under way. He
plays and sends feedback, and the architect turns it into ADR amendments and tasks. Phase 3 (match loop) is specced;
the maps are built as greybox for a look. ([ROADMAP](ROADMAP.md).)

## What exists (on main)

| Area | State | Where |
|------|-------|-------|
| Design | GDD, 32 ADRs, 8 specs (architecture, tank_combat, controls_camera, ai_and_balance, progression, crew_abilities, call_ins, art_style), proposals in `design/proposals/` (abilities / upgrades, maps) | `design/` |
| Sim | deterministic 30 Hz command sim. Core rules: ballistic 3D shells (arcs per gun), one armour set per tank, sloped hull hit volume, damage curve 100/90/80/70 % + chip 10 % ([ADR 0032](decisions/0032-readable-damage-curve-no-hull-down.md)), HE floor 30 %, face multiplier by angle, pen spread ±10 %. Also: sight 100 m + fog, abilities / statuses / crew, families and configurations, loadouts, map terrain (water, cliffs, objectives). No hull-down. | `sim/`, [tank_combat as built](specs/tank_combat.md#as-built), [architecture as built](specs/architecture.md#as-built) |
| Bots | duel bots (easy / normal / hard): cover behind high obstacles by reload fraction, arc lobs, abilities, push vs a passive player, line sidestep. No match brain yet. | `sim/ai/`, [ai_and_balance as built](specs/ai_and_balance.md#as-built) |
| Game | the duel / sandbox scene: loadout panel; maps duel_arena, front_01, lanes_01; opponent none / still / bot. Fair-view camera with wide zoom, fog, edge arrows. HUD: aim line + spread preview (Line + % / Band, colour = predicted pen result), hit numbers + log, ALT stat cards, Q/E HUD, F3 bot debug, F4 hit boxes, minimap (M). Models per loadout, scene light, audio. | `game/`, `data/view/`, [controls_camera as built](specs/controls_camera.md#as-built) |
| Data | tanks pz4g and m4_75 (families with 3 configurations each), plus pz4h and tiger1 (not in the roster); guns, kits, engines, rosters 0-5 (only pz4g / m4_75 built), abilities, crew, ai, maps, rules | `data/`, [data/README](../data/README.md) |
| Art | own Blender builders, reference-driven (blueprint planes, fresh critics; [ADR 0017](decisions/0017-reference-driven-tank-models.md)): Pz IV G + M4A1 with upgrade variants, 4 structures, 8 wave vehicles; audio set (CC0 / CC BY) | `assets/`, [art_style as built](specs/art_style.md#as-built) |
| Tools | validate_data, test (~1000 GUT tests), check_doc_links, worktree, shot, play (Steam entry "Panzer Lanes (dev)"), batch (duel, `--map`, loadouts, abilities, crew), maps generator `tools/maps/gen_maps.py` | `tools/` |

## Open: waiting on David

- **A16:** the damage curve + no hull-down. Duels got slow (median ~88 s, bots in cover 40-55 %) and Pz IV long 75 vs
  M4 75 is now 3 / 16 (B100): a balance pass is likely next once he has played.
- **A15:** the sandbox bots; is "pop out, shoot, duck" fun (B098)?
- **A14:** the spread preview colours (Line + % / Band, warm-white obstruction ring).
- **A10:** the sandbox: his feedback round 1 is done (ADR 0032, the spread preview, the screen feedback tasks). The
  camera still feels strange to him; he is getting used to it, so don't change it unasked.
- **Older pending looks:**
  - A2: the duel vs bot;
  - A4 / A5: the Pz IV G final look and the scene light;
  - A7: the upgrade variants;
  - A8: ballistics;
  - A9: structures.
- **Answered or approved:** A6 (M4), A12 (maps first look; maps parked: "need a lot more work later"), A13 (wave
  units: "good enough for now").
- **Open questions:** [QUESTIONS](QUESTIONS.md) Q1 asymmetry, Q3 fog / spotting (fog now exists as a view of the sight
  rule).

## Likely next tasks (architect's view)

1. **Balance pass** for the tier 2 sandbox (balancer + data), after David's A16 play: TTK back into 15-40 s, bots
   less hide-y, Pz IV vs M4 configurations, the elite vs stock targets ([progression](specs/progression.md#upgrades-inside-a-tank)).
   Includes the 2.6 balance part (B058 leftovers, B100).
2. **Phase 3 match loop**: waves with the wave models and a wave brain, gold / XP, shop with caps, depots and HQ,
   the match bot on lanes_01 first ([progression](specs/progression.md), [ROADMAP](ROADMAP.md) 3.x).
3. **Content tiers 0-2** (Pz II, Stuart, Pz III, StuG, Crusader, Matilda, conversions) once the match loop exists.

## Not ours / leave alone

**Another session** (David with a different agent) works in parallel. These are not the architect's:
- **Uncommitted edits in `/data/panzer_lanes`:** folder naming "topic first, date last" in `design/process/ASSETS.md`
  and `AGENTS.md`, plus `.opencode/agents/*` and `review/README.md`. Don't commit or revert them; ask David.
- **Its worktrees:** `pl-audio-research-gpt`, `pl-audio-trial-gpt`, `pl-roster-proposal`.
- **Waiting on those edits:** `artist.md`, `orchestrator.md` and `AGENTS.md` still describe `artist` as the model
  builder and don't name `modeller` / `critic`. Once the other session's edits are committed: take the model rules
  out of `artist.md`, add the two agents to the orchestrator's delegation list, to the `gpt-` list in
  `tools/sync_agent_twins.sh` and to the team and MCP lines in `AGENTS.md`. Until then, name the agents in the brief.

## Process notes for the next architect

- **One task = one orchestrator brief** ([BRIEF_TEMPLATE](process/BRIEF_TEMPLATE.md)) in its own worktree. Parallel
  tasks are split by folder; tell each one which files the others own.
- **Numbering:** BUGS ids, ADR numbers and APPROVALS ids collide when tasks run in parallel. Tell orchestrators to take
  the next free number at rebase and to commit only their own row in `review/README.md`.
- **Rate limits** (Anthropic / GPT) happen. A blocked task keeps its worktree, and you resume it via its session.
- **Architect's own commits:** doc-only commits in `/data/panzer_lanes` (ADRs, GDD, specs, STATUS, APPROVALS) on
  `main`, with explicit paths.

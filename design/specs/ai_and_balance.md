# AI and balance tests

- Status: built for the duel (Phase 1, roadmap 1.6-1.7); draft for matches (Phase 2-3)
- Decisions: [ADR 0011](../decisions/0011-vs-ai-first-lan-later.md), [0002](../decisions/0002-deterministic-command-sim.md)

## Bot rules

- Lives in `sim/ai/`, deterministic (match rng), produces the same `TankCommand`s as the player.
- Sees what a player would see: positions of tanks in line of sight (later: spotted), its own state. No reading
  hidden state (later fog of war).
- Reaction delay and aim error from a **difficulty** profile in `data/ai/difficulty.json` (`easy`, `normal`, `hard`):
  reaction ticks, aim error deg, lead accuracy, angling skill, retreat threshold.

## Duel brain (Phase 1)

Utility-style, a few behaviours scored each N ticks:

1. **Engage**: keep the front toward the main threat; at `hard`, angle the hull to the best angle for its armour vs
   the enemy gun (search a few headings, pick the one with the lowest damage expectation from the armour model, but
   never show the side beyond `max_angle`). Fire when the predicted hit (with lead) is on the target and the
   expected result is not a ricochet.
2. **Flank**: when the enemy front is too strong (expected result chip/ricochet), drive to reach its side or rear,
   using obstacles.
3. **Take cover / hull-down**: move behind a low wall facing the enemy when reloading or damaged.
4. **Retreat**: below HP threshold, back off keeping the front toward the enemy.

The armour model functions (`armour.gd`) are reused by the bot to evaluate angles and shots; no separate guesswork.

## Match brain (Phase 2-3, draft)

Lane choice, follow waves, retreat to depot to heal, shop builds per role (data: `data/ai/builds.json`), tier up
when gold and clock allow, capture depots, focus fire, call-ins at clustered or slow targets, AA when planes come.
Teammate bots respond to simple pings from the player (later).

## Batch tool

`tools/batch.sh` -> `tools/batch.gd` (headless). Modes:

```bash
tools/batch.sh duel --a pz4h --b m4_75 --runs 200 --seed 1 --start headon|flank|random --level normal
tools/batch.sh match --runs 20 --seed 1 --roster mirror|sides --bots 3v3     # Phase 2
```

Output: one JSON line per run + a summary table (stdout), written to `out/batch/<timestamp>.jsonl` (git-ignored).

### Duel metrics

- win rate per tank and start, median time to kill (TTK) and p25/p75
- shots per kill, hit rate, results share: pen / partial / chip / ricochet, hits by part and face
- mean impact angle on front hits (does angling happen?)
- draws (timeout)
- ticks per simulated second (performance)

### Match metrics (Phase 2+)

Win rate per side and roster, match length, gold curve per player, tier-up times, kills by role, depot holding
time, snowball (gold lead at 10 min -> win %), call-in use and damage.

## Balance targets (first)

- Head-on duel between same-tier mediums: 40-60 % either way, TTK 15-40 s.
- Same-tier medium flanking a heavy from the side: the medium wins clearly more often than head-on.
- Cross-tier 1v1 duels (e.g. M4 vs Tiger) are **not tuned** until Phase 2-3 progression (tier-ups, modules, gun
  upgrades), David 2026-11-29 ([ADR 0015](../decisions/0015-hull-is-the-main-target.md)). Batches still report them.
- Angling matters: hull hits are the majority of hits between good bots, and the mean impact angle on front hits rises
  with bot angling skill.
- Ricochets 10-25 % of hits between good bots; chip hits rare (< 15 %).
- Mirror matches: side win rate 45-55 %; sides matches: 40-60 %.

## Determinism check

`tools/batch.sh duel --runs 3 --seed 7` twice gives byte-identical JSON lines.

## As built

### Duel bot (roadmap 1.6, `sim/ai/`)

```gdscript
var bot := DuelBot.new(db, match, seat_id, "normal")   # "easy" | "normal" | "hard"; bad level/seat -> bot.errors, neutral commands
var cmd: TankCommand = bot.command_for_tick(match)     # once per tick, BEFORE match.step({seat_id: cmd, ...})
```

- Debug / metrics fields: `last_behaviour` (`engage|flank|cover|retreat|search`), `behaviour_ticks`, `shots_commanded`,
  `fire_block` (why it is not firing), `aim_point`, `target_id`, `angle_offset`, `profile`, `stuck_events()`.
- Files: `duel_bot.gd` (brain), `bot_profile.gd` (typed level + `brain` block, s -> ticks, deg -> rad), `bot_track.gd`
  (what it knows of one enemy), `bot_los.gd` (LOS, low-cover replica), `bot_nav.gd` (obstacle margins, one detour
  around the first blocking obstacle, probe rays), `bot_driver.gd` (steering, reverse-with-front-to-enemy, whiskers,
  stuck detector).
- **Determinism**: own `RandomNumberGenerator` seeded from `match.seed_value` + seat; drawn only for aim error and
  stuck escapes. Both bots compute from the same pre-step state.
- **Perception**: LOS = segments from its pivot to the enemy's pivot, centre and box corners, blocked by `high`
  obstacles and wrecks only (low walls never block sight). Sightings go into a ring buffer; the brain acts on the one
  from `reaction_ticks` ago; velocity from consecutive sightings; out of sight only "last seen" remains. It learns an
  enemy died only when it sees the wreck. Own state fully (incl. reload, bloom); enemy defs (tank type) are public.
- **Behaviours** (scored every `think_interval_ticks`, steered every tick): engage (front to the threat; heading search
  with `Armour.expected*`, blended by `angling_skill`, capped by `max_angle_deg`; the enemy gun is assumed to hit the
  hull centre (ADR 0015), so the angling search minimises the damage of that hull hit; the bot's own aim point is the
  enemy's hull centre, and when a low wall hides that hull it evaluates the turret instead, the same as the sim), flank (when the best expected damage fraction < `flank_trigger_frac`; goal point at
  the enemy's side relative to its hull), cover (behind a low wall within `low_cover_m`, when reload >=
  `cover_reload_min_s` or hp < `cover_hp_frac`), retreat (hp < `retreat_hp_frac`, reversing, front to the enemy),
  search (last seen, then a grid of search points). Fire only when loaded, turret within tolerance of the lead aim,
  bloom under `max_bloom_deg` (or patience ran out), line clear of high obstacles, and the expected result is not a ricochet or a pointless chip. A hull behind a low
  wall is not "blocked": the sim aims the shot at the turret then, and the bot evaluates the turret (it holds fire
  only if the turret line misses or the turret result is poor).
- **Data**: `data/ai/difficulty.json` (all `estimated`), keys in [data/README](../../data/README.md#aidifficultyjson).
  Levels easy / normal / hard: think 12 / 6 / 3 ticks, reaction 20 / 10 / 5, aim error 2.5 / 1.0 / 0.3 deg, lead
  0.3 / 0.75 / 1.0, angling 0 / 0.5 / 1.0, max angle 30 / 35 / 40, retreat 0.1 / 0.25 / 0.3, flank trigger 0 / 0.45 /
  0.4 (hard lowered from 0.5 with ADR 0015: the expected damage the bot compares is now that of the hull hit, which a
  sloped front plate drops below 0.5 at long range, so hard flanked from 120 m and lost to easy; `angle_samples` 8),
  cover reload 99 / 3.0 / 2.5 s; plus a shared `brain` block (steering, cover, stuck, aim). Structural consts
  left in code carry a `##` reason (`AMMO_KIND`, `COVER_RAY_M`, `PUSH_DEADBAND`, ...).
- Tried and reverted: an "orbit" flank goal (perpendicular to the enemy->bot line, committed side): more flank time,
  no more side hits, worse M4 vs Tiger results.
- Tests: `tests/sim/test_duel_bot.gd` (determinism, hidden enemy => no fire / no tracking, kill out of sight not known,
  fire only loaded + aimed, retreat threshold, angling beats square-on (and no angling when no angle helps), bad level, partial profile). Tests use the
  pinned profile in `tests/fixtures/data_valid/ai/difficulty.json`, not the live tuning.

### Batch tool (roadmap 1.7, `tools/batch.gd` + `tools/duel_batch.gd`)

```bash
tools/batch.sh duel --a <tank> --b <tank> [--runs 200] [--seed 1] [--start headon|flank|random] [--level normal]
    [--level-a L] [--level-b L] [--max-s 180] [--swap on|off] [--out path] [--print-lines]
```

- Run i uses seed `S + i`, map `duel_arena`. `--swap on` (default): odd runs put tank b in seat 0, because the map's
  starts are not symmetric; metrics are per tank plus a "seat 0 wins" line. A run ends on a kill (`kill`, both dead
  the same tick = `mutual`) or at `--max-s` (`timeout`, draw, `ttk_s` null). Exit 1 on bad usage (incl. `--runs 0`,
  unknown tank / level), `match` mode exits 2 (Phase 2).
- Output `out/batch/<YYYYmmdd-HHMMSS>_duel_<a>_<b>.jsonl` (or `--out`), one line per run, sorted keys, 3-decimal
  floats, no timing fields: `run, seed, start, tank_a, tank_b, level_a, level_b, seat_of_a, winner (a|b|draw),
  end_reason, ttk_s, a: {...}, b: {...}`; per tank: `shots, hits, kills, results {pen, partial, chip, ricochet},
  hits_by {<part>_<face>: n}` (hits **dealt**), `front_hits, front_impact_deg_sum, hit_range_sum, damage_dealt,
  hp_left, behaviour {shares of alive ticks}, low_cover` (own shells stopped by low cover), `stuck, stuck_at [[x, z]]`;
  ADR 0015 additions: `hull_front_hits, hull_front_impact_deg_sum`, `over` (own shells that passed over a tank, from
  the `over` field of the shell events), `unsnapped` (own shots with `aim_target` -1 while the enemy lived).
  The bot commands the *lead* point, which on a fast crosser can lie farther than `shells.aim_snap_m` from the hull
  centre; such a shot gets `default_aim_height_m` instead of the hull-centre height (the rule is unchanged, the batch
  summary counts these shots).
- Summary on stdout: draws, TTK median / p25 / p75, seat-0 win rate, per tank wins, hit rate, shots per kill, result
  shares, faces, mean front impact angle, hull vs turret share of hits dealt, mean impact angle on hull front hits,
  shells passed over a tank and unsnapped shots (count and % of shots), mean hit range, behaviour shares; per-start table for `random`; perf
  (wall s, ticks per wall second, ~4000-5000) only here.
- Determinism: `--runs 3 --seed 7` twice => `cmp`-identical files (tested in `tests/unit/test_batch.gd` and by hand).

### First batch (2026-11-29)

Numbers and proposals: [first duel batch](../reviews/2026-11-28_first_duel_batch/README.md). In short: Pz IV vs M4
head-on 52.5 / 47.5 % (TTK 26.6 s) on target; ladder hard > normal > easy holds (77 %, 96 %); ricochets 2-7 % (target
10-25 %) and front impact angles 2-4 deg, because frontal shots that cross the turret width hit the turret (75-90 %
of hits are `turret_front`), so hull angling and flanking barely matter; M4 vs Tiger 0 % head-on and flank (flank
target not met); map seat bias ~56-60 % for seat 0 in head-on. **B2 applied** (2026-11-29, `bot-wiring`): `wall_mid`
removed from `duel_arena.json` (measured seat 0 head-on 71.5 -> 47 %). The bot is wired into the duel scene as seat 1
([controls_camera as built](controls_camera.md#as-built)).

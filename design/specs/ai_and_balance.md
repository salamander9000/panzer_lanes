# AI and balance tests

- Status: built for the duel (Phase 1, roadmap 1.6-1.7); the match brain is built (roadmap 3.7, [Match brain as built](#match-brain-37-sim)), its tuning is open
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
3. **Take cover**: move behind a high obstacle (house, cliff) when reloading or damaged (hull-down removed, [ADR 0032](../decisions/0032-readable-damage-curve-no-hull-down.md)).
4. **Retreat**: below HP threshold, back off keeping the front toward the enemy.

The armour model functions (`armour.gd`) are reused by the bot to evaluate angles and shots; no separate guesswork.

## Match brain (Phase 2-3, draft)

Lane choice, follow waves, retreat to the HQ to heal, shop builds per role (data: `data/ai/builds.json`), tier up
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

- Debug / metrics fields: `last_behaviour` (`engage|flank|cover|hull_down|push|retreat|search`; the last two since 2.6), `behaviour_ticks`, `shots_commanded`, `cover_entries`, `arc_shots_over_cover`,
  `fire_block` (why it is not firing), `aim_point`, `target_id`, `angle_offset`, `profile`, `stuck_events()`.
- Files: `duel_bot.gd` (brain), `bot_profile.gd` (typed level + `brain` block, s -> ticks, deg -> rad), `bot_track.gd`
  (what it knows of one enemy), `bot_los.gd` (LOS, low-cover replica), `bot_nav.gd` (obstacle margins, one detour
  around the first blocking obstacle, probe rays), `bot_driver.gd` (steering, reverse-with-front-to-enemy, whiskers,
  stuck detector).
- **Determinism**: own `RandomNumberGenerator` seeded from `match.seed_value` + seat; drawn only for aim error and
  stuck escapes. Both bots compute from the same pre-step state.
- **Perception** (ADR 0016): an enemy is seen only through `Vision.can_see` ([architecture](architecture.md#sight-adr-0016)):
  within the tank's `vision_m` (100 m) and in line of sight from the pivot to the enemy's pivot, centre or a box corner,
  blocked by `high` obstacles only (low walls and, since David 2026-12-01, wrecks never block sight). Sightings go into a ring buffer; the brain acts on the one
  from `reaction_ticks` ago; velocity from consecutive sightings; out of sight only "last seen" remains. It learns an
  enemy died only when it sees the wreck. Own state fully (incl. reload, bloom); enemy defs (tank type) are public.
- **Behaviours** (scored every `think_interval_ticks`, steered every tick): engage (front to the threat; heading search
  with `Armour.expected*`, blended by `angling_skill`, capped by `max_angle_deg`; the enemy gun is assumed to hit the
  hull centre (ADR 0015), so the angling search minimises the damage of that hull hit; the bot's own aim point is the
  enemy's hull centre, and when a low wall hides that hull it evaluates the turret instead, the same as the sim), flank (P4, see below; goal on the circle round the enemy), cover (behind a low wall within `low_cover_m`, when the share of the gun's own reload left is above `cover_reload_frac` or hp < `cover_hp_frac`; *the first version used `cover_reload_min_s` seconds: superseded by [Sandbox bots (2.6)](#sandbox-bots-26-behaviour)*), retreat (hp < `retreat_hp_frac`, reversing, front to the enemy),
  search (last seen, then a grid of search points). Fire only when loaded, turret within tolerance of the lead aim,
  bloom under `max_bloom_deg` (or patience ran out), the predicted shell path not blocked (see "Bot arc aiming" below), and the expected result is not a ricochet or a pointless chip. A hull behind a low
  wall is not "blocked": the sim aims the shot at the turret then, and the bot evaluates the turret (it holds fire
  only if the turret line misses or the turret result is poor).
- **Data**: `data/ai/difficulty.json` (all `estimated`), keys in [data/README](../../data/README.md#aidifficultyjson).
  Levels easy / normal / hard: think 12 / 6 / 3 ticks, reaction 20 / 10 / 5, aim error 2.5 / 1.0 / 0.3 deg, lead
  0.3 / 0.75 / 1.0, `max_bloom_deg` 3.0 / 1.2 / 0.9 (hard 0.7 -> 0.9: at 0.7 hard waited for the bloom to settle and fired less than
  normal, the Pz IV G mirror ladder inverted), angling 0 / 0.5 / 1.0, max angle 30 / 35 / 40, retreat 0.1 / 0.25 / 0.3, `engage_range_m`
  52 / 55 / 65 (ADR 0016, was 70 / 85 / 85), `fire_range_m` 60 / 90 / 90, `flank_trigger_frac` 0 / 0.9 / 0.9 (P4, below), cover on hp < 0 / 0.5 / 0.5 and while at least
  99 / 4.0 / 4.0 s of reload are left (*superseded in 2.6: `cover_reload_frac` 99 / 0.6 / 0.6 of the gun's own reload*; easy never; see "Hull-down (ADR 0018)"); `hull_down_engage_mult` 1.0 / 0.7 / 0.6; `angle_samples` 8; plus a shared
  `brain` block (steering, cover, stuck, aim). Structural consts left in code carry a `##` reason (`AMMO_KIND`,
  `COVER_RAY_M`, `PUSH_DEADBAND`, ...).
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
  unknown tank / level). *(`match` mode: [Match batch](#match-batch-38-tool-half-toolsmatch_batchgd), since match-bots.)*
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

**Batch tools round (task `batch-tools`, 2026-12-03): start jitter, mirrored pairs, result by face.** Baseline finding: 35 of 49 pairings ended 0-2 % or
98-100 %, the seat decided close duels ([progression baseline](../reviews/progression_baseline_2026-12-03/README.md)). New duel options (all default off = the
old lines and summary, nothing in `sim/` changes unless they are on):

- `--jitter off|on|M,DEG` (`on` = 8 m, 20 deg, `DuelBatch.DEFAULT_JITTER_M` / `_DEG`): sim hook `MatchSetup.start_jitter_m`, `start_jitter_deg`,
  `start_jitter_seed` -> `Match.jitter_starts` moves **every start place** of the scenario (one offset per entry of the map file, in file order, so a place
  gets the same offset whichever tank stands there): position uniform within +-M in x and z, heading within +-DEG. A spot within 5 m of an obstacle / water
  box or the map edge, or within 9 m of an earlier jittered place, is drawn again (8 tries, then the place keeps its map position; safe for the 1v1 starts
  `headon`, `flank`, `mid_duel`, `bridge_duel`, not meant for the `hq` multi-tank starts). The draws come from a local generator seeded with
  `start_jitter_seed`, **not** `state.rng`: with the hook off (both 0, the default) nothing is drawn or changed, so every test, seed and pinned hash stays valid,
  and with it on the match's own random sequence is the same as without. `Match.check_setup` refuses negative / non-finite values. Lines get `jitter [m, deg]`,
  `start_a` / `start_b` (`[x, z, heading_deg]`, one decimal, where each tank was placed). The jitter seed is a fixed mix of the run's seed (`DuelBatch.jitter_seed_of`: `seed * 1000003 + 7741`), so the layout does not follow the match rng's own seed; a pair shares it.
- `--pairs on`: runs 2k and 2k + 1 share the seed `S + k` (match seed, jitter seed, `random` scenario), hence the same layout; tank a is in seat 0 / team 0 in the
  even run and in seat 1 / team 1 in the odd one (pairs imply `--swap on`). Lines get `pair` (k). Summary: `pairs: N complete: a won both, b won both, split (the same
  seat won both), not decided`.
- Summary for every duel batch: `a win share of the decided runs` with a Wilson 95 % interval, `seat 0 wins` (the share of decided runs won from seat 0 = `seat0_wins_frac`,
  0.5 = no seat bias). The same numbers are written to `<lines name>.summary.json` (`DuelBatch.summarise`: `a_wins, b_wins, draws, timeouts, mutual, decided, a_share,
  a_share_ci95, seat0_wins, seat0_decided (= decided), seat0_wins_frac, pairs {complete, a_both, b_both, split, drawn}`).
- Per tank (hits it **dealt**): `results_by_face` (`<part>_<face>`, the keys of `hits_by` -> `{pen, partial, chip, ricochet}`), `ricochet_by_cause` (cause -> count;
  the `cause` field of the `shell_hit` event when it has one, else `geometric`; **the event has no `cause` today**, the task `ricochet-chance` is to add it). The summary prints a
  table per tank (rows by hits, then the causes).
- Sanity (2026-12-03, `pz4g` mirror, 100 runs, `--jitter on`): a 45 % of runs (49.5 % of the 91 decided, 95 % 39-60 %), seat 0 54.9 % of decided, 9 mutual kills, 0 time-outs;
  `--swap off`: a 54.9 % (45-65 %); `--pairs on`: 47 of 50 pairs **split, the same seat won both**: with identical tanks the layout and the shared seed decide, not the tank
  (so across pairs the seats balance, 53 %). `m4_75` vs `pz4h` with jitter and pairs: m4 won both in 46 of 50 pairs (96 %), pz4h never: jitter does not turn a data-decided duel into a coin flip.

### First batch (2026-11-29)

Numbers and proposals: [first duel batch](../reviews/2026-11-28_first_duel_batch/README.md). In short: Pz IV vs M4
head-on 52.5 / 47.5 % (TTK 26.6 s) on target; ladder hard > normal > easy holds (77 %, 96 %); ricochets 2-7 % (target
10-25 %) and front impact angles 2-4 deg, because frontal shots that cross the turret width hit the turret (75-90 %
of hits are `turret_front`), so hull angling and flanking barely matter; M4 vs Tiger 0 % head-on and flank (flank
target not met); map seat bias ~56-60 % for seat 0 in head-on. **B2 applied** (2026-11-29, `bot-wiring`): `wall_mid`
removed from `duel_arena.json` (measured seat 0 head-on 71.5 -> 47 %). The bot is wired into the duel scene as seat 1
([controls_camera as built](controls_camera.md#as-built)).

### Fair view (ADR 0016, bot half, `fair-view`)

- **Sight**: `DuelBot._observe` asks `Vision.can_see(state, seat, enemy)`; the private LOS copy is deleted. The bot fires
  only when `visible_delayed and visible_now` (tests: an enemy 130 m away in a clear line, and one 90 m away behind a
  house, are never fired at over 120-150 ticks and `fire_block` is `no_target` / `hidden`; in sight it engages). The bot
  does not get hit events, so it does not turn toward an unseen shooter (the ADR's hit-direction hint is for the HUD).
- **Search**: still toward the enemy start, then the grid; a headon duel starts 120 m apart and the tanks see each other
  after 2.1 s (batch `first_sight_s`). When it loses the enemy it drives toward the last sighting only as far as
  `engage_range_m * approach_stop_frac` from it (closer than that: looks elsewhere), so it does not drive onto the spot
  and brawl at point blank round a house.
- **Ranges** (data): guns `max_range_m` 110; `engage_range_m` 52 / 55 / 65; `levels.*.fire_range_m` 60 / 90 / 90 (below); `retreat_safe_m` 140 -> 110 (beyond sight);
  `flank_radius_m` 40 -> 55 (the flank circle is the fight band). Reviewed and left: `cover_search_m` 40,
  `cover_trigger_range_mult` 1.5 (cover considered inside 68 / 82 / 98 m), `idle_aim_m` 60, `retreat_step_m` 40,
  `search_reach_m` 12, `search_grid_div` 6.
- **P4 flank rule**: the bot flanks (score `flank_score` > engage) when `flank_trigger_frac > 0` and the shot from here at
  the enemy's facing armour is **not a penetration** with an expected damage share below the trigger, **and** the enemy gun
  does at least `brain.flank_deficit_frac` (0.15) more expected damage to its hull than it does to his (it is losing the
  exchange), **and** the flank position (`flank_goal`, 120 deg off the enemy's heading at 55 m) gives a penetration or
  `brain.flank_gain_frac` (0.25) more. Once a flank is under way it is carried on (not re-judged every think) until the
  shot from here penetrates, the shot's damage share passes `flank_trigger_frac * flank_release_mult`, or the flank goal
  is reached (`arrive_m`); test: the better position stops being better mid-flank, the bot keeps flanking. The flank is driven round the enemy on the 55 m circle in steps of
  `brain.flank_step_deg` (45), not straight at the point (a straight flank passes the enemy at point blank). Only normal
  and hard flank. The deficit clause is an addition to P4: without it the M4 mirror (partial hit both ways) flanked
  48 % of the time, showed its side to the standing easy bot and lost 72 % to it (ladder inverted). Tests: M4-like bot
  vs a thicker front -> flank; vs a side it can penetrate -> engage; even exchange -> no flank; no better flank position
  -> no flank; easy never flanks; flank keeps a fighting distance.
- **Cover for reload removed** (superseded by "Hull-down (ADR 0018)" below, which turns it on again with a near-wall search) (data: `cover_reload_min_s` normal 3.0 -> 99, hard 2.5 -> 99; hp-based cover stays): with
  the symmetric map (below) both seats have a wall near the fight, and hiding behind it every reload cost the normal and
  hard bots (hull-down shows a turret no better than the hull, review finding 3 / P7): hard beat easy only 52 % (was 100 %). Without it
  the ladder is hard > normal > easy again (60 duels each, seed 3001, M4 mirror: hard beat normal 100 %, normal beat easy
  97 %, hard beat easy 100 %). Revisit with P7.
- **Nav fix** (`BotNav.detour`): the detour corner is now chosen so that the way on from it is clear too; before, a bot
  that was sent round a house reached the near corner, found the house still in the way and circled there forever (two
  bots in the first batch idled for 150 s behind `house_w`).
- **Map** `duel_arena`: point-symmetric (every obstacle has a twin at `(-x, -z)`), `house_w` moved from (-8, 5) to
  (-13, 5) so the centre houses leave a 14 m gap, `house_ne` replaced by `barn_n` (mirror of `barn_s`), `flank` start of
  team 0 (-20, 55) -> (-12, 55) (the new `wall_sw2` stands at (-25, 55)). M4 mirror `--swap off`, headon, 40 runs: seat 0
  57 % (was 88 %).
- **Batch**: new per-run `first_sight_s` (first tick either tank sees the other by `Vision`, null if never) and per tank
  `shot_dist_sum` (m to the enemy when it fires, summed), `shots_near` / `shots_band` / `shots_far` (shots below 40 m, 40-70 m, above 70 m) and `shots_unseen` (shots with the target not in the shooter's
  sight, must be 0 for bots); the summary prints `first sight s` median / p25 / p75, the mean distance of shots and the
  unseen count. Old fields unchanged.
- **Numbers** (normal vs normal, final data: M3 +12 %, `fire_range_m` 60 / 90 / 90; full table in the
  [fair-view review](../reviews/2026-11-29_fair_view/README.md)): pz4h vs m4_75 head-on (200, seed 1) pz4h 50.5 %, TTK
  22.5 s, first sight 2.1 s, shots 0 / 83 / 17 % below 40 / 40-70 / above 70 m; flank (200, seed 1001) pz4h 55 %, no
  timeouts; M4 mirror `--swap off` (100, seed 6001) seat 0 50 % of decided, 34 mutual kills; ladder hard > normal 97.5 %,
  normal > easy 100 %; 0 shots at an unseen target. With a 70 m cap head-on was 25 % (80: 33 %, 90: 52 %, no cap 43 %):
  the Pz IV's edge is its pen at 70-90 m, the M4's at 40-60 m.
- **Fire range cap**: `levels.*.fire_range_m` (easy 60, normal 90, hard 90) is the farthest a bot fires at, in both the
  engage path and the approach path (`stop_to_fire` stands and shoots only inside it); the effective range is
  `min(gun max_range_m * fire_range_frac, fire_range_m)`. The first playtest saw a normal bot fire at 88 m and 70 m while
  closing in. Tests: no shot at 85 m with a 70 m cap (`fire_block` `range`), and an approach where every shot is within
  the cap.
- **Back-off** (`brain.min_range_frac` 0.7): while standing, a visible enemy closer than `min_range_frac * engage_range_m`
  (36 / 39 / 46 m) makes the bot reverse with its front to the enemy toward the stand-off point (balancer fix B); 0 turns it
  off (the fixture profile). Test: reverses inside the minimum range, holds with 0.
- **Sight is symmetric** ([tank_combat as built](tank_combat.md#fair-view-adr-0016-sim-half)): the bots and the view see
  each other or neither does; `DuelBot` takes its high-obstacle list from `Vision.high_polys` and uses
  `Vision.segment_blocked` (`BotLos.segment_blocked` stays as a pass-through for the tests).
- **P2** (data, balancer batch 2026-11-29): `m3_75` `ammo.ap.pen_mm` +12 % (92 / 84 / 76 / 69 / 62), now an `estimated`
  gameplay value (see the gun's note); the only step that gave Pz IV vs M4 head-on 42 % and flank 55 %.

### Hull-down (ADR 0018, `view-fairness`, sim / bot half)

*Hull-down and low-wall cover were removed by [ADR 0032](../decisions/0032-readable-damage-curve-no-hull-down.md): see [Bots without hull-down](#bots-without-hull-down-adr-0032-2026-11-30).*

- **Expected damage = damage x hit chance.** `DuelBot._evaluate` returns `{dmg (expected), hit_dmg, chance, result, part,
  hull_down}`: `hit_dmg` is the damage of one hit, `chance` is `ShellAim.hit_chance` ([tank_combat as
  built](tank_combat.md#sim-roadmap-11-13)), `dmg = hit_dmg x chance`. A hull-down enemy (the low wall hides its hull, so the
  turret is evaluated) is a small target: the chance falls with distance and dispersion. **Like with like:** the fire gate
  (`min_fire_dmg_frac`), `_best_frac` and the flank gain compare **per-hit** damage (`hit_dmg`), as the enemy's damage on me
  (`damage_at_offset`) is per hit too; the low chance against a hull-down enemy is handled by its own rule
  (`hull_down_flank_chance`, below) and never stops a shot (a first version gated on `dmg` and held fire at range).
  The angling search stays on pure armour numbers (`with_chance` false). Shot distances use `TankState.muzzle()` like the sim.
- **Against a hull-down enemy**: (1) it stands closer: `levels.*.hull_down_engage_mult` (1.0 / 0.7 / 0.6) scales the fighting
  distance (approach stop, stand-off, back-off band), easy ignores it; (2) levels that flank (`flank_trigger_frac` > 0) take the
  flank behaviour (score `flank_score`) while the chance to hit it is below `brain.hull_down_flank_chance` (0.6), whether or
  not a flank position is a better armour shot: the point is to get round the wall.
- **Cover is back** (B032): the search for a wall to hide behind while reloading or damaged is limited to
  `brain.cover_seek_m` (20 m; the retreat keeps `cover_search_m` 40): in the first retuning the 40 m trip across the open
  cost more than the wall gave (234 ticks in the cover behaviour, never near the spot, 0 % of the time hull-down). Cover on
  reload while at least `cover_reload_min_s` (4.0 s at normal / hard, easy 99 = never; *superseded in 2.6 by `cover_reload_frac`*) is left, or hp below `cover_hp_frac`
  (0.5 / 0.5) with `cover_hp_score` 1.2 (above the engage score 1, so the hp trigger alone wins). Shorter reload thresholds
  (2.0 / 3.0 s) hid every reload and cost the ladder (hard vs easy fell to 40-80 %).
- **Metrics** (`tools/duel_batch.gd`, per tank): `shots_hd` (own shots at a hull-down target, `shot_fired.hull_down`),
  `hits_hd`, `hits_hd_turret`, `low_cover_hd` (walled), `over_hd` (flew over), `hull_down_share` (share of its alive ticks a
  wall hid its own hull from the enemy's pivot). The summary prints "vs hull-down targets: shots, hit rate, turret share of
  the hits, walled, flew over" and "own time hull-down".
- **Numbers** (fix round, 40-run batches, `--start random`, seed 1, normal unless stated; `shells.hull_down_vertical_mult` 3.0
  and hard `max_bloom_deg` 0.9 from the balancer): Pz IV G mirror hard vs normal 47.5 % (50.5 % at n = 100; was 23-40 %), M4
  mirror hard vs normal 80 % (balancer, n = 40: 72.5 %), normal vs easy 90-100 %; pz4g vs m4_75 head-on (40) 55 % (balancer
  n = 200: 51.0 %, TTK 22.5 s), flank (200) 53.3 %, M4 mirror `--swap off` (100) seat 0 60.3 % of decided. Hit rate against
  hull-down targets (own shots, flank start): 87.5 % at mult 2.0, 66-79 % at 3.0, 60 % at 4.0 (open about 91 %); in the M4
  hard vs normal batch 17 hull-down shots at 70.6 % and 11 at 54.5 %, 12-18 % of them walled, 18 % flew over. Own time
  hull-down 0-6 %.
- **Finding: in the duel arena the bots almost never get hull-down** (3-6 % of their time, a few shots per batch at hull-down
  targets). *(Fixed in 2.6, B050 / B058: see Sandbox bots.)* Reasons: the reload trigger (`cover_reload_min_s` 4.0) is longer than the 3.5-3.8 s reloads of the M4 / Pz IV G, so
  it never fires for them; the hp trigger (below 0.5) comes late, the fight is mostly over; and there is rarely a low wall within
  `cover_seek_m` (20 m) in the 40-70 m fight band. Needs a bot rule (hold a hull-down spot and fire from it; choose the
  fighting spot behind a wall) and / or more low walls in the middle of the map later; the hull-down numbers above are mostly
  for the player's side.
- Tests: `tests/sim/test_hull_down_spread.gd` (spread, borders, events, hit-chance helper, determinism),
  `tests/sim/test_duel_bot.gd` (profile keys, expected damage x chance, closing in, flanking, determinism),
  `tests/unit/test_batch.gd` (metrics).

### Ballistics and loadouts in the batch (2.2, `tools/batch.sh duel`)

New options: `--loadout-a gun=ID` / `--loadout-b ...` (later also `hull=`, `ammo=`, `full`; `kit=` / `engine=` are retired since
`cleanup-old-paths` and give a usage error; an id the tank does not have is a usage error, exit 1), `--pen-mult-b F` (scales tank b's gun penetration: the B027 cliff test,
e.g. 0.98 / 1 / 1.02), `--pen-spread F` / `--damage-spread F` (override `rules/armour.json pen_spread_frac` / `damage_spread_frac`,
0..1). pz4g without a loadout now has the stock L/24 HEAT gun: use `--loadout-a gun=kwk40_l48` for the old duel. The JSON line
carries `loadout_a` / `loadout_b` (the resolved ids), `pen_mult_b` and, when set, `pen_spread` / `damage_spread`. New per-tank
metrics: `roof_hits`, `over_obstacle_hits` (hits by shells that flew over an obstacle), `ground_misses` (shells that ended on the
ground); the summary prints them with their shares (`roof hits N (x % of hits), hits after flying over an obstacle ..., ground
misses ... (x % of shots)`) and a `loadouts:` line. Bots still aim as before (a flat aim point, the sim elevates the gun); they
reason with the gun's `default_ammo` (HEAT for the arcing guns) and the face multipliers (via `Armour.expected*`). The arc-aware
bot aim followed (next section).

**Upgrade-tree loadouts (`tu-flip`, 2026-12-03).** `--loadout-a` / `-b` also take `hull=ID` (a step of the tank's `hulls`; the tank has the plates, HP and mobility of
that step) and `ammo=ID` (a round of the fitted gun: its default round or one in the gun-line entry's `ammo`), both through `TankConfigs.LOADOUT_KEYS`. Two shorthands:
**`full`** = the tank fully upgraded: the last hull step + the line's upgrade gun (the configuration, or the gun-line entry, with `slot: "upgrade"`; none = the stock
gun) + the gun's default round (`TankConfigs.full_loadout`, expanded per tank by `DuelBatch.resolve_loadout`); explicit keys win (`full,ammo=apcr`, `full,hull=hull_2`),
and the full gun is dropped when an explicit `configuration` differs from the full one. **`fresh`** = no keys (as bought, same as leaving the option out). The JSON lines
carry the resolved loadout (`hull` / `ammo` empty = step 1 / default round).

### Bot arc aiming (2.2, ballistics part 2, `sim/ai/duel_bot.gd`)

- **Lead with the ballistic flight time**: the time to the lead point is `d / hspeed` with `d` the horizontal distance from the muzzle
  and `hspeed` from `Ballistics.launch` (the elevation through the aimed height of the believed target, turret centre when it is
  hull-down), iterated 3 times from the lead point as before. For a flat gun this is the old `distance / speed` to a few percent;
  an L/24 lob (110 m/s) needs a visibly bigger lead (test: 2x the 300 m/s gun at 90 m, and equal to speed x time of flight).
  The bot still commands a flat aim point (the lead point); the sim elevates the gun.
- **Blocked-path rule** (replaces the 2D "line clear of high obstacles" check): before firing the bot asks `ShotPreview.preview` with
  the world its team sees (`Vision.team_visible_enemies`; obstacles, allies and seen enemies, never a hidden tank; wrecks, allies and own structures do not stop a path) for the path
  the shell would fly now (present turret yaw, commanded aim point). `fire_block` `line`: an obstacle (also a low one: a 1 m wall
  stops a flat shot that is too low, a lob clears it); a wreck and an ally do not (a wreck blocks movement only since ADR 0043, no
  friendly fire since 2026-12-01, ADR 0034 amendment); the path ends more than `ballistics.path_margin_m` before the aim distance only on an obstacle; `short`: the shell comes down short (aim point beyond the gun's elevation limit or range). Both hold fire.
  Lobbing over houses at a spotted target is still task 2.6 (a seen target has a clear sight line, so it never needs it yet).
- Tests: `tests/sim/test_shot_preview.gd` (a lobbing bot over a 1 m wall lands on / next to the target; a flat gun does not fire into a 5 m
  low-class wall; a lobbing bot does not fire into a 30 m wall; out-of-reach target; lead).

### Bots use abilities and crew picks (2.4 part 3, `sim/ai/bot_abilities.gd`, `bot_builds.gd`)

- **Perception**: `DuelBot` reads `Vision.visible_enemies_for(state, seat)` (the team's union, minus what a blinded bot is too
  far to see) for its tracks and the shot preview; a dead enemy is noticed only while the bot's own sight reaches its wreck. Without
  blinding or smoke the batch output is byte-identical to before.
- **`DuelBot.use_abilities`** (default false): every think the bot asks `BotAbilities.choose` for "Q" then "E" (the first usable
  slot wins this tick); usable = `Abilities.refusal` is empty, so it never sends a refused request. The rule of an ability is
  `ai/abilities.json` `rules.<id>` = `{when, params}`; no rule = never. Conditions (the bot knows its own tank, the enemies it sees,
  its allies' health and its own hp drops; "enemy" = the nearest one seen, "in range" = within the bot's fire range):

  | `when` | holds when |
  |---|---|
  | `retreating` {hp_frac} | behaviour is `retreat`, or hp below `hp_frac` of max |
  | `withdrawing` {hp_frac, recent_s, min_goal_m} | (2.6) `retreating`, **or crossing open ground to a spot under fire**: behaviour `cover` / `hull_down` / `push`, the hull moves, at least `min_goal_m` still to go, and **under fire**: hit within `recent_s`, or an enemy in sight seen firing within `recent_s` (the flash proxy below). An enemy merely in range is not fire: a bot pushing a passive player pops no smoke (fix round) |
  | `hit_recently` {recent_s} | (2.6) its hp dropped within `recent_s` (an enemy in range alone is not enough) |
  | `holding_spot` | (2.6) stationary in behaviour `hull_down` or `cover` |
  | `taking_fire` {recent_s} | its hp dropped within `recent_s`, or an enemy in sight is within fire range |
  | `holding_still` | stationary ([`Abilities.is_stationary`]) and (no enemy in sight or behaviour `cover`) |
  | `allies_hurt` {missing_frac} | HP missing on living allies (itself included) within the ability's `radius_m` with a clear line >= `missing_frac` x its own max HP |
  | `after_turn` {turn_deg, window_s, reload_left_s} | net hull turn within `window_s` >= `turn_deg`, gun loaded within `reload_left_s`, enemy in range |
  | `front_shot` {reload_left_s, front_arc_deg} | enemy in range, gun loaded within `reload_left_s`, the bot is within `front_arc_deg` either side of the enemy's hull heading; since 2.6 also: the turret is on the aim point, the shot from here would be a `pen` / `partial` on the **front** face, and the enemy is neither blinded nor still immune to blinding (`immune_until`, which a player counts from the blinding he saw) |
  | `hvap_needed` {reload_left_s} | (2.6) a shot is ready, the gun has an `apcr` table, the normal round would not penetrate the face it hits (`Armour.expected_vs_tank`) and the apcr round would |
  | `precise_shot` {reload_left_s, min_range_m} | (2.6) a shot is ready and lined up, and the target is hull-down or at least `min_range_m` away |
  | `advancing` {reload_left_s} | (2.6) behaviour `push`, the hull moves, a shot is ready (the bot also caps its throttle to Steady Advance's `max_speed_frac` while it runs) |
  | `shot_ready` {reload_left_s} | enemy in range, gun loaded within `reload_left_s` |
  | `moving_shot` {reload_left_s} | `shot_ready` and the hull is not stationary |
  | `watching` | stationary and no enemy in sight |
  | `never` | never |

  The bot does not ask to fire while Sprint bars firing (`fire_block` `no_fire`). Crew picks: with an open offer
  (`tank.crew.offers`) the command carries `crew_pick` = the first offered skill in `ai/builds.json` `builds.<role>`, else the first
  offer (also with `use_abilities` off). `BotBuilds.build_ranks(db, role, picks)` fills a crew's ranks for `--crew-level`.
- **Batch**: `--abilities on|off` (bots use abilities and the sim allows them; default off = disabled), `--crew-level N` (1..10; both
  crews at level N with `N - 1` picks from the role's build), `--crew-xp on|off`. None given: the old output. Any given: the JSON
  lines gain `abilities`, `crew_level_opt`, `crew_xp` and per side `ability_uses`, `ability_refused`, `blinds_applied` (blinded
  applied by that side), `level_ups`, `picks`, `crew_level`, `crew_ranks`; the summary gains an `abilities ..., crew level ...` block
  with the same per side. E unlocks at crew level 3, so `--abilities on` alone only uses Q abilities.
- Tests: `tests/sim/test_bot_abilities.gd` (each condition true / false, choose order and usability, no requests with the switch
  off, no refusals over a duel, blinded bot loses a far target, crew pick preference, round-robin ranks and caps),
  `tests/unit/test_batch.gd` (option parsing, off = old lines, metrics, determinism, tally).

### Bots and the ricochet chance (progression overhaul step 2)

[Progression overhaul](progression_overhaul.md#bots) is the rule; as built in `sim/ai/`:

- **Scoring.** `DuelBot._evaluate` and `_with_lob` read `ricochet_chance` from `Armour.expected_vs_tank` / `expected` (the target's class, items and Brace) and set
  `hit_dmg = damage x (1 - ricochet_chance)`, `dmg = hit_dmg x chance`; the result dictionary also carries `ricochet_chance`. `result` is still the plate's geometric result.
  The fire gate (`min_fire_dmg_frac` / `he_min_fire_dmg_frac` x base damage), `_best_frac` (flank trigger) and the flank gain compare the weighted value; the enemy's damage on me
  (`damage_at_offset`, the angling search) is weighted by my chance (class, items, my Brace on `_self_ghost`).
- **Gate.** A predicted geometric `ricochet` is refused as before (`fire_block` `result`); a chance bounce is no refusal by itself, only the lower weighted damage against the gate. At
  the shipped gate (0.12) and the 0.45 cap nothing is refused by the chance alone. Wave-unit guns (`bot_unit_gun.gd`) score structures and units, which never bounce: unchanged.
- **What it sees.** The chance comes from the prediction functions, no rng. The visible enemy's Brace points are copied onto its ghost (`DuelBot._see_target_mods`, only while in sight; out of sight the last seen value stays).
- **`front_threat`** (`BotAbilities`, Brace): the nearest visible enemy in fire range, within `front_arc_deg` either side of the bot's own hull heading, and the bot hit within
  `recent_s` or an enemy in sight seen firing within `recent_s` (`Picture.ticks_since_flash`). Rule: `{"when": "front_threat", "recent_s": 2.0, "front_arc_deg": 35}` (estimated).
- **Off = unchanged.** Without the chance keys `hit_dmg` is multiplied by 1.0: both stagger hashes and `GOLDEN_SPREAD_ZERO_HASH` stay.
- Tests: `tests/sim/test_bot_ricochet_chance.gd` (value `damage x (1 - chance)`, the foe's Brace, the ghost, geometric still refused, the gate fires / refuses by weighted damage, the flank score, off = plain damage, `front_threat` in / out of the arc, range, recent flash / hit).

### Sandbox bots (2.6 behaviour)

*Hull-down and low-wall cover were removed by [ADR 0032](../decisions/0032-readable-damage-curve-no-hull-down.md): see [Bots without hull-down](#bots-without-hull-down-adr-0032-2026-11-30).*

Behaviour only, **no balancing** (`sim/ai/`, `data/ai/`; all values `estimated`; keys in [data/README](../../data/README.md#aidifficultyjson)).
Tests: `tests/sim/test_sandbox_bots.gd` (cover, hold, arcs, push, angling, determinism), `tests/sim/test_sandbox_bot_abilities.gd`
(the new `when`s), `tests/unit/test_batch.gd` (metrics, `--map`), `tests/unit/test_data_abilities.gd` (validator). The tests use the pinned
fixture profile (`hold_hp_frac` 99 and `passive_push_s` 0 there: the old tests see the old bot) and synthetic maps.

- **Cover by the share of the reload left (B058).** `levels.*.cover_reload_frac`: the bot looks for a low wall within `cover_seek_m` (20 m) while
  `reload_left_s / gun.reload_s` is **above** the value (normal / hard 0.6: right after a shot until 40 % of the reload has run; easy 99 = never).
  Every gun follows its own reload (the 7 s 105 and the 3.5 s M3 alike; *the old `cover_reload_min_s` seconds rule never fired for 3.5-3.8 s guns
  and half-fired for 5-7 s ones: superseded*). No wall in reach: it keeps engaging. The hp trigger (`cover_hp_frac`) is unchanged. New: once at
  the spot it **stays while the gun is still reloading** (more than `stop_to_fire_s` left) and goes out when nearly loaded; the cover and
  hold spots count as reached within `hold_arrive_m` (1 m, not `arrive_m` 3 m: the hull is hidden only on the spot). `cover_entries` counts
  the trips started because of the reload.
- **Hold a hull-down spot (B050), behaviour `hull_down`.** At hp >= `hold_hp_frac` (0.7; easy never) the bot searches (`hold_seek_m` 30 m,
  `_find_spot`, cached like the cover search) for a spot behind a low wall with: the distance to the enemy inside `hold_range_lo_mult` ..
  `hold_range_hi_mult` x the fighting distance (0.7 .. 1.3, the arc class band for a lobbing gun); the hull **hidden by the sim's own test
  `ShellAim.hull_down`** from the enemy's muzzle, its pivot and its pivot moved `hold_hide_margin_m` (1.5 m) to either side; the sight lines to
  the enemy and two parallel ones `hold_sight_margin_m` (2.5 m) aside clear of houses and wrecks (a marginal view loses the enemy at the first
  step: the bot would go searching); and **the gun reaches the enemy from there** (`ShotPreview.preview` on a view of just the two tanks, the
  map and the wrecks ends on the enemy: a flat gun behind a tall wall, or a house, does not qualify). It drives there (utility `hold_score` 1.3: above engage 1,
  below flank 1.5), faces the enemy and fights from it. Each think the spot is **re-judged** against where the enemy is believed to be
  now (no longer hidden, out of the band, no shot from it: engage; hp below `cover_hp_frac` 0.5: the usual cover / retreat rules; the entry needs
  `hold_hp_frac`, an entered hold is kept down to the cover fraction, so the label does not flicker between cover and hull-down while the hp sits
  in between). A bot in **cover that is loaded again, still hidden at a fighting distance with a shot from there**, is reported as `hull_down` from then on
  (same place, same fight; also at hp between the two fractions). Leaving it for a
  flank or a push blocks holding for `hold_cooldown_s` (10 s). The reload cover is not taken while a hold spot exists. The existing flank rule
  against a hull-down enemy keeps its higher score, so two holders do not sit forever (see the push).
- **Arcing guns** (muzzle speed <= `arc_gun_speed_mps` 150: the L/24 HEAT at 110 m/s, the 105 mm HE howitzers at 90; the class comes from
  `brain.arc_classes`, first by `max_speed_mps`: `howitzer` <= 100, `lob` <= 150). The aim point the bot commands only picks the target and the
  turret yaw: the sim's elevation comes from the distance to the intended target and the aimed height (turret centre when hull-down), so the
  bot **chooses where to stand and what to expect**, not an aim point:
  - `_shot_from(spot, heading, enemy)` flies the gun's real path (`ShotPreview.preview`, which is `Ballistics.fly`) from a hypothetical spot and
    reports whether it ends on the enemy, **which face** it enters (the sim's `Shells.tank_hit` on the last segment: `roof` / `front` / ...) and the
    impact angle. The bot's expected result for a lobbing gun uses that face and angle through `Armour.expected` (a roof hit = thin roof plate =
    a penetration; test: prediction face = the face of the real `shell_hit`). The fire gate (path blocked by a wall / house) is the old
    blocked-path rule; a 300 m/s flat shot from the same spot at the same wall holds fire (`line`), the lob flies over (test).
  - **Flanking (fix round).** Arcing guns **never take the hull-down flank** (the rule is for flat guns: a lob goes over the wall, and when no lob reaches
    the bot holds a wall spot, stands in its sweet spot or, against a passive enemy, pushes). The P4 flank rule judges an **HE** gun by its damage, not by
    penetration: HE does damage on a non-pen (a partial), so it only counts as "falls short" below `he_min_fire_dmg_frac`. The 20-run 105 batch (seed 11)
    had the 105 in `flank` 25 % of the time because every HE partial looked like a loss, and one run showed it spinning for over 60 s: the flank goal
    is the nearer of two side points and flipped between them (west / east, 100 m apart) as the enemy's heading wobbled, the bot turning back and forth with throttle 0
    (a goal 126 deg off the nose gives no throttle). A flank under way now **keeps its side** (`_flank_side`, reset when a flank starts). Tests: HE vs AP flank, arc
    vs a tall wall, the side commit. `arc_shots_over_cover` counts the shots commanded with a low wall across the flat line and the lob clear.
  - Distance: the class's `stand_m` (howitzer 48, lob 45 m) replaces the level's `engage_range_m` (no `hull_down_engage_mult`: the lob goes over the wall), it
    backs off inside `range_lo_m` (35 / 32); hold spots lie in `range_lo_m` .. `range_hi_m` (35-62 / 32-58). A spot from which the lob comes down on the roof counts
    `arc_roof_pref_m` (8 m) nearer when the nearest spot is picked.
  - **Not trading in the open**: when the bot's reload is above the enemy gun's x `arc_open_reload_factor` (1.3: the 5 s L/24 and 7 s 105
    against 3.5-3.8 s guns) it looks `arc_seek_mult` (1.5) x as far for a hold spot from which the lob reaches and scores holding it
    `arc_hold_score` 1.6 (above the flank): "go there first". No such spot: it engages as before.
  - **HE fire gate**: HE does splash damage on a non-penetration (about 0.1-0.4 of 200), so `he_min_fire_dmg_frac` (0.08) replaces
    `min_fire_dmg_frac` (0.12) for guns whose `default_ammo` is `he`; HE never ricochets. A flat AP shot at a 300 mm plate is still held (`result`); the same plate does not stop the HE (test).
  - **B026 (lead snapping): skipped.** The command is one point, and the snap radius `shells.aim_snap_m` (6 m) is smaller than the lead of a slow shell on
    a crossing target; clamping the lead would give up the lead to gain a hull-centre elevation that an unsnapped shot (distance to the lead point,
    default aim height) already has within decimetres. Measured in the 10-run sanity batches: 0-5 % `unsnapped` shots for the 105 and the L/24
    (the 25 % of B058 was before the hold / sweet-spot rules).
- **Abilities (B069)**: rules in `data/ai/abilities.json`; the new `when`s are in the table above. Sprint / Fighting Withdrawal / Smoke Screen
  / Smoke Dischargers: `withdrawing` (retreat, or crossing open ground to cover, a hold spot or a push under fire; never at first sight: a
  hit within 2 s, or an enemy in sight seen firing within 2 s, 15-18 m to go). Brace: `hit_recently` (2 s). Ambush: `holding_spot`.
  HVAP: `hvap_needed` (AP does not penetrate the face it would hit, the apcr does, by `Armour.expected_vs_tank` with `"apcr"`). Vision Port Shot:
  `front_shot` (lined up, frontal pen / partial, enemy not blinded / immune). Precision Shot: `precise_shot` (lined up, hull-down target or
  >= 55 m). Steady Advance: `advancing` (a push; the bot creeps while it runs). Stabilizer / Moving Fire: `moving_shot` unchanged. Quick Lay:
  `after_turn` unchanged (45 deg in 1.5 s, gun within 1 s of loaded: looked at, sane). Demolition Shot: `never`. `DuelBot` fills a
  `BotAbilities.Picture` each tick (goal distance, lined up, target distance, hull-down, shot result and face, apcr result).
- **Passive player (B014), behaviour `push`.** `_calm_ticks` counts ticks with an enemy in sight **within the fire range** (`_fire_range`: the gun's range
  x `fire_range_frac`, capped by the level's `fire_range_m`; an enemy sighted from afar on a big map is not a standoff) in which nobody fired; no enemy in
  sight at all resets it. Damage taken resets it; so does the **flash proxy**: the `reload_left_s` of an enemy in sight rising. The reload is hidden state; the proxy stands in for
  the visible muzzle flash (nothing else of the enemy's gun is read), and the news reaches the brain `reaction_ticks` later (`_flash_queue`), the same
  delay the sightings have. The `withdrawing` ability condition reads the same delayed flash. After `passive_push_s` (normal 12 s, hard 8 s, easy 0 = never) at
  hp >= `cover_hp_frac` the bot pushes (utility `push_score` 1.4, below the flank; it also ends a hold): to a hull-down spot nearer the enemy by `push_gain_m` (10 m) within
  `push_seek_m` (40 m) if there is one, else to `push_range_mult` (0.6) x the fighting distance (the class's near limit for an arc gun), the hull
  angled as in an engage. The enemy shooting again resets the timer and the bot is back in the normal fight.
- **Metrics** (`tools/batch.sh duel`, per tank, old fields unchanged): `cover_entries`, `arc_shots_over_cover`, behaviour shares now also
  `hull_down` and `push`, plus the existing `hull_down_share`, `roof_hits`, `over_obstacle_hits`, `stuck`, ability uses (`--abilities on`). The summary prints
  "cover entries on reload ..., arc shots over cover ...". New batch options **`--map ID`** and **`--start NAME`** (any start of the map,
  `random` = one of its starts): `front_01` / `bridge_duel`, `lanes_01` / `mid_duel`; the JSON line gets `map` only when `--map` is given.
- **Bigger maps**: `BotNav` already treats water as an obstacle (cliffs are `high` obstacles); no sim change was needed. 3-4 run batches of
  pz4g vs m4_75 and the 105 vs the L/48 on `front_01` / `bridge_duel` and `lanes_01` / `mid_duel` (120 s): no crash, 0 stuck, all duels end in a kill.
  The wall search skips walls too far to matter (`front_01` runs at about 520 instead of 300 ticks per wall second, results byte-identical).
- **Numbers** (20 runs, seed 11, `--start random --abilities on --crew-level 5`, normal vs normal; behaviour shares of alive ticks, **not balance**; before = the
  first 2.6 build, after = the fix round). **m4 howitzer_105 (a) vs pz4g L/48 (b)**: a before: engage 4, flank 25, cover 9, retreat 32, search 21, hull_down 10, push 0 %,
  stuck 10, hull-down time 21 %, cover entries 1.65 / run, arc shots over cover 25 of 90, roof hits 2 of 58, ground misses 31 %, smoke 31; a after: engage 20, flank 0, cover 18,
  retreat 9, search 27, hull_down 26, push 0 %, **stuck 0**, hull-down 36 %, cover entries 1.2, arc over cover 48 of 103, roof hits 14 of 80 (17 %), ground misses 21 %, smoke 21,
  unsnapped 14 of 103 (B026, open); b before / after: flank 0 / 0, stuck 3 / 3, smoke 26 / 19, vision port 22 / 17 (blinds 2 / 10). **pz4g L/24 (a) vs m4_75 (b)**: a before: engage 26,
  cover 33, retreat 15, search 19, hull_down 8 %, hull-down time 53 %, cover entries 3.55, arc over cover 93 of 137, roof hits 18, quick_lay 36, smoke 24, stuck 4; a after: engage 24,
  cover 39, retreat 10, search 19, hull_down 8 %, hull-down 51 %, cover entries 3.15, arc over cover 84 of 128, roof hits 12, quick_lay 30, smoke 20, stuck 1; b before: engage 9, flank 9, cover 20,
  hull_down 29, **push 5 %** (sightings from afar counted as calm), stuck 2; b after: engage 4, flank 3, cover 18, hull_down 50, **push 0 %**, stuck 1, cover entries 0.75, smoke 17,
  stabilizer 39. The batches show no `push` after the fix (the bots shoot each other): it is the passive-player sandbox case (tests).
- **Fix round (2026-11-30)**: the flank / spin fix above; calm gating by fire range, reset on lost sight, flash delayed by `reaction_ticks`; smoke while crossing needs
  real fire; the cover-to-hold relabel and the hold kept down to the cover fraction; `cover_entries` counts only trips where the reload was the sole trigger; the believed shot
  (`_lob`, `_shot_eval`, `_apcr_result`) is forgotten when there is no target in sight; named consts (`AMMO_APCR`, `AMMO_HE`, `FACE_PROBE_EXTEND`); validator: `hold_range_lo_mult <= hold_range_hi_mult`
  and the largest `arc_classes.max_speed_mps` reaches `arc_gun_speed_mps`. Tests are trace-based now (hold dropped within 60 ticks of the enemy moving; no `push` while shots / hits keep
  coming, then `push`; out-of-range and lost-sight calm; flash delay) and a determinism run with a lob gun, hold and push.
- **Left out**: **B010** (flank rarely reaches a side or rear; an orbit variant was tried and reverted, needs the balancer) and **B011** (stuck events: 0-4 per 10 runs
  in these batches, positions in `stuck_at`; no cheap fix). `design/BUGS.md` rows B010 / B011 / B026 stay open; B014 / B050 / B058 / B069 are addressed (the row
  text is the architect's to update).

### Bots without hull-down (ADR 0032, 2026-11-30)

Behaviour only, no balancing. Code: `sim/ai/duel_bot.gd`, `bot_los.gd` (`low_line_crossed` -> `line_crossed`), `bot_profile.gd`,
`bot_abilities.gd`; `tools/duel_batch.gd`. Tests: `tests/sim/test_no_hull_down.gd` (no `hull_down` behaviour over 3 seeds x 2 starts on
`duel_arena`), `test_sandbox_bots.gd` (a low wall is no cover, no hold; lobs over a house with an ally spotter), `test_duel_bot.gd`,
`test_duel_arena_cover.gd` (the arena's low walls are movement-only).

- **Removed**: the `hull_down` behaviour (hold a hull-down spot), the hull-down flank and stand-off, the low-wall cover search and the
  "roof preference" of arcing guns. Data keys gone: `levels.*.hold_hp_frac`, `hull_down_engage_mult`; `brain.hull_down_flank_chance`,
  `hold_seek_m`, `hold_range_lo_mult`, `hold_range_hi_mult`, `hold_score`, `hold_sight_margin_m`, `hold_hide_margin_m`, `hold_cooldown_s`,
  `push_seek_m`, `push_gain_m`, `arc_open_reload_factor`, `arc_seek_mult`, `arc_hold_score`, `arc_roof_pref_m`. `hold_arrive_m` stays (the
  cover spot's arrival distance). Behaviours now: `engage|flank|cover|push|retreat|search`.
- **Cover = `high` obstacles only** (houses, cliffs; not wrecks, they come and go), with the reload-fraction and hp triggers unchanged.
  A bot hidden behind a house loses sight of the enemy; it stays in cover while its gun still reloads (or hp is low) for up to
  `retreat_memory_s` after the last sighting instead of dropping straight to search.
- **Push**: the goal is the push distance on the line to the enemy (no hull-down spot).
- **Arcing guns** still lob over a house when the arc clears it; `arc_shots_over_cover` counts those lobs.
- **Line sidestep (new, orchestrator):** with only high cover two tanks could see each other with a house corner on the line of fire and
  neither able to shoot. After `brain.line_block_s` (1 s) of a blocked line the bot drives to the nearest spot (rings of `unblock_step_m`
  up to `unblock_max_m`, `unblock_angles` directions) where its predicted shot ends on the enemy, for at least `unblock_commit_s`;
  labelled `flank`. All estimated.
- **Batch**: the hull-down metrics (`shots_hd`, `hits_hd`, `low_cover_hd`, `over_hd`, `hull_down_share`) and `low_cover` are gone; the
  behaviour shares stay. `test_batch.gd` runs with `max_s` 150 (duels got longer).
- **Sanity numbers** (after the fix round; 20 runs, seed 1, headon, normal, before any balancing; 3-run batch twice byte-identical):
  pz4g long_75 vs m4_75 gun_75: Pz IV 3 wins, M4 16, 1 draw, TTK median 88 s (main before: 13 / 7, 44 s); mean damage per hit Pz IV
  pen 95.9 / partial 69.0 / ricochet 0, M4 pen 103.6 / partial 75.5 / chip 8.0; behaviour Pz IV engage 16 flank 4 cover 41 retreat 15
  search 21 push 4 %, M4 19 / 4 / 40 / 7 / 30 / 0 %. m4_75 howitzer_105 vs pz4g long_75: M4 12 wins, Pz IV 6, 2 draws, TTK 89 s; M4 HE
  pen 228.3 (51 % of hits) / partial 60.3 (49 %), roof hits 6; Pz IV pen 98.3 / partial 68.0; behaviour M4 engage 11 flank 1 cover 55
  retreat 17 search 15 %, Pz IV 26 / 4 / 23 / 12 / 35 %. Bots spend 40-55 % in cover and the long-75 duel swung to the M4: balance work
  for 2.6 / David, not this task.


### Match brain (3.7, sim)

Code `sim/ai/match_bot.gd` (`MatchBot`), `match_profile.gd`, `bot_shopper.gd`, `bot_unit_gun.gd`, `bot_view_cache.gd`, hooks in `duel_bot.gd`
(opt-in, default off: the duel is byte-identical, checked with `tools/batch.sh duel --runs 3 --seed 7` before / after, also with
`--abilities on --crew-level 5 --map lanes_01 --start mid_duel`); `Shop.check(..., remote)` (range not tested); `MatchState.bot_scratch`.
Data `data/ai/match.json` ([keys](../../data/README.md#aimatchjson)) and `data/ai/builds.json` `shop`. Tests `tests/sim/test_match_bot.gd`.
Smoke tool: `tools/match_smoke.sh --bots 5v5 [--level normal] [--minutes 25] [--seed N] [--timeline]`. Seats come from `MatchSeats.make_setup`.

```gdscript
var bot := MatchBot.new(db, match, seat_id, "normal", true)   # level, use_abilities; errors -> bot.errors, neutral commands
var cmd: TankCommand = bot.command_for_tick(match)          # once per tick before match.step
```

- **Fair play (ADR 0016)**: its own tank, what its team sees (`BotViewCache`: `Vision.team_visible_enemies` / `team_visible_units` once per tick and
  team, the tank picture at most 2 ticks old and the unit picture at most 6), public state (clock, depot owners / progress / report state, structure hp and alive, both HQ bars,
  alive counts = the kill feed, its own wave units), its own gold and the shop queries. No hidden positions, no enemy gold; `Shop.check` is asked
  before every request, so the bots never send a refused one.
- **Roles and lanes**: slot = place in the team; `roles_by_slot` (medium, heavy, td, medium, light), `lane_by_role` (the n-th bot of a role takes the n-th
  lane of the list: lane 0 medium + heavy, lane 1 TD + second medium + light). **As built (lanes03, B275)**: a team of three (medium, heavy, TD; the human is
  slot 0 and counts) goes 2 on lane 0 + 1 on lane 1, a team of five 2 + 3 (it was 3 + 0 and 3 + 2); a data change only (`lane_by_role.td` = [1]), lane 0 / 1 is
  the same physical lane for both teams (lanes_02 / lanes_03: 0 = north). A map whose lanes share a stem (lanes_03) orders its `hq` start places by lane side
  (north places for slots 0 and 1, south for slots 2 to 4, both teams alike; a free start list, not point-mirrored) so bots do not cross each other in the stem;
  the test `test_lanes_03_start_places_lie_on_the_side_of_the_bots_lane` keeps it. Lane offsets (`lane_lateral_m`: +w, -w, +2w, ...; never the centre line where the wave columns walk) follow the sides of the spawn places so the paths
  do not cross, `lane_stagger_m` stands each further bot farther back; a healing bot stands in the ring at its lateral offset, and the stand-off point of an
  engagement is moved sideways by `engage_side_frac` x its offset (`DuelBot.goal_side_m`), so allies do not pick the same spot. The role grows through the shop plan (below); the lane stays.
- **Modes** (`mode`, `mode_ticks`): `advance` (goal = its lane at the wave front: the `front_rank`-th most advanced armed own vehicle + the role's
  `front_offset_m`, the lead capped by `lead_early_m` until `lead_after_s`; no vehicle: the last front held back, decaying), `units` (the same with a
  wave vehicle or structure in fire range; backs off inside `unit_min_m`), `fight` (an enemy tank seen within `fight_m` hands the movement to the duel
  brain for `fight_linger_s` more), `capture` (the enemy depot: the wave front within `capture_gate_m` of it, or its bunker down, or the push is
  on), `assault` (nearest enemy HQ bunker, then the HQ, while `Depots.hq_damageable`; stand-off `struct_stand_m`), `defend` (an own depot with progress /
  capturing / contested within `defend_range_m`, or the own HQ lost hp in the last `defend_hq_window_s`: every bot; also the depot keepers), `recall`
  / `heal` (below), `shop` (at the HQ buying), `trip` (on the way to the HQ for a planned purchase: a bot far from its HQ in `shop` was the trip, now labelled), `dead`.
- **Push**: with at least `push_min_alive` own tanks alive and `push_advantage` more alive than the enemy (kill feed), for `push_commit_s` from then,
  the team does not wait for the wave front, and only an enemy tank within `push_fight_m` takes the movement from it. `depot_keeper_slots` stay in the
  ring of an enemy-side depot the team holds (contested ground: it cannot be retaken), the rest go on to the bunkers and the HQ.
- **Duel hooks** (`DuelBot`, all default off): `set_override(me, goal, face, keep_front, arrive_m, label)` / `clear_override()` (the hull drives where the
  match brain says; targeting, gunnery, abilities, crew picks and the stuck detector keep running; label `retreat` is what Sprint reads),
  `focus_lowest_hp` (target = the lowest-hp enemy in sight within fire range, else the nearest), `view_cache`, plus the read-only
  `visible_enemies()`, `has_tank_in_range()`, `fire_range()`, `free_spot()`.
- **Unit gunnery** (`BotUnitGun`, only while the duel has no tank in range): target by `unit_priority` then distance among what the team sees within
  fire range (the HQ only while it can be damaged); aim point = the unit's centre with the flight-time lead (a player's shot at a unit is aimed at
  `default_aim_height_m`, `ShellAim` snaps to tanks only); fires when loaded, the turret is on it, the bloom is low and `ShotPreview` (team view) ends on an
  enemy unit / tank or the target structure's obstacle: never when it ends on a house or rubble (a wreck stops no shell, ADR 0043). A shell passes through allies (no friendly fire, ADR 0034 amendment, B112 closed): the bots
  fire through an ally in the line, the duel's blocked-path rule (and its line sidestep) only knows houses (wrecks only for the drive line).
- **Recall and heal**: below `recall_hp_frac` (0.3 / 0.35 / 0.38, above the duel's retreat 0.1 / 0.25 / 0.3) it goes to its HQ spot (the fountain heals there; depots do not heal since [ADR 0052](../decisions/0052-face-damage-reduction-item-depots-super-wave-paint.md), `depot_heal_per_s` 0); only while `depot_heal_per_s` > 0 does it go to the nearest depot the team holds (ring heals) and hold there until `heal_until_frac`. With the HQ fountain on ([ADR 0042](../decisions/0042-match-pacing-respawn-super-waves-fountain.md), `rules/match.json`
  `fountain`) and the own HQ alive the HQ heals like a depot: it shops on arrival, holds inside `depot_hold_frac` of the fountain radius until `heal_until_frac` and
  goes out with no lockout. With a heal point behind the HQ ([ADR 0055](../decisions/0055-heal-point-behind-hq-kick-from-tanks-lanes-rework.md): a team-owned `repair` objective is the fountain centre) it drives to that ring, only heals (no shopping on the way; the shop stays at the HQ) and goes out at `heal_until_frac`; held in a fountain ring while hit for `brain.heal_combat_s` it gives the recall up and fights (`heal_combat_block_s` without a new recall, B273). Without a fountain (key absent or HQ dead) there is no heal rule there: it uses a repair kit, shops, waits
  `hq_wait_s`, goes out and does not recall again for `recall_cooldown_s`. The duel's gunnery keeps firing on the way (override with keep-front).
  A carried repair kit is used below `kit_use_hp_frac` while no enemy tank is in sight.
- **Shop** (`BotShopper`): on every spawn and recall at the HQ, and on a deliberate trip when the next planned tank is affordable, its tier open and no
  enemy within the fight radius (`shop_trip_gap_s` apart, only in the bot's own `shop_trip_window_s` time window so the team never goes shopping at once; it starts even in a fight once no enemy tank is within `shop_trip_clear_m`, also during a push (the first version refused trips while the team pushed or held a depot and, with a human seat counted as alive, bots of the player's team stayed at tier 0 with 2000+ gold; the windows already stagger it); a trip is dropped when it stops being possible). One request per own team slot tick, so two bots
  of a team never race for a cap. Plan = `builds.json shop.plans.<side>.<role>` steps `{family, config?}`: the highest step it can buy now, else wait for
  the lowest; a `cap` refusal tries `fallback_roles` and remembers the role; then upgrades by `upgrades.<role>` and one repair kit (once a tier >= 1 tank
  is owned) under the saving rule (`shop_save_window_s`: keep the next tank's price from that long before its tier unlocks). 0 gold buys nothing.
- **Soft obstacles** (`DuelBot.set_soft_obstacles` -> `BotNav.soft_pos` / `soft_r`, default empty = off): allied tanks, own wave vehicles and wrecks within
  `soft_range_m` are circles the steering probe rays go round. This took the stuck events from about 400-480 to 80-90 per 25-minute 5v5 run (most were a
  bot driving into an own wave vehicle or an ally on the road).
- **Structures** (`struct_min_dmg_frac`): a bunker or pillbox is only a target (and the assault only goes for the HQ guard bunkers) when one hit of the bot's gun
  does at least that share of its base damage to the plate (`Armour.resolve`, front plate, square impact); a Pz II / Luchs / Matilda 40 mm only chips an 80 mm
  plate and goes for the HQ (60 mm) instead. Before this fix a won push (5 Allies against 2 Germans, depot held from 0:37) did 150 damage to the HQ in 11 minutes.
- **Siege and late push (built, off by default)**: `_update_siege` lets a bot whose team has seen no enemy tank within `siege_scan_m` for `siege_clear_s`, whose
  team is not behind in living tanks and which has `siege_group_min` allies within `siege_group_m` go past the wave front to the objectives as in a push (the
  enemy depot, then the bunkers it can hurt and the HQ; field-lane bots take part because the objectives are lane-independent); an enemy tank in the fight radius
  ends it. `late_push_after_s` / `late_push_advantage` lower the push lead late in a match. Both ship neutral (`siege_after_s` 100000, late advantage = the normal
  one) because the batches below show no gain; set `siege_after_s` (e.g. 120) to try them. Test: `test_the_siege_goes_past_the_front_when_the_lane_is_clear_and_an_ally_is_near`.
- **Stall rule**: not 4 m in `stall_s` with a far goal: via the lane path for `via_s` (the duel's one-obstacle detour has dead ends, e.g. the wall and house
  east of depot_e).
- **Lane route (lanes03, 2026-12-03)**: a drive (a lane goal, a shop trip, a recall to the heal point or HQ spot) from farther than `brain.home_via_m` (40 m,
  estimated; 0 = off) goes along the lane path toward the target instead of in a straight line: onto the road first when the bot is off it, else a point
  `via_step_m` farther along it at the bot's lateral offset (`MatchBot._way_to`; `goal` stays the real target). On lanes_03 the straight line from a lane
  over the island chain (a bot sent back to its rally spot from the centre, a recall to the heal point) ran into the cliff tips of the openings at x +-70:
  27 stuck events of 61 in the first 6 batch matches at (+-75, -75). Maps with an open field (lanes_01, lanes_02) take the same route; the 5v5 hash re-pinned.
  The batch lines now carry per seat `stuck_at`, `recalls`, `stalls`, and the summary a `stuck places (25 m cells)` line.
- **Results (2026-12-01, normal, 5v5, 25 min, seeds 1-4, nothing tuned, after no friendly fire and the stuck / push fixes)**: no match ended: no HQ fell
  (HQ hp at the end 3000 / 3000 in all four, 2997 in one), 0-3 depot captures per run (Allies take depot_w at 2-3.5 min, the Germans retake it within
  20-120 s), 0 `shop_refused`, stuck events 80-88 per run (was 375-479). The Allies win the kill exchange in every seed (55-68 kills against 42-54).
  Both teams spend 40-50 % of their time in `fight` at the centre, ~10 % dead, ~10 % recalling / healing. The controlled won push (3 of 5 Germans dead for
  good, depot_w held from 0:37) now ends: HQ down at 14:25 (seed 1; before the HQ-first rule it did about 125 damage to the HQ in 13 min), seed 2
  has the HQ at 2804 after 18:30. Reasons seen for the stall: the home advantage (respawn 8-15 s next to the HQ, two AT bunkers, 80 mm plates that
  a Stuart / Crusader only partly hurts), a central choke where both teams and the waves meet, equal bots, no gold sink (8-13 k unspent), and the
  Allied waves / tanks being stronger. Design levers (respawn, HQ / bunker numbers, gold sink, HQ heal) are the architect's.
- **Siege round (2026-12, `tools/batch.sh match --runs 8 --seed 1 --minutes 25 --jobs 8`, normal)**: eight 25-minute matches per variant, none ended and no HQ fell
  (HQ hp 3000 / 3000 in every run of every variant, 2997 once in the baseline), 0 `shop_refused`:

  | Variant | Depot captures (8 runs) | assault / capture / fight / dead share | stuck |
  |---|---|---|---|
  | baseline (before) | 24 | 1.5 / 13.7 / 43.8 / 9.9 % | 691 |
  | siege from the start + late push 1 | 17 | 1.0 / 22.1 / 42.8 / 11.0 % | 681 |
  | + `push_advantage` 1, commit 60 s, `push_fight_m` 25 | 13 | 0.5 / 33.3 / 29.8 / 13.1 % | 1115 |
  | siege from 2 min + late push 1 | 9 | 0.3 / 22.1 / 40.4 / 10.6 % | 719 |

  More pushing only moves bots from `fight` into `capture` and the grave (dead 13 %), it does not break the stalemate. Why (seed 1 traced): the Allies took depot_w at
  0:53 and held it for 300 s with the HQ open and did **zero** damage to it, because the five Germans camp at x -150 .. -190 between the depot and their HQ, in range
  of the two AT bunkers (110 m against the tanks' 90 m), each respawn 8-15 s away, so an attack is a 5v5 into bunkers; a won teamfight is over before the winners
  arrive (respawn 8-15 s + 25 s from the HQ to the centre). With `hq_needs_depot` false (HQ open all match) the architect's scratch batch also had 0 HQ damage, and with
  respawn x3 one HQ fell. The bot side cannot beat that with equal bots; the levers that would: respawn time growing with the match time or with a team's recent deaths,
  fewer / weaker HQ bunkers or a smaller HQ (hp 3000 is about 40 hits while a bunker kills a tank in 5), the HQ in range of a shell from the depot ring, an HQ gate that
  does not need the depot to be held for minutes (the depot flips back in 20-120 s). The 5v2 controlled push still ends the match (HQ down at 14:25).

### Match bots and artillery (`arty-match`, 2026-12-04)

Two match-brain modes react to deployed guns (they still never deploy): **`evade`** (an enemy ground-aimed shell landed
within `brain.arty_near_m` and the bot is not fighting: it leaves `arty_leave_m` along its lane toward home and keeps its
goals out of the impact circle for `arty_avoid_s`) and **`hunt`** (the nearest light or medium bot of the team drives to a
revealed deployed gun, one hunter per gun). Order: recall > shop visit > trip start > FIGHT > hunt > trip drive > evade >
defend > objectives > advance. Rules, keys and limits: [artillery As built step 2](artillery.md#step-2-arty-match-2026-12-04).
The keys are absent from the frozen snapshot, so its hashes do not move.

### Match bots on the front line (lanes_03 v2, ADR 0062, 2026-12-08)

A depot whose front pillboxes (`bunker` objectives with `gates`, [progression As built](progression.md#lanes_03-v2-front-line-and-structure-scaling-2026-12-08))
live is `locked` (public: `DepotState.locked`, `depot_lock` events). A lone tank loses to a front pillbox (it out-ranges the tanks, 50 m, and out-damages one), so
the bots take it down **as a group** ([`GateSiege`](../../sim/ai/gate_siege.gd), one plan per team, shared through `MatchState.bot_scratch` like the view cache; not
state, not hashed; everything it reads is public: the team's tanks and the structures):

- **Decision** (every `think` interval, first bot to ask does it): the candidates are the living front pillboxes of the locked enemy depots that at least
  `gate_group_min` bots can hurt (`BotUnitGun.hurts_at`: alive, a bot seat (a human is never a member), not busy (recall, shop visit or trip), a gun that gets through
  the plate, within `gate_group_range_m` of the pillbox's staging point). **Lane pillboxes** (within `gate_lane_m` of a lane path) first, inner ones only when no lane
  pillbox qualifies; among them the one whose lane has **the own wave front furthest forward relative to the pillbox** (`front - s_pillbox` on the lane path; the front is
  the `front_rank`-th most advanced armed wave vehicle; a lane with no wave scores lowest but is **not excluded**: a wave nearby is a bonus, not a gate), then the lower unit id.
- **Gather**: the members drive to the staging point: on the pillbox's lane path, backwards from the pillbox's nearest path point until it is at least `gate_stage_m`
  (70) from the pillbox (out of its 50 m range), spread across the lane by the lateral offset (mode `gather`). It ends when every member is within
  `gate_gather_arrive_m` of the point, or after `gate_gather_s` (20 s) when at least `gate_group_min` are there; with fewer it waits up to twice that and gives the plan up (`gather_aborts`).
- **Attack**: the members go to their stand-off places (`struct_stand_m` on the centre side, at most the bot's own fire range minus the pillbox's half size and `goal_arrive_m`, so a 33 m gun does not stand where its shots fall short; spread by the lateral offset; mode `assault`) and shoot the pillbox: the unit
  gunnery is told the siege target (`BotUnitGun.pick(..., siege)`): the pillbox is the target as soon as it is in range, whatever `unit_priority` says, except that an
  armed enemy wave vehicle within `gate_threat_m` is shot first (it threatens or blocks). Enemy tanks are still the duel brain's (mode `fight` when one is in range).
- **End**: the pillbox dies (the next target is chosen at once and, within `gate_gather_s` of the kill, attacked **without a new gather**), the depot unlocks or flips,
  or fewer than `gate_group_min` eligible bots are left. A bot below its recall hp (or on a trip) is not eligible: the normal hp rules take it out and it is back in when fit.
  A bot that is no member (a lone bot, no group) follows the older single-bot rule: it only sieges a pillbox it hurts when the team pushes / waves are off / it stands in the
  locked ring (it then leaves for the pillbox), or when the wave front on the pillbox's lane is within `capture_gate_m` of it; else it follows the lane behind the wave.
- A bot **never captures a locked depot**; once the half's pillboxes are dead the depot is the objective again (capture goals come before the plan's goal in `_objective_goal`).
- **Defence** (`_gate_defend_goal`, after the HQ and own-depot defence): an own front pillbox that lost hp within `gate_defend_window_s` while an enemy tank (the team's
  view) is within `gate_defend_enemy_m` calls the bots within `gate_defend_range_m`: they stand `gate_defend_back_m` behind it on the HQ side (mode `defend`).
- Keys (`brain.*`, all optional, all-or-none, estimated; [data README](../../data/README.md#aimatchjson)): `gate_lane_m`, `gate_defend_*`, `gate_group_min`
  (live 2), `gate_stage_m` (70), `gate_gather_s` (20), `gate_group_range_m` (130), `gate_gather_arrive_m` (24, above the largest lateral offset), `gate_threat_m` (14).
  `siege_after_s` (the older wave-free "siege", off at 100000) is separate and stays neutral: the group siege replaces what it was meant for at the pillboxes.
- **`BotUnitGun.hurts` ignores `tank_damage_mult` on purpose**: it asks whether the shell gets through the plate, not how long the kill takes (the front
  pillbox takes half from tank shells; the sim scales that after `Armour.resolve`). A gun that cannot get through armour 60 never sieges.
- **Flank tracks**: the match brain has **no flank / sneak behaviour** (the duel brain's `flank_*` keys are in-fight positioning only) and the bots read the
  map's `lanes` and objectives only, not the plan sidecar's `flank` routes (not game data), so they never drive the flank tracks on purpose. A sensible
  small use later: map data carrying the route as an extra `lanes`-like path plus one slot (e.g. the light) on a `sneak` role that follows it at a data chance; not built.
- Metrics (`tools/batch.sh match`): per run `gate_kills` `[[s, pillbox, depot, team, killer], ...]`, `first_gate_kill_s`, `unlocks`, `locked_ring_s`, `siege` (per team
  plans started / gathers that ran into the limit / attacks); the summary has a "front line" line.
- **Measured (2026-12-08, lanes_03 v2, normal, seed 1, 30 min)**: 3v3 x4: groups form (50 plans, 13 attacks), 0 pillbox kills; 5v5 x2: 70 plans, 23 attacks, 1 kill (t 1476 s), no depot unlocked, all time-outs. Without the group siege: 0 kills. An attack of two tier 1-2 tanks takes about 40 hp/s off a pillbox (a 2538-hp one fell to 1633 in one episode) while it deals ~25 hp/s to them, so the groups retreat on the hp rules before it falls; the pillbox's time scaling (+15 % hp per 300 s, hp keeps its fraction) hands back what is lost between attacks. Levers left: pillbox hp / damage / scaling (balancer), `gate_group_min`, group size per team size.
- Tests: `tests/sim/test_bot_front_line.gd` (target choice, no loitering in a locked ring, back to the depot, chip-only gun, defence; the group: forms, gathers, early end on arrival,
  time limit, lane with the wave ahead, no wave needed, moves on without a new gather, ends when the group drops below the minimum or the depot unlocks, busy / human seats,
  the pillbox is the target unless a wave vehicle is close; determinism of a short match).

### Skirmish bots (ADR 0043, `sim/ai/skirmish_bot.gd`, `data/ai/skirmish.json`)

[`SkirmishBot`](../../sim/ai/skirmish_bot.gd) is the duel brain plus the minimum team behaviour, no lanes, waves or shop. `MatchBot` hands a seat to it when the
match is a skirmish (`MatchBot.skirmish`, role / mode for the name tags and F3), so the game's `MatchBotController` and the HUD need nothing new. The hooks it
sets on its `DuelBot` (all existed for the match brain; two tiny ones are new: `set_search_index`, `wake`):
- **Target: lowest hp first.** `focus_lowest_hp`: among the enemy tanks the **team** sees (`BotViewCache`, what a player sees) within fire range, the one with the
  fewest hp (hp fraction of the sighting x max hp), ties the nearer, then the lower id; none in range: the nearest one seen. Tested with two visible enemies.
- **Spread.** The stand-off point at the target moves sideways by `LanePath.slot_offset(place in team) x spread_m` (`goal_side_m`), so allies do not choose the same
  spot; allied tanks and wrecks within `soft_range_m` are circles the steering rays go round (`set_soft_obstacles`, refreshed every `soft_s`).
- **Search.** No enemy seen: the duel brain walks its search points (the enemy `hq` start places, then the map centre and quarter points); each bot starts at the
  point of its team place, so the team fans out; after a respawn the bot thinks at once (`wake`).
- **Spawn keepout** (`spawn_keepout_m` 35 m, estimated, not scaled with the range preset like `spread_m`; playtest 2026-12-01: bots drove to the enemy spawn and sat 8-16 m from
  it, killing the respawning player in seconds; spawn invulnerability is a design choice and not made). `DuelBot.set_keepout(centres, radius)` with the places the enemy team spawns
  on (its `hq` start): the search points built at the start move to the edge of the zone on the map-centre side (radius + 1 m), and `_search_think` runs every search goal through
  `keepout_clear` (the goal "last place the enemy was seen" too; a goal inside a circle is pushed radially out of it, toward the map centre when it lies on the centre or the push would leave the map).
  So a bot with no target never heads for a point in the zone and one standing in it drives out. Not restricted: shooting a visible enemy from anywhere, and the fight goals (stand-off point,
  cover, flank, push, retreat), i.e. a bot may still chase a respawned player into the zone. Tests: no search point or search goal in the zone, a bot in the zone with no target leaves it,
  a visible enemy in the zone is still the target.
- **Cover and reload** are the duel brain's as before (hide behind a house to reload / when hurt, retreat); allies never block the line of fire (ADR 0034:
  shells pass allied tanks), so no extra line-of-fire check against allies is needed or made.
- **First batch (2026-12-01, `tools/batch.sh skirmish --teams 2v2 --runs 4 --seed 1`, tier 2, `normal`, 10 minute cap, with the first guess of 10 / 15 / 20 kills):** 1 of 4 ended
  by kill score (549 s), 3 timed out at 600 s with 6 / 9 / 12 kills: about 1.1 kills per minute for four bots, which is the duel's rate (a duel takes
  ~90 s per kill) times two pairs. Bots spend 33-60 % of the time behind cover (reload / hp), the rest engage, flank or search. That is why the shipped
  `kill_score` is 3 / 6 / 9 / 15 (estimated): about 5 min for a 2v2 of bots; the human player in the middle is expected to be faster. Stuck 5-15 per run. With the shipped 3 / 6 / 9 / 15 (same seeds): 2v2 3 of 4 ended by kill score (279-369 s), run 0 timed out at 4:5 (a stalemate: both teams in cover); one 3v3 ended 7:9 at 312 s. Open: a time limit or a bot that pushes a passive enemy harder.
- **Batch** `tools/batch.sh skirmish [--runs 10] [--seed 1] [--map skirmish_01] [--teams 2v2] [--tier 2] [--level normal] [--minutes 10] [--swap on|off] [--abilities on|off] [--out path] [--print-lines]`
  ([`SkirmishBatch`](../../tools/skirmish_batch.gd), every seat a `SkirmishBot`, tier picks from the run's seed, odd runs swap the sides): one line per run
  (winner, score, target, length, stuck, bot errors), JSON lines in `out/batch/<stamp>_skirmish_<map>_<teams>.jsonl` (per seat: tank, kills, deaths, shots, stuck), then wins by
  side, draws, time-outs, mean / longest length, kills per run.
- Tests `tests/sim/test_skirmish.gd` (target pick, spread offsets, search points, a whole 2v2 ends by kill score and repeats), `tests/unit/test_skirmish_view.gd`.

### Bot distances at the game scale (ADR 0043, 0045, `rules/ranges.json` `ai_scaled`)

**The bot distances in the data are written at the game scale** (ADR 0045: tank sight 50 m, gun ranges 35-50 m by class): `ai/difficulty.json` and `ai/abilities.json` hold the old values
x 50/110 (rounded, `estimated`), i.e. what the old `short` preset produced from the 110 m data, so at the default (`short`, factor 1) the bots behave as they did at the old short preset with 50 m
instead of 45 m: per level `engage_range_m` 24 / 25 / 30 (easy / normal / hard), `fire_range_m` 27 / 41 / 41 (a gun's own `max_range_m x fire_range_frac` caps it: a 35 m MG fires from 33 m);
`brain.flank_radius_m` 25, `cover_search_m` 18, `cover_seek_m` 9, `retreat_safe_m` 50, `retreat_step_m` 18, `idle_aim_m` 27; arc classes `howitzer` stand / lo / hi 22 / 16 / 28, `lob` 20 / 15 / 26;
the ability rules `precision_shot.min_range_m` 25 and the `min_goal_m` 8 / 7 / 7 / 8 of sprint / smoke_screen / smoke_dischargers / fighting_withdrawal. `DuelBot` still builds its
[`BotProfile`](../../sim/ai/bot_profile.gd) with the match's `range_scale` k and the key lists of `ranges.json` `ai_scaled`; k = 1.0 at `short` (nothing multiplied), 1.4 at medium, 2.0 at long
(SkirmishBot and MatchBot inherit it through their duel brain). The sight-type numbers use `sight_mult` (`sight_scaled`, Eagle Eye 2 / 4 / 6 m, binoculars 15 m, Observe 12 m). **Not scaled** (movement, steering and geometry): `arrive_m`, `waypoint_reach_m`, `probe_*`, `path_*`,
`bounds_inset_m`, `stuck_*`, `unstick_*`, `cover_gap_m`, `cover_cache_m`, `search_reach_m`, `unblock_*`, `hold_arrive_m`, `cover_*` fractions / multipliers, every `*_frac` / `*_mult`;
`ai/skirmish.json` `spread_m` (8 m), `soft_range_m` (30 m) and `spawn_keepout_m` (35 m) (nothing in `ai/skirmish.json` is a range-dependent distance: no change). `ai/match.json` (lane brain) is **not scaled by the presets** (it is written at the game scale; the lane match accepts every preset since ADR 0045 but under medium / long its distances stay, so **a medium / long lane match is for comparison only, never for tuning the match bots**): see "Match bots at the game scale" below. **Pen by range is gone from the bots**: penetration is flat (ADR 0045), so `Armour.expected_vs_tank` (the fire gate, flank scoring,
angling model) has no distance term; no bot code chose a stand-off range or a closing-in move for penetration (the bands were always about the gun's reach), nothing to remove. The validator
checks that every listed key is a number of the file it scales. Tests `tests/sim/test_range_presets.gd`.
### Match bots at the game scale (ADR 0045, task short-range-match step 2)

`ai/match.json` is rewritten for the 50 m world (the per-key table, old -> new -> why, is in [progression](progression.md#the-match-at-the-game-scale-adr-0045-task-short-range-match-step-2)): `fight_m` 27 / 41 / 41 (= the duel's `fire_range_m`),
`struct_stand_m` 32 (inside every gun's range, 35-50 m), `capture_gate_m` 30, `push_join_m` 40, `push_fight_m` 18, `shop_trip_clear_m` 25, `hold_back_m` 18, `lead_late_m` 14, `unit_min_m` 14 / `unit_backoff_m` 7, `siege_*` 58 / 36, `front_offset_m` x ~0.45;
map-geometry keys (`rally_s_m`, `defend_range_m`, `hq_guard_*`, `stall_*`, `soft_range_m`) stay. **New rule (waves off):** with `MatchRules.waves_on` false there is no wave front, so a strong team's capture gate is open (`MatchBot._objective_goal`: `strong and (no_waves or front >= s - capture_gate_m)`); nothing else about the push / siege changed. No bot code reasons about the Waves profile otherwise.
Tests: `tests/sim/test_match_bot.gd` (scale-dependent positions moved to the 50 m world; `PINNED_HASH` re-pinned, ADR 0045 match scale), `tests/sim/test_waves_option.gd` (the bots with and without waves).

**Open: the match does not reliably end at this scale** (batch `tools/batch.sh match --map lanes_01 --bots 3v3 --runs 6 --seed 1 --minutes 25 --jobs 3`, normal bots, nothing tuned beyond the table above):

| Waves | HQ kills in 25 min | first depot capture (runs) | notes |
|---|---|---|---|
| normal 3v3 | 3 / 6 (894-1425 s) | 143 s median (5 of 6) | the old 5v5 normal at the 110 m scale: 10 / 12, median 21 min |
| light 3v3 | 0 / 6 | 484 s (2 of 6) | the two small streams stop head to head at the centre (0.7 x their range), the front never reaches the enemy depot gate |
| off 3v3 | 0 / 6 | 581 s (6 of 6) | the team captures but dies in the depot fights: a tank lives 60-90 s, respawns in 8-25 s and is back at the depot in ~13 s (HQ 130 m away), so no assault reaches the HQ bunkers |
| normal 5v5 | 0 / 6 | 157 s (2 of 6) | |

Quick experiments (data only, 6 runs each, light 3v3, reverted): `push_min_alive` 3 -> 2 (the count assumes 5v5: all three must live for a 3v3 push) 0 / 6; `siege_after_s` 100000 -> 300: 0 / 6 (captures later, 927-1374 s).
Options for the architect (nothing of this is built): (1) a time gate: after N s without a capture a strong team opens the capture gate even with waves (the waves-off rule, by the clock); (2) team-size scaling of `push_min_alive` / `push_advantage` (2 of 3, lead 1 for 3v3);
(3) a quicker respawn growth at this scale (`respawn_growth.after_s` 120 -> 60, `per_min_s` 2 -> 4) or a longer first respawn, since the way from the HQ to the depot is only 13 s; (4) light waves with one more vehicle per lane or `stop_range_frac` 0.5 so the streams push past the centre; (5) leave it to David's play: the bots are the weak link, a human pushes.
First contact (spawn to the first tank shot): 63.1 s with waves (light or normal), 19.1 s with none; lanes_02: 69.3 s.

- **Skirmish batch** (`--range short|medium|long`, default short; the duel batch takes it too, default short since ADR 0045; the match batch has no `--range` yet and runs at short): `tools/batch.sh skirmish --teams 2v2 --runs 4 --seed 1 --tier 2`, 10 min cap, kill target 6:
  **short** 1 time-out (2:2), wins in 183 / 237 / 166 s, mean 297 s, 1.7 kills per minute, stuck 16; **long** (same seeds) 1 time-out (4:5), wins in 321 / 369 / 279 s, mean 392 s,
  1.3 kills per minute, stuck 26; **medium** (2 runs) 1 win in 346 s, 1 time-out (3:1), 0.9 kills per minute, stuck 12. The bots fight at short (more kills per minute and fewer stuck events than at long; the one time-out is the seed-1 line-up
  luchs / churchill / brummbaer / m24, which timed out at long too); bot errors 0. Behaviour only, not a balance result.

### Match batch (3.8 tool half, `tools/match_batch.gd`)

```bash
tools/batch.sh match [--runs 20] [--seed 1] [--map lanes_01] [--bots 5v5] [--level normal] [--level-a L] [--level-b L] [--minutes 30]
    [--roster sides|mirror] [--mirror-side germany] [--swap on|off] [--abilities on|off] [--jobs N] [--first-run K] [--out path] [--print-lines] [--quiet]
tools/batch.sh match-summary <files...> [--out summary.json]
```

- Every seat is a `MatchBot` (`MatchSeats.make_setup`: tier 0 stock tanks, seats interleave the teams); run i uses seed S + i; `--swap on` puts the sides
  on the other teams in odd runs (`--level-a` / `--level-b` follow the side: a = germany; in mirror the group on team 0 in even runs); `--minutes` is the
  time-out (default `MatchBatch.DEFAULT_MINUTES` 30); the loop stops when `state.winner >= 0`. Bad usage exits 1.
- One JSON line per run (sorted keys, 3-decimal floats, no timing) in `out/batch/<stamp>_match_<map>_<bots>.jsonl` plus `<name>.summary.json` (the
  summary; `perf` with wall time only there); the summary is built from the re-read lines, so serial, `--jobs` and `match-summary` agree byte for byte.
  `--jobs N` (capped at the processor count) runs N headless Godot processes, one run each, merged in run order; a failed job's output is lost.
- Line keys: `outcome` / `winner_team` / `winner_side` / `end_reason` / `length_s`, `hq_hp_by_min` (per team), `hq_destroyed_s`, `captures`,
  `depot_hold_s` (counts the starting ownership of home depots), `gold_lead_8min`; per seat `team, side, role, lane, earned_by_min` (cumulative, = gold +
  spent - start gold), `gold_reasons` incl. `other` and passive, `tanks_bought`, `tier_up_s`, `upgrades`, `items`, kills / deaths / assists, damage, `mode_shares`,
  `stuck`, `shop_sent`, `shop_refused`; per team kills / deaths by family, `ttk_s` (first damaging hit of a life to its death), `waves_alive_by_min`,
  wave units destroyed / lost, gold by reason.
- Summary: win rate per team / side / group, draws, time-outs, end reasons, length and first capture / HQ kill quantiles, gold earned at 5 / 10 / 15 min
  per role, tier-up medians per team / side, buys per role / family, kills and deaths per family, TTK, waves alive per minute, mode shares per role,
  stuck, `shop_refused`, snowball table (lead at minute 8 in % of the trailing team's gold), ticks per wall second.
- Tests `tests/unit/test_match_batch.gd` (option parsing, keys, determinism, `--jobs 2` = `--jobs 1`, mode shares sum to 1). The duel batch is unchanged.
- **Progression metrics** (task `batch-tools`, 2026-12-03; events and state only, old keys unchanged; the progression baseline's `match_batch_xp.patch` plus):
  per seat `xp_total`, `xp_by_reason`, `xp_by_tier {tier: {reason: xp}}`, `xp_by_family {family: xp}`, `xp_by_min` (cumulative), `time_by_family` / `time_by_tier` (seconds
  holding it, dead time included) and `ticks_by_tier`, `gold_by_min` (**unspent** gold in hand at every whole minute), `gold_src_by_min {wave, bounty, assist, depot,
  other, passive: [gold of each whole minute]}` (`other` = a `gold` event reason that is not wave / bounty / assist / depot; passive = the earned difference of the minute minus the other five, so only the silent tick income). One XP event goes to the family the seat drove at that
  tick (start tank, then the `equipped` events): the family at the tick of the XP event, not of the shot that earned it. `MatchBatch.xp_source(event, family_of, tank_xp_seen)` is the **one** function mapping an event to `{seat, family, amount, reason}`: today `crew_xp`
  (the crew does not name a tank, so the seat's current family is used); when the progression overhaul sends `tank_xp {tank, family, amount}` it reads the family from the event
  (already handled), and once a run has had a `tank_xp` event `crew_xp` is no longer counted here (no double count): the summary keys stay.
  Summary keys (per side `germany` / `allies`): `xp_per_min_by_tier`, `xp_per_min_by_family` (`{seats, minutes, xp, per_min (pooled), median_per_min (seats with at least 60 s there)}`),
  `gold_per_min_by_source` (mean gold per seat-minute by source + `total`, `seat_minutes`), `gold_by_source_by_min` (the same per minute), `unspent_gold_by_min` (median per minute),
  `unspent_gold_min20` (stats at minute 20); all printed as text lines. Tier-reach times were already `tier_up_s`. Sanity (`--bots 3v3 --waves light --minutes 6 --runs 3`):
  XP per minute by tier Allies T0 58 / T1 33, Germany T0 6 / T1 20; passive gold 130 per seat-minute; `--jobs 3` file = `--jobs 1`, `match-summary` = the batch's own summary.

### Waves mode (3.21, ADR 0063, `tools/wave_batch.gd`)

```bash
tools/batch.sh waves [--runs 20] [--seed 1] [--map lanes_03] [--waves light|normal] [--minutes 15] [--range short] [--structures off|front|all]
    [--roster sides|mirror] [--mirror-side germany|allies] [--swap on|off] [--rules-override file.json] [--defender TANK_ID] [--hq-open on|off] [--no-parity on|off]
    [--level L] [--jobs N] [--first-run K] [--out path] [--print-lines] [--quiet]
```

Lane against lane, **no tanks**: the waves of both teams spawn, walk and fight with their normal brains (`WaveBrain`, `UnitFire`, the structures of the map); the batch reads
events and state only (no sim change). Run i uses seed S + i; `--swap on` swaps which team plays which side in odd runs; `--jobs` merges the lines in run order like `match`
(the file equals the `--jobs 1` file); `out/batch/<stamp>_waves_<map>_<waves>_<structures>.jsonl` + `.summary.json`; exit 1 on bad usage, data problems or a run with errors.

- **No tanks**: `Match.check_setup` refuses zero seats, so the match is built with one dummy tier 0 seat per team and `state.tanks` / `match.defs` are emptied before tick 0; the team sides
  (taken from the first tank of a team in the sim) are set on the state afterwards, so `--roster` / `--swap` work. Both HQs are then immune (`hq_needs_depot`, nobody captures a depot):
  every run times out unless `--hq-open on` lets the waves destroy the HQs; the flag does nothing tool-side in the run, it **writes `hq_needs_depot: false` into the batch override** (below),
  like `--no-parity on` writes `identical_slots: false`. `--defender TANK_ID`: one stock `MatchBot` tank
  (normal level, `--level`) of that tank's side plays for the team that plays that side (team 0 in a mirror roster, so it must be of the mirror side) at its HQ place and plays normally;
  reported: deaths, kills by unit kind, seconds alive. Nothing is removed then.
- **`--structures`**: `off` (default) = every structure except the two HQs is killed silently before tick 0 (`alive` false, `hp` 0, `death_tick` stays -1; no event, no gold; its obstacle stays as rubble); `front` = HQs plus the front
  pillboxes (`bunker` objectives with `gates`, label "Front pillbox"); `all` = the map as built. Depots stay in every mode.
- **The batch override** (`--rules-override file.json`, `--hq-open`, `--no-parity`): the file's object is deep-merged over `data/rules/match.json` (objects by key, arrays and numbers replace, so
  `composition` is replaced as a whole; `--waves light` reads `wave_profiles.light.*`, the profile replaces the top-level key of the same name), plus optional top-level `units` `{unit id: partial unit
  json}` (a new id needs a complete unit) and `economy` `{...}`; the flags then add `hq_needs_depot: false` / `identical_slots: false` (the flag wins over the file). The merged files go through
  `DataDB.with_overrides(rules_match, economy, units)`, which swaps the copies in **only when** the same checks as `load_dir` pass for them (schema and cross-key checks of each file, unit ids / kinds /
  sides of the composition, `wave_gold` of every used slot, and the slot parity of ADR 0063 while `identical_slots` is true); otherwise the batch is refused with the data errors and nothing runs.
  A parity-breaking experiment (a unit of a slot changed for one side only) therefore needs `--no-parity on`. Nothing is written to `data/`; one process = one data set (children of `--jobs` rebuild it
  from the same file and flags).
- **Line keys** (documented in `WaveBatch`): `push {lane id: [[s, front team 0, front team 1], ...]}` every 30 s: the front of a team = the farthest `path_s` of its living, released wave
  vehicles on that lane minus half the lane's length = signed m past the lane midpoint toward the enemy (null = none alive); `contact` per lane = `(front0 - front1) / 2` at the last sample
  where both exist (m from the centre, + = toward team 1's HQ); `pairs [[lane, wave, winner 0|1|-1|null, s]]`: wave k of team 0 against wave k of team 1 on one lane, the winner is the side
  with units of that wave alive when the other wave's units are all dead (-1 = both died in the same tick, null = both alive at the time-out); `structures_fell [{label, objective, def, team, s,
  killer_wave, killer_kind, enemy_waves_alive}]` (HQ excluded); `kills {team: {kind: n}}` (units of that team destroyed), `gold_offered {team: {kind: gold}}` (their `wave_gold`, structures
  excluded; no tank is paid, it is what the enemy could earn), `killed_by {victim kind: {killer kind | tank | none: n}}`, `alive_end`, `waves_spawned`, `hq_fell [[team, s]]`, `errors`, `defender_stats`. Every line also records what produced it: `override` (`{path, hash}`: the file path as given, "" with flags only, and the first
  12 hex digits of the SHA-256 of the merged match rules, economy and named units with sorted keys; null = the data as loaded), `hq_open` (the data's `hq_needs_depot` is false), `range`, `level` (the
  defender's bot level; recorded always). The summary carries them from the first line and prints them.
- **Summary**: push mean / median per minute (sample at t s -> minute ceil(t / 60)) per team and per side; final contact point (n, mean, median, min, max, per lane); pairings: team 0 share and
  (roster sides) Germany share with a Wilson 95 % CI over the decided pairs and a verdict (`PASS: 0.5 inside the CI` / `FAIL`; the **mirror check** is the team 0 share of a `--roster mirror` run, in a
  sides roster it is informational), wins per wave number; **the same share, CI and verdicts per lane** (`pairs.by_lane`, printed with the lane's mean contact point), because the lanes of a map can be lopsided and cancel in the total (on `lanes_03`
  team 0 wins the north lane about 83 : 424 and the south lane about 423 : 80: a total near 50 % passes the mirror check, each lane fails it); front pillbox: first-fall time per team (median / min / max, `none` = runs where none fell) and the wave of the unit that made the first fall;
  per side: waves spawned, units lost / killed by kind, **gold on offer per wave** by kind (the `wave_gold` of that side's units killed, divided by that side's waves spawned); the kill matrix; the defender.
- Limits: pairings of one run share a seed and a map, so the CI treats them as independent (it is too narrow for a few runs: use 20+ runs); a wave that never meets the enemy wave (killed by a structure)
  still counts; the push distance uses `path_s` (a unit pushed off its path stands still in it); a removed structure leaves its rubble obstacle.

**Sanity batch (2026-12-01, before the playtest fixes and the siege round; `--runs 12 --seed 1 --level normal --minutes 25 --jobs 6`, nothing tuned):**
12 of 12 time-outs, no HQ kill (both HQs at 3000 in 11 runs, 2997 in one); first depot capture median 129 s (110-759 s, 9 runs); tier-ups (first tank
of that tier bought, median) Germany T1 211 s / T2 465 s, Allies T1 237 s / T2 473 s (T1 reached by 97 of 120 seats, T2 by 102); gold earned per seat
(median) 1608 / 4030 / 7115 at 5 / 10 / 15 min; TTK median 25.1 s (p25 13.1, p75 71.0); waves alive (mean) Allies 13.8 / 17.6 / 22.7 / 29.8 at 5 / 10 / 15 / 20 min vs
Germany 9.7 / 9.8 / 10.2 / 17.8; kills Allies > Germany in 10 of 12 runs; mode shares about fight 45 %, capture 15-21 %, advance 12 %, dead 8-13 %, recall + heal
~11 %, assault 0-1 %; stuck 993 in 12 runs, `shop_refused` 0, bot errors 0; 329 ticks per wall second over 6 processes (~55-80 per process). Two scratch
experiments (data changed in a copy only, 8 runs each): `hq_needs_depot` false -> 8 / 8 time-outs, 0 HQ damage; `respawn_s` x3 -> 1 HQ kill (24:52).
The siege / late push round (above) did not change it either. The stall is open for the architect / David (B159).


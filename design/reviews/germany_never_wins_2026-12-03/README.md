# Why Germany never wins in bot batches (2026-12-03, task `batch-tools`)

Step 0 of the [progression overhaul](../../specs/progression_overhaul.md#build-order) asked: is "Germany never wins"
(0 of 134 decided 5v5 bot matches, Allies win every skirmish batch, the German tier 3 tank lost all four tier 3 duels,
seat order seemed to decide close duels) a **bug** (seat / tick order, bot builds) or **numbers**?

**Answer: numbers, not a bug.** No seat, team-index, tick-order or map-side bias was found in code or in batches.
The Allied lead comes from data: the wave armoured car and the tier 0 Pz II vs Stuart matchup, then the gold / tier-up
lead those kills buy. Nothing in `sim/` needed fixing; three bot / map findings are filed as bugs (lane spread, stuck
spot, a stagger inconsistency; B275-B277) but none of them favours a side. The side gap itself is B274 (for
`balance-overhaul`), with B160 / B172 / B187 / B203 / B211 updated.

Sources: `balancer` batches (measurements and commands in [measurements.md](measurements.md), duel seat table in
[duel_table.md](duel_table.md), scripts in [scripts/](scripts/), raw JSON lines outside git in
`/data/art/work/panzer_lanes/germany_inv/out/`), an `explore` code audit of tick and seat order, and the new batch
tool options of this task ([ai_and_balance "As built"](../../specs/ai_and_balance.md)).

**Data these batches used:** main before ADR 0052 / tu-schema / tu-sim landed: `face_damage_mult` front 0.8, side and
rear 1.15, roof 1.15; depots heal (`depot_heal_per_s` > 0); kits / engines / tier timers of the old shop. Match runs:
3v3, `--waves light --range short --minutes 20 --seed 1`, `lanes_01` unless stated; duels head-on on `duel_arena`,
100 runs, `--level normal`. Not rerun after those changes (architect's instruction); the last column says whether
they could plausibly shift each cause.

## Ranked causes

| # | Cause | Kind | Evidence (batch, n, numbers) | Could ADR 0052 (faces 100/120/150, no depot heal) shift it? |
|---|---|---|---|---|
| 1 | **Wave armoured car:** the German Sd.Kfz. 222 (pen 26, 20 dmg, front 14) vs the Allied M8 (pen 48, 40 dmg, front 19) | numbers (wave data, `data/units/`) | Sides, swap on, 12 runs: Germany minus Allies tank kills -9.8 +- 2.7 per run, Germany ahead 0 / 12. Same with only the armoured car swapped between the sides: -1.2 +- 1.6 (ahead 4 / 12); all six wave units swapped: -2.7 +- 2.9 (3 / 12) and the waves-alive gap flips (B160: Allies 11.8 vs 7.8 alive at 20 min -> Germany 11.9 vs 7.8). Only 9-23 % of tank deaths come from wave units, so the effect is indirect (lane pressure, where the tank fights happen); mechanism not separated | Unlikely: both cars take the same new face multipliers; the pen / damage gap stays |
| 2 | **Tier 0: Pz II vs Stuart** (Pz II 2 cm pen 35 vs Stuart front ~45 effective; Stuart pen 64 vs Pz II front) | numbers (tank / gun data) | Duel 100 / 100 Stuart in either seat. Waves off, 12 runs: gap -14.2 +- 4.7, of which ~9.6 kills per run at tier 0 (family K/D Pz II 0.19, Stuart 3.69; Pz II = 39-43 % of all German deaths). Knock-on: Allied bounty / assist / depot gold higher (bounty 2129 vs 1454 per seat), tier 2 at 523 s vs 689 s median | Little: the pen cliff stays; rear 150 % helps flankers of both sides (the Stuart flanks too) |
| 3 | **Tier 3 and the German TDs** | numbers | Family K/D (sides batches): Pershing 3.44-5.43 vs Panther 0.38-0.50 (few deaths, small sample); StuG III 0.45, Jagdpanzer IV 0.53 vs M10 0.85. Tier 1-2 tanks near parity (Pz III 0.97 vs Crusader 1.04). Duel m4_75 vs pz4h: M4 100 / 100 whichever seat (the Pz IV H is in `retreat` 40 % of its time) | Possibly: front 100 % raises damage on the thick fronts the Pershing / Churchill rely on; the overhaul retunes these anyway |
| 4 | **Nobody wins:** 0 HQ kills in 100+ 3v3 light-wave runs on both maps | pacing (B202), not a side cause | Every run timed out; "Germany never wins" here means "the Allies take the kills" | Depots not healing may make pushes stick a little better; not measured |
| 5 | Depot captures and healing | numbers (follows 1-2) | Allied depot gold 1348 vs 1032 per seat (waves off) | Yes, slightly in Germany's favour: the side holding more depots no longer heals there |

### Ruled out (with evidence)

- **Seat order in duels:** same tank in both seats, `--swap off`, 100 each: seat 0 won pz4g 49 % [37-62], m4_75 51 %
  [40-61], Stuart 57 % [45-68], Pz II 52 % [41-62] of decided duels. The old "m4_75 in seat 1 wins 73 %" does not
  reproduce at today's short range scale (it was measured at the old scale). With the new jitter: pz4g mirror 49.5 %
  of decided [39-60], seat 0 54.9 %.
- **Team index / map side:** mirror matches (both teams the same nation, 8 runs each): Germany mirror team 0 minus
  team 1 -2.2 +- 2.7 kills, Allies mirror +1.9 +- 1.9 (opposite signs, inside noise). Sides with swap on vs off: the
  same gap (-9.8 vs -9.7 on the even / odd runs; -8.6 with swap off).
- **Bot think stagger (ADR 0046, B211):** on vs off changes the sides matches nothing (-10.1 vs -9.8, 0 / 12 both).
  In mirror duels it does shift the seat share (pz4g 49 -> 33 %, Stuart 57 -> 68 %) and cuts mutual kills
  (pz4g 43 -> 15 %): a duel-only artefact of a one-tick phase shift, so it stays off.
- **Tick / shell order (code audit):** every shot of a tick is created before any hit lands; hits resolve in shell
  id order and a later lethal shell on a dead tank only loses the kill credit; a dead tank's shell in flight still
  hits (hence the many mutual kills in mirror duels, counted as draws); vision rays are symmetric; bots all read the
  pre-step state; per-seat rng streams are independent. Waves spawn team 0 first and ties in wave targeting go to the
  lower unit id: symmetric in expectation and nation-blind.
- **Map symmetry:** `lanes_01`, `lanes_02` (obstacles, ground, objectives, `hq` starts), `duel_arena` head-on and
  `skirmish_01` are exact point mirrors (checked by script). Only `free_roam` starts, `mid_duel` on `lanes_02` and
  `flank` on `duel_arena` are not mirrored (not used by the side batches).
- **Bot builds / shop plans:** no side-specific entries in `data/ai/*.json` or `bot_shopper.gd`, every planned family
  and configuration exists; both sides buy the same kinds (repair kits, engine / gun / kit upgrades), `shop_refused` 0.

### Skirmish (no waves, no gold; 3v3, 6 runs each)

Tier 0: Allies 6 - 0; tier 1: 3 - 3; tier 2: Allies 5 - 1. Consistent with causes 2 and 3 (tier 1 at parity).

## Bot / map findings (bugs, filed)

- **All bots of a 3v3 team take one lane** on both maps: `data/ai/match.json lane_by_role` gives medium, heavy and td
  lane 0; `match_bot.gd _assign_role_and_lane` reads it per slot, and 3v3 seats are slots 0-2 = medium, heavy, td. On
  lanes_02 both teams' lane 0 is `lane_north` (z = -75), so the teams meet; the south lane carries only waves and its
  depots were never captured (probe: 3 seeds x 6 seats, 0 live samples at z > 30). 5v5 splits 3 / 2. Options (not
  decided here): a `lane_by_role` per team size, a lane-balance rule in the assignment, or leave it (David plays the
  human seat). B275.
- **Stuck spot on lanes_02:** 11 of 21 stuck points over 3 seeds within 25 m of (-105, -72), the approach to the
  west north-lane depot (`wall_w_n1`, `traps_depot_w_n`, `bld_depot_w_n`), 2 at the east twin (108, -75). Matches the
  6 stuck events of the `lanes02-default` smoke. B277.
- **Match bot think phase ignores `brain.think_stagger`:** `match_bot.gd` always sets `_next_think = tick + seat %
  think_ticks`, so each team-1 bot's match-level think runs one tick after its team-0 counterpart. The mirrors show no
  measurable effect; S4 consistency note. B276.

## Batch tools added (step 0, part A)

Duel `--jitter off|on|M,DEG` (on = 8 m / 20 deg, a seeded, decorrelated start offset per place), `--pairs on|off`
(runs 2k / 2k+1: same seed and layout, tanks swapped), `results_by_face`, `ricochet_by_cause`, a Wilson 95 % interval,
seat-0 share and pair counts; match per-seat XP by reason / tier / family (from `crew_xp`, or `tank_xp` once the sim
sends it), time by family / tier, gold by source per minute (`wave`, `bounty`, `assist`, `depot`, `other`, `passive`)
and unspent gold per minute. Details: [ai_and_balance "As built"](../../specs/ai_and_balance.md).

What jitter shows: identical tanks with jitter come out at 45-55 %; different tanks stay decided by data
(m4_75 vs pz4h with jitter and pairs: M4 won both runs in 46 of 50 pairs). So the near-deterministic duels of the
baseline were a property of the tanks, not of the start; jitter makes the intervals honest.

## Not separated / not measured

- Why the armoured car matters so much when wave units cause only 9-23 % of tank deaths (lane pressure is the
  likely path; bot target choice around wave units is unmeasured).
- A tier 0 swap variant (only the family K/D estimates its share); 5v5 normal waves (the 0 / 134 batches) were not
  rerun, 3v3 light waves were used throughout.
- Whether the Pz IV H's 40 % retreat share against the M4 is a bot threshold or just its losing trade.
- Effect of ADR 0052 and the new upgrade tree: measure in `balance-overhaul` with the new tools.

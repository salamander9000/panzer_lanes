# AI and balance tests

- Status: ready for the duel (Phase 1); draft for matches (Phase 2-3)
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
- Ricochets 10-25 % of hits between good bots; chip hits rare (< 15 %).
- Mirror matches: side win rate 45-55 %; sides matches: 40-60 %.

## Determinism check

`tools/batch.sh duel --runs 3 --seed 7` twice gives byte-identical JSON lines.

## As built

(filled in by the implementing orchestrator)

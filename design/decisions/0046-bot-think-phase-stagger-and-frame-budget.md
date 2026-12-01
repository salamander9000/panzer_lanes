# 0046: Bot think phases staggered by seat; the game drops sim time under overload

- Status: Accepted
- Date: 2026-12-01
- Decided by: orchestrator (perf-60fps, roadmap 2b.1)

## Context

60 fps in a full match is required ([ADR 0043](0043-small-fights-first-fight-fits-the-screen.md)). The sim, bots, fog and HUD all
run on the main thread. Profiling (`tools/perf_match.sh`) showed tick spikes of 28-40 ms when every duel brain of a 5v5 did its heavy
think (cover / clear-spot search, hull angle, shot evaluation) on the same tick, because they all started on tick 0 with the same
interval. And a slow frame made the game step up to 5 catch-up ticks in the next one, which made that one slower (a spiral).

## Decision

1. **Think phase stagger** (`data/ai/difficulty.json` `brain.think_stagger`, on): the first think of seat n waits
   `n mod think_interval_ticks` ticks. The think interval is unchanged; no other behaviour changes. Deterministic (seat id only).
   Off gives exactly the old behaviour (pinned by `test_think_stagger_off_is_the_old_behaviour`).
2. **Frame budget** (`data/view/duel.json` `max_sim_ms_per_frame`, view only): a frame always runs the due tick, then more only while
   they fit the budget; leftover time is dropped. An overloaded machine plays in slow motion instead of freezing. The sim is unchanged.
3. The sim stays on the main thread for now. Moving it to a worker thread (snapshots for the views) is the next step if single-thread
   costs do not leave headroom ([BUGS](../BUGS.md) row of the perf follow-up).

## Consequences

- 15 min 5v5 seed 1: max tick 28-39 -> 14-16 ms, p99 7.5-10.8 -> 6.2 ms, no tick over 16.7 ms. A 20-run 5v5 batch shows no
  difference beyond noise. `test_match_bot` `PINNED_HASH` was re-pinned; skirmish and match bots behave slightly differently tick by tick.
- Pure optimisations elsewhere keep every hash; this is the only behaviour change of 2b.1.

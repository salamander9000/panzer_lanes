# 0046: The game drops sim time under overload; bot think stagger built but off

- Status: Accepted
- Date: 2026-12-01
- Decided by: orchestrator (perf-60fps, roadmap 2b.1)

## Context

60 fps in a full match is required ([ADR 0043](0043-small-fights-first-fight-fits-the-screen.md)). The sim, bots, fog and HUD all
run on the main thread. Profiling (`tools/perf_match.sh`) showed tick spikes of 28-40 ms when every duel brain of a 5v5 did its heavy
think (cover / clear-spot search, hull angle, shot evaluation) on the same tick, because they all started on tick 0 with the same
interval. And a slow frame made the game step up to 5 catch-up ticks in the next one, which made that one slower (a spiral).

## Decision

1. **Think phase stagger** (`data/ai/difficulty.json` `brain.think_stagger`, **off**): when on, the first think of seat n waits
   `n mod think_interval_ticks` ticks (interval unchanged, deterministic). It was meant as perf only, but a 40-80-run A/B (balancer,
   2026-12-02) showed it shifts outcomes: duel pz4h vs m4_75 head-on, pz4h wins 16.5 -> 28.5 % (p = 0.006; seat order breaks the
   shared first tick), 5v5 timeouts 9 -> 24 % (p = 0.02), m4_75 mirror duel timeouts 4 -> 19 %; skirmish 3v3 unaffected. "No balance
   changes" wins over the spike cut, so the key stays off (the old behaviour, pinned by `test_pinned_match_hash`). A variant that keeps
   a duel's seats in phase (stagger only the heavy searches, not the first decision) is B205.
2. **Frame budget** (`data/view/duel.json` `max_sim_ms_per_frame`, view only): a frame always runs the due tick, then more only while
   they fit the budget; leftover time is dropped. An overloaded machine plays in slow motion instead of freezing. The sim is unchanged.
3. The sim stays on the main thread for now. Moving it to a worker thread (snapshots for the views) is the next step if single-thread
   costs do not leave headroom ([BUGS](../BUGS.md) B203).

## Consequences

- With the stagger on: 15 min 5v5 seed 1 max tick 28-39 -> 14-16 ms, p99 7.5-10.8 -> 6.2 ms. Off, the pure optimisations alone give
  max ~16-28 ms, p99 ~7 ms; the game's frame budget absorbs those spikes.
- Every hash of 2b.1 equals the pre-perf code; the frame budget changes only how fast the game advances under overload.

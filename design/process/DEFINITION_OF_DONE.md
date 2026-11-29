# Definition of done

A change is done when the **always** items hold and the items of its **verification level** hold. The brief names
the level and a time budget; when it doesn't, the level is **Smoke**.

## Always

- [ ] `tools/validate_data.sh`, `tools/test.sh` and `tools/check_doc_links.sh` are green (read the output, not only
      the exit code). The coder runs them and reports them.
- [ ] Every new rule or algorithm has a GUT test (happy path; an edge case where it matters).
- [ ] `sim/` stays deterministic: seeded RNG, fixed tick, no nodes, no clock reads, no order-dependent iteration
      (sort dictionaries / ids before iterating).
- [ ] Rules only in `sim/`; `game/` only renders and turns input into commands.
- [ ] No tank, gun, item or rule numbers in code; new values in `data/` with honest `source` / `estimated` (+ `refs`).
- [ ] After a visual change, a screenshot or video was looked at.
- [ ] Docs updated **in the same commit**: spec ("As built"), GDD if the game as decided changed, ROADMAP item,
      STATUS, an ADR if a decision was taken, APPROVALS if David must look, BUGS rows for leftovers.
- [ ] Assets: CC0 / CC BY or our own work, credit line in `CREDITS.md`, nothing from `/data/art/archive/`
      (public repo), rules in [ASSETS.md](ASSETS.md).
- [ ] Worked in a task worktree and finished as in [WORKFLOW](WORKFLOW.md#worktree-per-task); explicit paths, pushed.

## Verification levels

| Level | When | What runs (on top of "Always") | Budget |
|-------|------|--------------------------------|--------|
| **Smoke** (default) | most features, data, tools, docs, art | one cheap sanity check: a 3-5 run `tools/batch.sh duel`, or the scene boots + 1 screenshot (`tools/shot.sh`) | ~5-10 min |
| **Feature check** | player-facing gameplay or UI | Smoke + one `gpt-playtester` pass (short scenario, <= 5 screenshots); `reviewer` if `sim/` changed non-trivially | ~15-20 min |
| **Full** | phase close, sim-core / determinism changes, or David asks | `tester` (determinism, edge cases), `reviewer`, Claude `playtester`; a short sanity batch (20 runs) that the feature works | as needed |

- **At most one fix round**; then commit what works and file the rest in [BUGS.md](../BUGS.md).
- **No balancing while features are being built** (David, 2026-11-30: "it doesn't have to be balanced at the moment, it
  just needs to do what it is supposed to"). Features are checked for function. Big balance batches only in a
  dedicated balance task (the architect schedules them, e.g. at a phase end) or when David asks.

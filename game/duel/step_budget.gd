class_name StepBudget
extends RefCounted
## The catch-up rule of the duel's fixed-step loop (view only, `data/view/duel.json` `max_steps_per_frame`, `max_sim_ms_per_frame`): how many sim
## ticks one rendered frame may run to catch up with real time. A slow frame owes several ticks; running them all makes the next frame
## slower still (a spiral and a frozen game). So a frame runs at least one due tick, then more only while they fit the time budget (and the
## step cap), and the time it could not simulate is dropped: under overload the game runs in slow motion instead of freezing.


## True when the loop may run another tick now. [param accumulator] seconds are owed, a tick is [param tick_dt] long, [param steps] have run in this
## frame, [param elapsed_us] / [param last_step_us] are the time all of them took and the last one took; [param max_steps] caps the ticks per
## frame and [param budget_us] the sim time per frame (0 = no time limit). The first due tick always runs.
static func may_step(accumulator: float, tick_dt: float, steps: int, max_steps: int, elapsed_us: int, last_step_us: int, budget_us: int) -> bool:
	if accumulator < tick_dt:
		return false
	if steps == 0:
		return true
	if steps >= max_steps:
		return false
	return budget_us <= 0 or elapsed_us + last_step_us <= budget_us


## What is left of [param accumulator] when the loop stopped: the whole ticks that were still owed are dropped (the fraction of a tick stays, so the
## render interpolation keeps its place).
static func leftover(accumulator: float, tick_dt: float) -> float:
	return fposmod(accumulator, tick_dt) if accumulator >= tick_dt else accumulator

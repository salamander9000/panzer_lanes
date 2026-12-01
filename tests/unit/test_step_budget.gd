extends GutTest
## StepBudget: the catch-up rule of the duel loop (task perf-60fps).

const DT: float = 1.0 / 30.0


func test_no_tick_due_no_step() -> void:
	assert_false(StepBudget.may_step(DT * 0.5, DT, 0, 5, 0, 0, 10000))


func test_first_due_tick_always_runs_even_over_budget() -> void:
	assert_true(StepBudget.may_step(DT * 3.0, DT, 0, 5, 0, 0, 1), "a tiny budget still allows the first tick")
	assert_true(StepBudget.may_step(DT, DT, 0, 5, 50000, 50000, 10000), "even when the clock already ran past it")


func test_more_ticks_only_while_they_fit_the_budget() -> void:
	assert_true(StepBudget.may_step(DT * 3.0, DT, 1, 5, 4000, 4000, 10000), "4 + 4 ms fits 10 ms")
	assert_true(StepBudget.may_step(DT * 3.0, DT, 2, 5, 6000, 4000, 10000), "6 + 4 ms is exactly the budget")
	assert_false(StepBudget.may_step(DT * 3.0, DT, 2, 5, 7000, 4000, 10000), "7 + 4 ms does not")


func test_step_cap_wins_over_budget() -> void:
	assert_false(StepBudget.may_step(DT * 9.0, DT, 5, 5, 1000, 200, 100000))
	assert_true(StepBudget.may_step(DT * 9.0, DT, 4, 5, 1000, 200, 100000))


func test_zero_budget_means_no_time_limit() -> void:
	assert_true(StepBudget.may_step(DT * 3.0, DT, 3, 5, 900000, 300000, 0))


func test_leftover_drops_whole_ticks_keeps_the_fraction() -> void:
	assert_almost_eq(StepBudget.leftover(DT * 3.25, DT), DT * 0.25, 1.0e-9)
	assert_almost_eq(StepBudget.leftover(DT * 0.4, DT), DT * 0.4, 1.0e-12, "nothing owed: unchanged")
	assert_almost_eq(StepBudget.leftover(DT, DT), 0.0, 1.0e-9, "exactly one tick owed and not run: dropped")

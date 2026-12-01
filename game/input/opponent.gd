class_name Opponent
extends RefCounted
## The choices for who plays seat 1 of the duel (start panel and pause menu share them) and the controller each makes.

## Option ids in menu order: nobody (a one-seat match: the duel adds no second tank), the idle target, then the bot levels
## (`data/ai/difficulty.json`).
const IDS: Array[String] = ["none", "still", "easy", "normal", "hard"]
const LABELS: Array[String] = ["Nobody (free roam)", "Still target", "Bot easy", "Bot normal", "Bot hard"]
const STILL := "still"
const NONE := "none"


## Menu index of [param id]; -1 when unknown.
static func index_of(id: String) -> int:
	return IDS.find(id)


## True when [param id] means no second seat at all (the duel builds a one-seat match).
static func is_none(id: String) -> bool:
	return id == NONE


## The [SeatController] for [param id] on [param seat_id] of [param match]: an [IdleController] for `still` (and `none`, which has
## no seat to control), else a
## [BotController] at that level ([param use_abilities]: it uses its abilities). An unknown id gives the idle target.
static func make_controller(id: String, db: DataDB, match: Match, seat_id: int, use_abilities: bool = false) -> SeatController:
	if id == STILL or id == NONE or not IDS.has(id):
		return IdleController.new()
	return BotController.new(db, match, seat_id, id, use_abilities)


## The controller for seat [param seat_id] of a match-mode game ([param match] has `match_rules`): an [IdleController] for `still` (and `none`),
## else a [MatchBotController] at that level, also as the 1v1 opponent (it replaces the duel brain there).
static func make_match_controller(id: String, db: DataDB, match: Match, seat_id: int, use_abilities: bool = true) -> SeatController:
	if id == STILL or id == NONE or not IDS.has(id):
		return IdleController.new()
	return MatchBotController.new(db, match, seat_id, id, use_abilities)


## Fills [param o] with the choices and selects [param selected_id].
static func fill(o: OptionButton, selected_id: String) -> void:
	for i in IDS.size():
		o.add_item(LABELS[i])
		o.set_item_metadata(i, IDS[i])
	o.select(maxi(index_of(selected_id), 0))

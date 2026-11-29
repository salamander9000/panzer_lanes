class_name Opponent
extends RefCounted
## The choices for who plays seat 1 of the duel (start panel and pause menu share them) and the controller each makes.

## Option ids in menu order: the idle target, then the bot levels (`data/ai/difficulty.json`).
const IDS: Array[String] = ["still", "easy", "normal", "hard"]
const LABELS: Array[String] = ["Still target", "Bot easy", "Bot normal", "Bot hard"]
const STILL := "still"


## Menu index of [param id]; -1 when unknown.
static func index_of(id: String) -> int:
	return IDS.find(id)


## The [SeatController] for [param id] on [param seat_id] of [param match]: an [IdleController] for `still`, else a
## [BotController] at that level ([param use_abilities]: it uses its abilities). An unknown id gives the idle target.
static func make_controller(id: String, db: DataDB, match: Match, seat_id: int, use_abilities: bool = false) -> SeatController:
	if id == STILL or not IDS.has(id):
		return IdleController.new()
	return BotController.new(db, match, seat_id, id, use_abilities)


## Fills [param o] with the choices and selects [param selected_id].
static func fill(o: OptionButton, selected_id: String) -> void:
	for i in IDS.size():
		o.add_item(LABELS[i])
		o.set_item_metadata(i, IDS[i])
	o.select(maxi(index_of(selected_id), 0))

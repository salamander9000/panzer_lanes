class_name BotController
extends SeatController
## Seat controller driven by a [DuelBot] (`sim/ai/`): the bot sees what a player would see and answers with the same
## [TankCommand]. It seeds itself from the match seed and the seat id, so a duel with the same match seed and the same
## player input plays out the same way. No rules here: this only forwards the bot's command.

## The wrapped bot; the debug overlay reads `last_behaviour`, `fire_block`, `target_id` and `aim_point` from it.
var bot: DuelBot = null
## `easy`, `normal` or `hard`.
var level: String = "normal"

var _warned: bool = false


## A fresh bot for seat [param seat_id] of [param match] at [param p_level]; [param use_abilities] lets it use its Q / E abilities
## ([member DuelBot.use_abilities]). Make a new controller for every new match.
func _init(db: DataDB, match: Match, seat_id: int, p_level: String, use_abilities: bool = false) -> void:
	level = p_level
	bot = DuelBot.new(db, match, seat_id, p_level)
	bot.use_abilities = use_abilities
	_warn_errors()


## The bot's command for the coming tick (called once per tick before `Match.step`).
func command_for(match: Match, _tank_id: int) -> TankCommand:
	var cmd := bot.command_for_tick(match)
	_warn_errors()
	return cmd


func _warn_errors() -> void:
	if _warned or bot.errors.is_empty():
		return
	_warned = true
	push_warning("bot (%s) has errors, it only sends neutral commands: %s" % [level, ", ".join(bot.errors)])

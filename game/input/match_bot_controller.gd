class_name MatchBotController
extends SeatController
## Seat controller driven by a [MatchBot] (`sim/ai/`): the match brain (lanes, waves, depots, shop) on top of the duel brain. Like the
## [BotController] it only forwards the bot's command; a bot seeds itself from the match seed and its seat. The HUD's F3 overlay and name
## tags read the public fields of [member bot] (`role`, `lane`, `mode`, `errors`). No rules here.

## The wrapped bot.
var bot: MatchBot = null
## `easy`, `normal` or `hard`.
var level: String = "normal"

var _warned: bool = false


## A fresh bot for seat [param seat_id] of [param match] at [param p_level]; [param use_abilities] lets it use its Q / E abilities. Make a
## new controller for every new match.
func _init(db: DataDB, match: Match, seat_id: int, p_level: String, use_abilities: bool = true) -> void:
	level = p_level
	bot = MatchBot.new(db, match, seat_id, p_level, use_abilities)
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
	push_warning("match bot %d (%s) has errors, it only sends neutral commands: %s" % [bot.seat_id, level, ", ".join(bot.errors)])

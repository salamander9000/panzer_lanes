class_name MatchBot
extends RefCounted
## Match brain (roadmap 3.7; design/specs/ai_and_balance.md "Match brain"). STUB: the API is fixed, the brain is being built.
## Wraps a [DuelBot] (the tank fight) and adds lane choice, wave following, depots, retreat, shopping.

## Data problems (unknown level, bad seat); non-empty = neutral commands only.
var errors: PackedStringArray = PackedStringArray()
var seat_id: int = 0
## The role the bot plays in its team (`data/ai/match.json`), e.g. `heavy`.
var role: String = ""
## The lane index it plays on (`MatchState.lane_paths[team][lane]`).
var lane: int = 0
## What the match brain does now: `advance` | `fight` | `units` | `capture` | `defend` | `recall` | `heal` | `shop` | `dead`.
var mode: StringName = &"advance"
## Ticks spent per mode (metrics).
var mode_ticks: Dictionary = {}
## Shop commands sent (metrics).
var shop_sent: int = 0
## The duel brain that runs the tank fight.
var duel: DuelBot = null


func _init(db: DataDB, m: Match, p_seat_id: int, p_level: String, p_use_abilities: bool = true) -> void:
	seat_id = p_seat_id
	duel = DuelBot.new(db, m, p_seat_id, p_level)
	duel.use_abilities = p_use_abilities
	errors = duel.errors


## The command for the coming tick; call once per tick before `Match.step`.
func command_for_tick(m: Match) -> TankCommand:
	return duel.command_for_tick(m)

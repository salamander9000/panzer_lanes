class_name DepotState
extends RefCounted
## Ownership and capture progress of one `depot` objective of the map (match mode). In [member MatchState.depots] in map
## objective order.

## Capture state names of `capture_progress` events and [member report_state].
const STATE_IDLE: String = "idle"
const STATE_CAPTURING: String = "capturing"
const STATE_CONTESTED: String = "contested"
const STATE_DECAYING: String = "decaying"

## Objective id (`depot_w`).
var id: String = ""
var pos: Vector2 = Vector2.ZERO
var radius_m: float = 0.0
## The team the map gives it to (the HQ gate looks at this), and the team that holds it now.
var map_team: int = 0
var owner: int = 0
## Capture progress of the enemy of [member owner], 0..1.
var progress: float = 0.0
## What the last `capture_progress` event said, and when (events are sent on a change and every N ticks while it moves).
var report_state: String = STATE_IDLE
var report_tick: int = -1000000
## Id of this depot's bunker unit (-1 = none); it follows the owner.
var bunker_unit: int = -1


func hash_into(ctx: HashCtx) -> void:
	ctx.put_string(id)
	ctx.put_int(map_team)
	ctx.put_int(owner)
	ctx.put_float(progress)
	ctx.put_string(report_state)
	ctx.put_int(report_tick)
	ctx.put_int(bunker_unit)

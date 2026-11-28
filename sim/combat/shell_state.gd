class_name ShellState
extends RefCounted
## One shell in flight. `prev_pos -> pos` is the segment it flew in the last tick (a shell fired this tick has
## `prev_pos` at the muzzle).

var id: int = 0
## Tank id of the shooter (a shell never hits its owner).
var owner: int = 0
var pos: Vector2 = Vector2.ZERO
var prev_pos: Vector2 = Vector2.ZERO
## Unit direction.
var dir: Vector2 = Vector2.ZERO
## Distance flown so far, metres.
var travelled: float = 0.0
var speed: float = 0.0
## Ammo kind ("ap" in Phase 1).
var ammo: String = "ap"
## Flight memory for low cover: the distance `travelled` at which the path last left a low obstacle (-1 = never),
## that obstacle's id and the exit point.
var low_exit_travelled: float = -1.0
var low_exit_id: String = ""
var low_exit_point: Vector2 = Vector2.ZERO


func hash_into(ctx: HashCtx) -> void:
	ctx.put_int(id)
	ctx.put_int(owner)
	ctx.put_vec2(pos)
	ctx.put_vec2(prev_pos)
	ctx.put_vec2(dir)
	ctx.put_float(travelled)
	ctx.put_float(speed)
	ctx.put_string(ammo)
	ctx.put_float(low_exit_travelled)
	ctx.put_string(low_exit_id)
	ctx.put_vec2(low_exit_point)

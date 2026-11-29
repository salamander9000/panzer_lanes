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
## Height (m above the ground) at which the shell reaches its target; shells fly flat in 2D and this decides only
## which part of a tank they hit (ADR 0015). Set at fire time by [method Gun.update]; the default 0 (a shell
## made by hand, e.g. in tests) is low enough for a hull hit.
var hit_height: float = 0.0
## Fire-time aim (ADR 0015): the intended target's id (-1 = none near the aim point), the aimed height before the
## vertical error, and whether the target was hull-down (aimed at the turret). Informational (events, tests).
var aim_target: int = -1
var aim_height: float = 0.0
var aim_hull_down: bool = false
## Ids of tanks the flight line has crossed without a hit (the shell was above hull and turret, or missed the
## turret); a tank in this list is not tested again.
var over_ids: Array[int] = []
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
	ctx.put_float(hit_height)
	ctx.put_int(aim_target)
	ctx.put_float(aim_height)
	ctx.put_bool(aim_hull_down)
	ctx.put_int(over_ids.size())
	for i in over_ids:
		ctx.put_int(i)

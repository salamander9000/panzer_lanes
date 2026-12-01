class_name WreckState
extends RefCounted
## A destroyed tank's hull, kept as an obstacle for movement only (tanks collide with it; shells fly through it, ADR 0043) until `expires_tick` (-1 = until match end).

var tank_id: int = 0
## Obstacle id used in events: `wreck_<tank id>`.
var id: String = ""
var center: Vector2 = Vector2.ZERO
var heading: float = 0.0
var length_m: float = 0.0
var width_m: float = 0.0
var expires_tick: int = -1
var poly: ConvexPoly = null


static func from_tank(t: TankState, p_expires_tick: int) -> WreckState:
	var w := WreckState.new()
	w.tank_id = t.id
	w.id = "wreck_%d" % t.id
	w.center = t.pos
	w.heading = t.heading
	w.length_m = t.def.hull_length_m
	w.width_m = t.def.hull_width_m
	w.expires_tick = p_expires_tick
	w.poly = t.hull_obb().to_poly()
	return w


func hash_into(ctx: HashCtx) -> void:
	ctx.put_int(tank_id)
	ctx.put_vec2(center)
	ctx.put_float(heading)
	ctx.put_int(expires_tick)

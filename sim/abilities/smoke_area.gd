class_name SmokeArea
extends RefCounted
## A smoke cloud: a circle that blocks sight lines through it from `form_tick` (it takes a moment to form) until
## `end_tick` (exclusive). Shells pass through. See [Vision].

var id: int = 0
## Tank id that made it.
var owner: int = 0
var team: int = 0
var pos: Vector2 = Vector2.ZERO
var radius_m: float = 0.0
var form_tick: int = 0
var end_tick: int = 0


static func make(p_id: int, p_owner: int, p_team: int, p_pos: Vector2, p_radius: float, p_form: int, p_end: int) -> SmokeArea:
	var s := SmokeArea.new()
	s.id = p_id
	s.owner = p_owner
	s.team = p_team
	s.pos = p_pos
	s.radius_m = p_radius
	s.form_tick = p_form
	s.end_tick = p_end
	return s


## True while the cloud blocks sight at tick [param tick].
func blocks_at(tick: int) -> bool:
	return tick >= form_tick and tick < end_tick


func hash_into(ctx: HashCtx) -> void:
	ctx.put_int(id)
	ctx.put_int(owner)
	ctx.put_int(team)
	ctx.put_vec2(pos)
	ctx.put_float(radius_m)
	ctx.put_int(form_tick)
	ctx.put_int(end_tick)

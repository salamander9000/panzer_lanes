class_name PlayerController
extends SeatController
## The human seat: keys (input map actions) and the aim point set by the duel each frame -> one [TankCommand] per tick.
##
## Scheme A: W/S throttle, A/D steer (tank controls). Scheme B: screen-relative, see [SchemeB].

enum Scheme { A, B }

## Active control scheme.
var scheme: Scheme = Scheme.A
## World point under the cursor (third person: ahead of the turret). Set by the duel every frame before stepping.
var aim_point: Vector2 = Vector2.ZERO
## True while the fire button is held (set by the duel from input events).
var fire_held: bool = false
## Scheme B tuning (`data/view/controls.json` `scheme_b`).
var scheme_b_tune: Dictionary = {}
## When false the controller returns no command (menus, start panel).
var enabled: bool = true

var _fire_latch: bool = false


## A click shorter than a tick still fires once (the next command carries it).
func press_fire() -> void:
	fire_held = true
	_fire_latch = true


func release_fire() -> void:
	fire_held = false


func command_for(match: Match, tank_id: int) -> TankCommand:
	if not enabled:
		return null
	var tank := match.state.tanks[tank_id]
	var up := Input.is_action_pressed(&"move_forward")
	var down := Input.is_action_pressed(&"move_back")
	var left := Input.is_action_pressed(&"move_left")
	var right := Input.is_action_pressed(&"move_right")
	var throttle := 0.0
	var steer := 0.0
	if scheme == Scheme.A:
		throttle = float(int(up)) - float(int(down))
		steer = float(int(right)) - float(int(left))
	else:
		var ts := SchemeB.map(SchemeB.direction_of(up, down, left, right), SchemeB.is_reverse_only(up, down, left, right),
			tank.heading, tank.speed, tank.def.reverse_steer_inverted, scheme_b_tune)
		throttle = ts.x
		steer = ts.y
	var cmd := TankCommand.make(throttle, steer, aim_point, fire_held or _fire_latch)
	_fire_latch = false
	return cmd

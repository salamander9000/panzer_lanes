class_name TankCommand
extends RefCounted
## What a player or bot asks of one tank for one tick (design/specs/architecture.md "Commands").
##
## A tank without a command in a tick keeps its previous throttle, steer and aim point and does not fire.

## W/S, -1..1 (clamped by the sim).
var throttle: float = 0.0
## A/D, -1..1 (+1 = turn right, heading increases).
var steer: float = 0.0
## World point the turret turns towards.
var aim_point: Vector2 = Vector2.ZERO
## Fire if loaded.
var fire: bool = false
## Inventory slot (Phase 2+, ignored now); -1 = none.
var use_item: int = -1
## Target for call-ins / mines (Phase 3, ignored now).
var item_target: Vector2 = Vector2.ZERO
## Ability to use this tick: `""` = none, `"Q"` (role ability) or `"E"` (tank ability). Handled once per command; refusals
## cost nothing and send `ability_refused` ([Abilities]).
var ability: String = ""
## World point for abilities that take one (unused by the first set; kept for smoke shell / recovery assist).
var ability_target: Vector2 = Vector2.ZERO
## Crew skill id picked from the tank's open level-up offer (`""` = none).
var crew_pick: String = ""


## Shorthand for tests and bots.
static func make(p_throttle: float = 0.0, p_steer: float = 0.0, p_aim_point: Vector2 = Vector2.ZERO,
		p_fire: bool = false) -> TankCommand:
	var c := TankCommand.new()
	c.throttle = p_throttle
	c.steer = p_steer
	c.aim_point = p_aim_point
	c.fire = p_fire
	return c

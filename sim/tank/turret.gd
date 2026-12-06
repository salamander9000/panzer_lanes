class_name Turret
extends RefCounted
## Turret traverse (design/specs/tank_combat.md "Turret and gun"). Stateless rules over a [TankState].

const AIM_EPS: float = 1.0e-9


## One tick. First the hull rotation of this tick carries the turret; then the turret turns towards the aim point
## at most `traverse * dt` the shortest way. Casemate tanks keep the gun within +-`gun_arc` of the hull axis
## (it stops at the limit). Returns the absolute traverse of this tick (without the hull carry), for dispersion.
static func step(t: TankState, rules: SimRules) -> float:
	var def := t.def
	t.turret_yaw = SimMath.wrap_angle(t.turret_yaw + SimMath.angle_diff(t.prev_heading, t.heading))
	if not t.has_aim:
		return 0.0
	var to_aim := t.aim_point - t.pivot()
	if to_aim.length_squared() <= AIM_EPS:
		return 0.0
	var max_step := def.traverse_rad_s * rules.dt
	var bearing := SimMath.heading_of(to_aim)
	var before := t.turret_yaw
	if def.casemate:
		var rel := SimMath.angle_diff(t.heading, t.turret_yaw)
		var want := clampf(SimMath.angle_diff(t.heading, bearing), -def.gun_arc_rad, def.gun_arc_rad)
		rel = clampf(rel, -def.gun_arc_rad, def.gun_arc_rad)
		rel += clampf(want - rel, -max_step, max_step)
		t.turret_yaw = SimMath.wrap_angle(t.heading + rel)
	else:
		t.turret_yaw = SimMath.wrap_angle(before + clampf(SimMath.angle_diff(before, bearing), -max_step, max_step))
	return absf(SimMath.angle_diff(before, t.turret_yaw))


## True when the gun of [param t] points at [param aim_point] within [param tol_rad]: the angle between the turret yaw and the bearing from the
## pivot to the point (the line [method step] turns towards). A casemate whose hull is still pivoting, or a point beyond its arc, does not bear;
## the shell flies along the turret yaw, so this is what a ground-aimed shot needs to land at the aim point (B303). Pure; a point on the pivot bears.
static func bears_on(t: TankState, aim_point: Vector2, tol_rad: float) -> bool:
	var to_aim := aim_point - t.pivot()
	if to_aim.length_squared() <= AIM_EPS:
		return true
	return absf(SimMath.angle_diff(t.turret_yaw, SimMath.heading_of(to_aim))) <= tol_rad

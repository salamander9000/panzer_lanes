class_name SchemeB
extends RefCounted
## Control scheme B (test): screen-relative WASD. The camera is north-up, so screen up = north = heading 0. The pressed
## keys give one of 8 directions; the hull turns toward it and drives there. S alone reverses along the current
## heading. Pure mapping, tuning from `data/view/controls.json` (`scheme_b`).


## Desired world direction (unit [Vector2], +x east, +z south) of the pressed keys, or `Vector2.ZERO` for none (or for
## opposite keys cancelling). [param up] = W, [param down] = S, [param left] = A, [param right] = D.
static func direction_of(up: bool, down: bool, left: bool, right: bool) -> Vector2:
	var v := Vector2(float(int(right)) - float(int(left)), float(int(down)) - float(int(up)))
	return v.normalized()


## True for S alone: reverse along the current heading instead of turning toward south.
static func is_reverse_only(up: bool, down: bool, left: bool, right: bool) -> bool:
	return down and not up and not left and not right


## `Vector2(throttle, steer)` for the pressed direction.
##
## [param desired_dir] world direction (see [method direction_of]); zero = no keys = `(0, 0)`.
## [param reverse_only] S alone: `(-1, 0)`.
## [param heading] current hull heading (rad), [param speed] signed m/s (the sim flips steering while reversing when
## [param reverse_steer_inverted] is set, so the steer is flipped back here: the hull still turns toward the key).
## [param tune] = `controls.json` `scheme_b`: `deadband_deg` (no steer inside), `full_steer_deg` (full steer from
## there), `slow_start_deg` (throttle starts to drop), `stop_deg` (throttle = `min_throttle` from there on).
static func map(desired_dir: Vector2, reverse_only: bool, heading: float, speed: float,
		reverse_steer_inverted: bool, tune: Dictionary) -> Vector2:
	if reverse_only:
		return Vector2(-1.0, 0.0)
	if desired_dir.length_squared() < 1.0e-9:
		return Vector2.ZERO
	var err := SimMath.angle_diff(heading, SimMath.heading_of(desired_dir))   # + = turn clockwise = steer right
	var abs_deg := absf(rad_to_deg(err))
	var steer := 0.0
	if abs_deg > float(tune["deadband_deg"]):
		steer = signf(err) * minf(abs_deg / float(tune["full_steer_deg"]), 1.0)
	var slow_start := float(tune["slow_start_deg"])
	var stop := float(tune["stop_deg"])
	var min_throttle := float(tune["min_throttle"])
	var throttle := 1.0
	if abs_deg >= stop:
		throttle = min_throttle
	elif abs_deg > slow_start:
		throttle = lerpf(1.0, min_throttle, (abs_deg - slow_start) / (stop - slow_start))
	if speed < 0.0 and reverse_steer_inverted:
		steer = -steer
	return Vector2(throttle, steer)

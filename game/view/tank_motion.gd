class_name TankMotion
extends RefCounted
## Pure helpers of the tank model motion (track scroll, gun recoil, hull pitch, suspension bob). No nodes, no sim state:
## [TankView] feeds them distances / speeds measured on the interpolated render state. Numbers: `data/view/models.json`
## `motion`.


## Ground speed of the left and right track (m/s) from the hull speed [param speed] (m/s, + forward) and the turn rate
## [param turn_rate] (rad/s, + = clockwise = a right turn, the sim's heading convention). [param half_track_m] is the
## distance from the hull centre line to the middle of a track. A right turn makes the left track faster; a pivot turn
## (speed 0) gives opposite directions. `x` = left, `y` = right.
static func side_speeds(speed: float, turn_rate: float, half_track_m: float) -> Vector2:
	return Vector2(speed + turn_rate * half_track_m, speed - turn_rate * half_track_m)


## Change of the track material's scroll (`uv_offset.y`) for a track that moved [param side_dist_m] metres forward (negative =
## backwards). One texture tile is one track link ([param link_pitch_m]); the glb's V grows in the direction the belt
## moves when the tank drives forward, so the pattern has to move toward +V on the ground run: the offset shrinks.
static func scroll_delta(side_dist_m: float, link_pitch_m: float) -> float:
	return -side_dist_m / maxf(link_pitch_m, 0.001)


## Gun displacement (m, along the gun's local +Z = backwards) [param t_s] seconds after a shot: 0 before the shot, linear
## to [param dist_m] at [param back_s], linear back to 0 at `back_s + return_s`, 0 after.
static func recoil_offset(t_s: float, dist_m: float, back_s: float, return_s: float) -> float:
	if t_s <= 0.0 or t_s >= back_s + return_s:
		return 0.0
	if t_s < back_s:
		return dist_m * t_s / maxf(back_s, 1e-6)
	return dist_m * (1.0 - (t_s - back_s) / maxf(return_s, 1e-6))


## Hull pitch target (rad, + = nose up about the local X axis) for a longitudinal acceleration [param accel_mps2]
## (+ speeding up in the direction of travel; braking is negative): [param deg_per_mps2] degrees per m/s^2, clamped to
## +-[param max_deg]. The nose lifts when accelerating forward and dips when braking.
static func pitch_target(accel_mps2: float, deg_per_mps2: float, max_deg: float) -> float:
	return deg_to_rad(clampf(accel_mps2 * deg_per_mps2, -max_deg, max_deg))


## Suspension bob height (m): a sine of [param phase_rad] (which advances with the distance driven), amplitude
## [param amp_m] scaled by [param speed_frac] (0..1, |speed| / top speed).
static func bob_offset(phase_rad: float, speed_frac: float, amp_m: float) -> float:
	return sin(phase_rad) * amp_m * clampf(speed_frac, 0.0, 1.0)


## Exponential smoothing step: [param current] moves toward [param target] with time constant [param tau_s] over
## [param delta_s]; frame-rate independent. `tau_s <= 0` jumps to the target.
static func smooth(current: float, target: float, delta_s: float, tau_s: float) -> float:
	if tau_s <= 0.0:
		return target
	return current + (target - current) * (1.0 - exp(-maxf(delta_s, 0.0) / tau_s))


## Wheel rotation (rad about the axle) for a track that moved [param side_dist_m] metres forward: a wheel of radius
## [param radius_m] rolling on the track turns its top toward the front (-Z): a negative rotation about X.
static func wheel_angle_delta(side_dist_m: float, radius_m: float) -> float:
	return -side_dist_m / maxf(radius_m, 0.001)


## One step of the suspension kick spring: [param x] (pitch, roll in rad) and [param v] (rad/s) move for [param delta_s] seconds with stiffness [param k] (1/s^2) and damping
## [param c] (1/s), semi-implicit so it stays stable at any frame rate. Returns `[x, v]`. A bump sets `v` ([method kick_velocity]); the hull rocks and settles.
static func kick_step(x: Vector2, v: Vector2, delta_s: float, k: float, c: float) -> Array[Vector2]:
	var dt := clampf(delta_s, 0.0, 0.05)
	v += (-k * x - c * v) * dt
	x += v * dt
	return [x, v]


## The start velocity (rad/s) of the kick spring (stiffness [param k], damping [param c]) that peaks at [param peak_deg] degrees: the first peak of an under-damped spring
## `x = v0 / wd * exp(-z w t) * sin(wd t)` is at `t = atan2(wd, z w) / wd`.
static func kick_velocity(peak_deg: float, k: float, c: float = 0.0) -> float:
	var w := sqrt(maxf(k, 0.001))
	var z := c / (2.0 * w)
	if z >= 0.999:
		return deg_to_rad(peak_deg) * w
	var wd := w * sqrt(1.0 - z * z)
	var tp := atan2(wd, z * w) / wd
	var gain := exp(-z * w * tp) / wd * sin(wd * tp)
	return deg_to_rad(peak_deg) / gain


## Peak kick (deg) of a bump at [param impact_mps]: [param deg_per_mps] per m/s, at most [param max_deg].
static func kick_peak_deg(impact_mps: float, deg_per_mps: float, max_deg: float) -> float:
	return clampf(impact_mps * deg_per_mps, 0.0, max_deg)


## The rattle of a hull over fresh rubble: a sum of two sines (so it does not read as one tone) of [param phase_rad], amplitude [param amp] x [param strength] (0..1).
static func rumble(phase_rad: float, strength: float, amp: float) -> float:
	return (sin(phase_rad) * 0.6 + sin(phase_rad * 2.3 + 1.7) * 0.4) * amp * clampf(strength, 0.0, 1.0)

class_name ArtyView
extends RefCounted
## Pure helpers for the reticle of a ground-aimed gun (a deployed howitzer, ADR 0051, design/specs/artillery.md): where the aim point
## ends up, whether it is in reach, the rings drawn on the ground and the flight-time text. View only: the rules (the clamp to the minimum
## and maximum range, the scatter, the splash) are the sim's ([ShellAim], [GunDef], [Ballistics]); this repeats the clamp only to place the
## reticle where the shell will be aimed.


## [param aim] pushed into the ring `[min_m, max_m]` around [param origin] (the muzzle), as [method ShellAim.aim_at] clamps the aim distance for
## a ground-aimed gun; [param fallback_dir] (the turret direction) is used when the aim point lies on the origin.
static func clamp_aim(origin: Vector2, aim: Vector2, min_m: float, max_m: float, fallback_dir: Vector2) -> Vector2:
	var d := aim - origin
	var len := d.length()
	var dir := d / len if len > 1.0e-4 else fallback_dir
	return origin + dir * clampf(len, min_m, max_m)


## True when an aim [param dist_m] away is inside `[min_m, max_m]` (a gun without a minimum has `min_m` 0).
static func in_reach(dist_m: float, min_m: float, max_m: float) -> bool:
	return dist_m >= min_m and dist_m <= max_m


## [param segments] points of a circle of [param radius] m round [param centre] on the ground (sim plane), not closed.
static func ground_ring(centre: Vector2, radius: float, segments: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := maxi(segments, 3)
	for i in n:
		var a := TAU * float(i) / float(n)
		out.append(centre + Vector2(cos(a), sin(a)) * radius)
	return out


## The flight time text ([param fmt] = `hud.json` `artillery.flight_format`, e.g. "%.1f s"); "" when there is no flight.
static func flight_text(seconds: float, fmt: String) -> String:
	if seconds <= 0.0:
		return ""
	return fmt % seconds


## Where the shell of a ground-aimed gun comes down: the end of the preview path ([param path], the last point, x / height / z) on the ground
## plane; [param fallback] when the path is empty.
static func landing_of(path: Array[Vector3], fallback: Vector2) -> Vector2:
	if path.is_empty():
		return fallback
	var p: Vector3 = path[path.size() - 1]
	return Vector2(p.x, p.z)


## The enemy tanks of [param team] that are **revealed** now ([method Vision.is_revealed]: a deployed gun that fired lately), in id order. The sim's
## sight shapes ([VisionShape], the fog mask) do not include them, so the fog lights a disc round each one ([FogView]) and the minimap rings them.
static func revealed_enemies(state: MatchState, team: int) -> Array[TankState]:
	var out: Array[TankState] = []
	for t in state.tanks:
		if t.team != team and Vision.is_revealed(state, t):
			out.append(t)
	return out

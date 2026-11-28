class_name SimMath
extends RefCounted
## Small deterministic math helpers shared by the sim: headings and angles.
##
## Coordinates are `Vector2(x, z)`, +x east, +z south. Heading 0 = north (-z), clockwise positive, so the
## direction of heading `h` is `Vector2(sin h, -cos h)` and the right-hand side of a tank is `Vector2(cos h, sin h)`.


## Unit direction of a heading (radians).
static func dir(heading: float) -> Vector2:
	return Vector2(sin(heading), -cos(heading))


## Unit vector to the right of a heading (clockwise by 90 degrees).
static func right(heading: float) -> Vector2:
	return Vector2(cos(heading), sin(heading))


## Heading (radians) of a direction vector; the inverse of [method dir].
static func heading_of(v: Vector2) -> float:
	return atan2(v.x, -v.y)


## Wraps an angle into [-PI, PI).
static func wrap_angle(a: float) -> float:
	return wrapf(a, -PI, PI)


## Signed shortest rotation from [param from] to [param to] (radians, -PI..PI).
static func angle_diff(from: float, to: float) -> float:
	return wrapf(to - from, -PI, PI)

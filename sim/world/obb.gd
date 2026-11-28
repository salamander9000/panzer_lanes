class_name Obb
extends RefCounted
## Oriented box in the 2D plane: `forward` is the length axis, `right` the width axis (clockwise from forward).

var center: Vector2 = Vector2.ZERO
var forward: Vector2 = Vector2(0.0, -1.0)
var right: Vector2 = Vector2(1.0, 0.0)
var half_len: float = 0.0
var half_wid: float = 0.0


## Box centred on [param center], its length along [param heading] (radians, see [SimMath]) and its width across.
static func make(center: Vector2, heading: float, length: float, width: float) -> Obb:
	var b := Obb.new()
	b.center = center
	b.forward = SimMath.dir(heading)
	b.right = SimMath.right(heading)
	b.half_len = length * 0.5
	b.half_wid = width * 0.5
	return b


## The four corners: front-right, front-left, rear-left, rear-right.
func corners() -> PackedVector2Array:
	var f := forward * half_len
	var r := right * half_wid
	return PackedVector2Array([center + f + r, center + f - r, center - f - r, center - f + r])


## The same box as a [ConvexPoly].
func to_poly() -> ConvexPoly:
	return ConvexPoly.from_points(corners())

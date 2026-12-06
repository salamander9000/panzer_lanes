class_name EdgeArrowPlace
extends RefCounted
## Where an off-screen enemy's edge arrow stands (View only, pure): on the ray from the screen centre towards the enemy, as near the inset
## screen edge as it can get without covering a HUD panel (the bottom cluster, the minimap, the top strip). An enemy straight below you is
## otherwise pointed at by an arrow hidden under the cluster. The direction stays true: the arrow only slides back along its own ray.


## The position of an arrow for the enemy at [param v] (screen vector from [param centre]; the real distance does not matter), kept within
## [param half] (half size of the inset screen area) and clear of every rect of [param keepouts] by [param clear_px] (the arrow's half size).
## Walks back from the edge towards the centre in [param step_px] steps until the arrow box touches no keep-out; if none is free (a panel
## on the centre) the edge position is returned. Rects without an area are ignored.
static func place(centre: Vector2, v: Vector2, half: Vector2, keepouts: Array[Rect2], clear_px: float, step_px: float = 4.0) -> Vector2:
	var k := minf(half.x / maxf(absf(v.x), 1.0e-6), half.y / maxf(absf(v.y), 1.0e-6))
	var edge := centre + v * k
	if not _blocked(edge, keepouts, clear_px):
		return edge
	var len := (edge - centre).length()
	var dir := (edge - centre) / maxf(len, 1.0e-6)
	var d := len - step_px
	while d > 0.0:
		var p := centre + dir * d
		if not _blocked(p, keepouts, clear_px):
			return p
		d -= step_px
	return edge


static func _blocked(p: Vector2, keepouts: Array[Rect2], clear_px: float) -> bool:
	var box := Rect2(p - Vector2(clear_px, clear_px), Vector2(clear_px, clear_px) * 2.0)
	for r in keepouts:
		if r.has_area() and r.intersects(box):
			return true
	return false

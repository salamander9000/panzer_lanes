class_name VisionShape
extends RefCounted
## The area a team sees, as polygons in the sim plane (x, y = world x, z): the picture of the sight rule ([Vision]) for the
## fog of war (ADR 0016 amendment). Pure, stateless, deterministic: no RNG, no clock, sorted iteration; the same state gives
## identical arrays. The view only draws these; it decides nothing.
##
## **One shape per living allied tank**: its sight circle (radius [method Vision.own_range], centred on the hull centre) cut by
## the line-of-sight shadows behind `high` obstacles and wrecks, seen from the turret pivot: exactly the rule of
## [method Vision.team_sees_point] (range from the hull centre, line from the pivot). A point is inside a shape when that
## rule says the team sees it, except within about [constant TOLERANCE_M] of a shape's edge (the polygon is inscribed in the
## circle and its shadow edges are as exact as the ray angles, [constant ANGLE_EPS]). The inside of a blocker is not seen
## (the line to it hits it), so [method lit_blockers] names the blockers whose face is lit, for a view that wants to draw them
## as seen. A blinded viewer's personal picture is the team's shapes under a circle mask ([method personal_mask]), as in
## [method Vision.visible_enemies_for].
##
## **Smoke** is cut too, approximately: a formed cloud ends every ray that enters it; a ray starting inside a cloud ends at the
## cloud's far edge or at `smoke.inside_sight_m`, whichever is nearer (the same-cloud allowance of [method Vision.smoke_blocked]
## without its hull-corner subtleties).
##
## [codeblock]
## for poly in VisionShape.team_shapes(m.state, 0):
##     if Geometry2D.is_point_in_polygon(p, poly): ...
## [/codeblock]

## How far from a shape's edge the shape and [method Vision.team_sees_point] may disagree (m): the chord sag of the circle
## samples plus the angular epsilon at full range.
const TOLERANCE_M: float = 0.5
## Offset (rad) of the rays on either side of an obstacle vertex: the silhouette edge is as sharp as `ANGLE_EPS * range`.
const ANGLE_EPS: float = 1.0e-4
## Rays closer than this (rad) are not refined further.
const MIN_GAP: float = 2.0e-4
## A ray midway between two others is added when its point is farther than this (m) from the chord between them.
const REFINE_TOL_M: float = 0.1
const MAX_DEPTH: int = 11
const DEFAULT_CIRCLE_SAMPLES: int = 96
## Consecutive polygon points closer than this (m) are merged.
const DEDUPE_M: float = 1.0e-3


## The sight polygon of one tank (empty when it is dead or sees nothing): points in increasing ray angle around its turret
## pivot. [param circle_samples] rays are cast evenly round the circle; more are added at obstacle corners and where the outline
## jumps.
static func viewer_shape(state: MatchState, viewer: TankState, circle_samples: int = DEFAULT_CIRCLE_SAMPLES) -> PackedVector2Array:
	var out := PackedVector2Array()
	if viewer == null or not viewer.alive:
		return out
	var r := Vision.own_range(state, viewer)
	if r <= 0.0:
		return out
	var ctx := _Ctx.new()
	ctx.centre = viewer.pos
	ctx.range_m = r
	ctx.pivot = viewer.pivot()
	var reach := r + 1.0
	for poly in Vision.high_polys(state):
		if _near(poly, viewer.pos, reach):
			ctx.blockers.append(poly)
	for w in state.wrecks:
		if _near(w.poly, viewer.pos, reach):
			ctx.blockers.append(w.poly)
	ctx.inside_m = state.ability_rules.smoke_inside_sight_m if state.ability_rules != null else 0.0
	for sm in state.smokes:
		if sm.blocks_at(state.tick) and sm.pos.distance_to(viewer.pos) <= reach + sm.radius_m:
			ctx.smokes.append(sm)
	var angles: Array[float] = []
	var n := maxi(circle_samples, 8)
	for i in n:
		angles.append(-PI + TAU * float(i) / float(n))
	for poly in ctx.blockers:
		for v in poly.points:
			if v.distance_to(ctx.pivot) <= reach + 1.0:
				var a := atan2(v.y - ctx.pivot.y, v.x - ctx.pivot.x)
				angles.append(_wrap(a - ANGLE_EPS))
				angles.append(_wrap(a + ANGLE_EPS))
	for sm in ctx.smokes:
		var d := sm.pos - ctx.pivot
		var dist := d.length()
		if dist > sm.radius_m:
			var a := atan2(d.y, d.x)
			var half := asin(clampf(sm.radius_m / dist, 0.0, 1.0))
			for s in [-1.0, 1.0]:
				angles.append(_wrap(a + s * half - ANGLE_EPS))
				angles.append(_wrap(a + s * half + ANGLE_EPS))
	angles.sort()
	var ts: Array[float] = []
	var any := false
	for a in angles:
		var t := _ray(ctx, a)
		ts.append(t)
		any = any or t > DEDUPE_M
	if not any:
		return out
	var pts := PackedVector2Array()
	var count := angles.size()
	for i in count:
		pts.append(_point(ctx, angles[i], ts[i]))
		var j := (i + 1) % count
		var a1 := angles[j] + (TAU if j == 0 else 0.0)
		_refine(ctx, pts, angles[i], ts[i], a1, ts[j], 0)
	return _dedupe(pts)


## The shapes of [param team]: one per living tank of the team, in tank id order. Empty polygons are left out.
static func team_shapes(state: MatchState, team: int, circle_samples: int = DEFAULT_CIRCLE_SAMPLES) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for t in state.tanks:
		if t.team != team or not t.alive:
			continue
		var s := viewer_shape(state, t, circle_samples)
		if s.size() >= 3:
			out.append(s)
	return out


## The shapes the *player of tank [param viewer_id]* sees by: his team's, drawn under [method personal_mask]. A dead viewer
## gets the whole team (spectating), like [method Vision.visible_enemies_for].
static func personal_shapes(state: MatchState, viewer_id: int, circle_samples: int = DEFAULT_CIRCLE_SAMPLES) -> Array[PackedVector2Array]:
	if viewer_id < 0 or viewer_id >= state.tanks.size():
		return []
	return team_shapes(state, state.tanks[viewer_id].team, circle_samples)


## The circle that masks the personal picture as `(x, y, radius)`: a blinded living viewer sees only within `blinded.blind_sight_m`
## of itself ([method Vision.visible_enemies_for]); `radius < 0` = no mask.
static func personal_mask(state: MatchState, viewer_id: int) -> Vector3:
	if viewer_id < 0 or viewer_id >= state.tanks.size() or state.ability_rules == null:
		return Vector3(0.0, 0.0, -1.0)
	var me := state.tanks[viewer_id]
	if not me.alive or not Abilities.is_blinded(me):
		return Vector3(0.0, 0.0, -1.0)
	return Vector3(me.pos.x, me.pos.y, state.ability_rules.blind_sight_m)


## True when [param p] is inside the personal picture: in one of the [param shapes] and inside [param mask] (if any).
static func personal_contains(shapes: Array[PackedVector2Array], mask: Vector3, p: Vector2) -> bool:
	if mask.z >= 0.0 and Vector2(mask.x, mask.y).distance_to(p) > mask.z:
		return false
	for s in shapes:
		if Geometry2D.is_point_in_polygon(p, s):
			return true
	return false


## The `high` obstacles and wrecks whose face the [param shapes] light: a polygon whose corner, nudged `nudge_m` outward, is
## inside a shape. The sight rule does not see *inside* a blocker, so a view that draws the lit blockers (house roofs, walls) as
## seen adds these (grown a little with [method grow]). Sorted: obstacles in map order, then wrecks.
static func lit_blockers(state: MatchState, shapes: Array[PackedVector2Array], nudge_m: float = 0.3) -> Array[ConvexPoly]:
	var out: Array[ConvexPoly] = []
	if shapes.is_empty():
		return out
	var all: Array[ConvexPoly] = Vision.high_polys(state)
	for w in state.wrecks:
		all.append(w.poly)
	for poly in all:
		var lit := false
		for v in poly.points:
			var dir := v - poly.centroid
			var p := v + (dir.normalized() * nudge_m if dir.length() > 0.0 else Vector2.ZERO)
			for s in shapes:
				if Geometry2D.is_point_in_polygon(p, s):
					lit = true
					break
			if lit:
				break
		if lit:
			out.append(poly)
	return out


## [param poly]'s points moved [param m] metres away from its centroid (a slightly bigger outline).
static func grow(poly: ConvexPoly, m: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in poly.points:
		var dir := v - poly.centroid
		out.append(v + (dir.normalized() * m if dir.length() > 0.0 else Vector2.ZERO))
	return out


# --- ray casting ------------------------------------------------------------------------------------------------

class _Ctx:
	extends RefCounted
	var centre: Vector2 = Vector2.ZERO
	var pivot: Vector2 = Vector2.ZERO
	var range_m: float = 0.0
	var blockers: Array[ConvexPoly] = []
	var smokes: Array[SmokeArea] = []
	var inside_m: float = 0.0


## How far (m) a point on the ray from the pivot at [param angle] is still seen: the circle, the nearest blocker, smoke.
static func _ray(ctx: _Ctx, angle: float) -> float:
	var d := Vector2(cos(angle), sin(angle))
	var f := ctx.pivot - ctx.centre
	var b := f.dot(d)
	var cc := f.dot(f) - ctx.range_m * ctx.range_m
	if cc >= 0.0:
		return 0.0   # the pivot is outside its own range circle: nothing is seen
	var t := -b + sqrt(maxf(b * b - cc, 0.0))
	for sm in ctx.smokes:
		var g := ctx.pivot - sm.pos
		var gb := g.dot(d)
		var gc := g.dot(g) - sm.radius_m * sm.radius_m
		var disc := gb * gb - gc
		if disc < 0.0:
			continue
		var root := sqrt(disc)
		if gc > 0.0:
			if -gb - root > 0.0:
				t = minf(t, -gb - root)
		else:
			t = minf(t, minf(-gb + root, ctx.inside_m))
	for poly in ctx.blockers:
		if t <= 0.0:
			return 0.0
		var e := ctx.pivot + d * t
		if poly.max_pt.x < minf(ctx.pivot.x, e.x) or poly.min_pt.x > maxf(ctx.pivot.x, e.x) \
				or poly.max_pt.y < minf(ctx.pivot.y, e.y) or poly.min_pt.y > maxf(ctx.pivot.y, e.y):
			continue
		var hit := Sweep.segment_vs_poly(ctx.pivot, e, poly)
		if hit["hit"]:
			t *= float(hit["t_in"])
	return t


static func _point(ctx: _Ctx, angle: float, t: float) -> Vector2:
	return ctx.pivot + Vector2(cos(angle), sin(angle)) * t


## Adds the points between the rays `a0` and `a1` (exclusive) where the outline bends away from the chord.
static func _refine(ctx: _Ctx, pts: PackedVector2Array, a0: float, t0: float, a1: float, t1: float, depth: int) -> void:
	if a1 - a0 <= MIN_GAP or depth >= MAX_DEPTH:
		return
	var am := 0.5 * (a0 + a1)
	var tm := _ray(ctx, _wrap(am))
	var q := _point(ctx, am, tm)
	var chord_mid := 0.5 * (_point(ctx, a0, t0) + _point(ctx, a1, t1))
	if q.distance_to(chord_mid) <= REFINE_TOL_M:
		return
	_refine(ctx, pts, a0, t0, am, tm, depth + 1)
	pts.append(q)
	_refine(ctx, pts, am, tm, a1, t1, depth + 1)


static func _dedupe(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		if out.is_empty() or out[out.size() - 1].distance_to(p) > DEDUPE_M:
			out.append(p)
	while out.size() > 1 and out[0].distance_to(out[out.size() - 1]) <= DEDUPE_M:
		out.remove_at(out.size() - 1)
	return out


static func _wrap(a: float) -> float:
	return wrapf(a, -PI, PI)


static func _near(poly: ConvexPoly, c: Vector2, reach: float) -> bool:
	return poly.max_pt.x >= c.x - reach and poly.min_pt.x <= c.x + reach and poly.max_pt.y >= c.y - reach and poly.min_pt.y <= c.y + reach

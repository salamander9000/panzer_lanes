class_name VisionShape
extends RefCounted
## The area a team sees, as polygons in the sim plane (x, y = world x, z): the picture of the sight rule ([Vision]) for the
## fog of war (ADR 0016 amendment). Pure, stateless, deterministic: no RNG, no clock, sorted iteration; the same state gives
## identical arrays. The view only draws these; it decides nothing.
##
## **One shape per living allied tank**: its sight circle (radius [method Vision.own_range], centred on the hull centre) cut by
## the line-of-sight shadows behind `high` obstacles (wrecks cast none, David 2026-12-01), seen from the turret pivot: exactly the rule of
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
## A blocker is only tried by rays within its angular span (seen from the pivot) widened by this (rad); a hit outside the span is impossible,
## the margin only covers rounding.
const SPAN_MARGIN: float = 1.0e-3


## The sight polygon of one tank (empty when it is dead or sees nothing): points in increasing ray angle around its turret
## pivot. [param circle_samples] rays are cast evenly round the circle; more are added at obstacle corners and where the outline
## jumps. Each ray is only tested against the blockers whose angular span contains it; [param prune] = false tests every blocker
## (the same result, slower: for the tests). [param refine_tol_m]: a ray is added between two others where the outline is farther than this
## from their chord (default [constant REFINE_TOL_M]; a view that blurs the edge over metres may use more and cast fewer rays).
static func viewer_shape(state: MatchState, viewer: TankState, circle_samples: int = DEFAULT_CIRCLE_SAMPLES, prune: bool = true,
		refine_tol_m: float = REFINE_TOL_M) -> PackedVector2Array:
	if viewer == null or not viewer.alive:
		return PackedVector2Array()
	return _shape_at(state, viewer.pos, viewer.pivot(), Vision.own_range(state, viewer), null, circle_samples, prune, refine_tol_m)


## The sight polygon of a wave unit or structure (match mode; empty when it is not active or has no sight): its `sight_m` circle
## cut by the shadows seen from its centre, exactly the rule of [method Vision.unit_sees_point] (a structure's own obstacle casts
## no shadow). [param circle_samples] and [param prune] as in [method viewer_shape].
static func unit_shape(state: MatchState, unit: UnitState, circle_samples: int = DEFAULT_CIRCLE_SAMPLES, prune: bool = true,
		refine_tol_m: float = REFINE_TOL_M) -> PackedVector2Array:
	if unit == null or not unit.is_active():
		return PackedVector2Array()
	return _shape_at(state, unit.pos, unit.pos, unit.def.sight_m, unit.own_poly, circle_samples, prune, refine_tol_m)


## The shape of a sight circle of [param r] m round [param centre], looking from [param pivot]; [param skip] is a polygon that
## casts no shadow (a structure's own obstacle).
static func _shape_at(state: MatchState, centre: Vector2, pivot: Vector2, r: float, skip: ConvexPoly, circle_samples: int,
		prune: bool, refine_tol_m: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if r <= 0.0:
		return out
	var ctx := _Ctx.new()
	ctx.centre = centre
	ctx.range_m = r
	ctx.pivot = pivot
	ctx.refine_tol_m = refine_tol_m
	var reach := r + 1.0
	for poly in Vision.sight_polys_in(state, centre.x - reach, centre.y - reach, centre.x + reach, centre.y + reach):   # the map's spatial index: the few near the circle
		if poly != skip:
			ctx.blockers.append(poly)
	ctx.inside_m = state.ability_rules.smoke_inside_sight_m if state.ability_rules != null else 0.0
	for sm in state.smokes:
		if sm.blocks_at(state.tick) and sm.pos.distance_to(centre) <= reach + sm.radius_m:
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
	var count := angles.size()
	var cands := _candidates(ctx, angles, prune)
	var ts: Array[float] = []
	var any := false
	for i in count:
		var t := _ray(ctx, angles[i], cands[i])
		ts.append(t)
		any = any or t > DEDUPE_M
	if not any:
		return out
	var pts := PackedVector2Array()
	for i in count:
		var p0 := _point(ctx, angles[i], ts[i])
		pts.append(p0)
		var j := (i + 1) % count
		var a1 := angles[j] + (TAU if j == 0 else 0.0)
		_refine(ctx, pts, cands[i], angles[i], p0, a1, _point(ctx, a1, ts[j]), 0)
	return _dedupe(pts)


## The shapes of [param team]: one per living tank of the team, in tank id order, then (match mode) one per active wave unit /
## structure with sight, in unit id order. Empty polygons are left out.
static func team_shapes(state: MatchState, team: int, circle_samples: int = DEFAULT_CIRCLE_SAMPLES,
		refine_tol_m: float = REFINE_TOL_M) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for t in state.tanks:
		if t.team != team or not t.alive:
			continue
		var s := viewer_shape(state, t, circle_samples, true, refine_tol_m)
		if s.size() >= 3:
			out.append(s)
	for u in Vision.unit_viewers(state, team):   # match mode: wave units and structures, after the tanks, in id order
		var us := unit_shape(state, u, circle_samples, true, refine_tol_m)
		if us.size() >= 3:
			out.append(us)
	return out


## The shapes the *player of tank [param viewer_id]* sees by: his team's, drawn under [method personal_mask]. A dead viewer
## gets the whole team (spectating), like [method Vision.visible_enemies_for].
static func personal_shapes(state: MatchState, viewer_id: int, circle_samples: int = DEFAULT_CIRCLE_SAMPLES,
		refine_tol_m: float = REFINE_TOL_M) -> Array[PackedVector2Array]:
	if viewer_id < 0 or viewer_id >= state.tanks.size():
		return []
	return team_shapes(state, state.tanks[viewer_id].team, circle_samples, refine_tol_m)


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


## The `high` obstacles whose face the [param shapes] light: a polygon whose corner, nudged `nudge_m` outward, is
## inside a shape. The sight rule does not see *inside* a blocker, so a view that draws the lit blockers (house roofs, walls) as
## seen adds these (grown a little with [method grow]). Sorted in map order. Wrecks block no sight, so they are not blockers.
static func lit_blockers(state: MatchState, shapes: Array[PackedVector2Array], nudge_m: float = 0.3) -> Array[ConvexPoly]:
	var out: Array[ConvexPoly] = []
	if shapes.is_empty():
		return out
	var cands := _blockers_near_shapes(state, shapes)
	for poly in cands:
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


## The sight polygons that touch the box of at least one of [param shapes] (grown by a metre), in map order, each once: the only ones a shape can light. Straight from the
## map's spatial index, so the cost follows the area the shapes cover, not the number of trees.
static func _blockers_near_shapes(state: MatchState, shapes: Array[PackedVector2Array]) -> Array[ConvexPoly]:
	var found: Dictionary = {}   # order key -> polygon
	if state.map == null:
		return []
	var index := state.map.obstacle_index()
	for s in shapes:
		if s.is_empty():
			continue
		var lo := s[0]
		var hi := s[0]
		for v in s:
			lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.y))
			hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.y))
		for ob in state.map.sight_blockers_near(lo - Vector2.ONE, hi + Vector2.ONE):
			found[index.order_of(ob)] = ob.sight()
	var keys: Array = found.keys()
	keys.sort()
	var out: Array[ConvexPoly] = []
	for k: int in keys:
		out.append(found[k])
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
	var refine_tol_m: float = REFINE_TOL_M


## How far (m) a point on the ray from the pivot at [param angle] is still seen: the circle, the nearest blocker, smoke.
static func _ray(ctx: _Ctx, angle: float, blockers: Array) -> float:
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
	for poly: ConvexPoly in blockers:
		if t <= 0.0:
			return 0.0
		var e := ctx.pivot + d * t
		if poly.max_pt.x < minf(ctx.pivot.x, e.x) or poly.min_pt.x > maxf(ctx.pivot.x, e.x) \
				or poly.max_pt.y < minf(ctx.pivot.y, e.y) or poly.min_pt.y > maxf(ctx.pivot.y, e.y):
			continue
		var t_in := _segment_entry(ctx.pivot, e, poly)
		if t_in >= 0.0:
			t *= t_in
	return t


## `Sweep.segment_vs_poly` without the Dictionary: the entry `t_in` (0..1) when the segment `a -> b` hits [param poly], -1.0 when it
## misses (same arithmetic, same numbers; the hot loop of [method _ray]).
static func _segment_entry(a: Vector2, b: Vector2, poly: ConvexPoly) -> float:
	var ax := float(a.x)
	var ay := float(a.y)
	var dx := float(b.x) - ax
	var dy := float(b.y) - ay
	var t_in := 0.0
	var t_out := 1.0
	for i in poly.points.size():
		var n := poly.normals[i]
		var p := poly.points[i]
		var s := n.x * (ax - p.x) + n.y * (ay - p.y)
		var denom := n.x * dx + n.y * dy
		if absf(denom) < Sweep.PARALLEL_EPS:
			if s > 0.0:
				return -1.0
			continue
		var t := -s / denom
		if denom < 0.0:
			if t > t_in:
				t_in = t
		elif t < t_out:
			t_out = t
		if t_in > t_out:
			return -1.0
	return t_in


static func _point(ctx: _Ctx, angle: float, t: float) -> Vector2:
	return ctx.pivot + Vector2(cos(angle), sin(angle)) * t


## Adds the points between the rays `a0` (ending at `p0`) and `a1` (at `p1`), exclusive, where the outline bends away from the chord.
## [param blockers]: the ones that can hit rays in that angle range.
static func _refine(ctx: _Ctx, pts: PackedVector2Array, blockers: Array, a0: float, p0: Vector2, a1: float, p1: Vector2, depth: int) -> void:
	if a1 - a0 <= MIN_GAP or depth >= MAX_DEPTH:
		return
	var am := 0.5 * (a0 + a1)
	var q := _point(ctx, am, _ray(ctx, _wrap(am), blockers))
	if q.distance_to(0.5 * (p0 + p1)) <= ctx.refine_tol_m:
		return
	_refine(ctx, pts, blockers, a0, p0, am, q, depth + 1)
	pts.append(q)
	_refine(ctx, pts, blockers, am, q, a1, p1, depth + 1)


## For each gap between consecutive sorted ray [param angles] (the last one wraps to `angles[0] + TAU`), the blockers whose angular
## span from the pivot touches it, in blocker order (the order of the unpruned loop, so the result is identical). A ray at
## `angles[i]` uses entry `i`. A blocker the pivot is next to (no useful span) is kept in every gap.
static func _candidates(ctx: _Ctx, angles: Array[float], prune: bool) -> Array:
	var count := angles.size()
	var out: Array = []
	for i in count:
		out.append(ctx.blockers if not prune else [])
	if not prune:
		return out
	var ext: Array[float] = angles.duplicate()
	ext.append(angles[0] + TAU)
	for poly in ctx.blockers:
		var pad := 0.01
		if ctx.pivot.x >= poly.min_pt.x - pad and ctx.pivot.x <= poly.max_pt.x + pad \
				and ctx.pivot.y >= poly.min_pt.y - pad and ctx.pivot.y <= poly.max_pt.y + pad:
			for i in count:
				out[i].append(poly)
			continue
		var c := poly.centroid - ctx.pivot
		var ac := atan2(c.y, c.x)
		var lo_rel := 0.0
		var hi_rel := 0.0
		for v in poly.points:
			var d := v - ctx.pivot
			var rel := wrapf(atan2(d.y, d.x) - ac, -PI, PI)
			lo_rel = minf(lo_rel, rel)
			hi_rel = maxf(hi_rel, rel)
		var lo := ac + lo_rel - SPAN_MARGIN
		var hi := ac + hi_rel + SPAN_MARGIN
		for shift in [-TAU, 0.0, TAU]:
			var l: float = lo + shift
			var h: float = hi + shift
			if h < ext[0] or l > ext[count]:
				continue
			var first := maxi(ext.bsearch(l, true) - 1, 0)
			var last := mini(ext.bsearch(h, false) - 1, count - 1)
			for i in range(first, last + 1):
				out[i].append(poly)
	return out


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

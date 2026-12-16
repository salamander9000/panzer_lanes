class_name FogCaster
extends RefCounted
## Casts the fog's sight shapes ([VisionShape], the sim's own rule) from a **thinned blocker set**. A forest of thousands of tree canopies puts a few hundred sight polygons inside one
## sight circle, and the cast adds eight rays for every one of them (two either side of each corner), almost all of them behind a nearer canopy: 5-14 ms a shape on the real lanes_03
## against 0.6 ms with the old forest blocks. The caster drops, before the cast, every blocker that is **hidden behind nearer ones in every direction it spans** (a conservative test:
## occluder coverage from inscribed circles in 2 degree bins, a hidden polygon from its bounding circle, so it never drops one that could be hit first). Rays only ever report the
## nearest hit, so the outline is the same (within the chord tolerance); tests compare the shapes with and without it.
##
## How the sim's cast is reused without touching it: [VisionShape] reads its blockers through `state.map.sight_polys_near(...)`; the caster hands it a private [MatchState] whose map is
## a [FogMap] that answers with the thinned list prepared for that one cast, and whose smokes / ability rules / tick are the real match's. The real state is never changed.

## Angular bins of the coverage test (2 degrees).
const BINS: int = 180
## Fewer blockers than this are cast as they are (the test would cost more than it saves).
const MIN_BLOCKERS: int = 16

## The map the private state carries: it answers [method sight_polys_near] with the list prepared for the cast in hand.
class FogMap:
	extends MapDef
	var current: Array[ConvexPoly] = []

	func sight_polys_near(_lo: Vector2, _hi: Vector2) -> Array[ConvexPoly]:
		return current

var _map: FogMap = FogMap.new()
var _state: MatchState = MatchState.new()
var _radii: Dictionary = {}          # ConvexPoly -> Vector2(inscribed radius about the centroid, bounding radius)
## Blockers offered to the cast and blockers kept, summed over all casts (a test / profile hook).
var offered: int = 0
var kept: int = 0
## Casts made.
var casts: int = 0
## False casts with every blocker (the sim's own call).
var thin: bool = true


## The sight shape of tank [param viewer] ([method VisionShape.viewer_shape] with the thinned blockers).
func viewer_shape(real: MatchState, viewer: TankState, circle_samples: int, refine_tol_m: float) -> PackedVector2Array:
	if viewer == null or not viewer.alive:
		return PackedVector2Array()
	if not thin:
		return VisionShape.viewer_shape(real, viewer, circle_samples, true, refine_tol_m)
	_prepare(real, viewer.pos, viewer.pivot(), Vision.own_range(real, viewer), null)
	return VisionShape.viewer_shape(_state, viewer, circle_samples, true, refine_tol_m)


## The sight shape of wave unit / structure [param unit] ([method VisionShape.unit_shape] with the thinned blockers).
func unit_shape(real: MatchState, unit: UnitState, circle_samples: int, refine_tol_m: float) -> PackedVector2Array:
	if unit == null or not unit.is_active():
		return PackedVector2Array()
	if not thin:
		return VisionShape.unit_shape(real, unit, circle_samples, true, refine_tol_m)
	_prepare(real, unit.pos, unit.pos, unit.def.sight_m, unit.own_poly)
	return VisionShape.unit_shape(_state, unit, circle_samples, true, refine_tol_m)


## Makes the private state and the blocker list for one cast: the real map's polygons near the circle (less [param skip]), thinned from the viewing point [param pivot].
func _prepare(real: MatchState, centre: Vector2, pivot: Vector2, r: float, skip: ConvexPoly) -> void:
	_state.map = _map
	_state.smokes = real.smokes
	_state.ability_rules = real.ability_rules
	_state.tick = real.tick
	var reach := r + 1.0
	var near := Vision.sight_polys_in(real, centre.x - reach, centre.y - reach, centre.x + reach, centre.y + reach)
	var list: Array[ConvexPoly] = []
	for poly in near:
		if poly != skip:
			list.append(poly)
	offered += list.size()
	casts += 1
	_map.current = thin_from(list, pivot)
	kept += _map.current.size()


## [param polys] without the ones that are hidden from [param pivot] behind nearer ones in every direction they span (same order). See the class comment for the test.
func thin_from(polys: Array[ConvexPoly], pivot: Vector2) -> Array[ConvexPoly]:
	var n := polys.size()
	if n < MIN_BLOCKERS or n >= 4096:
		return polys
	var keys := PackedFloat64Array()
	var ang := PackedFloat32Array()
	var dist := PackedFloat32Array()
	var rad := PackedVector2Array()
	ang.resize(n)
	dist.resize(n)
	rad.resize(n)
	keys.resize(n)
	for i in n:
		var poly := polys[i]
		var rr: Vector2 = _radii.get(poly, Vector2.ZERO)
		if rr == Vector2.ZERO:
			rr = _radii_of(poly)
			_radii[poly] = rr
		var d := poly.centroid - pivot
		var len := d.length()
		if len <= rr.y + 0.01:
			return polys   # the viewer is in or beside a blocker: no sound test, cast them all
		ang[i] = fposmod(atan2(d.y, d.x), TAU)
		dist[i] = len
		rad[i] = rr
		keys[i] = floorf((len - rr.y) * 16.0) * 4096.0 + float(i)   # nearest (by the lower bound of the distance) first; the index rides in the low bits
	keys.sort()
	var cover := PackedFloat32Array()
	cover.resize(BINS)
	cover.fill(INF)
	var width := TAU / float(BINS)
	var hidden := PackedByteArray()
	hidden.resize(n)
	var dropped := 0
	for key in keys:
		var i := int(fposmod(key, 4096.0))
		var len := dist[i]
		var a := ang[i]
		var near_lb := len - rad[i].y
		var half_out := asin(minf(rad[i].y / len, 1.0))
		var k0 := int(floorf((a - half_out) / width))
		var k1 := int(floorf((a + half_out) / width))
		var covered := true
		for k in range(k0, k1 + 1):
			if cover[posmod(k, BINS)] > near_lb:
				covered = false
				break
		if covered:
			hidden[i] = 1
			dropped += 1
			continue
		var half_in := asin(minf(rad[i].x / len, 1.0))
		var far_ub := len + rad[i].y
		var s0 := int(ceilf((a - half_in) / width))
		var s1 := int(floorf((a + half_in) / width)) - 1   # the bins that lie wholly inside the polygon's inscribed shadow
		for k in range(s0, s1 + 1):
			var b := posmod(k, BINS)
			if far_ub < cover[b]:
				cover[b] = far_ub
	if dropped == 0:
		return polys
	var out: Array[ConvexPoly] = []
	for i in n:
		if hidden[i] == 0:
			out.append(polys[i])
	return out


## `(inscribed radius about the centroid, bounding radius)` of [param poly]: the nearest edge line and the farthest corner from its centroid.
static func _radii_of(poly: ConvexPoly) -> Vector2:
	var r_in := INF
	var r_out := 0.0
	for e in poly.points.size():
		r_in = minf(r_in, absf((poly.centroid - poly.points[e]).dot(poly.normals[e])))
		r_out = maxf(r_out, poly.points[e].distance_to(poly.centroid))
	return Vector2(maxf(r_in, 0.001), maxf(r_out, 0.002))

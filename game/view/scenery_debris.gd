class_name SceneryDebris
extends Node3D
## The transient, non-blocking debris of the animated scenery destruction (design/specs/destructible_scenery.md, round 3): splintered planks, stone chunks, leaves and
## roof slabs. A **bounded pool**: one [MultiMeshInstance3D] per piece kind with a fixed number of instances (`world.json` `map.scenery.anim.max_debris` / `max_leaves`), so a
## mass break can never cost more than a few draw calls and a few hundred transforms; an [method emit] on a full pool is refused (the piece is simply not shown).
## Pieces fly ballistically, bounce once or twice on the ground, then sink into it over the last `sink_s` of their life (lifetime <= `max_life_s`), so nothing is ever left on
## an open path. View only: no collider, no sim input, no random numbers (the caller hands in hashed velocities).

## Piece kinds: a splintered board, a stone / brick chunk, a leaf (flutters down slowly), a roof slab (a flat tile of the roof).
enum Kind { PLANK, CHUNK, LEAF, SLAB }

var _cfg: Dictionary = {}
var _pools: Array[Pool] = []

## The pieces of one kind: parallel arrays indexed by slot (members, so the packed arrays change in place).
class Pool:
	extends RefCounted
	var mm: MultiMesh = null
	var cap: int = 0
	var free: Array[int] = []
	var active: Array[int] = []
	var px: PackedVector3Array = PackedVector3Array()   # positions
	var pv: PackedVector3Array = PackedVector3Array()   # velocities
	var pa: PackedVector3Array = PackedVector3Array()   # euler angles (rad)
	var pw: PackedVector3Array = PackedVector3Array()   # angular velocity (rad/s)
	var pl: PackedVector3Array = PackedVector3Array()   # (life left, life total, size)
	var pc: PackedColorArray = PackedColorArray()
	var rest: PackedByteArray = PackedByteArray()       # 1 = at rest on the ground (no more integration)

## Pieces shown right now (all kinds), a test hook.
var active_count: int = 0
## Emits refused because a pool was full (a test hook).
var refused: int = 0


## Builds the pools. [param cfg] = `map.scenery.anim` (`max_debris`, `max_leaves`, `debris`).
func setup(cfg: Dictionary) -> void:
	_cfg = cfg
	var caps: Array[int] = [int(cfg["max_debris"]), int(cfg["max_debris"]), int(cfg["max_leaves"]), maxi(int(cfg["max_debris"]) / 4, 4)]
	var meshes: Array[Mesh] = []
	var plank := BoxMesh.new()
	plank.size = Vector3(0.12, 0.05, 1.0)
	meshes.append(plank)
	var chunk := BoxMesh.new()
	chunk.size = Vector3(1.0, 0.7, 0.85)
	meshes.append(chunk)
	var leaf := QuadMesh.new()
	leaf.size = Vector2(1.0, 1.0)
	meshes.append(leaf)
	var slab := BoxMesh.new()
	slab.size = Vector3(1.0, 0.08, 0.7)
	meshes.append(slab)
	var mat := ViewUtil.lit(Color.WHITE)
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for k in 4:
		var pool := Pool.new()
		pool.cap = caps[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[k]
		mm.instance_count = caps[k]
		for i in caps[k]:
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
			pool.free.append(caps[k] - 1 - i)
		pool.mm = mm
		pool.px.resize(caps[k])
		pool.pv.resize(caps[k])
		pool.pa.resize(caps[k])
		pool.pw.resize(caps[k])
		pool.pl.resize(caps[k])
		pool.pc.resize(caps[k])
		pool.rest.resize(caps[k])
		_pools.append(pool)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Debris_" + ["Planks", "Chunks", "Leaves", "Slabs"][k]
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if k == Kind.LEAF else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mmi.custom_aabb = AABB(Vector3(-4000.0, -50.0, -4000.0), Vector3(8000.0, 400.0, 8000.0))
		add_child(mmi)


## Shows one piece of [param kind] at [param at] with velocity [param vel] and angular velocity [param spin], [param size] m, [param life_s] s (capped by `max_life_s`), in
## [param color]. False when the pool of that kind is full.
func emit(kind: int, at: Vector3, vel: Vector3, spin: Vector3, size: float, life_s: float, color: Color) -> bool:
	var pool := _pools[kind]
	if pool.free.is_empty():
		refused += 1
		return false
	var i: int = pool.free.pop_back()
	pool.active.append(i)
	var life := minf(life_s, float((_cfg["debris"] as Dictionary)["max_life_s"]))
	pool.px[i] = at
	pool.pv[i] = vel
	pool.pa[i] = spin * 0.1
	pool.pw[i] = spin
	pool.pl[i] = Vector3(life, life, size)
	pool.pc[i] = color
	pool.rest[i] = 0
	active_count += 1
	_write(pool, i, kind)
	return true


## Advances every piece by [param dt] seconds.
func step(dt: float) -> void:
	if active_count == 0 or dt <= 0.0:
		return
	var d: Dictionary = _cfg["debris"]
	var g := float(d["gravity_mps2"])
	var leaf_fall := float(d["leaf_fall_mps"])
	var bounce := float(d["bounce"])
	var fric := float(d["friction"])
	for kind in 4:
		var pool := _pools[kind]
		var k := 0
		while k < pool.active.size():
			var i: int = pool.active[k]
			var l: Vector3 = pool.pl[i]
			l.x -= dt
			if l.x <= 0.0:
				_release(pool, i, k)
				continue
			pool.pl[i] = l
			if pool.rest[i] == 0:
				var p: Vector3 = pool.px[i]
				var v: Vector3 = pool.pv[i]
				if kind == Kind.LEAF:
					v.y = move_toward(v.y, -leaf_fall, g * 0.5 * dt)
					var sway := sin((l.y - l.x) * 7.0 + float(i)) * 0.9
					v.x = lerpf(v.x, v.x * 0.9 + sway, minf(dt * 3.0, 1.0))
					v.z = lerpf(v.z, v.z * 0.9 - sway, minf(dt * 3.0, 1.0))
				else:
					v.y -= g * dt
				p += v * dt
				var half := l.z * 0.18
				if p.y < half:
					p.y = half
					if absf(v.y) > 0.8 and kind != Kind.LEAF:
						v.y = -v.y * bounce
						v.x *= fric
						v.z *= fric
					else:
						v = Vector3.ZERO
						pool.rest[i] = 1
				pool.px[i] = p
				pool.pv[i] = v
				if pool.rest[i] == 0:
					pool.pa[i] += pool.pw[i] * dt
			_write(pool, i, kind)
			k += 1


## Hides everything at once (a new match, a test).
func clear() -> void:
	for pool in _pools:
		while not pool.active.is_empty():
			_release(pool, pool.active[pool.active.size() - 1], pool.active.size() - 1)


## The velocities of the pieces of [param kind] shown now (a test hook).
func velocities_of(kind: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var pool := _pools[kind]
	for i: int in pool.active:
		out.append(pool.pv[i])
	return out


## The colours of the pieces of [param kind] shown now (a test hook).
func colours_of(kind: int) -> Array[Color]:
	var out: Array[Color] = []
	var pool := _pools[kind]
	for i: int in pool.active:
		out.append(pool.pc[i])
	return out


## Pieces of [param kind] shown now.
func count_of(kind: int) -> int:
	return _pools[kind].active.size()


## The capacity of [param kind].
func capacity_of(kind: int) -> int:
	return _pools[kind].cap


## The longest remaining life (s) of any piece (0 = none): a test hook for "no piece outlives the cap".
func longest_life() -> float:
	var out := 0.0
	for pool in _pools:
		for i: int in pool.active:
			out = maxf(out, pool.pl[i].x)
	return out


func _release(pool: Pool, i: int, at_index: int) -> void:
	pool.active.remove_at(at_index)
	pool.free.append(i)
	pool.mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	active_count -= 1


func _write(pool: Pool, i: int, kind: int) -> void:
	var l: Vector3 = pool.pl[i]
	var sink_s := float((_cfg["debris"] as Dictionary)["sink_s"])
	var shrink := clampf(l.x / maxf(sink_s, 0.001), 0.0, 1.0)   # the last `sink_s` of the life: sinks into the ground
	var size := l.z
	var p: Vector3 = pool.px[i]
	p.y -= (1.0 - shrink) * size * 0.4
	var basis := Basis.from_euler(pool.pa[i]).scaled(Vector3(size, size * (0.4 + 0.6 * shrink) if kind != Kind.LEAF else size, size))
	pool.mm.set_instance_transform(i, Transform3D(basis, p))
	pool.mm.set_instance_color(i, pool.pc[i])

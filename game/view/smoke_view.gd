class_name SmokeView
extends Node3D
## Smoke clouds ([SmokeArea]) as soft billboard puffs inside the sim's circle, plus a faint flat disc of the exact sim radius on the
## ground (the area that blocks sight). Smoke is world: both sides see it, no fair-view check. A cloud grows and fades in from its
## spawn to the sim's form tick and fades out over the last `fade_out_s` before the sim removes it; the look is
## `data/view/effects.json` `smoke_cloud`. Cosmetic only: puff positions come from a view RNG seeded with the cloud id.

class Cloud extends RefCounted:
	var area_id: int = 0
	var spawn_tick: int = 0
	var root: Node3D
	var puffs: Array[MeshInstance3D] = []
	var offsets: Array[Vector3] = []   # unit-circle position (x, z) and height 0..1 (y) per puff
	var drift: Array[Vector2] = []
	var mat: StandardMaterial3D
	var ground_mat: StandardMaterial3D

var _cfg: Dictionary = {}
var _match: Match = null
var _clouds: Dictionary = {}       # smoke id -> Cloud
var _spawn: Dictionary = {}        # smoke id -> tick it was made (from `smoke_spawned`)
var _texture: GradientTexture2D = null
var _mesh: QuadMesh = null


## [param smoke_cfg] = `effects.json` `smoke_cloud`.
func setup(match: Match, smoke_cfg: Dictionary) -> void:
	_match = match
	_cfg = smoke_cfg
	_mesh = QuadMesh.new()
	_mesh.size = Vector2.ONE
	_texture = _make_texture()


## Remembers when each new cloud was made (events of one step).
func on_step(events: Array[SimEvent]) -> void:
	for e in events:
		if e.type == &"smoke_spawned":
			_spawn[int(e.data["id"])] = e.tick


## How visible a cloud is at match time [param now] (ticks, fractional): 0 at its spawn rising to 1 at the sim's form tick, 1 while
## it stands, falling to 0 over the last [param fade_ticks] before [param end_tick]. Pure.
static func envelope(now: float, spawn_tick: int, form_tick: int, end_tick: int, fade_ticks: float) -> float:
	var up := 1.0
	if form_tick > spawn_tick:
		up = clampf((now - float(spawn_tick)) / float(form_tick - spawn_tick), 0.0, 1.0)
	var down := 1.0
	if fade_ticks > 0.0:
		down = clampf((float(end_tick) - now) / fade_ticks, 0.0, 1.0)
	return minf(up, down)


## The number of puffs of a cloud of [param radius_m] (`puffs_per_m2` over its area, within `puff_min` .. `puff_max`).
static func puff_count(cfg: Dictionary, radius_m: float) -> int:
	return clampi(roundi(float(cfg["puffs_per_m2"]) * PI * radius_m * radius_m), int(cfg["puff_min"]), int(cfg["puff_max"]))


## Syncs the clouds with the sim state and draws them at [param alpha] between the last two ticks.
func update(alpha: float) -> void:
	var state := _match.state
	var now := float(state.tick - 1) + alpha
	var hz := float(state.ability_rules.tick_hz) if state.ability_rules != null else 30.0
	var live: Dictionary = {}
	for sm in state.smokes:
		live[sm.id] = true
		if not _clouds.has(sm.id):
			_clouds[sm.id] = _make_cloud(sm)
		_pose(_clouds[sm.id], sm, now, hz)
	for id: int in _clouds.keys():
		if not live.has(id):
			(_clouds[id] as Cloud).root.queue_free()
			_clouds.erase(id)


## Number of clouds drawn now (tests).
func cloud_count() -> int:
	return _clouds.size()


func _make_cloud(sm: SmokeArea) -> Cloud:
	var c := Cloud.new()
	c.area_id = sm.id
	c.spawn_tick = int(_spawn.get(sm.id, sm.form_tick))
	c.root = Node3D.new()
	add_child(c.root)
	var col := ViewUtil.color(_cfg["color"])
	c.mat = ViewUtil.unshaded(col, false)
	c.mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	c.mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	c.mat.billboard_keep_scale = true   # the puff size is the node scale
	c.mat.albedo_texture = _texture
	c.mat.render_priority = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_cfg["seed"]) * 7919 + sm.id
	var n := puff_count(_cfg, sm.radius_m)
	for i in n:
		# uniform over the disc (sqrt) so the cloud fills the sim circle
		var rad := sqrt(rng.randf()) * (1.0 - 0.5 * float(_cfg["puff_size_frac"]))
		var ang := rng.randf() * TAU
		c.offsets.append(Vector3(cos(ang) * rad, rng.randf(), sin(ang) * rad))
		c.drift.append(Vector2.from_angle(rng.randf() * TAU))
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh
		mi.material_override = c.mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.root.add_child(mi)
		c.puffs.append(mi)
	# the flat disc of the exact sim radius
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = sm.radius_m
	cyl.bottom_radius = sm.radius_m
	cyl.height = 0.04
	cyl.radial_segments = 48
	cyl.rings = 1
	disc.mesh = cyl
	c.ground_mat = ViewUtil.unshaded(ViewUtil.color(_cfg["ground_color"]))
	c.ground_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc.material_override = c.ground_mat
	disc.position = Vector3(0.0, 0.06, 0.0)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.root.add_child(disc)
	return c


func _pose(c: Cloud, sm: SmokeArea, now: float, hz: float) -> void:
	var env := envelope(now, c.spawn_tick, sm.form_tick, sm.end_tick, float(_cfg["fade_out_s"]) * hz)
	c.root.position = ViewUtil.v3(sm.pos, 0.0)
	var col := ViewUtil.color(_cfg["color"])
	col.a *= env
	c.mat.albedo_color = col
	var gc := ViewUtil.color(_cfg["ground_color"])
	gc.a = float(_cfg["ground_alpha"]) * env
	c.ground_mat.albedo_color = gc
	var t_s := (now - float(c.spawn_tick)) / hz
	var spread := lerpf(float(_cfg["spread_from"]), 1.0, env if now < float(sm.form_tick) else 1.0)
	var h0 := float(_cfg["height_min_m"])
	var h1 := float(_cfg["height_max_m"])
	var size := sm.radius_m * float(_cfg["puff_size_frac"])
	for i in c.puffs.size():
		var o := c.offsets[i]
		var dr := c.drift[i] * float(_cfg["drift_mps"]) * t_s
		c.puffs[i].position = Vector3(o.x * sm.radius_m * spread + dr.x, lerpf(h0, h1, o.y), o.z * sm.radius_m * spread + dr.y)
		c.puffs[i].scale = Vector3(size, size, size) * (0.6 + 0.4 * env)


func _make_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, float(_cfg["puff_mid"]), 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, float(_cfg["puff_mid_alpha"])), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = int(_cfg["texture_px"])
	t.height = int(_cfg["texture_px"])
	return t

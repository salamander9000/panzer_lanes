class_name FxView
extends Node3D
## Effects of one duel, driven only by sim events and state: shell tracers (interpolated), muzzle flash, impact dust /
## sparks, hit flashes per armour result, the ricochet bounce streak, explosion and burning wrecks, and the screen
## shake requests. All numbers in `data/view/effects.json`. Cosmetic only; the randomness is a view-side RNG.
##
## **Fair view (ADR 0016):** with a [SightView] only what the player's team can see is drawn. Always shown: everything of
## the team's own tanks (shots, tracers, flashes, hits on them), hits on a friendly tank, wreck fires. Enemy muzzle flashes
## and smoke only while the shooter is seen; an enemy tracer while the shooter is seen or the shell is in the team's sight;
## impacts and ricochet streaks of enemy tanks only when the tank was seen (our own blind hit on an unseen enemy shows only dust);
## explosions only when the tank was seen; dust and
## sparks of an enemy's shell only where the team sees the point. Without a SightView everything is drawn.

## Screen shake wanted (trauma 0..1 added to the camera).
signal shake_requested(trauma: float)

## One fading / moving effect node.
class Timed extends RefCounted:
	var node: Node3D
	var ttl: float = 0.0
	var total: float = 0.0
	var velocity: Vector3 = Vector3.ZERO
	var fade_material: StandardMaterial3D = null
	var base_alpha: float = 1.0
	var shrink: bool = false

## A burning wreck's emitters: after `ttl` s the smoke stops (and the fire too when `all`, a unit / structure), then the
## holder is freed once the last puffs faded (`all` only; a tank wreck's holder goes with the wreck).
class Burn extends RefCounted:
	var holder: Node3D
	var ttl: float = 0.0
	var all: bool = false

## One shell in flight, as drawn.
class Tracer extends RefCounted:
	var node: MeshInstance3D
	var origin: Vector2
	var from: Vector2
	var to: Vector2
	var dir: Vector2
	var height: float = 1.0    # the muzzle height: where the shell starts
	var from_h: float = 1.0    # the shell's height at `from` / `to` (m): a lob (the deployed howitzer's high arc) is drawn at its real height
	var to_h: float = 1.0
	var dying: bool = false
	var shooter: int = -1      # the firing tank, -1 for a unit's shell
	var unit: int = -1         # the firing wave unit / structure (match mode), -1 for a tank's shell
	var team: int = -1         # the shooter's team
	var shown: bool = true
	var blast_m: float = 0.0   # splash radius (m) of an HE shell with a blast (ADR 0051 / 0063), 0 = none: drawn where the shell ends

var _fx: Dictionary
var _tank_cfg: Dictionary
var _match: Match
var _db: DataDB
var _player_id: int = 0
var _rng := RandomNumberGenerator.new()
var _timed: Array[Timed] = []
var _burns: Array[Burn] = []
var _blasts: Array[Array] = []     # the nodes of each HE blast still showing (cap `splash.max_blasts`)
var _tracers: Dictionary = {}       # shell id -> Tracer
var _shell_dirs: Dictionary = {}    # shell id -> launch dir (for the cosmetic bounce)
var _wreck_fx: Dictionary = {}      # tank id -> Node3D (burning wreck)
var _unit_fx: Dictionary = {}       # unit id -> Node3D (smoke and fire over a destroyed wave unit / structure)
var _tracer_mat: StandardMaterial3D
var _part_mesh: QuadMesh
var _part_mats: Dictionary = {}
var _caliber: Dictionary = {}       # tank id -> caliber mm
var _sight: SightView = null
var _trails: Dictionary = {}        # tank id -> CPUParticles3D (dust trail, emitting while the tank drives)
var _clock: float = 0.0
var _sc_times: Array[float] = []    # when the recent scenery dust bursts started (the per-second budget)
var _sc_live: Array[Node3D] = []    # scenery dust bursts still alive (the live budget)
## Scenery dust bursts drawn so far (a test hook).
var scenery_bursts: int = 0
## Optional `func(tank_id: int) -> Vector3`: the world position of a model's muzzle (`Vector3.INF` = none, use the
## sim's muzzle point). Set by the duel from the tank views; the muzzle flash and smoke start there.
var muzzle_provider: Callable = Callable()
## The same for wave units, `func(unit_id: int) -> Vector3` (set by the duel from the [UnitViews]).
var unit_muzzle_provider: Callable = Callable()


## [param fx_cfg] = `effects.json`, [param tank_cfg] = `world.json` `tank` (hit heights), [param sight] the team's sight
## (null = draw everything).
func setup(match: Match, db: DataDB, fx_cfg: Dictionary, tank_cfg: Dictionary, player_id: int, view_seed: int,
		sight: SightView = null) -> void:
	_match = match
	_sight = sight
	_db = db
	_fx = fx_cfg
	_tank_cfg = tank_cfg
	_player_id = player_id
	_rng.seed = view_seed
	_tracer_mat = ViewUtil.unshaded(ViewUtil.color(_fx["tracer"]["color"]))
	_part_mesh = QuadMesh.new()   # a camera-facing soft round puff (see _particle_material), 1 m across before scaling
	_part_mesh.size = Vector2.ONE
	for t in match.state.tanks:
		_caliber[t.id] = float(db.gun(t.def.gun.id)["caliber_mm"])
	_make_trails()


## The tank [param t] got another gun (the HQ shop swapped its def): its muzzle flash and smoke follow the new caliber.
func refresh_tank(t: TankState) -> void:
	_caliber[t.id] = float(_db.gun(t.def.gun.id)["caliber_mm"])


## Everything of this step: new tracers and effects from [param events], tracer end points from the shell list.
func on_step(events: Array[SimEvent]) -> void:
	# tracers that ended in the previous step have finished their last tick
	for id: int in _tracers.keys():
		if (_tracers[id] as Tracer).dying:
			_free_tracer(id)
	for e in events:
		if e.type == &"shot_fired":
			_on_shot(e.data)
		elif e.type == &"unit_shot":
			_on_unit_shot(e.data)
	var live: Dictionary = {}
	for s in _match.state.shells:
		live[s.id] = true
		var tr: Tracer = _tracers.get(s.id)
		if tr != null:
			tr.from = s.prev_pos
			tr.to = s.pos
			tr.from_h = s.prev_height
			tr.to_h = s.height
			tr.shown = _tracer_shown(tr, s.pos)
	for id: int in _tracers.keys():
		if live.has(id):
			continue
		var tr: Tracer = _tracers[id]
		var end := _end_point_of(id, events)
		if end == Vector2.INF:
			_free_tracer(id)
			continue
		tr.from = tr.to
		tr.from_h = tr.to_h
		tr.to = end
		tr.to_h = _end_height_of(id, events, tr.to_h)
		tr.dying = true
		tr.shown = tr.shown or _tracer_shown(tr, end)
	for e in events:
		match e.type:
			&"shell_hit":
				_blast_at(e.data)
				_on_hit(e.data)
			&"splash_hit":
				_on_splash_hit(e.data)
			&"shell_expired":
				_blast_at(e.data)
				_on_expired(e.data)
			&"tank_destroyed":
				_on_destroyed(e.data)
			&"wreck_expired":
				_remove_wreck_fx(int(e.data["tank"]))
			&"unit_destroyed":
				_on_unit_destroyed(e.data)
			&"structure_stepped":
				_on_structure_stepped(e.data)
			&"unit_removed":
				_remove_unit_fx(int(e.data["unit"]))
			&"scenery_broken":
				_on_scenery_broken(e.data)
			&"scenery_damaged":
				_on_scenery_damaged(e.data)


## Draws the tracers at [param alpha] between the last two ticks. [param px_per_m] (screen pixels per metre near the
## action, 0 = unknown) keeps them at least `tracer.min_px` wide and `min_len_px` long on screen when zoomed out.
func render(alpha: float, px_per_m: float = 0.0) -> void:
	var width := float(_fx["tracer"]["width_m"])
	var streak := float(_fx["tracer"]["streak_len_m"])
	if px_per_m > 0.0:
		width = maxf(width, float(_fx["tracer"]["min_px"]) / px_per_m)
		streak = maxf(streak, float(_fx["tracer"]["min_len_px"]) / px_per_m)
	for id: int in _tracers:
		var tr: Tracer = _tracers[id]
		var from3 := ViewUtil.v3(tr.from, tr.from_h)
		var to3 := ViewUtil.v3(tr.to, tr.to_h)
		var head := from3.lerp(to3, alpha)
		var fly := tracer_dir(from3, to3, tr.dir)
		var length := clampf(head.distance_to(ViewUtil.v3(tr.origin, tr.height)), 0.3, streak)
		var mid := head - fly * (length * 0.5)
		tr.node.transform = Transform3D(Basis.looking_at(fly, Vector3.UP if absf(fly.y) < 0.999 else Vector3.RIGHT).scaled_local(
				Vector3(width, width, length)), mid)
		tr.node.visible = tr.shown
	_update_trails(alpha)


## Unit direction of a tracer flying from [param from3] to [param to3] (x, height, z): along the 3D segment, a lob's steep climb and fall
## included; [param dir] (the launch direction on the ground) when the segment has no length.
static func tracer_dir(from3: Vector3, to3: Vector3, dir: Vector2) -> Vector3:
	var v := to3 - from3
	if v.length() < 1.0e-4:
		return Vector3(dir.x, 0.0, dir.y).normalized() if dir != Vector2.ZERO else Vector3.FORWARD
	return v.normalized()


## Removes every effect (new match).
func clear() -> void:
	for t in _timed:
		if is_instance_valid(t.node):
			t.node.queue_free()
	_timed.clear()
	_burns.clear()
	for id: int in _tracers.keys():
		_free_tracer(id)
	for id: int in _wreck_fx.keys():
		_remove_wreck_fx(id)
	for id: int in _unit_fx.keys():
		_remove_unit_fx(id)
	_shell_dirs.clear()
	_trails.clear()   # the nodes are children: freed with the duel's world


func _process(delta: float) -> void:
	_clock += delta
	var keep: Array[Timed] = []
	for t in _timed:
		t.ttl -= delta
		if t.ttl <= 0.0 or not is_instance_valid(t.node):
			if is_instance_valid(t.node):
				t.node.queue_free()
			continue
		var k := 1.0 - t.ttl / t.total
		if t.velocity != Vector3.ZERO:
			t.node.position += t.velocity * delta
		if t.fade_material != null:
			var c := t.fade_material.albedo_color
			c.a = t.base_alpha * (1.0 - k)
			t.fade_material.albedo_color = c
		if t.shrink:
			var p: Dictionary = _fx["particles"]
			t.node.scale = t.node.scale.lerp(Vector3.ONE * float(p["shrink_end_scale"]), k * float(p["shrink_rate"]))
		keep.append(t)
	_timed = keep
	_update_burns(delta)


## Stops the wreck smoke after `wreck_smoke.smoke_s` (David 2026-12-01: a wreck must not hide what is behind it).
func _update_burns(delta: float) -> void:
	var keep: Array[Burn] = []
	for b in _burns:
		if not is_instance_valid(b.holder):
			continue
		b.ttl -= delta
		if b.ttl > 0.0:
			keep.append(b)
			continue
		for c in b.holder.get_children():
			var p := c as CPUParticles3D
			if p != null and (b.all or p.name == "smoke"):
				p.emitting = false
		if b.all:
			var s: Dictionary = _fx["wreck_smoke"]
			var t := Timed.new()
			t.node = b.holder
			t.ttl = maxf(float(s["lifetime_s"]), float(s["fire_lifetime_s"])) + float(_fx["particles"]["free_pad_s"])
			t.total = t.ttl
			_timed.append(t)
	_burns = keep


# --- events ---------------------------------------------------------------------------------------------------

func _on_shot(d: Dictionary) -> void:
	var tank: TankState = _match.state.tanks[int(d["tank"])]
	var pos := Vector2(float(d["pos"][0]), float(d["pos"][1]))
	var dir := Vector2(float(d["dir"][0]), float(d["dir"][1]))
	var shell_id := int(d["shell"])
	var height := tank.def.muzzle_height_m
	var tr := Tracer.new()
	tr.node = ViewUtil.box(Vector3.ONE, _tracer_mat)
	tr.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tr.node.visible = false
	add_child(tr.node)
	tr.origin = pos
	tr.from = pos
	tr.to = pos
	tr.dir = dir
	tr.height = height
	tr.from_h = height
	tr.to_h = height
	tr.shooter = tank.id
	tr.team = tank.team
	tr.shown = _shooter_shown(tank)
	for sh in _match.state.shells:   # a deployed howitzer's HE shell blasts where it ends
		if sh.id == shell_id:
			tr.blast_m = _blast_radius(sh.gun, sh.ammo)
			break
	_tracers[shell_id] = tr
	_shell_dirs[shell_id] = dir
	var mf: Dictionary = _fx["muzzle_flash"]
	var cal: float = _caliber[tank.id]
	var radius := float(mf["radius_per_100mm_m"]) * cal / 100.0
	if tr.shown:   # an unseen enemy's muzzle flash and smoke would give its position away
		var at := ViewUtil.v3(pos, height)
		if muzzle_provider.is_valid():   # a model's own muzzle node, the sim's point for a greybox
			var mw: Vector3 = muzzle_provider.call(tank.id)
			if mw != Vector3.INF:
				at = mw
		_flash(at, radius, float(mf["duration_s"]), ViewUtil.color(mf["color"]))
		_burst(at, Vector3(dir.x, float(mf["smoke_up"]), dir.y), int(mf["smoke_count"]),
			float(mf["smoke_lifetime_s"]), float(mf["smoke_size_m"]), float(mf["smoke_speed_mps"]),
			ViewUtil.color(mf["smoke_color"]), float(mf["smoke_spread_deg"]), float(mf["smoke_gravity_mps2"]))
	if tank.id == _player_id:
		shake_requested.emit(float(_fx["shake"]["own_shot_per_100mm"]) * cal / 100.0)


func _on_hit(d: Dictionary) -> void:
	if int(d["target"]) < 0:   # a wave unit or structure was hit (`unit`), not a tank
		_on_unit_hit(d)
		return
	var target: TankState = _match.state.tanks[int(d["target"])]
	var owner_id := int(d["owner"])   # -1 = a unit's shell (`owner_unit`)
	var result: String = d["result"]
	var p := Vector2(float(d["point"][0]), float(d["point"][1]))
	var y := TankView.hit_height(target.def, String(d["part"]), _tank_cfg)
	var h: Dictionary = _fx["hit"][result]
	var shape: Dictionary = _fx["hit_shape"]
	var at := ViewUtil.v3(p, y)
	if _sight != null and _sight.hit_generic(_match.state, target, owner_id):
		_dust(p)   # a blind hit: only the dust of the impact, no flash, burst or bounce at the target
	elif _hit_shown(target, owner_id):
		_flash(at, float(h["flash_radius_m"]), float(h["flash_duration_s"]), ViewUtil.color(h["color"]))
		_burst(at, Vector3.UP, int(h["count"]), float(h["lifetime_s"]), float(h["size_m"]), float(h["speed_mps"]),
			ViewUtil.color(h["color"]), float(shape["spread_deg"]), float(shape["gravity_mps2"]))
		if result == "ricochet":
			_bounce(p, y, target, d)
	if int(d["target"]) == _player_id:
		var cal: float = _caliber.get(owner_id, 75.0) if owner_id >= 0 else _unit_caliber(int(d.get("owner_unit", -1)))
		var kick := HitKick.trauma(_fx["shake"], cal, result, "tank" if owner_id >= 0 else "unit")
		if kick > 0.0:   # the "you got hit" kick: pen > partial > bounce; only from enemy tanks (ADR 0055)
			shake_requested.emit(kick)


## `splash_hit` (a deployed gun's blast): only the camera kick of the OWN tank being hit, from an enemy tank's shell, scaled by
## `shake.own_hit_source_mult.splash` (a lighter, farther blast than a direct hit). No flash or burst of its own yet.
func _on_splash_hit(d: Dictionary) -> void:
	if int(d["target"]) != _player_id or int(d["target"]) < 0:
		return
	var owner_id := int(d["owner"])
	var cal: float = _caliber.get(owner_id, 75.0) if owner_id >= 0 else _unit_caliber(int(d.get("owner_unit", -1)))
	var kick := HitKick.trauma(_fx["shake"], cal, str(d["result"]), "splash" if owner_id >= 0 else "unit")
	if kick > 0.0:
		shake_requested.emit(kick)


func _on_expired(d: Dictionary) -> void:
	var reason: String = d["reason"]
	var p := Vector2(float(d["point"][0]), float(d["point"][1]))
	var shell_id := int(d["shell"])
	var tr: Tracer = _tracers.get(shell_id)
	var owner_id := int(d["owner"])   # -1 = a unit's shell: its team and muzzle height come from the tracer
	var friendly_shell := false
	var muzzle_h := 1.5
	if owner_id >= 0:
		var owner_tank: TankState = _match.state.tanks[owner_id]
		friendly_shell = _sight == null or _sight.friendly(owner_tank)
		muzzle_h = owner_tank.def.muzzle_height_m
	elif tr != null:
		friendly_shell = _sight == null or tr.team == _sight.team
		muzzle_h = tr.height
	if _sight != null and not friendly_shell and not _sight.point_seen(_match.state, p):
		return   # an unseen enemy's shell ends out of sight: no dust or sparks to give it away
	if reason == "obstacle":
		var w: Dictionary = _fx["wall"]
		var at := ViewUtil.v3(p, muzzle_h * float(w["height_frac"]))
		_flash(at, float(w["flash_radius_m"]), float(w["flash_duration_s"]), ViewUtil.color(w["color"]))
		_burst(at, Vector3.UP, int(w["count"]), float(w["lifetime_s"]), float(w["size_m"]), float(w["speed_mps"]),
			ViewUtil.color(w["color"]), float(w["spread_deg"]), float(w["gravity_mps2"]))
	else:
		_dust(p)


## A wave unit / structure fired (`unit_shot`): the tracer of its shell, a muzzle flash and smoke where the team may see it.
func _on_unit_shot(d: Dictionary) -> void:
	var u := _match.state.unit(int(d["unit"]))
	if u == null:
		return
	var pos := Vector2(float(d["pos"][0]), float(d["pos"][1]))
	var dir := Vector2(float(d["dir"][0]), float(d["dir"][1]))
	var height := u.def.muzzle_height_m
	var tr := Tracer.new()
	tr.node = ViewUtil.box(Vector3.ONE, _tracer_mat)
	tr.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tr.node.visible = false
	add_child(tr.node)
	tr.origin = pos
	tr.from = pos
	tr.to = pos
	tr.dir = dir
	tr.height = height
	tr.from_h = height
	tr.to_h = height
	tr.unit = u.id
	tr.team = u.team
	tr.shown = _unit_shooter_shown(u.id, u.team)
	tr.blast_m = _blast_radius(u.def.gun, String(d.get("ammo", "")))
	_tracers[int(d["shell"])] = tr
	_shell_dirs[int(d["shell"])] = dir
	if not tr.shown:
		return
	var mf: Dictionary = _fx["muzzle_flash"]
	var radius := float(mf["radius_per_100mm_m"]) * _unit_caliber(u.id) / 100.0
	var at := ViewUtil.v3(pos, height)
	if unit_muzzle_provider.is_valid():
		var mw: Vector3 = unit_muzzle_provider.call(u.id)
		if mw != Vector3.INF:
			at = mw
	_flash(at, radius, float(mf["duration_s"]), ViewUtil.color(mf["color"]))
	_burst(at, Vector3(dir.x, float(mf["smoke_up"]), dir.y), int(mf["smoke_count"]), float(mf["smoke_lifetime_s"]),
		float(mf["smoke_size_m"]), float(mf["smoke_speed_mps"]), ViewUtil.color(mf["smoke_color"]),
		float(mf["smoke_spread_deg"]), float(mf["smoke_gravity_mps2"]))


## The splash radius (m) of a shell of [param gun] with round [param ammo]: > 0 only for an HE round of a gun with `splash_radius_m` (the sim's
## `Shells._splashes` rule: a HEAT / AP round and a smoke shell never blast).
static func _blast_radius(gun: GunDef, ammo: String) -> float:
	if gun == null or gun.splash_radius_m <= 0.0 or gun.kind_of(ammo) != "he":
		return 0.0
	return gun.splash_radius_m


## The blast of an HE shell with splash at the point where it ended (`shell_hit` or `shell_expired` of event data [param d]): a fireball and
## a burst of dirt sized by the splash radius (`effects.json` `splash`; no section = none). Where the team may see it, like the tracer; a smoke shell
## and a shell that left the map have no blast, as in the sim. The direct hit's own flash comes on top.
func _blast_at(d: Dictionary) -> void:
	var tr: Tracer = _tracers.get(int(d["shell"]))
	var cfg: Variant = _fx.get("splash")
	if tr == null or tr.blast_m <= 0.0 or not (cfg is Dictionary):
		return
	if d.has("reason") and (d["reason"] == "bounds" or d["reason"] == "smoke"):
		return
	var p := Vector2(float(d["point"][0]), float(d["point"][1]))
	if not _tracer_shown(tr, p):
		return
	var x: Dictionary = cfg
	var live: Array[Array] = []   # blasts still showing: a salvo piles up, so at most `max_blasts` at once (the rest are skipped)
	for b in _blasts:
		if is_instance_valid(b[0]):
			live.append(b)
	_blasts = live
	if _blasts.size() >= int(x["max_blasts"]):
		return
	var at := ViewUtil.v3(p, maxf(float(d.get("hit_height", 0.0)), 0.3))
	var r := tr.blast_m
	var nodes: Array = []
	nodes.append(_blast_flash(at, float(x["flash_radius_frac"]) * r, float(x["flash_duration_s"]), ViewUtil.color(x["color"])))
	nodes.append(_burst(at, Vector3.UP, int(x["count_per_m"] * r), float(x["lifetime_s"]), float(x["size_m"]), float(x["speed_per_m_mps"]) * r,
		ViewUtil.color(x["color"]), float(x["spread_deg"]), float(x["gravity_mps2"])))
	nodes.append(_burst(Vector3(at.x, 0.3, at.z), Vector3.UP, int(x["dirt_count_per_m"] * r), float(x["dirt_lifetime_s"]), float(x["size_m"]),
		float(x["speed_per_m_mps"]) * r * 0.7, ViewUtil.color(x["dirt_color"]), float(x["spread_deg"]), float(x["gravity_mps2"]) * 2.0))
	_blasts.append(nodes)


## The fireball of a blast: an additive, translucent sphere that fades out over [param duration] while it shrinks (it must not hide what is under it).
func _blast_flash(at: Vector3, radius: float, duration: float, color: Color) -> Node3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 8
	sm.rings = 4
	mi.mesh = sm
	var mat := ViewUtil.unshaded(color)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	add_child(mi)
	var t := Timed.new()
	t.node = mi
	t.ttl = duration
	t.total = duration
	t.shrink = true
	t.fade_material = mat
	t.base_alpha = color.a
	_timed.append(t)
	return mi


## A shell hit a wave unit or structure (`unit` set, `target` -1): the flash and sparks of the armour result, where it is shown: a unit of
## the team, an enemy that was in sight, or any hit of the team's own shells.
func _on_unit_hit(d: Dictionary) -> void:
	var u := _match.state.unit(int(d.get("unit", -1)))
	if u == null:
		return
	var owner_tank := int(d["owner"])
	var ours := owner_tank >= 0 and (_sight == null or _sight.friendly(_match.state.tanks[owner_tank]))
	if _sight != null and not (ours or u.team == _sight.team or _sight.unit_was_seen(u.id)):
		return
	var p := Vector2(float(d["point"][0]), float(d["point"][1]))
	var h: Dictionary = _fx["hit"][String(d["result"])]
	var shape: Dictionary = _fx["hit_shape"]
	var at := ViewUtil.v3(p, float(d["hit_height"]))
	_flash(at, float(h["flash_radius_m"]), float(h["flash_duration_s"]), ViewUtil.color(h["color"]))
	_burst(at, Vector3.UP, int(h["count"]), float(h["lifetime_s"]), float(h["size_m"]), float(h["speed_mps"]),
		ViewUtil.color(h["color"]), float(shape["spread_deg"]), float(shape["gravity_mps2"]))


## A structure stepped up (ADR 0062): a short warm flash over it where the team sees it (`effects.json` `structure_step`).
func _on_structure_stepped(d: Dictionary) -> void:
	var u := _match.state.unit(int(d["unit"]))
	if u == null or not (_sight == null or u.team == _sight.team or _sight.unit_shown(u)):
		return
	var x: Dictionary = _fx["structure_step"]
	_flash(ViewUtil.v3(u.pos, u.def.height_m * 0.5), float(x["flash_radius_m"]), float(x["flash_duration_s"]), ViewUtil.color(x["color"]))


## A wave unit or structure was destroyed: an explosion where the team sees it and smoke and fire over the wreck until it is removed.
func _on_unit_destroyed(d: Dictionary) -> void:
	var id := int(d["unit"])
	var u := _match.state.unit(id)
	if u == null:
		return
	var x: Dictionary = _fx["destroyed"]
	var at := ViewUtil.v3(u.pos, u.def.height_m)
	if _sight == null or u.team == _sight.team or _sight.unit_was_seen(id):
		_flash(at, float(x["flash_radius_m"]), float(x["flash_duration_s"]), ViewUtil.color(x["explosion_color"]))
		_burst(at, Vector3.UP, int(x["explosion_count"]), float(x["explosion_lifetime_s"]), float(x["explosion_size_m"]),
			float(x["explosion_speed_mps"]), ViewUtil.color(x["explosion_color"]), float(x["spread_deg"]), float(x["gravity_mps2"]))
	_remove_unit_fx(id)
	_unit_fx[id] = _wreck_smoke_at(at, true)   # structures never get `unit_removed`: the burn stops and frees itself


func _remove_unit_fx(id: int) -> void:
	var n: Variant = _unit_fx.get(id)   # untyped: the holder may have freed itself already (a typed assign of a freed instance errors)
	if is_instance_valid(n):
		(n as Node).queue_free()
	_unit_fx.erase(id)


## The smoke and fire emitters of a wreck at [param at] under one holder node; the smoke stops after `smoke_s` (with
## [param all] the fire too, and the holder is freed after the last puffs).
func _wreck_smoke_at(at: Vector3, all: bool = false) -> Node3D:
	var holder := Node3D.new()
	holder.position = at
	add_child(holder)
	var s: Dictionary = _fx["wreck_smoke"]
	var smoke := _particles(int(s["count"]), float(s["lifetime_s"]), float(s["size_m"]), float(s["speed_mps"]),
		ViewUtil.color(s["color"]), Vector3.UP, float(s["smoke_spread_deg"]), float(s["smoke_gravity_mps2"]), false)
	smoke.name = "smoke"
	holder.add_child(smoke)
	var fire := _particles(int(s["fire_count"]), float(s["fire_lifetime_s"]), float(s["fire_size_m"]),
		float(s["speed_mps"]) * float(s["fire_speed_frac"]), ViewUtil.color(s["fire_color"]), Vector3.UP,
		float(s["fire_spread_deg"]), float(s["fire_gravity_mps2"]), false)
	fire.name = "fire"
	holder.add_child(fire)
	var b := Burn.new()
	b.holder = holder
	b.ttl = float(s["smoke_s"])
	b.all = all
	_burns.append(b)
	return holder


## One dust-trail emitter per tank (world-space particles, off until the tank drives).
func _make_trails() -> void:
	var g: Dictionary = _fx["trail_dust"]
	for t in _match.state.tanks:
		var p := _particles(int(g["count"]), float(g["lifetime_s"]), float(g["size_m"]), float(g["speed_mps"]),
			ViewUtil.color(g["color"]), Vector3.UP, float(g["spread_deg"]), float(g["gravity_mps2"]), false)
		p.emitting = false
		p.position = ViewUtil.v3(t.pos, float(g["height_m"]))
		add_child(p)
		_trails[t.id] = p


## Dust behind a driving tank: on above `min_speed_mps`, the emission speed follows the ground speed. An enemy the team
## does not see leaves no trail (fair view); a wreck none.
func _update_trails(alpha: float) -> void:
	var g: Dictionary = _fx["trail_dust"]
	for t in _match.state.tanks:
		var p: CPUParticles3D = _trails.get(t.id)
		if p == null:
			continue
		var sp := absf(t.speed)
		var on := t.alive and sp >= float(g["min_speed_mps"]) and _shooter_shown(t)
		if p.emitting != on:
			p.emitting = on
		if not on:
			continue
		p.speed_scale = clampf(sp / float(g["full_speed_mps"]), float(g["min_scale"]), 1.0)
		var h := lerp_angle(t.prev_heading, t.heading, alpha)
		var behind := t.prev_pos.lerp(t.pos, alpha) - SimMath.dir(h) * (t.def.hull_length_m * 0.5 * signf(t.speed))
		p.position = ViewUtil.v3(behind, float(g["height_m"]))


func _dust(p: Vector2) -> void:
	var g: Dictionary = _fx["dust"]
	var at := ViewUtil.v3(p, float(g["height_m"]))
	_burst(at, Vector3.UP, int(g["count"]), float(g["lifetime_s"]), float(g["size_m"]), float(g["speed_mps"]),
		ViewUtil.color(g["color"]), float(g["spread_deg"]), float(g["gravity_mps2"]))


## A destructible tree / wall span / house broke (event `scenery_broken`): the player's own ram shakes the camera a little (`effects.json` `shake.scenery_ram_*`, by the
## impact speed). The dust is drawn where the [SceneryView] animation puts it ([method scenery_dust]); the broken look is its too.
func _on_scenery_broken(d: Dictionary) -> void:
	if String(d.get("cause", "")) == "ram" and int(d.get("by", -1)) == _player_id:
		var sh: Dictionary = _fx["shake"]
		shake_requested.emit(minf(float(sh["scenery_ram_min"]) + float(sh["scenery_ram_per_mps"]) * float(d.get("impact_mps", 0.0)), float(sh["scenery_ram_max"])))


## Damage that did not break the obstacle (event `scenery_damaged`): a ram by the player's tank nudges the camera.
func _on_scenery_damaged(d: Dictionary) -> void:
	if String(d.get("cause", "")) == "ram" and int(d.get("by", -1)) == _player_id:
		shake_requested.emit(float((_fx["shake"] as Dictionary)["scenery_hit"]))


## A puff of dust of the scenery animation ([signal SceneryView.dust]): `effects.json` `scenery_break.<kind>` scaled by [param size], drawn where the team sees the spot, and
## bounded (`scenery_budget`: bursts per second and alive at once; the extra ones are not drawn). False when nothing was drawn.
func scenery_dust(kind: StringName, at: Vector2, size: float = 1.0) -> bool:
	var cfg: Dictionary = (_fx["scenery_break"] as Dictionary).get(String(kind), {})
	if cfg.is_empty():
		return false
	if _sight != null and not _sight.point_seen(_match.state, at):
		return false
	var b: Dictionary = _fx["scenery_budget"]
	_sc_times.assign(_sc_times.filter(func(x: float) -> bool: return x > _clock - 1.0))
	_sc_live.assign(_sc_live.filter(func(n: Variant) -> bool: return is_instance_valid(n)))
	if _sc_times.size() >= int(b["max_per_s"]) or _sc_live.size() >= int(b["max_live"]):
		return false
	var p := _burst(ViewUtil.v3(at, float(cfg["height_m"])), Vector3.UP, maxi(int(round(float(cfg["count"]) * size)), 3), float(cfg["lifetime_s"]),
		float(cfg["size_m"]) * clampf(size, float(b["size_min"]), float(b["size_max"])), float(cfg["speed_mps"]), ViewUtil.color(cfg["color"]), float(cfg["spread_deg"]), float(cfg["gravity_mps2"]))
	_sc_times.append(_clock)
	_sc_live.append(p)
	scenery_bursts += 1
	return true


func _on_destroyed(d: Dictionary) -> void:
	var id := int(d["tank"])
	var tank: TankState = _match.state.tanks[id]
	var x: Dictionary = _fx["destroyed"]
	var at := ViewUtil.v3(tank.pos, tank.def.hull_height_m)
	if _sight == null or _sight.friendly(tank) or _sight.was_seen(tank.id):   # the wreck fire below is always drawn: wrecks are
		_flash(at, float(x["flash_radius_m"]), float(x["flash_duration_s"]), ViewUtil.color(x["explosion_color"]))
		_burst(at, Vector3.UP, int(x["explosion_count"]), float(x["explosion_lifetime_s"]), float(x["explosion_size_m"]),
			float(x["explosion_speed_mps"]), ViewUtil.color(x["explosion_color"]), float(x["spread_deg"]), float(x["gravity_mps2"]))
	_remove_wreck_fx(id)
	var holder := _wreck_smoke_at(at)
	_wreck_fx[id] = holder
	if id == _player_id:
		shake_requested.emit(float(_fx["shake"]["destroyed"]))


## True when a shot by [param shooter] is drawn muzzle-first: no sight rules, a friendly shooter, or an enemy in sight.
func _shooter_shown(shooter: TankState) -> bool:
	return _sight == null or _sight.friendly(shooter) or _sight.was_seen(shooter.id)


## True when a shot by the wave unit / structure [param unit_id] of [param team] is drawn muzzle-first: no sight rules, the team's own, or
## an enemy in sight.
func _unit_shooter_shown(unit_id: int, team: int) -> bool:
	return _sight == null or team == _sight.team or _sight.unit_was_seen(unit_id)


## The gun caliber (mm) of unit [param unit_id] (its `data/units` weapon), 75 for an unknown unit.
func _unit_caliber(unit_id: int) -> float:
	var u := _match.state.unit(unit_id)
	if u == null or u.def.gun == null:
		return 75.0
	var w: Variant = _db.unit(u.def_id).get("weapon")
	return float(((w as Dictionary)["gun"] as Dictionary)["caliber_mm"]) if w is Dictionary else 75.0


## A tracer is drawn while its shooter is shown or the shell itself is in the team's sight.
func _tracer_shown(tr: Tracer, at: Vector2) -> bool:
	if _sight == null:
		return true
	if tr.unit >= 0:
		return _unit_shooter_shown(tr.unit, tr.team) or _sight.point_seen(_match.state, at)
	return _shooter_shown(_match.state.tanks[tr.shooter]) or _sight.point_seen(_match.state, at)


## True when the effects of a hit on [param target] by tank [param owner_id] are drawn ([method SightView.hit_shown]).
func _hit_shown(target: TankState, owner_id: int) -> bool:
	return _sight == null or _sight.hit_shown(_match.state, target, owner_id)


func _remove_wreck_fx(id: int) -> void:
	var n: Node3D = _wreck_fx.get(id)
	if n != null and is_instance_valid(n):
		n.queue_free()
	_wreck_fx.erase(id)


## End point of a finished shell from this step's events, or `Vector2.INF`.
func _end_point_of(shell_id: int, events: Array[SimEvent]) -> Vector2:
	for e in events:
		if (e.type == &"shell_hit" or e.type == &"shell_expired") and int(e.data["shell"]) == shell_id:
			return Vector2(float(e.data["point"][0]), float(e.data["point"][1]))
	return Vector2.INF


## Height of the end point of a finished shell from this step's events ([param fallback] when there is none).
func _end_height_of(shell_id: int, events: Array[SimEvent], fallback: float) -> float:
	for e in events:
		if (e.type == &"shell_hit" or e.type == &"shell_expired") and int(e.data["shell"]) == shell_id:
			return float(e.data.get("hit_height", fallback))
	return fallback


func _free_tracer(id: int) -> void:
	var tr: Tracer = _tracers[id]
	if is_instance_valid(tr.node):
		tr.node.queue_free()
	_tracers.erase(id)
	_shell_dirs.erase(id)


## Cosmetic bounce of a ricochet: the launch direction reflected about the hit face's outward normal (from the
## target's current hull / turret orientation and the event's `face`; the sim has no normal in the event), turned by
## a small random angle from the view RNG, drawn as a streak flying off for a moment.
func _bounce(p: Vector2, y: float, target: TankState, d: Dictionary) -> void:
	var dir: Vector2 = _shell_dirs.get(int(d["shell"]), Vector2.ZERO)
	if dir == Vector2.ZERO:
		return
	var ang := target.turret_yaw if d["part"] == "turret" and target.def.has_turret else target.heading
	var fwd := SimMath.dir(ang)
	var right := SimMath.right(ang)
	var n := fwd
	match String(d["face"]):
		"rear":
			n = -fwd
		"side":
			n = right if dir.dot(right) < 0.0 else -right
		_:
			n = fwd
	var refl := dir - n * (2.0 * dir.dot(n))
	var jitter := deg_to_rad(float(_fx["bounce"]["turn_jitter_deg"]))
	refl = refl.rotated(_rng.randf_range(-jitter, jitter)).normalized()
	var b: Dictionary = _fx["bounce"]
	var dur := float(b["duration_s"])
	var mat := ViewUtil.unshaded(ViewUtil.color(b["color"]))
	var length := float(_fx["tracer"]["streak_len_m"]) * float(b["streak_frac"])
	var node := ViewUtil.box(Vector3.ONE, mat)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.scale = Vector3(float(b["width_m"]), float(b["width_m"]), length)
	node.position = ViewUtil.v3(p, y) + ViewUtil.v3(refl, 0.0) * (length * 0.5)
	node.rotation.y = -SimMath.heading_of(refl)
	add_child(node)
	var t := Timed.new()
	t.node = node
	t.ttl = dur
	t.total = dur
	t.velocity = Vector3(refl.x, float(b["rise"]), refl.y) * (float(b["length_m"]) / dur)
	t.fade_material = mat
	_timed.append(t)


# --- builders ---------------------------------------------------------------------------------------------------

func _flash(at: Vector3, radius: float, duration: float, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 8
	sm.rings = 4
	mi.mesh = sm
	var mat := ViewUtil.unshaded(color)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	add_child(mi)
	var t := Timed.new()
	t.node = mi
	t.ttl = duration
	t.total = duration
	t.shrink = true
	_timed.append(t)


## One-shot particle burst at [param at] (frees itself after the lifetime).
func _burst(at: Vector3, dir: Vector3, count: int, lifetime: float, size: float, speed: float, color: Color,
		spread_deg: float, gravity_y: float) -> Node3D:
	var p := _particles(count, lifetime, size, speed, color, dir, spread_deg, gravity_y, true)
	p.position = at
	add_child(p)
	var t := Timed.new()
	t.node = p
	t.ttl = lifetime + float(_fx["particles"]["free_pad_s"])
	t.total = t.ttl
	_timed.append(t)
	return p


func _particles(count: int, lifetime: float, size: float, speed: float, color: Color, dir: Vector3,
		spread_deg: float, gravity_y: float, one_shot: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(count, 1)
	p.lifetime = lifetime
	p.one_shot = one_shot
	p.explosiveness = 1.0 if one_shot else 0.0
	p.direction = dir.normalized()
	p.spread = spread_deg
	var shape: Dictionary = _fx["particles"]
	p.initial_velocity_min = speed * float(shape["min_speed_frac"])
	p.initial_velocity_max = speed
	p.gravity = Vector3(0.0, gravity_y, 0.0)
	p.scale_amount_min = size * float(shape["min_size_frac"])
	p.scale_amount_max = size
	p.mesh = _part_mesh
	p.material_override = _particle_material()
	var g := Gradient.new()
	g.set_color(0, Color(color.r, color.g, color.b, color.a))
	g.set_color(1, Color(color.r, color.g, color.b, 0.0))
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not one_shot:
		# A continuous emitter draws its not-yet-emitted pool particles as opaque black discs at the emitter until each has
		# been emitted once (seen on the real GPU as a black blob behind a driving tank). Pre-simulating one lifetime makes
		# every particle live from the start.
		p.preprocess = lifetime
	p.emitting = true
	return p


func _particle_material() -> StandardMaterial3D:
	if not _part_mats.has("m"):
		var m := ViewUtil.unshaded(Color.WHITE, true)
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.albedo_texture = _puff_texture()
		m.render_priority = 1
		_part_mats["m"] = m
	return _part_mats["m"]


## A small radial gradient (opaque centre, soft transparent rim), made once and shared by every particle.
func _puff_texture() -> GradientTexture2D:
	var p: Dictionary = _fx["particles"]
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, float(p["puff_mid"]), 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, float(p["puff_mid_alpha"])), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = int(p["puff_texture_px"])
	t.height = int(p["puff_texture_px"])
	return t

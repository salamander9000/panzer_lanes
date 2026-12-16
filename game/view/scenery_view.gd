class_name SceneryView
extends Node3D
## The broken-state dressing of the destructible scenery (design/specs/destructible_scenery.md, ADR 0068). The intact obstacle is drawn like any other
## (kit MultiMesh instances, greybox tree, prism); when the sim reports `scenery_broken` the [MapView] hides those drawn parts and this node stands the
## broken look there, built from the existing assets only: a tree becomes a stump (a short cut cylinder) and the same tree glb lying along the way the hit
## came, a wall span a row of low stones (`rock_outcrop_s`, squashed flat, jittered along the span), a house or barn the `house_ruin` glb fitted to
## every remnant box of the sim plus flat rubble on the freed ground. All of it is non-blocking decoration (the sim holds the colliders: the remnants of
## a house are real obstacles). No runtime random numbers: every variation is a hash of the obstacle id ([method MapMath.hash01]) and the event's
## `dir_deg`, so the same break looks the same on every machine. Sizes and props: `world.json` `map.scenery`. Rules: none.
##
## **Animated destruction (round 3):** with [member anim_enabled] a break the player can see is *played* instead of swapped: a tree falls about its foot along the way the hull
## or shell came (ease-in, bounce, settle), a small tree is flattened, a fence's posts tip and its boards fly, a wall span topples into its rubble tile, a house's roof caves
## in (named `roof*` / `beam*` parts of the glb when it has them, else the whole body sinks and squashes) before the permanent gable ruin takes over under a dust plume.
## The animation ends in exactly the settled state of the instant path, which is what an unseen / offscreen break or one over the budget (`map.scenery.anim.max_active`)
## gets at once. Transient pieces (planks, chunks, leaves, roof slabs) live in the bounded pool [SceneryDebris]. [signal dust] and [signal cue] tell the effects and the audio.
## All of it is decoration: it never reads or writes the sim.

## A puff of dust is due where the animation puts it: `kind` is an `effects.json` `scenery_break` entry, `size` a multiplier.
signal dust(kind: StringName, at: Vector2, size: float)
## A sound is due [param delay_s] from now: [param cue] an `audio.json` cue name, [param gain_db] / [param pitch] shape it (the audio rate-limits and picks the nearest).
signal cue(cue: String, at: Vector2, delay_s: float, gain_db: float, pitch: float)

## True lets visible breaks play as animations (the duel sets it; a plain view, a test or a look shot gets the settled state at once).
var anim_enabled: bool = false
## `(at: Vector2) -> bool`, true when a break at that spot is on screen and seen by the player's team (the duel's camera and fog); invalid = everywhere.
var anim_gate: Callable = Callable()
## Round-3 draw data of the tree obstacles ([member KitPlan.Overrides.trees]): `{id: {prop, scale, yaw_deg, canopy_m, crush}}`.
var tree_info: Dictionary = {}
## Counters: animations started, breaks that skipped to the end (`unseen`, `budget`), damage animations.
var stats: Dictionary = {"played": 0, "unseen": 0, "budget": 0, "damage": 0}

## Obstacles broken (and dressed) so far.
var broken_count: int = 0

var _map: MapDef = null
var _cfg: Dictionary = {}              # world.json `map`
var _scn: Dictionary = {}              # world.json `map.scenery`
var _kit: WorldKitView = null          # null: the kit is off (boxes and prisms stand in for the glbs)
var _defs: Dictionary = {}             # destructible obstacle id -> its ObstacleDef (taken at build: the sim drops it from the map on a break)
var _holders: Dictionary = {}          # obstacle id -> the Node3D that holds its dressing
var _hide: Callable = Callable()       # (id: String) -> bool, hides the intact drawing
var _prop_mat: Material = null
var _stump_mesh: CylinderMesh = null
var _stump_mat: StandardMaterial3D = null
var _cut_mesh: CylinderMesh = null
var _cut_mat: StandardMaterial3D = null
var _box_mat: StandardMaterial3D = null
var _anim_cfg: Dictionary = {}         # world.json `map.scenery.anim` ({} = no animations)
var _anims: Array[SceneryAnim] = []
var _debris: SceneryDebris = null
var _puppets: Node3D = null            # the stand-in nodes of running animations
var _damage: Dictionary = {}           # id -> SceneryAnim (a shake of a hit, not broken obstacle)
var _clock: float = 0.0
var _rubble: Array[Dictionary] = []    # recent rubble `{pos, r, until}` the tanks rumble over
var _settled: SettledPool = null       # the stumps and lying trees that stay (MultiMesh chunks per cell, O(1) per tree)
var _tree_marker: Node3D = null        # what [method holder_of] answers for a tree that settled into the pool (it has no nodes of its own)


## [param map] = the match's [MapDef], [param cfg] = `world.json` `map`, [param kit] = the [WorldKitView] (null when the kit is off),
## [param breakables] = the destructible obstacles as built, [param hide_fn] = `(obstacle id) -> bool`, hides what was drawn for one.
func setup(map: MapDef, cfg: Dictionary, kit: WorldKitView, breakables: Array[ObstacleDef], hide_fn: Callable) -> void:
	_map = map
	_cfg = cfg
	_scn = cfg["scenery"]
	_kit = kit
	_hide = hide_fn
	for ob in breakables:
		_defs[ob.id] = ob
	_settled = SettledPool.new()
	_settled.name = "Settled"
	add_child(_settled)
	_tree_marker = Node3D.new()
	_tree_marker.name = "SettledTrees"
	add_child(_tree_marker)
	_anim_cfg = _scn.get("anim", {})
	if not _anim_cfg.is_empty():
		_puppets = Node3D.new()
		_puppets.name = "Puppets"
		add_child(_puppets)
		_debris = SceneryDebris.new()
		_debris.name = "Debris"
		add_child(_debris)
		_debris.setup(_anim_cfg)


## True when [param obstacle_id] is a destructible obstacle that has not been broken yet.
func is_standing(obstacle_id: String) -> bool:
	return _defs.has(obstacle_id) and not _holders.has(obstacle_id)


## The node holding the dressing of the broken obstacle [param obstacle_id]; null while it stands.
func holder_of(obstacle_id: String) -> Node3D:
	return _holders.get(obstacle_id)


## Applies one `scenery_broken` event ([param d] = its data: `id`, `dir_deg`, `cause`, `crush`, ...): hides the intact drawing and dresses the break, as an animation when
## [param animate], [member anim_enabled], the pool budget and [member anim_gate] allow, else the settled state at once. False for an unknown or already broken id (nothing changes).
func break_obstacle(d: Dictionary, animate: bool = true) -> bool:
	var id := String(d.get("id", ""))
	if not is_standing(id):
		return false
	_cancel_damage(id)
	var ob: ObstacleDef = _defs[id]
	var at := _pos_of(d, ob)
	var play := _may_play(animate, at, ob.breakable_kind == &"wall" or ob.breakable_kind == &"house")
	if _hide.is_valid():
		_hide.call(id)
	var holder: Node3D = _tree_marker if _tree_in_pool(ob) else null   # a kit tree settles into the pool: no nodes of its own
	if holder == null:
		holder = Node3D.new()
		holder.name = "Broken_" + id
		add_child(holder)
	_holders[id] = holder
	broken_count += 1
	match ob.breakable_kind:
		&"tree":
			_dress_tree(ob, d, holder, play)
		&"wall":
			_dress_wall(ob, d, holder, play)
		&"fence":
			_dress_fence(ob, d, holder, play)
		&"house":
			_dress_house(ob, d, holder, play)
	return true


## Applies one `scenery_damaged` event (damage that did not break the obstacle): a tree shakes and leans a few degrees and puffs leaves, a wall or house puffs dust and
## drops a few pieces. False for an unknown or already broken id.
func damage_obstacle(d: Dictionary, animate: bool = true) -> bool:
	var id := String(d.get("id", ""))
	if not is_standing(id) or _anim_cfg.is_empty():
		return false
	var ob: ObstacleDef = _defs[id]
	var at := _pos_of(d, ob)
	if d.has("point"):
		var pt: Array = d["point"]
		at = Vector2(float(pt[0]), float(pt[1]))
	var dc: Dictionary = _anim_cfg["damage"]
	var cause := String(d.get("cause", "shell"))
	var dir_deg := float(d.get("dir_deg", 0.0))
	var key := "%s_hit%d" % [id, int(_clock * 10.0)]
	match ob.breakable_kind:
		&"tree":
			_cue("tree_shell" if cause == "shell" else "tree_crack", at, 0.0, float(dc["tree_cue_db"]), lerpf(0.95, 1.08, _unit(key + "p")))
			if animate and anim_enabled and _kit != null and _kit.breakable_items.has(id) and not _damage.has(id):
				if _may_play(true, at):
					_play_shake(ob, dir_deg, cause == "ram", float(d.get("impact_mps", 0.0)))
					stats["damage"] += 1
					return true
			_leaves(ViewUtil.v3(at, 3.0), int(dc["leaves"]), 1.4, key, 1.5)
		&"house":
			_dust(&"house_hit", at, 1.0)
			_chunks(ViewUtil.v3(at, 1.5), dir_deg, int(dc["chunks"]), 2.0, key, false, _prop_colour(id, false))
			_cue("debris", at, 0.1, float(dc["debris_cue_db"]), 1.0)
		&"wall":
			_dust(&"wall_hit", at, 1.0)
			_chunks(ViewUtil.v3(at, 0.8), dir_deg, int(dc["chunks"]), 2.0, key, false, _prop_colour(id, false))
			_cue("debris", at, 0.05, float(dc["debris_cue_db"]), 1.0)
		_:
			_dust(&"wall_hit", at, 0.5)
	return true


## One step of every animation and debris piece by [param dt] seconds (the node's own `_process`; tests call it with fixed steps).
func advance(dt: float) -> void:
	_clock += dt
	var i := 0
	while i < _anims.size():
		var a := _anims[i]
		a.step(dt)
		if a.done:
			_anims.remove_at(i)
		else:
			i += 1
	if _debris != null:
		_debris.step(dt)
	if not _rubble.is_empty() and float(_rubble[0]["until"]) < _clock:
		_rubble.assign(_rubble.filter(func(r: Dictionary) -> bool: return float(r["until"]) >= _clock))


func _process(delta: float) -> void:
	advance(delta)


## Runs every running animation to its settled state now (a new match, a look shot, a test). The marks (dust, sounds) still fire unless [param silent].
func finish_all(silent: bool = false) -> void:
	for a in _anims:
		a.finish(silent)
	_anims.clear()
	for id: String in _damage.keys():
		_cancel_damage(id)
	if _debris != null:
		_debris.clear()


## Animations running now (a test hook; the budget is `anim.max_active`).
func active_animations() -> int:
	return _anims.size()


## The running animation of the obstacle [param obstacle_id] (null when none).
func anim_of(obstacle_id: String) -> SceneryAnim:
	for a in _anims:
		if a.id == obstacle_id:
			return a
	return null


## How far (m) from its centre the obstacle [param obstacle_id] reached when it stood (half the bounding diagonal; a tree's canopy square counts): the fog recasts the sight
## shapes that reach this far. `anim.fog_reach_default_m` for an id nobody knows.
func reach_of(obstacle_id: String) -> float:
	var ob: ObstacleDef = _defs.get(obstacle_id)
	if ob == null:
		return float(_anim_cfg.get("fog_reach_default_m", 0.0))
	var r := (ob.poly.max_pt - ob.poly.min_pt).length() * 0.5
	var canopy := float((tree_info.get(obstacle_id, {}) as Dictionary).get("canopy_m", 0.0))
	return maxf(r, canopy * 0.71)


## The debris pool (null without `anim` data).
func debris() -> SceneryDebris:
	return _debris


## How strongly (0..1) the ground at [param p] is fresh rubble of a wall, fence or house that broke in the last `rubble.seconds`: a tank that drives over it rumbles.
func rumble_at(p: Vector2) -> float:
	var best := 0.0
	for r: Dictionary in _rubble:
		if float(r["until"]) < _clock:
			continue
		var d := p.distance_to(r["pos"])
		if d <= float(r["r"]):
			best = maxf(best, (1.0 - d / float(r["r"])) * clampf((float(r["until"]) - _clock) / float(r["life"]), 0.0, 1.0) * 2.0)
	return clampf(best, 0.0, 1.0)


## True while some rubble is fresh (the duel skips the per-tank lookups otherwise).
func has_fresh_rubble() -> bool:
	return not _rubble.is_empty()


func _note_rubble(at: Vector2, r: float) -> void:
	var rc: Dictionary = _anim_cfg.get("rubble", {})
	if rc.is_empty():
		return
	_rubble.append({"pos": at, "r": r + float(rc["pad_m"]), "until": _clock + float(rc["seconds"]), "life": float(rc["seconds"])})
	while _rubble.size() > int(rc["max"]):
		_rubble.pop_front()


# --- animation plumbing ---------------------------------------------------------------------------------------------

func _pos_of(d: Dictionary, ob: ObstacleDef) -> Vector2:
	if d.get("pos") is Array:
		var a: Array = d["pos"]
		return Vector2(float(a[0]), float(a[1]))
	return ob.poly.centroid


## True when this break is played as an animation (else it takes the settled state at once, and the counters say why).
func _may_play(animate: bool, at: Vector2, big: bool = false) -> bool:
	if not animate or not anim_enabled or _anim_cfg.is_empty():
		return false
	if _anims.size() >= int(_anim_cfg["max_active"]) + (int(_anim_cfg["reserve_big"]) if big else 0):
		stats["budget"] += 1
		return false
	if anim_gate.is_valid() and not bool(anim_gate.call(at)):
		stats["unseen"] += 1
		return false
	return true


func _start(a: SceneryAnim) -> void:
	_anims.append(a)
	stats["played"] += 1
	a.step(0.0)   # the first pose (the standing look) is written now


func _num(section: String, key: String, fallback: float) -> float:
	var sec: Variant = _anim_cfg.get(section)
	if sec is Dictionary and (sec as Dictionary).has(key):
		return float((sec as Dictionary)[key])
	return fallback


func _dust(kind: StringName, at: Vector2, size: float) -> void:
	dust.emit(kind, at, size)


func _cue(key: String, at: Vector2, delay_s: float, gain_db: float = 0.0, pitch: float = 1.0) -> void:
	cue.emit("scenery_" + key, at, delay_s, gain_db, pitch)


## A throw direction, hashed: [param base] (a unit XZ direction) turned by up to +-[param spread] rad.
static func _fan(base: Vector2, spread: float, key: String) -> Vector3:
	var a := base.angle() + (_unit(key) - 0.5) * 2.0 * spread
	return Vector3(cos(a), 0.0, sin(a))


## Leaves bursting from [param at] (a crown): [param count] pieces flung out up to [param reach] m/s and up.
func _leaves(at: Vector3, count: int, reach: float, key: String, up_speed: float) -> void:
	if _debris == null:
		return
	var dc: Dictionary = _anim_cfg["debris"]
	var cols: Array = _cfg["tree"]["canopy_colors"]
	for i in count:
		var h := "%s_leaf%d" % [key, i]
		var ang := _unit(h + "a") * TAU
		var sp := lerpf(0.5, 1.0, _unit(h + "s")) * reach
		var vel := Vector3(cos(ang) * sp, up_speed * (0.4 + _unit(h + "u")), sin(ang) * sp)
		var col := ViewUtil.color(cols[int(_unit(h + "c") * float(cols.size())) % cols.size()]).lightened(0.12 + 0.2 * _unit(h + "l"))
		var off := Vector3(cos(ang), _unit(h + "y") - 0.5, sin(ang)) * (0.3 + _unit(h + "r") * 1.2)
		var spin := Vector3(_unit(h + "x") - 0.5, _unit(h + "w") - 0.5, _unit(h + "z") - 0.5) * 9.0
		_debris.emit(SceneryDebris.Kind.LEAF, at + off, vel, spin, lerpf(float(dc["leaf_min_m"]), float(dc["leaf_max_m"]), _unit(h + "z")),
			lerpf(float(dc["leaf_life_min_s"]), float(dc["leaf_life_max_s"]), _unit(h + "t")), col)


## Stone / brick chunks thrown along [param dir_deg] from [param at]; [param base] (alpha > 0) = the colour of the material they broke from (sampled from the wall's atlas), else the data's
## stone / brick colours.
func _chunks(at: Vector3, dir_deg: float, count: int, power: float, key: String, brick: bool, base: Color = Color(0, 0, 0, 0)) -> void:
	if _debris == null:
		return
	var dc: Dictionary = _anim_cfg["debris"]
	var cols: Array = dc["brick_colors"] if brick else dc["stone_colors"]
	var dirv := SimMath.dir(deg_to_rad(dir_deg))
	for i in count:
		var h := "%s_chunk%d" % [key, i]
		var f := _fan(dirv, 1.0, h + "a")
		var sp := power * lerpf(0.5, 1.4, _unit(h + "s"))
		var vel := Vector3(f.x * sp, 2.0 + 3.0 * _unit(h + "u"), f.z * sp)
		var spin := Vector3(_unit(h + "x") - 0.5, _unit(h + "w") - 0.5, _unit(h + "z") - 0.5) * 12.0
		var off := Vector3(_unit(h + "ox") - 0.5, _unit(h + "oy") * 0.5, _unit(h + "oz") - 0.5) * 1.2
		_debris.emit(SceneryDebris.Kind.CHUNK, at + off, vel, spin, lerpf(float(dc["chunk_min_m"]), float(dc["chunk_max_m"]), _unit(h + "m")),
			lerpf(float(dc["life_min_s"]), float(dc["life_max_s"]), _unit(h + "t")),
			_varied(base, _unit(h + "c")) if base.a > 0.0 else ViewUtil.color(cols[int(_unit(h + "c") * float(cols.size())) % cols.size()]))


## The sampled colour of the kit prop drawn for obstacle [param id] (`top_only`: its roof), transparent (alpha 0) when the kit draws none: the debris takes the data's colours then.
func _prop_colour(id: String, top_only: bool) -> Color:
	if _kit == null or not _kit.breakable_items.has(id):
		return Color(0, 0, 0, 0)
	var kp := _kit.prop(((_kit.breakable_items[id] as Array)[0] as KitPlan.Item).prop)
	return kp.sample_colour(top_only) if kp != null else Color(0, 0, 0, 0)


## [param base] lighter or darker by up to `debris.colour_var` (a hash [param u]), so pieces of one material are not all alike.
func _varied(base: Color, u: float) -> Color:
	var v := float((_anim_cfg["debris"] as Dictionary)["colour_var"])
	return base.lightened(v * (u - 0.5) * 2.0) if u >= 0.5 else base.darkened(v * (0.5 - u) * 2.0)


## Splintered boards flung along [param dir_deg].
func _planks(at: Vector3, dir_deg: float, count: int, key: String, base: Color = Color(0, 0, 0, 0), spread: float = 0.9) -> void:
	if _debris == null:
		return
	var dc: Dictionary = _anim_cfg["debris"]
	var cols: Array = dc["plank_colors"]
	var dirv := SimMath.dir(deg_to_rad(dir_deg))
	for i in count:
		var h := "%s_plank%d" % [key, i]
		var f := _fan(dirv, spread, h + "a")
		var sp := lerpf(2.0, 5.0, _unit(h + "s"))
		var vel := Vector3(f.x * sp, 2.5 + 2.5 * _unit(h + "u"), f.z * sp)
		var spin := Vector3(_unit(h + "x") - 0.5, _unit(h + "w") - 0.5, _unit(h + "z") - 0.5) * 14.0
		_debris.emit(SceneryDebris.Kind.PLANK, at + Vector3(_unit(h + "ox") - 0.5, _unit(h + "oy") * 0.6, _unit(h + "oz") - 0.5) * 1.5, vel, spin,
			lerpf(float(dc["plank_min_m"]), float(dc["plank_max_m"]), _unit(h + "m")), lerpf(float(dc["life_min_s"]), float(dc["life_max_s"]), _unit(h + "t")),
			_varied(base, _unit(h + "c")) if base.a > 0.0 else ViewUtil.color(cols[int(_unit(h + "c") * float(cols.size())) % cols.size()]))


func _cancel_damage(id: String) -> void:
	if _damage.has(id):
		var a: SceneryAnim = _damage[id]
		a.finish(true)
		_anims.erase(a)
		_damage.erase(id)


# --- tree ----------------------------------------------------------------------------------------------------------

## The pose of a tree [param th] (0 standing .. 1 lying) of the way to the ground: rotated about its foot [param foot] to fall along [param fall] (a unit XZ vector, [param side]
## = `fall x UP` normalised is the hinge), turned [param yaw] about its own trunk, scaled [param s], pushed [param push] m along the fall and raised [param lift] m.
static func tree_xf(foot: Vector3, fall: Vector3, side: Vector3, th: float, yaw: float, s: float, push: float, lift: float) -> Transform3D:
	var b := Basis(side, -th * PI * 0.5) * Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(s, s, s))
	return Transform3D(b, foot + fall * push + Vector3(0.0, lift, 0.0))


## The heading (deg) a tree falls: the way the hit went, but a tree **rammed by a hull** is deflected `tree.deflect_min_deg` .. `deflect_max_deg` (by hash of the id) toward the side of
## the trunk the hull struck (the trunk's side of the hull's line of travel, from the event's `point` = the hull's position), so the tank does not drive through the crown it knocked down
## and a cleared path reads as stumps and logs beside it. A head-on strike (the trunk within `deflect_centre_m` of the line) picks a side by hash; a shell keeps its own direction.
func _fall_heading(ob: ObstacleDef, d: Dictionary, trunk: Vector2, cause: String) -> float:
	var dir_deg := float(d.get("dir_deg", 0.0))
	if (cause != "ram" and cause != "contact") or not (d.get("point") is Array) or _anim_cfg.is_empty():
		return dir_deg
	var pt: Array = d["point"]
	var hull := Vector2(float(pt[0]), float(pt[1]))
	var side_m := (trunk - hull).dot(SimMath.right(deg_to_rad(dir_deg)))   # + = the trunk is on the hull's right
	var side := 1.0 if side_m >= 0.0 else -1.0
	if absf(side_m) < _num("tree", "deflect_centre_m", 0.3):
		side = 1.0 if _unit(ob.id + "_deflect_side") < 0.5 else -1.0
	var lo := _num("tree", "deflect_min_deg", 0.0)
	var hi := _num("tree", "deflect_max_deg", 0.0)
	return dir_deg + side * lerpf(lo, hi, _unit(ob.id + "_deflect"))


func _dress_tree(ob: ObstacleDef, d: Dictionary, holder: Node3D, play: bool) -> void:   # [param holder] is only used by the greybox tree
	var t: Dictionary = _scn["tree"]
	var cause := String(d.get("cause", "debug"))
	var shell := cause == "shell"
	var fc := MapMath.footprint_circle(ob.poly)
	var foot: Vector2 = fc["centre"]
	var item: KitPlan.Item = null
	if _kit != null and _kit.breakable_items.has(ob.id):
		item = (_kit.breakable_items[ob.id] as Array)[0]
		foot = Vector2(item.xf.origin.x, item.xf.origin.z)
	var k := item.xf.basis.get_scale().x if item != null else float(t["greybox_scale"])
	var info: Dictionary = tree_info.get(ob.id, {})
	var crush := String(d.get("crush", info.get("crush", "")))
	var shrub := crush == "tree_small" or (item != null and k < _num("shrub", "scale_below", 0.0))
	var stump_h := -1.0
	if shrub:
		stump_h = _num("shrub", "stump_m", -1.0)
	elif shell:
		stump_h = _num("tree", "shell_stump_m", -1.0)
	_add_stump(foot, k, t, stump_h)
	var fall := _fall_heading(ob, d, foot, cause) + (_unit(ob.id + "_fall") - 0.5) * 2.0 * float(t["yaw_jitter_deg"])
	var along := SimMath.dir(deg_to_rad(fall))
	var fall3 := Vector3(along.x, 0.0, along.y)            # the way the crown falls
	var side := fall3.cross(Vector3.UP).normalized()
	var s_end := k * lerpf(float(t["scale_min"]), float(t["scale_max"]), _unit(ob.id + "_fallsize"))
	var foot_off := _num("tree", "shell_foot_offset_m", float(t["foot_offset_m"])) if shell and not shrub else float(t["foot_offset_m"])
	var yaw0 := atan2(-item.xf.basis.x.z, item.xf.basis.x.x) if item != null else 0.0
	var twist := (_unit(ob.id + "_spin") - 0.5) * 2.0 * deg_to_rad(_num("tree", "twist_deg", 55.0))
	var foot3 := Vector3(foot.x, 0.0, foot.y)
	# --- sounds and dust: the crack now, the thump when the crown lands
	var kp: KitProp = _kit.prop(item.prop) if item != null and _kit != null else null
	var sec := "shrub" if shrub else "tree"
	var dur := SceneryAnim.tree_duration(k, _num(sec, "fall_s_min", _num(sec, "fall_s", 1.0)), _num(sec, "fall_s_max", _num(sec, "fall_s", 1.0)),
		_num("tree", "size_lo", 0.7), _num("tree", "size_hi", 1.1), (_num("tree", "shell_time_mult", 1.0) if shell else _num("tree", "ram_time_mult", 1.0)) if not shrub else 1.0)
	var land := _num(sec, "land_frac", 0.78)
	var key := ob.id + "_f"
	var pitch := lerpf(0.92, 1.02, _unit(key + "p")) if cause == "ram" else lerpf(1.02, 1.12, _unit(key + "p"))
	var crack := "shrub" if shrub else ("tree_shell" if shell else "tree_crack")
	_cue(crack, foot, 0.0, 0.0, 1.0 if shell else pitch)
	var crown_at := foot + along * (kp.height * s_end * _num("tree", "crown_height_frac", 0.6) if kp != null else 4.0)
	if not shrub:
		_cue("tree_fall", crown_at, land * dur if play else 0.25, 0.0, lerpf(0.94, 1.06, _unit(key + "q")))
	if kp == null or item == null:   # kit off / no glb: the greybox tree lies down at once (its own nodes)
		var xf := tree_xf(foot3, fall3, side, 1.0, yaw0 + twist, s_end, foot_off, 0.0)
		_add_greybox_fallen_tree(holder, xf, s_end, ob)
		_dust(&"tree", crown_at, 1.0)
		return
	# the lying tree = the standing tree's own parts, moved by [method tree_xf] with the crown flattened and every part lowered onto the ground by its lowest point
	var parts: Array[Dictionary] = []
	for part in kp.parts:
		if bool(part["visible"]):
			parts.append(part)
	var squash_of: Array[float] = []
	var lift_of: Array[float] = []
	var xf_end := tree_xf(foot3, fall3, side, 1.0, yaw0 + twist, s_end, foot_off, 0.0)
	var crown_squash := float((t["crown_squash"] as Dictionary).get(item.prop, 1.0))
	var max_h := _num("tree", "lying_max_h_m", INF)
	for part in parts:
		var sq := crown_squash if String(part["name"]) == "Canopy" else 1.0
		var flat := Transform3D(Basis.from_scale(Vector3(1.0, sq, 1.0)), Vector3.ZERO)
		var box := (flat * xf_end * (part["xform"] as Transform3D)) * (part["mesh"] as Mesh).get_aabb()
		if box.size.y > max_h:   # a lying crown is never taller than `lying_max_h_m`: flattened further, so a cleared path reads as open ground
			sq *= max_h / box.size.y
			flat = Transform3D(Basis.from_scale(Vector3(1.0, sq, 1.0)), Vector3.ZERO)
			box = (flat * xf_end * (part["xform"] as Transform3D)) * (part["mesh"] as Mesh).get_aabb()
		squash_of.append(sq)
		lift_of.append(float(t["ground_gap_m"]) - box.position.y)
	var sq_from := _num("tree", "squash_from", 0.6)
	var ease_pow := _num(sec, "shell_ease_pow", _num(sec, "ease_pow", 2.0)) if shell else _num(sec, "ease_pow", 2.0)
	var bounce := _num(sec, "bounce", 0.07)
	var kick_m := _num("tree", "shell_kick_m", 0.0) if shell and not shrub else 0.0
	var kick_frac := _num("tree", "shell_kick_frac", 0.15)
	var part_xfs := func(th: float, p: float) -> Array[Transform3D]:
		var thc := clampf(th, 0.0, 1.0)
		var e := SceneryAnim.smooth(thc, 0.0, 1.0)
		var lift_kick := kick_m * sin(PI * clampf(p / kick_frac, 0.0, 1.0)) if kick_m > 0.0 else 0.0
		var xf := tree_xf(foot3, fall3, side, th, yaw0 + twist * e, lerpf(k, s_end, e), foot_off * e, lift_kick)
		var out: Array[Transform3D] = []
		for i in parts.size():
			var post := Transform3D(Basis.from_scale(Vector3(1.0, lerpf(1.0, squash_of[i], SceneryAnim.smooth(thc, sq_from, 1.0)), 1.0)),
				Vector3(0.0, lift_of[i] * thc * thc, 0.0))
			out.append(post * xf * (parts[i]["xform"] as Transform3D))
		return out
	if not play:   # the settled pose goes straight into the pool: no node
		_settle_tree(item.prop, parts, part_xfs.call(1.0, 1.0))
		_dust(&"tree", crown_at, 1.0)
		return
	# falling: stand-in nodes, handed over to the pool slot when it has landed
	var root := Node3D.new()
	root.name = "Fall_" + ob.id
	_puppets.add_child(root)
	var mis := _kit.spawn_prop(item.prop, tree_xf(foot3, fall3, side, 0.0, yaw0, k, 0.0, 0.0), root)
	var mats: Array[ShaderMaterial] = []   # an own copy per stand-in: it fades to the lighter, less saturated look of a lying tree as it falls
	for mi in mis:
		if mi.material_override is ShaderMaterial:
			var own := (mi.material_override as ShaderMaterial).duplicate() as ShaderMaterial
			mi.material_override = own
			mats.append(own)
	var lighten := _num("tree", "lying_lighten", 1.0)
	var desat := _num("tree", "lying_desaturate", 0.0)
	var a := SceneryAnim.new()
	a.id = ob.id
	a.kind = &"shrub" if shrub else &"tree"
	a.duration = dur
	a.on_update = func(_ts: float, p: float) -> void:
		var th := SceneryAnim.fall_frac(p, land, ease_pow, bounce)
		var xfs: Array[Transform3D] = part_xfs.call(th, p)
		for i in mis.size():
			mis[i].transform = xfs[i]
		var e := SceneryAnim.smooth(clampf(th, 0.0, 1.0), 0.0, 1.0)
		for m in mats:
			m.set_shader_parameter("lighten", lerpf(1.0, lighten, e))
			m.set_shader_parameter("desaturate", lerpf(0.0, desat, e))
	a.on_done = func() -> void:
		_settle_tree(item.prop, parts, part_xfs.call(1.0, 1.0))
		if is_instance_valid(root):
			root.queue_free()
	var leaves_land := int(_num(sec, "leaves", _num("tree", "leaves_land", 14.0)))
	a.mark(land * dur, func() -> void:
		_dust(&"shrub" if shrub else &"tree", crown_at, 0.7 if shrub else 1.0)
		_leaves(ViewUtil.v3(crown_at, 1.2), leaves_land, 2.6, key + "_land", 2.2))
	if shell and not shrub:   # the trunk snaps at height: leaves and splinters fly from the break at once
		_leaves(ViewUtil.v3(foot, stump_h + 0.4), int(_num("tree", "leaves_snap", 10.0)), 2.2, key + "_snap", 2.5)
		_planks(ViewUtil.v3(foot, stump_h), fall, int(_num("tree", "splinters", 4.0)), key + "_spl")
	elif cause == "ram" and not shrub:   # the hull shakes the crown as it goes in
		_leaves(ViewUtil.v3(foot, 5.0), int(_num("tree", "leaves_ram", 6.0)), 1.6, key + "_ram", 1.2)
	_start(a)


## True when the broken tree [param ob] settles into the [SettledPool]: it is drawn by a kit prop (the greybox tree keeps its own nodes).
func _tree_in_pool(ob: ObstacleDef) -> bool:
	if ob.breakable_kind != &"tree" or _kit == null or not _kit.breakable_items.has(ob.id):
		return false
	return _kit.prop(((_kit.breakable_items[ob.id] as Array)[0] as KitPlan.Item).prop) != null


## One slot of the pool per part of the settled tree ([param xfs] = the part transforms in the world): O(1) whatever lies there already.
func _settle_tree(prop_id: String, parts: Array[Dictionary], xfs: Array[Transform3D]) -> void:
	var cell := _kit.cell_m()
	for i in parts.size():
		_settled.add("%s|%s" % [prop_id, parts[i]["name"]], parts[i]["mesh"], _kit.lying_material(prop_id, parts[i], _num("tree", "lying_lighten", 1.0), _num("tree", "lying_desaturate", 0.0)),
			_kit.prop_shadows(prop_id),
			_kit.prop_range_m(prop_id), xfs[i], cell)


## The settled pool (stumps and lying trees).
func settled() -> SettledPool:
	return _settled


## A hit that left the tree standing: it shakes about its foot and leans a few degrees away from the hit, a puff of leaves, then it is the standing tree again.
func _play_shake(ob: ObstacleDef, dir_deg: float, ram: bool, impact_mps: float) -> void:
	var dc: Dictionary = _anim_cfg["damage"]
	var item: KitPlan.Item = (_kit.breakable_items[ob.id] as Array)[0]
	var kp := _kit.prop(item.prop)
	if kp == null or _kit.hide_obstacle(ob.id, true) == 0:
		return
	var root := Node3D.new()
	root.name = "Shake_" + ob.id
	_puppets.add_child(root)
	var mis := _kit.spawn_prop(item.prop, item.xf, root)
	var parts: Array[Dictionary] = []
	for part in kp.parts:
		if bool(part["visible"]):
			parts.append(part)
	var along := SimMath.dir(deg_to_rad(dir_deg))
	var axis := Vector3(along.x, 0.0, along.y).cross(Vector3.UP).normalized()   # the hinge: the crown leans away along the hit
	var power := 1.0 + (clampf(impact_mps / 8.0, 0.0, 1.0) * float(dc["ram_boost"]) if ram else 0.0)
	var dur := float(dc["shake_s"])
	var shake_deg := float(dc["shake_deg"]) * power
	var lean_deg := float(dc["lean_deg"]) * power
	var hz := float(dc["shake_hz"])
	var a := SceneryAnim.new()
	a.id = ob.id
	a.kind = &"damage"
	a.duration = dur
	a.on_update = func(ts: float, p: float) -> void:
		var ang := deg_to_rad(lean_deg * sin(PI * minf(p * 2.0, 1.0)) * (1.0 - p) + shake_deg * SceneryAnim.shake(ts, dur, hz))
		var rot := Transform3D(Basis(axis, -ang), Vector3.ZERO)
		var xf := Transform3D(rot.basis * item.xf.basis, item.xf.origin)
		for i in mis.size():
			mis[i].transform = xf * (parts[i]["xform"] as Transform3D)
	a.on_done = func() -> void:
		if is_instance_valid(root):
			root.queue_free()
		_kit.restore_obstacle(ob.id)
		_damage.erase(ob.id)
	_damage[ob.id] = a
	_leaves(ViewUtil.v3(Vector2(item.xf.origin.x, item.xf.origin.z), kp.height * item.xf.basis.get_scale().x * 0.7), int(dc["leaves"]), 1.6,
		"%s_shk%d" % [ob.id, int(_clock * 10.0)], 1.4)
	_start(a)


## The cut stump: a short cylinder of the trunk's colour with a pale top, two slots of the [SettledPool].
func _add_stump(foot: Vector2, k: float, t: Dictionary, height_m: float = -1.0) -> void:
	if _stump_mesh == null:
		var tree: Dictionary = _cfg["tree"]
		var segs := int(tree["trunk_segments"]) + int(t["stump_extra_segments"])
		_stump_mesh = CylinderMesh.new()
		_stump_mesh.top_radius = 1.0
		_stump_mesh.bottom_radius = float(t["stump_flare"])
		_stump_mesh.height = 1.0
		_stump_mesh.radial_segments = segs
		_stump_mesh.rings = 1
		_stump_mat = ViewUtil.lit(ViewUtil.color(tree["trunk_color"]))
		_cut_mesh = CylinderMesh.new()
		_cut_mesh.top_radius = 1.0
		_cut_mesh.bottom_radius = 1.0
		_cut_mesh.height = 1.0
		_cut_mesh.radial_segments = segs
		_cut_mesh.rings = 1
		_cut_mat = ViewUtil.lit(ViewUtil.color(t["cut_color"]))
	var r := float((_cfg["tree"]["fixed"] as Dictionary)["trunk_radius_m"]) * k * float(t["stump_radius_frac"])
	var h := float(t["stump_height_m"]) if height_m < 0.0 else height_m
	var cell := float(_cfg["kit"]["cell_m"])
	_settled.add("stump", _stump_mesh, _stump_mat, true, 0.0, Transform3D(Basis.from_scale(Vector3(r, h, r)), Vector3(foot.x, h * 0.5, foot.y)), cell)
	var rc := r * float(t["cut_radius_frac"])
	_settled.add("stump_cut", _cut_mesh, _cut_mat, false, 0.0,
		Transform3D(Basis.from_scale(Vector3(rc, float(t["cut_thickness_m"]), rc)), Vector3(foot.x, h + float(t["cut_lift_m"]), foot.y)), cell)


## Kit off: the fallen greybox tree is a cylinder trunk and a cone canopy lying along the way it fell.
func _add_greybox_fallen_tree(holder: Node3D, xf: Transform3D, s: float, ob: ObstacleDef) -> void:
	var tree: Dictionary = _cfg["tree"]
	var f: Dictionary = tree["fixed"]
	var total := float(f["height_m"]) * s
	var trunk_len := total * float(tree["trunk_frac"])
	var trunk_r := float(f["trunk_radius_m"]) * s
	var canopy_r := float(f["canopy_radius_m"]) * s
	var lift := maxf(trunk_r, canopy_r * float(_scn["tree"]["greybox_canopy_lift_frac"]))
	var trunk := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = trunk_r
	tm.bottom_radius = trunk_r
	tm.height = trunk_len
	tm.radial_segments = int(tree["trunk_segments"])
	trunk.mesh = tm
	trunk.material_override = _stump_mat if _stump_mat != null else ViewUtil.lit(ViewUtil.color(tree["trunk_color"]))
	trunk.transform = Transform3D(xf.basis.orthonormalized(), xf.origin + Vector3(0.0, lift, 0.0)) * Transform3D(Basis.IDENTITY, Vector3(0.0, trunk_len * 0.5, 0.0))
	holder.add_child(trunk)
	var canopy := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = canopy_r
	cm.height = total - trunk_len * 0.5
	cm.radial_segments = int(tree["canopy_segments"])
	canopy.mesh = cm
	var cols: Array = tree["canopy_colors"]
	canopy.material_override = ViewUtil.lit(ViewUtil.color(cols[int(_unit(ob.id) * 1000.0) % cols.size()]))
	canopy.transform = Transform3D(xf.basis.orthonormalized(), xf.origin + Vector3(0.0, lift, 0.0)) * Transform3D(Basis.IDENTITY, Vector3(0.0, trunk_len * 0.5 + cm.height * 0.5, 0.0))
	holder.add_child(canopy)


# --- wall ----------------------------------------------------------------------------------------------------------

## The village kit's rubble tile (`<wall id>_broken`, or the manifest's `broken`) on every tile of the span, with the intact tile's transform; false when the span has
## no such glb (then the rubble band below).
func _dress_wall_glb(ob: ObstacleDef, holder: Node3D) -> bool:
	if _kit == null or not _kit.breakable_items.has(ob.id):
		return false
	var tiles: Array = _kit.breakable_items[ob.id]
	var ids: Array[String] = []
	for it: KitPlan.Item in tiles:
		var prop := _kit.prop(it.prop)
		var id := VillageKit.broken_for(_kit.config(), prop, 0.0, _kit.loaded_props()) if prop != null else ""
		if id == "":
			return false
		ids.append(id)
	for i in tiles.size():
		_kit.spawn_prop(ids[i], (tiles[i] as KitPlan.Item).xf, holder)
	return not tiles.is_empty()


## The wall span broke: its rubble ([method _dress_wall_glb] tile, or a band of low stones) stands at once; with [param play] the intact tiles collapse over it, each one
## after its own hashed delay along the span: they tip toward the hit, slide, and sink into the rubble, stone chunks fly and dust rises.
func _dress_wall(ob: ObstacleDef, d: Dictionary, holder: Node3D, play: bool) -> void:
	if not _dress_wall_glb(ob, holder):
		_dress_wall_band(ob, holder)
	var dir_deg := float(d.get("dir_deg", 0.0))
	var crush := String(d.get("crush", ""))
	var brick := crush == "wall_brick" or (_kit != null and _kit.breakable_items.has(ob.id) and String((_kit.breakable_items[ob.id] as Array)[0].prop).contains("brick"))
	var at := ob.poly.centroid
	var length := _long_side(ob)
	_note_rubble(at, length * 0.5)
	_cue("wall_brick" if brick else "wall_stone", at, 0.0, 0.0, lerpf(0.94, 1.06, _unit(ob.id + "_wp")))
	var key := ob.id + "_wc"
	var wall_prop: KitProp = _kit.prop((_kit.breakable_items[ob.id][0] as KitPlan.Item).prop) if _kit != null and _kit.breakable_items.has(ob.id) else null
	var stuff := wall_prop.sample_colour(false) if wall_prop != null else Color(0, 0, 0, 0)   # the chunks are the wall's own brick / stone
	if not play or _kit == null or not _kit.breakable_items.has(ob.id):
		_dust(&"wall", at, 1.0)
		_chunks(ViewUtil.v3(at, 0.6), dir_deg, int(_num("wall", "chunks", 8.0)) / 2, 2.0, key, brick, stuff)
		_cue("debris", at, 0.5, 0.0, 1.0)
		return
	var w: Dictionary = _anim_cfg["wall"]
	var tiles: Array = _kit.breakable_items[ob.id]
	var root := Node3D.new()
	root.name = "Wall_" + ob.id
	_puppets.add_child(root)
	var dirv := SimMath.dir(deg_to_rad(dir_deg))
	var dir3 := Vector3(dirv.x, 0.0, dirv.y)
	var n := tiles.size()
	var tile_s := float(w["tile_s"])
	var stagger := float(w["stagger_s"])
	var puppets: Array[Array] = []   # per tile: [mesh instances, parts, delay]
	var kp: KitProp = _kit.prop((tiles[0] as KitPlan.Item).prop)
	var parts: Array[Dictionary] = []
	if kp != null:
		for part in kp.parts:
			if bool(part["visible"]):
				parts.append(part)
	for i in n:
		var it: KitPlan.Item = tiles[i]
		puppets.append([_kit.spawn_prop(it.prop, it.xf, root), parts, stagger * _unit("%s_t%d" % [key, i])])
	var total := tile_s + stagger
	var tilt := deg_to_rad(float(w["tilt_deg"]))
	var sink := float(w["sink_frac"])
	var push := float(w["push_m"])
	var a := SceneryAnim.new()
	a.id = ob.id
	a.kind = &"wall"
	a.duration = total
	a.on_update = func(ts: float, _p: float) -> void:
		for i in n:
			var it: KitPlan.Item = tiles[i]
			var pp: Array = puppets[i]
			var q := clampf((ts - float(pp[2])) / tile_s, 0.0, 1.0)
			var e := q * q
			var axis := it.xf.basis.x.normalized()
			var sgn := 1.0 if dir3.dot(it.xf.basis.z) >= 0.0 else -1.0
			var h := (it.xf.basis.y.length()) * kp.height if kp != null else 1.0
			var xf := Transform3D(Basis(axis, tilt * q * sgn) * it.xf.basis, it.xf.origin + dir3 * (push * q) + Vector3(0.0, -sink * h * e, 0.0))
			var mis: Array = pp[0]
			for j in mis.size():
				(mis[j] as MeshInstance3D).transform = xf * (parts[j]["xform"] as Transform3D)
	a.on_done = func() -> void:
		if is_instance_valid(root):
			root.queue_free()
	a.mark(0.05, func() -> void:
		_dust(&"wall", at, 1.0))
	if length > float(w["second_dust_m"]):
		a.mark(total * 0.5, func() -> void:
			_dust(&"wall", at + Vector2(dirv.y, -dirv.x) * length * 0.3, 0.8))
	a.mark(total * 0.45, func() -> void:
		_cue("debris", at, 0.0, 0.0, 1.0))
	for i in mini(n, int(w["chunk_tiles_max"])):
		var it: KitPlan.Item = tiles[i]
		var spot := ViewUtil.v3(Vector2(it.xf.origin.x, it.xf.origin.z), 0.7)
		var ci := i
		a.mark(float((puppets[i] as Array)[2]) + 0.05, func() -> void:
			_chunks(spot, dir_deg, int(w["chunks_per_tile"]), 2.4, "%s_c%d" % [key, ci], brick, stuff))
	_start(a)


func _long_side(ob: ObstacleDef) -> float:
	var c := ob.poly.points
	return maxf((c[1] - c[0]).length(), (c[2] - c[1]).length())


## A band of low rubble along the span: flat boulders and broken-off slabs of the wall's own stone, jittered along and across it, a few dm high, so it reads
## as drivable. Slabs lie roughly along the span, boulders any way.
func _dress_wall_band(ob: ObstacleDef, holder: Node3D) -> void:
	var w: Dictionary = _scn["wall"]
	var c := ob.poly.points
	var u := c[1] - c[0]
	var v := c[2] - c[1]
	var along: Vector2 = u.normalized() if u.length() >= v.length() else v.normalized()
	var length := maxf(u.length(), v.length())
	var thick := minf(u.length(), v.length())
	var across := Vector2(-along.y, along.x)
	var n := maxi(int(ceil(length / float(w["spacing_m"]))), 2)
	var span_yaw := atan2(-along.y, along.x)   # the yaw that lays a model's +X along the span
	for i in n:
		var key := "%s_stone%d" % [ob.id, i]
		var t := (float(i) + _unit(key + "a")) / float(n)
		var off := (_unit(key + "o") - 0.5) * 2.0 * (thick * 0.5 + float(w["lateral_m"]))
		var p := ob.poly.centroid + along * (t - 0.5) * length + across * off
		var slab := _unit(key + "s") < float(w["slab_share"])
		_add_stone(holder, String(w["slab_prop"]) if slab else String(w["prop"]), p, key, float(w["height_m"]), float(w["width_min"]),
			float(w["width_max"]), float(w["sink_frac"]), float(w["tilt_deg"]), span_yaw if slab else NAN)


## One flat stone / rubble piece of prop [param prop_id] at [param p]: hashed yaw (around [param yaw_base] +- 0.7 rad when that is not NAN) and size,
## squashed to about [param height_m] tall, leaning up to [param tilt_deg].
func _add_stone(holder: Node3D, prop_id: String, p: Vector2, key: String, height_m: float, w_min: float, w_max: float, sink_frac: float,
		tilt_deg: float, yaw_base: float = NAN) -> void:
	var prop: KitProp = _kit.prop(prop_id) if _kit != null else null
	var st: Dictionary = _scn["stone"]
	var fb: Array = st["fallback_footprint_m"]
	var nominal_h := prop.height if prop != null else float(st["fallback_height_m"])
	var nominal_w := prop.footprint if prop != null else Vector2(float(fb[0]), float(fb[1]))
	var sxz := lerpf(w_min, w_max, _unit(key + "w"))
	var sy := height_m * lerpf(float(st["height_var_min"]), float(st["height_var_max"]), _unit(key + "h")) / nominal_h
	var yaw := _unit(key + "y") * TAU if is_nan(yaw_base) else yaw_base + (_unit(key + "y") - 0.5) * float(st["slab_yaw_spread_rad"])
	var lean := Basis(Vector3.RIGHT, deg_to_rad((_unit(key + "tx") - 0.5) * 2.0 * tilt_deg)) \
		* Basis(Vector3.FORWARD, deg_to_rad((_unit(key + "tz") - 0.5) * 2.0 * tilt_deg))
	var basis := Basis(Vector3.UP, yaw) * lean * Basis.from_scale(Vector3(sxz, sy, sxz))
	var origin := Vector3(p.x, -sink_frac * height_m, p.y)
	if prop != null:
		_kit.spawn_prop(prop_id, Transform3D(basis, origin), holder)
		return
	if _box_mat == null:   # kit off: a grey slab
		_box_mat = ViewUtil.lit(ViewUtil.color(_cfg["looks"]["wall"]["wall"]))
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(nominal_w.x * float(st["fallback_box_frac"]), nominal_h, nominal_w.y * float(st["fallback_box_frac"]))
	mi.mesh = bm
	mi.material_override = _box_mat
	mi.transform = Transform3D(basis, origin + Vector3(0.0, nominal_h * sy * 0.5, 0.0))
	holder.add_child(mi)


## A fence run that yielded (a hull drove through it): broken boards and posts lying flat along the run, the fence's own kit piece scaled low and leaning.
func _dress_fence(ob: ObstacleDef, d: Dictionary, holder: Node3D, play: bool) -> void:
	var dir_deg := float(d.get("dir_deg", 0.0))
	var at := ob.poly.centroid
	var key := ob.id + "_fb"
	var tiles: Array = _kit.breakable_items.get(ob.id, []) if _kit != null else []
	var tile_prop: KitProp = _kit.prop((tiles[0] as KitPlan.Item).prop) if not tiles.is_empty() else null
	var wood := tile_prop.sample_colour(false) if tile_prop != null else Color(0, 0, 0, 0)   # the splinters and boards are the fence's own wood
	_dress_fence_boards(ob, holder, tile_prop.id if tile_prop != null else "")
	_note_rubble(at, _long_side(ob) * 0.5)
	_cue("fence", at, 0.0, 0.0, lerpf(0.94, 1.06, _unit(key + "p")))
	var fc: Dictionary = _anim_cfg.get("fence", {})
	var spread := float(fc.get("splinter_spread_rad", 0.35))
	if not play or tile_prop == null:
		_dust(&"fence", at, 1.0)
		_planks(ViewUtil.v3(at, 0.7), dir_deg, 2, key, wood, spread)
		return
	holder.visible = false   # the broken pieces show when the fence has landed, not before
	var root := Node3D.new()
	root.name = "Fence_" + ob.id
	_puppets.add_child(root)
	var dirv := SimMath.dir(deg_to_rad(dir_deg))
	var dir3 := Vector3(dirv.x, 0.0, dirv.y)
	var parts: Array[Dictionary] = []
	for part in tile_prop.parts:
		if bool(part["visible"]):
			parts.append(part)
	var mis_of: Array = []
	var delay_of: Array[float] = []
	for i in tiles.size():
		var it: KitPlan.Item = tiles[i]
		mis_of.append(_kit.spawn_prop(it.prop, it.xf, root))
		delay_of.append(float(fc["stagger_s"]) * _unit("%s_t%d" % [key, i]))
	var tip_s := float(fc["tip_s"])
	var sink_s := float(fc["sink_s"])
	var landed := tip_s + float(fc["stagger_s"])   # every picket has tipped over
	var total := landed + sink_s
	var tip := deg_to_rad(float(fc["tip_deg"]))
	var a := SceneryAnim.new()
	a.id = ob.id
	a.kind = &"fence"
	a.duration = total
	a.on_update = func(ts: float, _p: float) -> void:
		var r := clampf((ts - landed) / sink_s, 0.0, 1.0)   # then the tipped pickets sink into the ground instead of being cut off
		for i in tiles.size():
			var it: KitPlan.Item = tiles[i]
			var q := clampf((ts - delay_of[i]) / tip_s, 0.0, 1.0)
			var sgn := 1.0 if dir3.dot(it.xf.basis.z) >= 0.0 else -1.0
			var rot := Basis(it.xf.basis.x.normalized(), tip * sgn * q * q)
			var squash := Basis.from_scale(Vector3(1.0, 1.0 - float(fc["squash"]) * q * q, 1.0))
			var xf := Transform3D(squash * rot * it.xf.basis, it.xf.origin + Vector3(0.0, -float(fc["sink_m"]) * r * r, 0.0))
			var mis: Array = mis_of[i]
			for j in mis.size():
				(mis[j] as MeshInstance3D).transform = xf * (parts[j]["xform"] as Transform3D)
	a.on_done = func() -> void:
		if is_instance_valid(root):
			root.queue_free()
		holder.visible = true
	var spot := ViewUtil.v3(at, 0.7)
	a.mark(0.08, func() -> void:
		_dust(&"fence", at, 1.0)
		_planks(spot, dir_deg, int(fc["planks"]), key, wood, spread))
	a.mark(landed, func() -> void:
		holder.visible = true)
	_start(a)


## The settled boards of a broken fence run (flat, along the run).
func _dress_fence_boards(ob: ObstacleDef, holder: Node3D, prop_id: String = "") -> void:
	var f: Dictionary = _scn["fence"]
	var c := ob.poly.points
	var u := c[1] - c[0]
	var v := c[2] - c[1]
	var along: Vector2 = u.normalized() if u.length() >= v.length() else v.normalized()
	var length := maxf(u.length(), v.length())
	var thick := minf(u.length(), v.length())
	var across := Vector2(-along.y, along.x)
	var n := maxi(int(ceil(length / float(f["spacing_m"]))), 1)
	var span_yaw := atan2(-along.y, along.x)
	for i in n:
		var key := "%s_board%d" % [ob.id, i]
		var t := (float(i) + _unit(key + "a")) / float(n)
		var off := (_unit(key + "o") - 0.5) * 2.0 * (thick * 0.5 + float(f["lateral_m"]))
		var p := ob.poly.centroid + along * (t - 0.5) * length + across * off
		_add_stone(holder, prop_id if prop_id != "" else String(f["prop"]), p, key, float(f["height_m"]), float(f["width_min"]), float(f["width_max"]), float(f["sink_frac"]),
			float(f["tilt_deg"]), span_yaw)


# --- house / barn ----------------------------------------------------------------------------------------------------

## The village kit's broken glb of this house (manifest `broken.xn` / `broken.xp`, the side where the remnant stands in the house's own frame) drawn with the intact
## house's transform; false when the house is not a kit house or the kit has no broken glb for it (the dressing below then applies).
func _dress_house_glb(ob: ObstacleDef, holder: Node3D) -> bool:
	if _kit == null or not _kit.breakable_items.has(ob.id):
		return false
	var it: KitPlan.Item = (_kit.breakable_items[ob.id] as Array)[0]
	var prop := _kit.prop(it.prop)
	if prop == null or ob.remnants.is_empty():
		return false
	var rx := 0.0
	for rem in ob.remnants:
		rx += (it.xf.affine_inverse() * Vector3(rem.poly.centroid.x, 0.0, rem.poly.centroid.y)).x
	var id := VillageKit.broken_for(_kit.config(), prop, rx / float(ob.remnants.size()), _kit.loaded_props())
	if id == "":
		return false
	_kit.spawn_prop(id, it.xf, holder)
	return true


## Each remnant box of the sim becomes a roofless wall ruin (jittered runs of the high stone wall along most of its edges, broken tops, a boulder mound
## inside: lower than the props' own ruins) and a little rubble lies against it. The rest of the footprint stays bare: that is the drive strip.
func _dress_house(ob: ObstacleDef, d: Dictionary, holder: Node3D, play: bool) -> void:
	_dress_house_ruin(ob, holder)
	var at := ob.poly.centroid
	var dir_deg := float(d.get("dir_deg", 0.0))
	var barn := ob.look == "barn"
	var key := ob.id + "_hc"
	_note_rubble(at, maxf(ob.poly.max_pt.x - ob.poly.min_pt.x, ob.poly.max_pt.y - ob.poly.min_pt.y) * 0.5)
	var item: KitPlan.Item = null
	if _kit != null and _kit.breakable_items.has(ob.id):
		item = (_kit.breakable_items[ob.id] as Array)[0]
	var kp: KitProp = _kit.prop(item.prop) if item != null else null
	var hc: Dictionary = _anim_cfg.get("house", {})
	var dur := float(hc.get("collapse_s", 1.2)) * (float(hc.get("barn_mult", 1.0)) if barn else 1.0)
	_cue("barn_collapse" if barn else "house_collapse", at, (0.2 * dur) if play else 0.0, 0.0, lerpf(0.94, 1.06, _unit(key + "p")))
	_cue("debris", at, (0.65 * dur) if play else 0.8, 0.0, 1.0)
	if not play or kp == null:
		_dust(&"house", at, 1.0)
		if _debris != null:
			_chunks(ViewUtil.v3(at, 2.0), dir_deg, int(hc.get("chunks", 12.0)) / 2, 3.0, key, false, _prop_colour(ob.id, false))
		return
	holder.visible = false   # the settled ruin takes over at `swap_frac`, hidden by the dust
	var root := Node3D.new()
	root.name = "House_" + ob.id
	_puppets.add_child(root)
	var mis := _kit.spawn_prop(item.prop, item.xf, root)
	var parts: Array[Dictionary] = []
	for part in kp.parts:
		if bool(part["visible"]):
			parts.append(part)
	var kinds: Array[int] = []   # 0 = body / walls, 1 = roof, 2 = beam
	var named := false
	for part in parts:
		var nm := String(part["name"]).to_lower()
		kinds.append(1 if nm.begins_with("roof") else (2 if nm.begins_with("beam") else 0))
		named = named or kinds[kinds.size() - 1] != 0
	var height := kp.height * item.xf.basis.get_scale().y
	var ctr := item.xf.origin
	var swap := float(hc["swap_frac"])
	var axis_w := item.xf.basis.x.normalized()          # the building's width axis: roofs and ridge beams tilt about it
	var roof_tilt := deg_to_rad(float(hc["roof_tilt_deg"])) * (1.0 if _unit(key + "t") < 0.5 else -1.0)
	var beam_deg := deg_to_rad(float(hc["beam_deg"]))
	var drop := float(hc["roof_drop_frac"]) * height
	var squash_end := float(hc["body_squash_named"]) if named else float(hc["body_squash"])
	# the authored hinges (manifest `anim_nodes`: `hinge_axis` x / z / none, `inward` for a slope; the node's origin is its hinge): a slope folds about its eave line toward the middle,
	# a beam about its foot toward the middle, a spire / lantern / chimney (`none`) drops and tilts the way the hit went
	var nodes: Dictionary = (((_kit.config().get("village_kit", {}) as Dictionary).get("anim_nodes", {}) as Dictionary).get(item.prop, {}) as Dictionary)
	var hinge: Array[Vector3] = []
	var hax: Array[Vector3] = []
	var hsgn: Array[float] = []
	var authored: Array[bool] = []
	for i in parts.size():
		var info: Dictionary = nodes.get(String(parts[i]["name"]), {})
		var px: Transform3D = item.xf * (parts[i]["xform"] as Transform3D)
		var ax_l := Vector3.ZERO
		match String(info.get("hinge_axis", "none")):
			"x":
				ax_l = Vector3.RIGHT
			"z":
				ax_l = Vector3.BACK
		var aw := (item.xf.basis * ax_l).normalized() if ax_l != Vector3.ZERO else Vector3.ZERO
		var sgn := 1.0
		if aw != Vector3.ZERO and kinds[i] == 1 and info.get("inward") is Array:
			var iw: Array = info["inward"]
			var inw := item.xf.basis * Vector3(float(iw[0]), float(iw[1]), float(iw[2]))
			sgn = -1.0 if aw.cross(inw).y >= 0.0 else 1.0
		elif aw != Vector3.ZERO and kinds[i] == 2:
			var tc := Vector3(ctr.x - px.origin.x, 0.0, ctr.z - px.origin.z)
			sgn = 1.0 if aw.cross(Vector3.UP).dot(tc) >= 0.0 else -1.0
		hinge.append(px.origin)
		hax.append(aw)
		hsgn.append(sgn)
		authored.append(not info.is_empty())
	var fold := deg_to_rad(float(hc["roof_fold_deg"]))
	var drop_none := float(hc["roof_drop_none_frac"]) * height
	var tilt_none := deg_to_rad(float(hc["chimney_tilt_deg"]))
	var dir_axis := Vector3(SimMath.dir(deg_to_rad(dir_deg)).x, 0.0, SimMath.dir(deg_to_rad(dir_deg)).y).cross(Vector3.UP).normalized()
	var jitter := deg_to_rad(float(hc["body_tilt_deg"])) * (_unit(key + "j") - 0.5) * 2.0
	var a := SceneryAnim.new()
	a.id = ob.id
	a.kind = &"house"
	a.duration = dur
	var rise_from := float(hc["ruin_rise_from"])
	var rise_s := float(hc["ruin_rise_s"])
	a.on_update = func(ts: float, p: float) -> void:
		var q := p * p
		var qr := SceneryAnim.smooth(p, 0.0, swap + float(hc["roof_lead_frac"]))   # roofs and beams are well down before the ruin takes over: no swap of a whole roof
		if ts >= swap * dur:   # the ruin rises out of the squashed body instead of popping in
			holder.scale.y = lerpf(rise_from, 1.0, SceneryAnim.smooth(ts, swap * dur, swap * dur + rise_s))
		for i in mis.size():
			var base: Transform3D = item.xf * (parts[i]["xform"] as Transform3D)
			var xf := base
			match kinds[i]:
				1:   # roof: caves in
					if hax[i] != Vector3.ZERO:   # a slope: folds about its eave line, inward
						var rot := Basis(hax[i], hsgn[i] * fold * qr)
						xf = Transform3D(rot * base.basis, hinge[i] + rot * (base.origin - hinge[i]) + Vector3(0.0, -0.35 * drop * qr, 0.0))
					elif authored[i]:   # a spire / lantern / chimney: drops and tilts the way the hit went
						var rot := Basis(dir_axis, tilt_none * qr)
						xf = Transform3D(rot * base.basis, hinge[i] + rot * (base.origin - hinge[i]) + Vector3(0.0, -drop_none * qr, 0.0))
					else:   # no authored hinge: the generic cave-in about the roof line
						var pivot := ctr + Vector3(0.0, height * 0.75, 0.0)
						var rot := Basis(axis_w, roof_tilt * q)
						xf = Transform3D(rot * base.basis * Basis.from_scale(Vector3(1.0, 1.0 - 0.3 * q, 1.0)), pivot + rot * (base.origin - pivot) + Vector3(0.0, -drop * q, 0.0))
				2 when hax[i] != Vector3.ZERO:   # a beam with an authored hinge: folds about its foot toward the middle
					var rot := Basis(hax[i], hsgn[i] * beam_deg * qr)
					xf = Transform3D(rot * base.basis, hinge[i] + rot * (base.origin - hinge[i]))
				2:   # beam: folds down about its foot, toward the building's middle
					var bb: AABB = base * (parts[i]["mesh"] as Mesh).get_aabb()
					var foot := Vector3(bb.get_center().x, bb.position.y, bb.get_center().z)
					var radial := Vector3(foot.x - ctr.x, 0.0, foot.z - ctr.z)
					var ax := radial.cross(Vector3.UP).normalized() if radial.length() > 0.01 else axis_w
					var rot := Basis(ax, beam_deg * q)
					xf = Transform3D(rot * base.basis, foot + rot * (base.origin - foot))
				_:   # walls / the whole body: sinks and squashes (about the ground) into the ruin
					var u := clampf(p / swap, 0.0, 1.0)
					var eased := SceneryAnim.smooth(p, 0.0, swap) if named else 1.0 - (1.0 - u) * (1.0 - u)   # a roof that is part of the body starts caving in at once
					var sink := 1.0 - (1.0 - squash_end) * eased
					var lean := Basis(axis_w, jitter * q)
					var sc := Basis.from_scale(Vector3(1.0, sink, 1.0))
					xf = Transform3D(lean * sc * base.basis, ctr + lean * (sc * (base.origin - ctr)))
			mis[i].transform = xf
	a.on_done = func() -> void:
		if is_instance_valid(root):
			root.queue_free()
		holder.visible = true
		holder.scale.y = 1.0
	var spot := ViewUtil.v3(at, 1.5)
	var wide := Vector2(item.xf.basis.x.x, item.xf.basis.x.z).normalized() * kp.footprint.x * item.xf.basis.x.length() * 0.3   # along the width: the plume rises on both ends and the middle
	a.mark(0.06 * dur, func() -> void:
		_dust(&"house", at, 1.2)
		_chunks(spot + Vector3(0.0, height * 0.5, 0.0), dir_deg, int(hc["chunks"]), 3.4, key, false, kp.sample_colour(false)))
	a.mark(0.2 * dur, func() -> void:
		_dust(&"house", at + wide, 1.2))
	a.mark(0.32 * dur, func() -> void:
		_dust(&"house", at - wide, 1.2))
	var roof_colour := kp.sample_colour(true) * float(hc["slab_boost"])   # the slabs are the roof's own material (sampled from the atlas under its upward faces)
	roof_colour.a = 1.0
	if not named and _debris != null:   # no authored roof: roof slabs fall in from the footprint
		var fp := kp.footprint * Vector2(item.xf.basis.x.length(), item.xf.basis.z.length())
		a.mark(0.08 * dur, func() -> void:
			var dc: Dictionary = _anim_cfg["debris"]
			for i in int(hc["slabs"]):
				var h := "%s_slab%d" % [key, i]
				var off := Vector3((_unit(h + "x") - 0.5) * fp.x * 0.5, height * 0.8, (_unit(h + "z") - 0.5) * fp.y * 0.5)
				var vel := Vector3((_unit(h + "a") - 0.5) * 2.0, 0.5, (_unit(h + "b") - 0.5) * 2.0)
				_debris.emit(SceneryDebris.Kind.SLAB, ctr + off, vel, Vector3(_unit(h + "r") - 0.5, 0.3, _unit(h + "s") - 0.5) * 3.0,
					minf(fp.x, fp.y) * float(hc["slab_size_frac"]), float(dc["slab_life_s"]), roof_colour))
	a.mark(swap * dur, func() -> void:
		holder.visible = true   # the gable ruin rises while the dust hides the body going
		_dust(&"house", at, 0.8))
	a.mark(swap * dur + float(hc["puppet_hide_delay_s"]), func() -> void:
		for i in mis.size():
			if kinds[i] == 0:
				mis[i].visible = false)
	_start(a)


## The settled ruin of a broken house: the village kit's broken glb, or the roofless wall ruins and rubble of the remnant boxes.
func _dress_house_ruin(ob: ObstacleDef, holder: Node3D) -> void:
	if _dress_house_glb(ob, holder):
		return
	var h: Dictionary = _scn["house"]
	var wall: KitProp = _kit.prop(String(h["ruin_wall_prop"])) if _kit != null else null
	for rem in ob.remnants:
		if wall != null:
			_dress_remnant(rem, wall, h, holder)
		else:
			_add_remnant_prism(holder, rem)
	for ri in ob.remnants.size():
		var rem := ob.remnants[ri]
		var perimeter := 0.0
		for e in rem.poly.points.size():
			perimeter += rem.poly.points[e].distance_to(rem.poly.points[(e + 1) % rem.poly.points.size()])
		var want := clampi(int(round(perimeter / float(h["per_remnant_m"]))), int(h["rubble_min"]), int(h["rubble_max"]))
		var reach := float(h["rubble_reach_m"])
		for k in want:
			for a in int(h["attempts"]):
				var key := "%s_rubble%d_%d_%d" % [ob.id, ri, k, a]
				var p := Vector2(lerpf(rem.poly.min_pt.x - reach, rem.poly.max_pt.x + reach, _unit(key + "x")),
					lerpf(rem.poly.min_pt.y - reach, rem.poly.max_pt.y + reach, _unit(key + "z")))
				if _inside_by(ob.poly, p, float(h["edge_margin_m"])) < 0.0:
					continue
				var d := _distance_outside(rem.poly, p)
				if d < float(h["remnant_margin_m"]) or d > reach:
					continue
				var in_other := false
				for other in ob.remnants:
					if other != rem and _inside_by(other.poly, p, -float(h["remnant_margin_m"])) > 0.0:
						in_other = true
						break
				if in_other:
					continue
				var slab := _unit(key + "s") < float(h["slab_share"])
				_add_stone(holder, String(h["slab_prop"]) if slab else String(h["rubble_prop"]), p, key, float(h["height_m"]), float(h["width_min"]),
					float(h["width_max"]), float(h["sink_frac"]), float(h["tilt_deg"]))
				break


## One remnant box as a ruin: wall runs on most edges (inset by half a wall), each cut into segments of hashed height, the last one of a run leaning
## down, plus a few boulders heaped inside so the box reads as the solid cover it is.
func _dress_remnant(rem: ObstacleDef, wall: KitProp, h: Dictionary, holder: Node3D) -> void:
	var pts := rem.poly.points
	var n := pts.size()
	var top := rem.height_m * float(h["ruin_height_frac"])
	var thick := float(h["ruin_wall_thick_m"])
	var wall_id := String(h["ruin_wall_prop"])
	var longest := 0
	for e in n:
		if pts[e].distance_to(pts[(e + 1) % n]) > pts[longest].distance_to(pts[(longest + 1) % n]):
			longest = e
	for e in n:
		var key := "%s_edge%d" % [rem.id, e]
		if e != longest and _unit(key) > float(h["ruin_edge_keep"]):
			continue
		var a := pts[e]
		var b := pts[(e + 1) % n]
		var dir := (b - a).normalized()
		var len := a.distance_to(b)
		var inward := -rem.poly.normals[e]
		var segs := maxi(int(round(len / float(h["ruin_segment_m"]))), 1)
		var seg_len := len / float(segs)
		for s in segs:
			var skey := "%s_seg%d" % [key, s]
			var last := s == segs - 1
			if not last and s > 0 and _unit(skey + "d") < float(h["ruin_seg_drop"]):
				continue   # a gap in the run
			var frac := lerpf(float(h["ruin_height_min_frac"]), 1.0, _unit(skey + "h"))
			var p := a + dir * (float(s) + 0.5) * seg_len + inward * thick * 0.5
			var yaw := atan2(-dir.y, dir.x)
			var lean := Basis.IDENTITY
			if last:
				lean = Basis(Vector3.FORWARD, deg_to_rad(float(h["ruin_end_tilt_deg"]) * (1.0 if _unit(skey + "t") < 0.5 else -1.0)))
			var basis := Basis(Vector3.UP, yaw) * lean * Basis.from_scale(Vector3(seg_len / wall.footprint.x, top * frac / wall.height, thick / wall.footprint.y))
			_kit.spawn_prop(wall_id, Transform3D(basis, Vector3(p.x, 0.0, p.y)), holder)
	var area := KitPlan.polygon_area(rem.poly)
	var mounds := clampi(int(round(area / float(h["ruin_mound_m2"]))), 2, int(h["ruin_mound_max"]))
	for k in mounds:
		for at in int(h["attempts"]):
			var key := "%s_mound%d_%d" % [rem.id, k, at]
			var p := Vector2(lerpf(rem.poly.min_pt.x, rem.poly.max_pt.x, _unit(key + "x")), lerpf(rem.poly.min_pt.y, rem.poly.max_pt.y, _unit(key + "z")))
			if _inside_by(rem.poly, p, thick) < 0.0:
				continue
			_add_stone(holder, String(h["rubble_prop"]), p, key, float(h["ruin_mound_height_m"]), float(h["ruin_mound_w_min"]),
				float(h["ruin_mound_w_max"]), float(h["sink_frac"]), float(h["tilt_deg"]))
			break


func _add_remnant_prism(holder: Node3D, rem: ObstacleDef) -> void:
	var look: Dictionary = (_cfg["looks"] as Dictionary).get("ruin", (_cfg["looks"] as Dictionary)["house"])
	var mi := MeshInstance3D.new()
	mi.mesh = WorldView.extrude(rem.poly, rem.height_m, ViewUtil.color(look["wall"]), ViewUtil.color(look["roof"]))
	if _prop_mat == null:
		_prop_mat = FairView.prop_material()
	mi.material_override = _prop_mat
	holder.add_child(mi)


## Distance (m) from [param p] to the convex [param poly]: 0 inside, else to the nearest edge segment.
static func _distance_outside(poly: ConvexPoly, p: Vector2) -> float:
	if _inside_by(poly, p, 0.0) >= 0.0:
		return 0.0
	var best := INF
	var n := poly.points.size()
	for e in n:
		var a := poly.points[e]
		var b := poly.points[(e + 1) % n]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1.0e-9), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


## How far [param p] is inside [param poly] beyond [param need] metres (negative = outside that inset).
static func _inside_by(poly: ConvexPoly, p: Vector2, need: float) -> float:
	var d := INF
	for e in poly.points.size():
		d = minf(d, -(p - poly.points[e]).dot(poly.normals[e]))
	return d - need


## A number in [0, 1) from [param key]: the string hash, mixed (the plain [method MapMath.hash01] gives nearly equal numbers for keys that differ in the last
## letter or digit, which lines the stones up). Same key, same number, on every machine.
static func _unit(key: String) -> float:
	var h := key.hash() & 0xFFFFFFFF
	h = ((h >> 16) ^ h) * 0x45d9f3b & 0xFFFFFFFF
	h = ((h >> 16) ^ h) * 0x45d9f3b & 0xFFFFFFFF
	h = (h >> 16) ^ h
	return float(h & 0xFFFFFF) / 16777216.0

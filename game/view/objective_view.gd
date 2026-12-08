class_name ObjectiveView
extends Node3D
## The objectives of a [MapDef] on the ground: a ring at `radius_m` in the team colour (blue 0, red 1, gold neutral) with a faint
## fill, and a billboard label with an icon-ish prefix that keeps its size on screen so it reads from the far zoom. Spawn and
## bunker rings are subtler. Colours, ring width, label sizes per kind: `data/view/world.json` `map.objective`. View only.
## Depot and bunker / pillbox rings are their own meshes: in match mode [method set_depot] gives one the colour of its current owner
## (a bunker follows its team; a depot also gets a capture progress arc in the colour of the capturing team). A **locked** depot (lanes_03 v2, its
## front pillboxes stand: [method set_depot_lock]) wears a chain ring (a dashed ring outside the solid one in a team-neutral light colour) and a padlock
## on the ground north of its centre, and its label says how many gates are left (`map.objective.lock`).

var _cfg: Dictionary = {}
var _depots: Dictionary = {}   # objective id -> {obj, kind, node, label}
var _label_cfg: Dictionary = {}
var _fountains: Dictionary = {}   # team -> MeshInstance3D of its HQ fountain ring
var _locks: Dictionary = {}       # depot objective id -> gates alive (>= 1) while it is locked
var _bases: Dictionary = {}       # objective id -> its plain label text (without the step numeral)
var _steps: Dictionary = {}       # objective id -> the step (1..) of the structure on it; absent = 0
var _lock_labels: Dictionary = {} # depot objective id -> the "LOCKED (n)" label under its padlock


## Draws every objective of [param map] ([param map_cfg] = `world.json` `map`).
func build(map: MapDef, map_cfg: Dictionary) -> void:
	_cfg = map_cfg["objective"]
	var cfg := _cfg
	_label_cfg = cfg["label"]
	_depots.clear()
	_fountains.clear()
	_locks.clear()
	_bases.clear()
	_steps.clear()
	_lock_labels.clear()
	var overlay := MeshBatch.new()
	var colors: Dictionary = cfg["team_colors"]
	var kinds: Dictionary = cfg["kinds"]
	for o in map.objectives:
		var kind: Dictionary = kinds[String(o.kind)]
		var col := ViewUtil.color(colors[str(o.team) if o.team >= 0 else "neutral"])
		var label := _add_label(o, kind, _label_cfg, _label_color(col), float(cfg["label_north_frac"]))
		if o.kind == &"depot" or o.kind == &"bunker":   # these change hands in a match: their ring and label are their own
			var node := MeshInstance3D.new()
			node.name = "Ring_" + o.id
			node.material_override = _ring_material()
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
			_depots[o.id] = {"obj": o, "kind": kind, "node": node, "label": label}
			_bases[o.id] = label.text
			_fill_depot(o.id, col, col, 0.0)
			continue
		_add_rings(overlay, o, kind, col, 0.0, col)
	var mesh := overlay.build()
	if mesh != null:
		var mi := MeshInstance3D.new()
		mi.name = "Rings"
		mi.mesh = mesh
		mi.material_override = _ring_material()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## Colour of the depot or bunker [param id]'s ring and label: [param owner_color] (the team that holds it), plus a progress arc of
## [param progress] (0..1 of a turn, from north clockwise) in [param capture_color] inside the ring. False when [param id] is neither.
func set_depot(id: String, owner_color: Color, capture_color: Color, progress: float) -> bool:
	if not _depots.has(id):
		return false
	_fill_depot(id, owner_color, capture_color, progress)
	return true


## Marks the depot [param id] locked ([param locked], [param gates_alive] front pillboxes left: the chain ring, the padlock and the count in the
## label) or open again. The ring is redrawn with the owner colour [param owner_color] and the capture arc ([param capture_color],
## [param progress]) it had. False when [param id] is not a depot or bunker of the map.
func set_depot_lock(id: String, locked: bool, gates_alive: int, owner_color: Color, capture_color: Color, progress: float) -> bool:
	if not _depots.has(id):
		return false
	if locked:
		_locks[id] = maxi(gates_alive, 1)
	else:
		_locks.erase(id)
	_fill_depot(id, owner_color, capture_color, progress)
	return true


## The text under the padlock of a depot with [param gates_left] gates (`map.objective.lock.label`: "LOCKED (%d)").
static func lock_label(fmt: String, gates_left: int) -> String:
	return fmt % gates_left


## Gives the structure on objective [param id] (a bunker / pillbox) its step ([param step] >= 1 shows the roman numeral after the name: "Front pillbox II",
## [method MatchHud.structure_title]); 0 = no numeral. False when [param id] is not a depot or bunker of the map.
func set_step(id: String, step: int) -> bool:
	if not _depots.has(id):
		return false
	if step > 0:
		_steps[id] = step
	else:
		_steps.erase(id)
	(_depots[id]["label"] as Label3D).text = MatchHud.structure_title(str(_bases[id]), step)
	return true


## The HQ fountain ring of [param team] (ADR 0042): a dashed ring of [param radius_m] around [param centre] in [param colour], softer than
## the solid objective rings. [param centre] = `Vector2.INF` (fountain off / HQ dead) hides it.
func set_fountain(team: int, centre: Vector2, radius_m: float, colour: Color) -> void:
	var node: MeshInstance3D = _fountains.get(team)
	if node == null:
		node = MeshInstance3D.new()
		node.name = "Fountain_%d" % team
		node.material_override = _ring_material()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_fountains[team] = node
	if centre == Vector2.INF or radius_m <= 0.0:
		node.mesh = null
		return
	var f: Dictionary = _cfg["fountain"]
	var batch := MeshBatch.new()
	var y := float(f["y_m"])
	var ring := Color(colour.r, colour.g, colour.b, float(f["ring_alpha"]))
	batch.add_flat_ring(centre, 0.0, radius_m, y, Color(colour.r, colour.g, colour.b, float(f["fill_alpha"])), int(_cfg["segments"]))
	var dashes := int(f["dashes"])
	var slot := TAU / float(dashes)
	for i in dashes:
		batch.add_flat_arc(centre, maxf(radius_m - float(f["ring_width_m"]), 0.0), radius_m, y + 0.01, slot * float(i),
			slot * (float(i) + float(f["dash_frac"])), ring, 3)
	node.mesh = batch.build()


func _ring_material() -> StandardMaterial3D:
	var mat := ViewUtil.unshaded(Color.WHITE, true)
	mat.vertex_color_is_srgb = true
	return mat


func _label_color(col: Color) -> Color:
	return Color(col.r, col.g, col.b, 1.0).lerp(Color.WHITE, float(_label_cfg["white_mix"]))


func _fill_depot(id: String, owner_color: Color, capture_color: Color, progress: float) -> void:
	var d: Dictionary = _depots[id]
	var batch := MeshBatch.new()
	_add_rings(batch, d["obj"], d["kind"], owner_color, progress, capture_color)
	if _locks.has(id) and _cfg.has("lock"):
		_add_lock(batch, d["obj"])
	(d["node"] as MeshInstance3D).mesh = batch.build()
	var label := d["label"] as Label3D
	label.text = MatchHud.structure_title(str(_bases[id]), int(_steps.get(id, 0)))
	_update_lock_label(id)
	var c := _label_color(owner_color)
	label.modulate = Color(c.r, c.g, c.b, float((d["kind"] as Dictionary)["label_alpha"]))


func _add_rings(batch: MeshBatch, o: ObjectiveDef, kind: Dictionary, col: Color, progress: float, capture_color: Color) -> void:
	var cfg := _cfg
	var ring := Color(col.r, col.g, col.b, float(cfg["ring_alpha"]) * float(kind["alpha_mul"]))
	var fill := Color(col.r, col.g, col.b, float(cfg["fill_alpha"]) * float(kind["alpha_mul"]))
	var y := float(cfg["y_m"])
	var segs := int(cfg["segments"])
	var w := float(cfg["ring_width_m"])
	batch.add_flat_ring(o.pos, 0.0, o.radius_m, y, fill, segs)
	batch.add_flat_ring(o.pos, maxf(o.radius_m - w, 0.0), o.radius_m, y + 0.01, ring, segs)
	if progress > 0.0:   # capture arc just inside the ring, from north clockwise (north = -z = angle -90 degrees)
		var arc := Color(capture_color.r, capture_color.g, capture_color.b, float(cfg["ring_alpha"]))
		batch.add_flat_arc(o.pos, maxf(o.radius_m - w * 2.2, 0.0), maxf(o.radius_m - w * 1.2, 0.0), y + 0.02,
			-PI * 0.5, -PI * 0.5 + TAU * clampf(progress, 0.0, 1.0), arc, segs)


## The "LOCKED (n)" label under the padlock of depot [param id]: made on first use, hidden while the depot is open. It sits inside the depot ring (the depot's own
## name stays on the ring's north edge), a billboard of the objective label style.
func _update_lock_label(id: String) -> void:
	if not _cfg.has("lock"):
		return
	var l: Dictionary = _cfg["lock"]
	var o: ObjectiveDef = _depots[id]["obj"]
	var lab: Label3D = _lock_labels.get(id)
	if not _locks.has(id):
		if lab != null:
			lab.visible = false
		return
	if lab == null:
		lab = _add_label(o, _depots[id]["kind"], _label_cfg, ViewUtil.color(l["color"]), 0.0)
		lab.name = "LockLabel_" + id
		lab.font_size = int(l.get("label_size", 30))
		lab.position = ViewUtil.v3(o.pos + Vector2(0.0, float(l["icon_m"]) * (0.62 + float(l.get("label_dy_frac", 0.35)))), float(l.get("label_height_m", 0.5)))
		_lock_labels[id] = lab
	lab.text = lock_label(str(l["label"]), int(_locks[id]))
	lab.modulate = ViewUtil.color(l["color"])
	lab.visible = true


## The chain ring (dashes just outside the ring, over a dark underlay) and the padlock north of the centre of the locked objective [param o]. Flat
## meshes at `y_m` + 0.03 (above the capture arc); the padlock is `lock.icon_m` tall: a body, a shackle arc, a dark outline round both.
func _add_lock(batch: MeshBatch, o: ObjectiveDef) -> void:
	var l: Dictionary = _cfg["lock"]
	var y := float(_cfg["y_m"]) + 0.03
	var col := ViewUtil.color(l["color"])
	var dark := ViewUtil.color(l["outline_color"])
	var w := float(l["width_m"])
	var dashes := int(l["dashes"])
	var slot := TAU / float(dashes)
	batch.add_flat_ring(o.pos, o.radius_m, o.radius_m + w + 0.4, y, dark, int(_cfg["segments"]))
	for i in dashes:
		batch.add_flat_arc(o.pos, o.radius_m + 0.2, o.radius_m + 0.2 + w, y + 0.01, slot * float(i), slot * (float(i) + float(l["dash_frac"])), col, 4)
	var h := float(l["icon_m"])
	var c := o.pos + Vector2(0.0, -o.radius_m * float(l["icon_dy_frac"]))
	var o_m := 0.25 * h * 0.25   # outline thickness
	batch.add_flat_polygon(_rect(c + Vector2(0.0, 0.3 * h), 0.86 * h, 0.64 * h), y + 0.02, dark)
	batch.add_flat_arc(c, 0.14 * h, 0.34 * h, y + 0.02, PI, TAU, dark, 12)
	batch.add_flat_polygon(_rect(c + Vector2(0.0, 0.3 * h), 0.86 * h - 2.0 * o_m, 0.64 * h - 2.0 * o_m), y + 0.03, col)
	batch.add_flat_arc(c, 0.18 * h, 0.30 * h, y + 0.03, PI, TAU, col, 12)
	batch.add_flat_polygon(_rect(c + Vector2(-0.24 * h, -0.05 * h), 0.12 * h, 0.1 * h), y + 0.03, col)   # shackle legs down to the body
	batch.add_flat_polygon(_rect(c + Vector2(0.24 * h, -0.05 * h), 0.12 * h, 0.1 * h), y + 0.03, col)
	batch.add_flat_polygon(_rect(c + Vector2(0.0, 0.3 * h + 0.02 * h), 0.1 * h, 0.2 * h), y + 0.04, dark)   # keyhole


## The corners (clockwise on the ground plane) of the rectangle of [param w] x [param d] m round [param c].
static func _rect(c: Vector2, w: float, d: float) -> PackedVector2Array:
	return PackedVector2Array([c + Vector2(-w, -d) * 0.5, c + Vector2(w, -d) * 0.5, c + Vector2(w, d) * 0.5, c + Vector2(-w, d) * 0.5])


func _add_label(o: ObjectiveDef, kind: Dictionary, label_cfg: Dictionary, color: Color, north_frac: float) -> Label3D:
	var l := Label3D.new()
	l.name = "Label_" + o.id
	l.text = String(kind["prefix"]) + o.label
	l.font_size = int(kind["font_size"])
	l.pixel_size = float(label_cfg["pixel_size"])
	l.fixed_size = true
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.shaded = false
	l.modulate = Color(color.r, color.g, color.b, float(kind["label_alpha"]))
	l.outline_size = int(label_cfg["outline_px"])
	l.outline_modulate = ViewUtil.color(label_cfg["outline_color"])
	l.render_priority = 2
	l.position = ViewUtil.v3(o.pos + Vector2(0.0, -o.radius_m * north_frac), float(kind["label_height_m"]))   # north (-z) edge: clear of a tank in the ring
	add_child(l)
	return l

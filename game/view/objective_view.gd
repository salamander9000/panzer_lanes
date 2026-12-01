class_name ObjectiveView
extends Node3D
## The objectives of a [MapDef] on the ground: a ring at `radius_m` in the team colour (blue 0, red 1, gold neutral) with a faint
## fill, and a billboard label with an icon-ish prefix that keeps its size on screen so it reads from the far zoom. Spawn and
## bunker rings are subtler. Colours, ring width, label sizes per kind: `data/view/world.json` `map.objective`. View only.
## Depot and bunker / pillbox rings are their own meshes: in match mode [method set_depot] gives one the colour of its current owner
## (a bunker follows its team; a depot also gets a capture progress arc in the colour of the capturing team).

var _cfg: Dictionary = {}
var _depots: Dictionary = {}   # objective id -> {obj, kind, node, label}
var _label_cfg: Dictionary = {}
var _fountains: Dictionary = {}   # team -> MeshInstance3D of its HQ fountain ring


## Draws every objective of [param map] ([param map_cfg] = `world.json` `map`).
func build(map: MapDef, map_cfg: Dictionary) -> void:
	_cfg = map_cfg["objective"]
	var cfg := _cfg
	_label_cfg = cfg["label"]
	_depots.clear()
	_fountains.clear()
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
	(d["node"] as MeshInstance3D).mesh = batch.build()
	var label := d["label"] as Label3D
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

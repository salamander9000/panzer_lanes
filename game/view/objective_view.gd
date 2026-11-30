class_name ObjectiveView
extends Node3D
## The objectives of a [MapDef] on the ground: a ring at `radius_m` in the team colour (blue 0, red 1, gold neutral) with a faint
## fill, and a billboard label with an icon-ish prefix that keeps its size on screen so it reads from the far zoom. Spawn and
## bunker rings are subtler. Colours, ring width, label sizes per kind: `data/view/world.json` `map.objective`. View only.


## Draws every objective of [param map] ([param map_cfg] = `world.json` `map`).
func build(map: MapDef, map_cfg: Dictionary) -> void:
	var cfg: Dictionary = map_cfg["objective"]
	var overlay := MeshBatch.new()
	var colors: Dictionary = cfg["team_colors"]
	var kinds: Dictionary = cfg["kinds"]
	for o in map.objectives:
		var kind: Dictionary = kinds[String(o.kind)]
		var col := ViewUtil.color(colors[str(o.team) if o.team >= 0 else "neutral"])
		var ring := Color(col.r, col.g, col.b, float(cfg["ring_alpha"]) * float(kind["alpha_mul"]))
		var fill := Color(col.r, col.g, col.b, float(cfg["fill_alpha"]) * float(kind["alpha_mul"]))
		var y := float(cfg["y_m"])
		var segs := int(cfg["segments"])
		overlay.add_flat_ring(o.pos, 0.0, o.radius_m, y, fill, segs)
		overlay.add_flat_ring(o.pos, maxf(o.radius_m - float(cfg["ring_width_m"]), 0.0), o.radius_m, y + 0.01, ring, segs)
		_add_label(o, kind, cfg["label"], Color(col.r, col.g, col.b, 1.0).lerp(Color.WHITE, float(cfg["label"]["white_mix"])), float(cfg["label_north_frac"]))
	var mesh := overlay.build()
	if mesh != null:
		var mi := MeshInstance3D.new()
		mi.name = "Rings"
		mi.mesh = mesh
		var mat := ViewUtil.unshaded(Color.WHITE, true)
		mat.vertex_color_is_srgb = true
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


func _add_label(o: ObjectiveDef, kind: Dictionary, label_cfg: Dictionary, color: Color, north_frac: float) -> void:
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

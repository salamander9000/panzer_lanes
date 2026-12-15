class_name MapView
extends Node3D
## The map beyond the plain obstacles of [WorldView]: the lane names (on the road), cliffs ([CliffMesh], procedural rock), houses, walls,
## hedges, bridge rails (vertex-colour prisms in a few merged meshes, [MeshBatch]), trees (one MultiMesh), structures (the
## `assets/models/structures` glbs fitted to the obstacle footprint) and the objective rings ([ObjectiveView]). The ground, roads, fords and
## water are the [TerrainView]'s (built by [WorldView]); with `map.terrain.enabled` false the old flat decals / road strips / water come
## back. The tall props (prisms, tree canopies, cliffs) share the fair-view fade ([FairView]: they dither out in front of a visible unit).
## Heights come from the sim (`ObstacleDef.height_m`), colours and model paths from `data/view/world.json` `map`. Rules: none; it only
## draws what the [MapDef] says.

## The objective rings and labels (depot rings change colour in match mode, [method ObjectiveView.set_depot]).
var objectives: ObjectiveView = null

var _cfg: Dictionary = {}
var _map: MapDef = null
var _structure_ids: Dictionary = {}    # obstacle ids of the hq / bunker objectives (match structures)
var _structure_nodes: Dictionary = {}  # obstacle id -> Node3D (the placed glb, or the separate prism of a structure)
var _team_mats: Dictionary = {}        # obstacle id -> Array of the copied TeamMarker materials
var _prop_mat: ShaderMaterial = null   # the shared prop material (vertex colours + the fair-view fade)


## True when [param look] is drawn here (a look with an entry in `map.looks`, `map.structures`, or `tree` / `forest`); an obstacle with
## another look (or none) stays with the plain [WorldView] prism.
static func handles(look: String, map_cfg: Dictionary) -> bool:
	if look == "":
		return false
	return look == "tree" or look == "forest" or (map_cfg["looks"] as Dictionary).has(look) or (map_cfg["structures"] as Dictionary).has(look)


## The world kit of the map ([WorldKitView]); null when `map.kit.enabled` is false (the prisms and cones are drawn then).
var kit: WorldKitView = null

var _depot_props: Dictionary = {}      # depot objective id -> obstacle id of its depot prop (a structure node)

## The broken-scenery dressing ([SceneryView]); null on a map without a destructible obstacle (nothing is built, nothing costs).
var scenery: SceneryView = null
## Instances of shared MultiMeshes hidden by breaks so far (kit parts, greybox trunk + canopy; a test hook: a headless run cannot read a MultiMesh back).
var hidden_instances: int = 0
var _grey_slots: Dictionary = {}       # destructible tree id -> [trunk MultiMesh, canopy MultiMesh, instance index] (the greybox trees, kit off)
var _prism_nodes: Dictionary = {}      # destructible obstacle id -> its own MeshInstance3D (a prism drawn without the kit)


## Draws [param map] with [param map_cfg] (= `world.json` `map`); [param overrides] = [method KitPlan.overrides] of the raw map data (or a plain `{obstacle id: prop id}` dictionary).
func build(map: MapDef, map_cfg: Dictionary, overrides: Variant = {}) -> void:
	_map = map
	_cfg = map_cfg
	_structure_ids.clear()
	_structure_nodes.clear()
	_team_mats.clear()
	_depot_props.clear()
	_grey_slots.clear()
	_prism_nodes.clear()
	hidden_instances = 0
	scenery = null
	var ov := KitPlan.Overrides.coerce(overrides)   # the raw map's extras: tree draw data, backdrop forests (view-only)
	var tree_data: Dictionary = ov.trees.duplicate()
	for ob in map.obstacles:   # the sim's own copy of the draw data wins nothing over the raw file, but covers a caller that handed no raw map
		if ob.breakable_kind == &"tree" and ob.tree_prop != "" and not tree_data.has(ob.id):
			tree_data[ob.id] = KitPlan.tree_data_of(ob)
	for o in map.objectives:
		if o.kind == &"hq" or o.kind == &"bunker":
			_structure_ids[o.id] = o
	var flat := MeshBatch.new()      # decals, water, lanes: lit, no shadow (only without a terrain)
	var solid := MeshBatch.new()     # prisms: lit, cast shadows
	var terrain := bool((_cfg["terrain"] as Dictionary)["enabled"])   # the splat of the TerrainView replaces the flat decals / road strips / water
	FairView.setup(_cfg["fair_view"])
	_prop_mat = FairView.prop_material()
	if not terrain:
		_build_ground(flat)
		_build_water(flat)
	_build_lanes(flat, not terrain)
	var trees: Array[ObstacleDef] = []
	var forests: Array[ObstacleDef] = []
	var cliffs: Array[ObstacleDef] = []
	var cliff_on := bool((_cfg["cliff"] as Dictionary)["enabled"])
	if bool((_cfg["kit"] as Dictionary)["enabled"]):
		kit = WorldKitView.new()
		kit.name = "Kit"
		add_child(kit)
		kit.build(map, _cfg, overrides)
		for id: String in kit.structures:
			_structure_nodes[id] = kit.structures[id]
		_bind_depot_props(map)
	for ob in map.obstacles:
		if not handles(ob.look, _cfg) or (kit != null and kit.covered.has(ob.id)):
			continue
		if ob.terrain == &"cliff" and cliff_on:
			cliffs.append(ob)
		elif ob.look == "tree":
			trees.append(ob)
		elif ob.look == "forest":
			forests.append(ob)
		elif (_cfg["structures"] as Dictionary).has(ob.look):
			_place_structure(ob, solid)
		else:
			_add_prism(ob, solid)
	_add_mesh(flat, false, "Ground")
	_add_mesh(solid, true, "Solid", _prop_mat)
	_build_cliffs(cliffs)
	_build_trees(trees, tree_data)
	var backdrop: Array[ObstacleDef] = []
	if kit == null:   # the kit draws the backdrop through KitPlan; without it the greybox cones do
		backdrop = ov.backdrop
	_build_forest(forests, backdrop)
	objectives = ObjectiveView.new()
	objectives.name = "Objectives"
	add_child(objectives)
	objectives.build(map, _cfg)
	var breakables: Array[ObstacleDef] = []
	for ob in map.obstacles:
		if ob.breakable_kind != &"":
			breakables.append(ob)
	if not breakables.is_empty():
		scenery = SceneryView.new()
		scenery.name = "Scenery"
		add_child(scenery)
		scenery.tree_info = tree_data
		scenery.setup(map, _cfg, kit, breakables, _hide_obstacle)


## The destructible obstacle [param id] stops being drawn (kit instances zeroed, the greybox tree or prism hidden). True when something was hidden.
func _hide_obstacle(id: String) -> bool:
	var hidden := false
	if kit != null:
		var n := kit.hide_obstacle(id)
		hidden_instances += n
		hidden = n > 0
	if _grey_slots.has(id):
		var g: Array = _grey_slots[id]
		for k in 2:
			var mm: MultiMesh = g[k]
			mm.set_instance_transform(int(g[2]), Transform3D(Basis.from_scale(Vector3.ZERO), mm.get_instance_transform(int(g[2])).origin))
		_grey_slots.erase(id)
		hidden_instances += 2
		hidden = true
	if _prism_nodes.has(id):
		(_prism_nodes[id] as Node3D).visible = false
		_prism_nodes.erase(id)
		hidden = true
	return hidden


## The sim broke a destructible obstacle (event `scenery_broken`, [param d] = its data): its drawn parts go and the broken-state dressing
## ([SceneryView]) stands there. False on a map without destructible scenery, or an id nobody knows.
## [param animate] false stands the settled state at once (look shots, tests).
func on_scenery_broken(d: Dictionary, animate: bool = true) -> bool:
	return scenery != null and scenery.break_obstacle(d, animate)


func _add_mesh(batch: MeshBatch, shadows: bool, node_name: String, prop_mat: Material = null) -> void:
	var mesh := batch.build()
	if mesh == null:
		return
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	if prop_mat != null:
		mi.material_override = prop_mat
	else:
		var mat := ViewUtil.lit(Color.WHITE)
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true   # the data colours are sRGB like every other colour in data/view
		mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# --- ground, water, lanes ------------------------------------------------------------------------------------------

func _build_ground(flat: MeshBatch) -> void:
	var looks: Dictionary = _cfg["ground_looks"]
	var order: Array[ObstacleDef] = _map.ground.duplicate()
	order.sort_custom(func(a: ObstacleDef, b: ObstacleDef) -> bool:   # low layers first: the later one is drawn above
		return _ground_y(a.look) < _ground_y(b.look))
	for g in order:
		if not looks.has(g.look):
			continue
		flat.add_flat_polygon(g.poly.points, _ground_y(g.look), ViewUtil.color(looks[g.look]["color"]))


func _ground_y(look: String) -> float:
	var looks: Dictionary = _cfg["ground_looks"]
	return float(looks[look]["y_m"]) if looks.has(look) else 0.0


func _build_water(flat: MeshBatch) -> void:
	var w: Dictionary = _cfg["water"]
	for ob in _map.water:
		flat.add_flat_polygon(ob.poly.points, float(w["y_m"]), ViewUtil.color(w["color"]))


func _build_lanes(flat: MeshBatch, strips: bool) -> void:
	var lane_cfg: Dictionary = _cfg["lane"]
	var col := ViewUtil.color(lane_cfg["color"])
	for lane in _map.lanes:
		if strips:   # without a terrain splat the road is a flat strip
			var edges := MapMath.strip_outline(lane.points, lane.width_m * 0.5, float(lane_cfg["miter_limit"]))
			flat.add_flat_strip(edges[0], edges[1], float(lane_cfg["y_m"]), col)
		_add_lane_names(lane, lane_cfg["name"])


## The lane's name lying on the road near both ends (reads along the road, never upside down).
func _add_lane_names(lane: LaneDef, name_cfg: Dictionary) -> void:
	var total := MapMath.polyline_length(lane.points)
	for frac: float in [float(name_cfg["at_frac"]), 1.0 - float(name_cfg["at_frac"])]:
		var at := MapMath.along(lane.points, total * frac)
		var l := Label3D.new()
		l.name = "Name_%s_%d" % [lane.id, int(frac * 100.0)]
		l.text = lane.name
		l.font_size = int(name_cfg["font_size"])
		l.pixel_size = float(name_cfg["pixel_size"])
		l.modulate = ViewUtil.color(name_cfg["color"])
		l.outline_size = 0
		l.shaded = false
		l.double_sided = false
		l.rotation = Vector3(-PI * 0.5, MapMath.flat_text_yaw(at["dir"]), 0.0)
		l.position = ViewUtil.v3(at["pos"], float(name_cfg["y_m"]))
		add_child(l)


# --- obstacles -----------------------------------------------------------------------------------------------------

## Team colour of the objective (hq / depot / ...) whose ring contains [param p], nearest first; `Color(0, 0, 0, 0)` = none.
func _team_colour_at(p: Vector2) -> Color:
	var best := INF
	var out := Color(0.0, 0.0, 0.0, 0.0)
	for o in _map.objectives:
		var d := o.pos.distance_to(p)
		if o.team >= 0 and d <= o.radius_m and d < best:
			best = d
			out = ViewUtil.color(_cfg["objective"]["team_colors"][str(o.team)])
	return out


func _add_prism(ob: ObstacleDef, solid: MeshBatch) -> void:
	var look: Dictionary = _cfg["looks"][ob.look]   # every look of `looks` and `structures` has a colour entry (validated)
	var wall := ViewUtil.color(look["wall"])
	var roof := ViewUtil.color(look["roof"])
	if bool(look.get("team_roof", false)):
		var team := _team_colour_at(ob.poly.centroid)
		if team.a > 0.0:
			roof = roof.lerp(Color(team.r, team.g, team.b, 1.0), float(_cfg["objective"]["roof_team_mix"]))
	if ob.breakable_kind != &"":   # a destructible house / wall without the kit: its own node, so a break can hide it
		var own := MeshInstance3D.new()
		own.name = ob.id
		own.mesh = WorldView.extrude(ob.poly, ob.height_m, wall, roof)
		own.material_override = _prop_mat
		add_child(own)
		_prism_nodes[ob.id] = own
		return
	if _structure_ids.has(ob.id):   # a match structure (the HQ): its own mesh, so a destroyed one can sink and darken
		var mi := MeshInstance3D.new()
		mi.name = ob.id
		mi.mesh = WorldView.extrude(ob.poly, ob.height_m, wall, roof)
		mi.material_override = _prop_mat.duplicate() as ShaderMaterial   # its own copy: the destroyed look tints just this one
		add_child(mi)
		_structure_nodes[ob.id] = mi
		return
	solid.add_prism(ob.poly, 0.0, ob.height_m, wall, roof)


# --- match structures ----------------------------------------------------------------------------------------------

## The node of the structure on obstacle [param obstacle_id] (the glb, or the prism mesh of an HQ); null when there is none.
func structure_node(obstacle_id: String) -> Node3D:
	return _structure_nodes.get(obstacle_id)


## Pairs every depot objective with the depot prop standing in its ring (the nearest one), so [method set_depot_team] can find it.
func _bind_depot_props(map: MapDef) -> void:
	for o in map.objectives:
		if o.kind != &"depot":
			continue
		var best := INF
		for ob in map.obstacles:
			if ob.look == "depot" and kit.structures.has(ob.id):
				var d := ob.poly.centroid.distance_to(o.pos)
				if d <= o.radius_m and d < best:
					best = d
					_depot_props[o.id] = ob.id


## Gives the depot prop of the depot objective [param objective_id] the team marker colour [param color] (the depot changed hands).
## False when the depot has no prop (a map without the kit) or no marker to colour.
func set_depot_team(objective_id: String, color: Color) -> bool:
	return _depot_props.has(objective_id) and set_structure_team(_depot_props[objective_id], color)


## The destroyed look of the structure on [param obstacle_id] (`unit_destroyed`): a glb shows its `Wreck` mesh instead of the intact
## parts, a prism sinks to `structure_destroyed.prism_height_frac` and darkens. False when there is no such structure.
func mark_destroyed(obstacle_id: String) -> bool:
	var n: Node3D = _structure_nodes.get(obstacle_id)
	if n == null:
		return false
	var d: Dictionary = _cfg["structure_destroyed"]
	if n is MeshInstance3D:
		n.scale.y = float(d["prism_height_frac"])
		ViewUtil.set_tint((n as MeshInstance3D).material_override, ViewUtil.color(d["prism_tint"]))
		return true
	var wreck := n.find_child("Wreck", true, false) as Node3D
	if wreck == null:   # a model without a wreck mesh: sink it like a prism
		n.scale.y *= float(d["prism_height_frac"])
		return true
	for part in ["Body", "Gun", "TeamMarker"]:
		var c := n.find_child(part, true, false) as Node3D
		if c != null:
			c.visible = false
	wreck.visible = true
	return true


## Gives the structure on [param obstacle_id] the team marker colour [param color] (a depot's bunker changes hands). The marker mesh
## material is copied on first use (the glb's is shared by every placed structure). False when there is no marker to colour.
func set_structure_team(obstacle_id: String, color: Color) -> bool:
	var n: Node3D = _structure_nodes.get(obstacle_id)
	if n == null:
		return false
	if not _team_mats.has(obstacle_id):
		var copies: Array = []
		var marker := n.find_child("TeamMarker", true, false) as MeshInstance3D
		if marker != null and marker.mesh != null:
			for i in marker.mesh.get_surface_count():
				var src := marker.get_active_material(i)
				if src is ShaderMaterial or src is BaseMaterial3D:
					var copy := src.duplicate()
					marker.set_surface_override_material(i, copy)
					copies.append(copy)
		_team_mats[obstacle_id] = copies
	var mats: Array = _team_mats[obstacle_id]
	for m: Material in mats:
		ViewUtil.set_tint(m, color)
	return not mats.is_empty()


func _place_structure(ob: ObstacleDef, solid: MeshBatch) -> void:
	var s: Dictionary = _cfg["structures"][ob.look]
	var path := String(s["model"])
	var scene: PackedScene = load(path) as PackedScene if ResourceLoader.exists(path) else null
	if scene == null or ob.poly.points.size() != 4:
		push_warning("MapView: cannot place %s with %s; drawing a prism" % [ob.id, path])
		_add_prism(ob, solid)
		return
	var fp: Array = s["footprint_m"]
	var centre := (_map.bounds_min + _map.bounds_max) * 0.5
	var fit := MapMath.structure_fit(ob.poly.points, Vector2(float(fp[0]), float(fp[1])), centre,
			float(_cfg["structure_aspect_slack"]))
	var k := float(fit["scale"])
	var model_h := float(s["height_m"])
	if model_h > 0.0 and ob.height_m > 0.0:   # a model never grows taller than the sim's height of the obstacle
		k = minf(k, ob.height_m * float(_cfg["structure_height_slack"]) / model_h)
	var node := scene.instantiate() as Node3D
	node.name = ob.id
	node.position = ViewUtil.v3(ob.poly.centroid)
	node.rotation.y = ViewUtil.yaw_of(float(fit["heading"]))
	node.scale = Vector3(k, k, k)
	add_child(node)
	_structure_nodes[ob.id] = node


# --- cliffs --------------------------------------------------------------------------------------------------------

## The `terrain: cliff` obstacles as one procedural mesh ([CliffMesh], inward-only noise, uneven top) with the rock shader.
func _build_cliffs(cliffs: Array[ObstacleDef]) -> void:
	var mesh := CliffMesh.build(cliffs, _cfg["cliff"])
	if mesh == null:
		return
	var mi := MeshInstance3D.new()
	mi.name = "Cliffs"
	mi.mesh = mesh
	mi.material_override = cliff_material(_cfg)
	add_child(mi)


## The cliff material for `world.json` `map` ([param map_cfg]): rock and grass are the terrain's layers of that name.
static func cliff_material(map_cfg: Dictionary) -> ShaderMaterial:
	var c: Dictionary = map_cfg["cliff"]
	var layers: Dictionary = (map_cfg["terrain"] as Dictionary)["layers"]
	var rock: Dictionary = layers["rock"]
	var grass: Dictionary = layers["grass"]
	var m := ShaderMaterial.new()
	m.shader = load("res://game/view/shaders/cliff.gdshader") as Shader
	m.set_shader_parameter("rock_albedo", TerrainView.texture_or(String(c.get("rock_albedo", "")) if String(c.get("rock_albedo", "")) != "" else String(rock["albedo"]), "grey"))   # optional own rock files
	m.set_shader_parameter("rock_normal", TerrainView.texture_or(String(c.get("rock_normal", "")) if String(c.get("rock_normal", "")) != "" else String(rock["normal"]), "flat_normal"))
	var own_grass := String(c.get("grass_albedo", ""))   # optional own grass file / tile: a ground look that swaps the layer's texture does not change the tops
	m.set_shader_parameter("grass_albedo", TerrainView.texture_or(own_grass if own_grass != "" else String(grass["albedo"]), "grey"))
	m.set_shader_parameter("macro_tex", TerrainView.texture_or(String((map_cfg["terrain"] as Dictionary)["macro"]["texture"]), "grey_half"))
	m.set_shader_parameter("macro_gain", float((map_cfg["terrain"] as Dictionary)["macro"]["gain"]))
	m.set_shader_parameter("rock_misc", Vector4(float(c["rock_scale_m"]), float(c["normal_strength"]), float(c["triplanar_sharpness"]),
		float(c["foot_dark"])))
	m.set_shader_parameter("top_misc", Vector4(float(c["top_grass"]), float(c["top_grass_scale_m"]), float(c["top_start"]), float(c["foot_dark_m"])))
	m.set_shader_parameter("tint", ViewUtil.color(c["tint"]))
	m.set_shader_parameter("top_rock_max", float(c["top_rock_max"]))
	m.set_shader_parameter("rock_detail", Vector2(float(c["rock_detail_ratio"]), float(c["rock_detail_mix"])))
	m.set_shader_parameter("grass_scale_m", float(c.get("grass_scale_m", 0.0)) if float(c.get("grass_scale_m", 0.0)) > 0.0 else float(grass["scale_m"]))
	m.set_shader_parameter("roughness", float(rock["roughness"]))
	# look-study switches (`map.cliff`, all optional: absent = off, the plain look)
	var r2_mix := float(c.get("rock2_mix", 0.0))
	if r2_mix > 0.0:
		m.set_shader_parameter("rock2_albedo", TerrainView.texture_or(String(c["rock2_albedo"]), "grey"))
		m.set_shader_parameter("rock2_normal", TerrainView.texture_or(String(c["rock2_normal"]), "flat_normal"))
		m.set_shader_parameter("rock2_misc", Vector4(r2_mix, float(c["rock2_scale_m"]), float(c["rock2_macro_m"]), float(c["rock2_threshold"])))
	m.set_shader_parameter("grass_tint", ViewUtil.color(c.get("grass_tint", [1.0, 1.0, 1.0])))
	m.set_shader_parameter("island", Vector4(float(c.get("hue_var", 0.0)), float(c.get("tex_offset_var_m", 0.0)), float(c.get("top_flat", 0.0)), 0.0))
	m.set_shader_parameter("spill", Vector4(float(c.get("spill", 0.0)), float(c.get("spill_m", 1.8)), float(c.get("spill_ragged_m", 1.2)), 0.0))
	m.set_shader_parameter("face_patch", Vector4(float(c.get("face_grass", 0.0)), float(c.get("face_grass_scale_m", 9.0)),
		float(c.get("face_grass_threshold", 0.6)), float(c.get("face_grass_reach_m", 5.0))))
	var fdc: Color = ViewUtil.color(c.get("foot_dirt_color", [0.3, 0.24, 0.17]))
	m.set_shader_parameter("foot_dirt", Vector4(fdc.r, fdc.g, fdc.b, float(c.get("foot_dirt", 0.0))))
	return m


# --- trees ---------------------------------------------------------------------------------------------------------

## One greybox tree: [param c] the foot, [param total_h] / [param canopy_r] / [param trunk_r] its size, [param h01] picks the canopy colour.
class GreyTree:
	extends RefCounted
	var id: String = ""   # the obstacle id of a destructible lone tree ("" = not destructible)
	var c: Vector2 = Vector2.ZERO
	var total_h: float = 0.0
	var canopy_r: float = 0.0
	var trunk_r: float = 0.0
	var h01: float = 0.0


## One trunk cylinder and one cone canopy per tree obstacle, as two MultiMeshes. With `kit.looks.tree.scale_from` `fixed` a tree has the size of
## `map.tree.fixed` (x a hash factor `scale_min` .. `scale_max`), whatever its box: the hit box is the trunk. Otherwise position / size come from the footprint.
func _build_trees(trees: Array[ObstacleDef], tree_data: Dictionary = {}) -> void:
	if trees.is_empty():
		return
	var t: Dictionary = _cfg["tree"]
	var rule: Dictionary = (_cfg["kit"] as Dictionary)["looks"].get("tree", {})
	var fixed: bool = String(rule.get("scale_from", "obstacle")) == "fixed"
	var list: Array[GreyTree] = []
	for ob in trees:
		var fc := MapMath.footprint_circle(ob.poly)
		var g := GreyTree.new()
		g.c = fc["centre"]
		g.h01 = MapMath.hash01(ob.id)
		if ob.breakable_kind != &"":
			g.id = ob.id
		if fixed:
			var k := lerpf(float(rule["scale_min"]), float(rule.get("scale_max", 1.0)), MapMath.hash01(ob.id + "_size"))
			if tree_data.has(ob.id):
				k = float((tree_data[ob.id] as Dictionary)["scale"])   # round 3: the generator's own size, as the kit trees
			var f: Dictionary = t["fixed"]
			g.total_h = float(f["height_m"]) * k
			g.trunk_r = float(f["trunk_radius_m"]) * k
			g.canopy_r = float(f["canopy_radius_m"]) * k
		else:
			var size_k := 1.0 + (g.h01 - 0.5) * 2.0 * float(t["size_var"])
			g.total_h = ob.height_m * size_k
			g.trunk_r = float(t["trunk_radius_m"])
			g.canopy_r = float(fc["radius"]) * float(t["canopy_radius_mult"]) * size_k
		list.append(g)
	_add_cone_trees(list, "")


## The greybox of the `forest` obstacles (the kit is off, or a part got no kit tree): cones of `map.tree.fixed` at the places of [ForestPlan], the
## trunk and canopy as the lone greybox trees.
func _build_forest(forests: Array[ObstacleDef], backdrop: Array[ObstacleDef] = []) -> void:
	if forests.is_empty() and backdrop.is_empty():
		return
	var rule: Dictionary = (_cfg["kit"] as Dictionary)["looks"].get("forest", {})
	if rule.is_empty():
		return
	var ids: Dictionary = {}
	for ob in forests:
		ids[ob.id] = true
	var parts: Array[ObstacleDef] = _map.obstacles
	if not backdrop.is_empty():   # `backdrop_forests`: view-only woods outside the bounds
		parts = _map.obstacles.duplicate()
		parts.append_array(backdrop)
		for ob in backdrop:
			ids[ob.id] = true
	var f: Dictionary = _cfg["tree"]["fixed"]
	var list: Array[GreyTree] = []
	for ft in ForestPlan.plan(_map.id, parts, rule):
		if not ids.has(ft.source):
			continue
		var k := ForestPlan.scale_of(ft, rule)
		var g := GreyTree.new()
		g.c = ft.pos
		g.h01 = ft.pick
		g.total_h = float(f["height_m"]) * k
		g.trunk_r = float(f["trunk_radius_m"]) * k
		g.canopy_r = float(f["canopy_radius_m"]) * k
		list.append(g)
	_add_cone_trees(list, "Forest")


## Two MultiMeshes (trunks, canopies) for [param list]; node names get [param prefix].
func _add_cone_trees(list: Array[GreyTree], prefix: String) -> void:
	if list.is_empty():
		return
	var t: Dictionary = _cfg["tree"]
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 1.0
	trunk_mesh.bottom_radius = 1.0
	trunk_mesh.height = 1.0
	trunk_mesh.radial_segments = int(t["trunk_segments"])
	trunk_mesh.rings = 1
	var canopy_mesh := CylinderMesh.new()
	canopy_mesh.top_radius = 0.0
	canopy_mesh.bottom_radius = 1.0
	canopy_mesh.height = 1.0
	canopy_mesh.radial_segments = int(t["canopy_segments"])
	canopy_mesh.rings = 1
	var trunk_mm := _tree_multimesh(trunk_mesh, list.size())
	var canopy_mm := _tree_multimesh(canopy_mesh, list.size())
	var canopy_colors: Array = t["canopy_colors"]
	for i in list.size():
		var g := list[i]
		var trunk_h := g.total_h * float(t["trunk_frac"])
		var canopy_h := g.total_h - trunk_h * 0.5
		trunk_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(g.trunk_r, trunk_h, g.trunk_r)),
			Vector3(g.c.x, trunk_h * 0.5, g.c.y)))
		trunk_mm.set_instance_color(i, ViewUtil.color(t["trunk_color"]))
		canopy_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(g.canopy_r, canopy_h, g.canopy_r)),
			Vector3(g.c.x, trunk_h * 0.5 + canopy_h * 0.5, g.c.y)))
		canopy_mm.set_instance_color(i, ViewUtil.color(canopy_colors[int(g.h01 * 1000.0) % canopy_colors.size()]))
		if g.id != "":
			_grey_slots[g.id] = [trunk_mm, canopy_mm, i]
	for pair: Array in [["Trunks", trunk_mm], ["Canopies", canopy_mm]]:
		var mmi := MultiMeshInstance3D.new()
		mmi.name = prefix + String(pair[0])
		mmi.multimesh = pair[1]
		mmi.material_override = _prop_mat
		add_child(mmi)


func _tree_multimesh(mesh: Mesh, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	return mm

class_name WorldView
extends Node3D
## The arena built from the sim's [MapDef]: the textured terrain ([TerrainView]; the greybox grid and a darker outer plane when
## `map.terrain.enabled` is false), boundary bars, obstacles extruded from their polygons (`low` ~1 m, `high` ~6 m; heights and colours in
## `data/view/world.json`). Obstacles with a `look` (and the cliffs, trees, structures and objectives of the bigger maps) are drawn by [MapView].


## The [MapView] of the map (cliffs, props, structures, objective rings); set by [method build].
var map_view: MapView = null
## The [TerrainView] (textured ground + water); null when `map.terrain.enabled` is false (the greybox grid then).
var terrain: TerrainView = null


## [param overrides] = the [KitPlan.Overrides] of the raw map data ([method KitPlan.overrides]: forced props, box frames, dressing; a plain `{obstacle id: prop id}` dictionary also works); default none.
func build(map: MapDef, cfg: Dictionary, overrides: Variant = {}) -> void:
	var size := map.bounds_max - map.bounds_min
	var centre := (map.bounds_min + map.bounds_max) * 0.5
	if bool(cfg["map"]["terrain"]["enabled"]):
		terrain = TerrainView.new()
		terrain.name = "TerrainView"
		add_child(terrain)
		terrain.build(map, cfg)   # the textured ground + water over the map and its margin replaces the grid and the outer plane
	else:
		_build_greybox_ground(map, cfg, size, centre)
	_build_boundary(map, cfg["boundary"])
	var o: Dictionary = cfg["obstacles"]
	map_view = MapView.new()
	map_view.name = "MapView"
	add_child(map_view)
	map_view.build(map, cfg["map"], overrides)
	var plain_mat: ShaderMaterial = null
	for ob in map.obstacles:
		if MapView.handles(ob.look, cfg["map"]):
			continue   # drawn by the MapView (merged prisms, trees, structures)
		var low := not ob.high
		var h := float(o["low_height_m"]) if low else float(o["high_height_m"])
		var wall := ViewUtil.color(o["low_color"] if low else o["high_color"])
		var roof := wall if low else ViewUtil.color(o["roof_color"])
		var mi := MeshInstance3D.new()
		mi.name = ob.id
		mi.mesh = extrude(ob.poly, h, wall, roof)
		if low or not FairView.is_enabled():
			mi.material_override = ViewUtil.lit(Color.WHITE)
			(mi.material_override as StandardMaterial3D).vertex_color_use_as_albedo = true
		else:   # a tall plain obstacle (the arena's 6 m blocks) fades in front of a unit like the houses do; its colours are not sRGB
			if plain_mat == null:
				plain_mat = FairView.prop_material(false)
			mi.material_override = plain_mat
		add_child(mi)


func _build_greybox_ground(map: MapDef, cfg: Dictionary, size: Vector2, centre: Vector2) -> void:
	var g: Dictionary = cfg["ground"]
	# outer plane (below the playable ground so the edge reads)
	var outer := MeshInstance3D.new()
	var om := PlaneMesh.new()
	var margin := float(g["outer_margin_m"])
	om.size = size + Vector2(margin, margin) * 2.0
	outer.mesh = om
	outer.material_override = ViewUtil.lit(ViewUtil.color(g["outer_color"]))
	outer.position = ViewUtil.v3(centre, -0.03)
	add_child(outer)
	# playable ground with a grid texture
	var ground := MeshInstance3D.new()
	var gm := PlaneMesh.new()
	gm.size = size
	ground.mesh = gm
	var mat := ViewUtil.lit(Color.WHITE)   # the texture carries the colours
	mat.albedo_texture = _grid_texture(ViewUtil.color(g["color"]), ViewUtil.color(g["grid_color"]))
	mat.uv1_scale = Vector3(size.x / float(g["cell_m"]), size.y / float(g["cell_m"]), 1.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	ground.material_override = mat
	ground.position = ViewUtil.v3(centre)
	add_child(ground)


## Prism over a convex polygon: walls in [param wall_color], flat top in [param roof_color] (vertex colours).
static func extrude(poly: ConvexPoly, height: float, wall_color: Color, roof_color: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := poly.points
	var n := pts.size()
	st.set_color(roof_color)
	st.set_normal(Vector3.UP)
	for i in range(1, n - 1):
		for idx: int in [0, i, i + 1]:
			st.add_vertex(Vector3(pts[idx].x, height, pts[idx].y))
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var nrm := poly.normals[i]
		var normal := Vector3(nrm.x, 0.0, nrm.y)
		st.set_color(wall_color)
		st.set_normal(normal)
		var a0 := Vector3(a.x, 0.0, a.y)
		var a1 := Vector3(a.x, height, a.y)
		var b0 := Vector3(b.x, 0.0, b.y)
		var b1 := Vector3(b.x, height, b.y)
		for v: Vector3 in [a0, a1, b1, a0, b1, b0]:
			st.add_vertex(v)
	return st.commit()


func _build_boundary(map: MapDef, b: Dictionary) -> void:
	var t := float(b["thickness_m"])
	var h := float(b["height_m"])
	var mat := ViewUtil.lit(ViewUtil.color(b["color"]))
	var lo := map.bounds_min
	var hi := map.bounds_max
	var w := hi.x - lo.x
	var d := hi.y - lo.y
	for spec: Array in [
		[Vector2((lo.x + hi.x) * 0.5, lo.y - t * 0.5), Vector3(w + 2.0 * t, h, t)],
		[Vector2((lo.x + hi.x) * 0.5, hi.y + t * 0.5), Vector3(w + 2.0 * t, h, t)],
		[Vector2(lo.x - t * 0.5, (lo.y + hi.y) * 0.5), Vector3(t, h, d)],
		[Vector2(hi.x + t * 0.5, (lo.y + hi.y) * 0.5), Vector3(t, h, d)],
	]:
		var bar := ViewUtil.box(spec[1], mat)
		bar.position = ViewUtil.v3(spec[0], h * 0.5)
		add_child(bar)


## Small tiling texture: base colour with a line along two edges (one cell of the 10 m grid).
static func _grid_texture(base: Color, line: Color) -> ImageTexture:
	var s := 64
	var img := Image.create(s, s, true, Image.FORMAT_RGBA8)
	img.fill(base)
	for i in s:
		for k in 2:
			img.set_pixel(i, k, line)
			img.set_pixel(k, i, line)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

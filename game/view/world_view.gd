class_name WorldView
extends Node3D
## Greybox arena built from the sim's [MapDef]: grid ground, a darker outer plane, boundary bars, obstacles extruded
## from their polygons (`low` ~1 m, `high` ~6 m; heights and colours in `data/view/world.json`). Obstacles with a `look`
## (and the ground decals, lanes, water, trees, structures and objectives of the bigger maps) are drawn by [MapView].


## The [MapView] of the map (terrain decals, structures, objective rings); set by [method build].
var map_view: MapView = null


func build(map: MapDef, cfg: Dictionary) -> void:
	var size := map.bounds_max - map.bounds_min
	var centre := (map.bounds_min + map.bounds_max) * 0.5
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
	_build_boundary(map, cfg["boundary"])
	var o: Dictionary = cfg["obstacles"]
	map_view = MapView.new()
	map_view.name = "MapView"
	add_child(map_view)
	map_view.build(map, cfg["map"])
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
		mi.material_override = ViewUtil.lit(Color.WHITE)
		(mi.material_override as StandardMaterial3D).vertex_color_use_as_albedo = true
		add_child(mi)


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

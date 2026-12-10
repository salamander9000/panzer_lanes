extends SceneTree
## Baked-texture check of the wave units and structures (group bakes, assets/source/units/bake/bake_group.py), headless:
##   godot --headless --path . --import
##   godot --headless --path . --script res://assets/source/units/check_baked.gd
## Per group (units_us, units_de, structures) and each of its glbs (imported, so the .import material mapping is checked):
##  - every body surface (all meshes but TeamMarker and Track*) has the EXTERNAL material
##    res://assets/textures/<category>/<group>/<group>_body.tres (tank_baked.gdshader), UVs in 0..1, tangents;
##  - half-track tracks keep tank_track.tres; Wreck imports hidden and is baked too;
##  - team colour: TeamMarker is on res://assets/textures/team_marker.tres (plain near-white StandardMaterial3D); a copy
##    takes both team colours (units: ViewUtil.set_tint, the unit_view.gd path, world.json tank player / enemy marker
##    colours; structures: albedo_color, the map_view.gd set_structure_team path, map.objective.team_colors 0 / 1) and the
##    tinted HSV value is >= 0.85x the team colour's and >= 1.2x the mean value of the group atlas (the hull paint);
##  - the group's 3 PNGs: VRAM compressed with mipmaps, normal flagged, <= 2048 px; VRAM (.ctex size) printed.
## Prints triangles per node. Exit code 1 on any failure.

const GROUPS := {
	"units_us": ["units", ["gmc_cckw", "m3_halftrack", "m8_greyhound", "t48_gmc"]],
	"units_de": ["units", ["opel_blitz", "sdkfz222", "sdkfz251_1", "sdkfz251_22"]],
	"units_us2": ["units", ["willys_jeep", "m15a1", "m3_75_hmc", "cckw_rocket"]],   # ADR 0063 wave roles (task wave-models)
	"units_de2": ["units", ["kubelwagen", "sdkfz251_17", "sdkfz251_9", "maultier_pzw42"]],
	"structures": ["structures", ["at_gun_bunker", "pillbox", "sandbag_wall", "tank_traps"]],
}
const TRACK_MAT := "res://assets/textures/tanks/tank_track.tres"
const BAKED_SHADER := "res://assets/textures/tanks/tank_baked.gdshader"
const UV_EPS := 0.001
const MARKER_MAT := "res://assets/textures/team_marker.tres"
const BASE_LIGHT := 1.0   # the tint replaces albedo_color; nothing else darkens the plate

var failures := 0
var _hull_lum := {}   # asset id -> mean HSV value of its group atlas (sRGB)
var _tank_cfg: Dictionary = {}
var _team_cols: Dictionary = {}


func _initialize() -> void:
	var db := DataDB.new()
	db.load_dir("res://data")
	var world: Dictionary = db.view("world")
	_tank_cfg = world["tank"]
	_team_cols = world["map"]["objective"]["team_colors"]
	var vram_total := 0
	for g: String in GROUPS:
		var cat: String = GROUPS[g][0]
		var body_path := "res://assets/textures/%s/%s/%s_body.tres" % [cat, g, g]
		var bm := load(body_path) as ShaderMaterial if ResourceLoader.exists(body_path) else null
		if bm == null or bm.shader == null or bm.shader.resource_path != BAKED_SHADER:
			_fail("%s: %s missing or not on %s" % [g, body_path, BAKED_SHADER])
		vram_total += _check_textures(cat, g)
		var lum := _atlas_lum("res://assets/textures/%s/%s/%s_albedo.png" % [cat, g, g])
		for id: String in GROUPS[g][1]:
			_hull_lum[id] = lum
			_check_asset(cat, g, id, body_path)
	print("check_baked: VRAM all groups %.1f MB" % (vram_total / 1048576.0))
	print("check_baked: %d failure(s)" % failures)
	quit(1 if failures > 0 else 0)


func _fail(msg: String) -> void:
	failures += 1
	print("FAIL  " + msg)


func _check_textures(cat: String, g: String) -> int:
	var total := 0
	for kind in ["albedo", "normal", "orm"]:
		var p := "res://assets/textures/%s/%s/%s_%s.png" % [cat, g, g, kind]
		var tex := load(p) as Texture2D if ResourceLoader.exists(p) else null
		if tex == null:
			_fail("%s missing" % p)
			continue
		var cfg := ConfigFile.new()
		if cfg.load(p + ".import") != OK:
			_fail("%s.import missing" % p)
			continue
		if int(cfg.get_value("params", "compress/mode", 0)) != 2 or not bool(cfg.get_value("params", "mipmaps/generate", false)):
			_fail("%s not VRAM compressed with mipmaps" % p)
		if kind == "normal" and int(cfg.get_value("params", "compress/normal_map", 0)) != 1:
			_fail("%s not flagged as a normal map" % p)
		if tex.get_width() > 2048 or tex.get_height() > 2048:
			_fail("%s larger than 2048" % p)
		var bytes := 0
		for d: String in cfg.get_value("deps", "dest_files", []):
			var f := FileAccess.open(d, FileAccess.READ)
			if f != null:
				bytes += f.get_length()
		total += bytes
		print("TEX %s %dx%d %.2f MB" % [p.get_file(), tex.get_width(), tex.get_height(), bytes / 1048576.0])
	return total


func _check_asset(cat: String, g: String, id: String, body_path: String) -> void:
	var path := "res://assets/models/%s/%s.glb" % [cat, id]
	var ps := load(path) as PackedScene
	if ps == null:
		_fail("%s does not load" % path)
		return
	var root := ps.instantiate() as Node3D
	var tris := {}
	var wreck := root.find_child("Wreck", true, false) as Node3D
	if wreck == null or wreck.visible:
		_fail("%s: Wreck missing or visible" % id)
	for mi: MeshInstance3D in _meshes(root):
		var n := String(mi.name)
		tris[n] = _tris(mi.mesh)
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			var mp := mat.resource_path if mat != null else ""
			if n == "TeamMarker":
				_check_marker(cat, id, mi, s)
			elif n.begins_with("Track"):
				if mp != TRACK_MAT:
					_fail("%s %s: track material %s" % [id, n, mp])
			else:
				if mp != body_path:
					_fail("%s %s surface %d: material '%s', expected %s" % [id, n, s, mp, body_path])
				var arr := mi.mesh.surface_get_arrays(s)
				var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
				if uv.is_empty():
					_fail("%s %s: no UV" % [id, n])
				for u in uv:
					if u.x < -UV_EPS or u.y < -UV_EPS or u.x > 1.0 + UV_EPS or u.y > 1.0 + UV_EPS:
						_fail("%s %s: UV outside 0..1 %s" % [id, n, u])
						break
				if arr[Mesh.ARRAY_TANGENT] == null:
					_fail("%s %s: no tangents" % [id, n])
	var live := 0
	for k: String in tris:
		if k != "Wreck":
			live += int(tris[k])
	print("ASSET %s/%s live=%d wreck=%d nodes=%s" % [g, id, live, int(tris.get("Wreck", 0)), tris])
	root.free()


func _check_marker(cat: String, id: String, mi: MeshInstance3D, s: int) -> void:
	var src := mi.get_active_material(s)
	if src == null or src.resource_path != MARKER_MAT:
		_fail("%s TeamMarker: material %s, expected %s" % [id, src.resource_path if src != null else "none", MARKER_MAT])
		return
	var sm := src as StandardMaterial3D
	if sm == null or minf(sm.albedo_color.r, minf(sm.albedo_color.g, sm.albedo_color.b)) < 0.8 or sm.albedo_texture != null \
			or sm.vertex_color_use_as_albedo:
		_fail("%s TeamMarker: not a plain near-white StandardMaterial3D" % id)
		return
	var hull: float = _hull_lum.get(id, 0.0)
	var cols: Array = []
	if cat == "units":
		cols = [_tank_cfg["player_marker_color"], _tank_cfg["enemy_marker_color"]]
	else:
		cols = [_team_cols["0"], _team_cols["1"]]
	var out := []
	for c: Array in cols:
		var want := Color(float(c[0]), float(c[1]), float(c[2]))
		var copy := sm.duplicate() as StandardMaterial3D
		if cat == "units":
			ViewUtil.set_tint(copy, want)   # unit_view.gd path
		else:
			copy.albedo_color = want        # map_view.gd set_structure_team path
		var got := copy.albedo_color
		if not got.is_equal_approx(want):
			_fail("%s TeamMarker tint did not take: %s" % [id, got])
		var eff := Color(got.r * BASE_LIGHT, got.g * BASE_LIGHT, got.b * BASE_LIGHT)   # what the plate shows (no texture, no vertex colour)
		if eff.v < 0.85 * want.v or eff.v < hull * 1.2:
			_fail("%s TeamMarker tinted %s value %.2f: below the team colour or not clearly above the hull %.2f" % [id, want, eff.v, hull])
		out.append("%s v %.2f" % [want.to_html(false), eff.v])
	print("MARKER %s white base, tints %s (hull atlas mean value %.2f)" % [id, out, hull])


## Mean HSV value of the texels of a group atlas (the hull paint the marker must stand out from).
func _atlas_lum(path: String) -> float:
	var tex := load(path) as Texture2D
	if tex == null:
		return 0.0
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	img.resize(256, 256, Image.INTERPOLATE_BILINEAR)
	var sum := 0.0
	for y in 256:
		for x in 256:
			sum += img.get_pixel(x, y).v
	return sum / 65536.0


func _meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out.append(n)
	for c in n.get_children():
		out.append_array(_meshes(c))
	return out


func _tris(m: Mesh) -> int:
	var t := 0
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		t += (idx.size() if not idx.is_empty() else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return t

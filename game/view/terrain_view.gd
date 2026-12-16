class_name TerrainView
extends Node3D
## The terrain of a map (`world.json` `map.terrain`, `map.water_shader`): ONE flat mesh over the map bounds and the outer margin, drawn by
## `shaders/terrain.gdshader` from a splat map rasterised at load ([TerrainSplat]). Textures, tiling, grading, water look: all data;
## a texture file that is missing falls back to a generated placeholder, so swapping art is a data / file edit. View only.
##
## One draw call, no shadow casting (the ground only receives), the textures filter with mipmaps + anisotropy (shader hints, the
## import settings: `tools/ground_texture_imports.sh`). The only CPU work is the splat at load ([member build_ms]): read from the map's bake
## (`assets/maps/splat/<id>.res`, [TerrainSplatBake]) when it is fresh, else rasterised on the spot (seconds on a big map with a fine splat).

const SHADER_PATH: String = "res://game/view/shaders/terrain.gdshader"
## Mean (linear) brightness of the generated grey placeholder (sRGB 0.5).
const PLACEHOLDER_LINEAR: float = 0.214

## The splat map of the map drawn (null before [method build]).
var splat: TerrainSplat = null
## Milliseconds getting the splat took (loading the bake or rasterising it).
var build_ms: float = 0.0
## Where the splat came from: `baked` (fresh bake file), or `runtime` (rasterised: no bake, a stale one, or a map without a data file).
var splat_source: String = ""
## The ground / water material.
var material: ShaderMaterial = null

static var _placeholders: Dictionary = {}
static var _warned: Dictionary = {}


## Draws [param map] with [param world_cfg] (= `world.json`; reads `map.terrain`, `map.water_shader`, `ground.outer_margin_m`).
func build(map: MapDef, world_cfg: Dictionary) -> void:
	var cfg: Dictionary = world_cfg["map"]["terrain"]
	var t0 := Time.get_ticks_usec()
	var loaded := TerrainSplatBake.load_for(map.id, cfg["splat"])
	if loaded.splat != null:
		splat = loaded.splat
		splat_source = "baked"
	else:
		splat = TerrainSplat.rasterise(map, cfg)
		splat_source = "runtime"
		if loaded.state != "unkeyed":
			_warn_bake_missing(map.id, loaded.state)
	build_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	material = make_material(splat, cfg, world_cfg["map"]["water_shader"])
	var size := map.bounds_max - map.bounds_min
	var margin := float((world_cfg["ground"] as Dictionary)["outer_margin_m"])
	var plane := PlaneMesh.new()
	plane.size = size + Vector2(margin, margin) * 2.0
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = plane
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = ViewUtil.v3((map.bounds_min + map.bounds_max) * 0.5)
	add_child(mi)


## Once per map: the splat bake is missing or stale. With a look preset asked for (`--look`, a study) the config differs on purpose: no warning.
static func _warn_bake_missing(map_id: String, state: String) -> void:
	if _warned.has(map_id) or not LookPresets.requested().is_empty():
		return
	_warned[map_id] = true
	push_warning("splat bake %s for %s: rasterising at load (slow); run tools/bake_splat.sh" % [state, map_id])


## The terrain material for [param splat] with the data [param cfg] (`map.terrain`) and [param water] (`map.water_shader`).
static func make_material(splat: TerrainSplat, cfg: Dictionary, water: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SHADER_PATH) as Shader
	m.set_shader_parameter("splat_a", ImageTexture.create_from_image(splat.image_a()))
	m.set_shader_parameter("splat_b", ImageTexture.create_from_image(splat.image_b()))
	var img_c := splat.image_c()
	if img_c != null:
		var tex_c := ImageTexture.create_from_image(img_c)
		m.set_shader_parameter("splat_c", tex_c)
		m.set_shader_parameter("splat_c_kind", tex_c)   # the same picture again, read without filtering for the kind byte
	m.set_shader_parameter("splat_rect", Vector4(splat.origin.x, splat.origin.y, splat.extent.x, splat.extent.y))
	var sc: Dictionary = cfg["splat"]["water"]
	var shore := float(sc["shore_m"]) / float(sc["deep_m"])   # the water depth value at the edge of a water obstacle
	m.set_shader_parameter("water_shore", Vector2(shore * 0.5, shore * 1.5))
	var layers: Dictionary = cfg["layers"]
	var la := PackedVector4Array()
	var lb := PackedVector4Array()
	var lr := PackedFloat32Array()
	var ld := PackedFloat32Array()
	for i in TerrainSplat.LAYERS.size():
		var l: Dictionary = layers[TerrainSplat.LAYERS[i]]
		var found := ResourceLoader.exists(String(l["albedo"]))
		m.set_shader_parameter("alb_%d" % i, load(String(l["albedo"])) if found else placeholder("grey"))
		m.set_shader_parameter("nrm_%d" % i, load(String(l["normal"])) if ResourceLoader.exists(String(l["normal"])) else placeholder("flat_normal"))
		var tint := ViewUtil.color(l["tint"])
		if not found:   # the placeholder is a grey noise around sRGB 0.5: the fallback colour tints it
			var fb := ViewUtil.color(l["fallback_color"]).srgb_to_linear()
			tint = Color(tint.r * fb.r, tint.g * fb.g, tint.b * fb.b) / PLACEHOLDER_LINEAR
		var t3 := Vector3(tint.r, tint.g, tint.b)
		la.append(Vector4(t3.x, t3.y, t3.z, float(l["saturation"])))
		lb.append(Vector4(float(l["brightness"]), float(l["contrast"]), float(l["scale_m"]), float(l["normal_strength"])))
		lr.append(float(l["roughness"]))
		ld.append(float(l["detail"]))
	m.set_shader_parameter("layer_a", la)
	m.set_shader_parameter("layer_b", lb)
	m.set_shader_parameter("layer_rough", lr)
	m.set_shader_parameter("layer_detail", ld)
	var mac: Dictionary = cfg["macro"]
	m.set_shader_parameter("macro_tex", texture_or(String(mac["texture"]), "grey_half"))
	m.set_shader_parameter("macro_scale_m", float(mac["scale_m"]))
	m.set_shader_parameter("macro_gain", float(mac["gain"]))
	m.set_shader_parameter("macro_strength", float(mac["strength"]))
	m.set_shader_parameter("macro_detail_scale_m", float(mac["detail_scale_m"]))
	m.set_shader_parameter("macro_detail_strength", float(mac["detail_strength"]))
	m.set_shader_parameter("macro_mid", Vector2(float(mac["mid_scale_m"]), float(mac["mid_strength"])))
	_set_road(m, cfg, img_c != null)
	var hb: Dictionary = cfg["hblend"]
	m.set_shader_parameter("hblend", Vector4(float(hb["strength"]), float(hb["gain"]), float(hb["noise"]), float(hb["noise_scale_m"])))
	var hg := PackedFloat32Array()
	for i in TerrainSplat.LAYERS.size():
		hg.append(float((hb["layer_gain"] as Dictionary)[TerrainSplat.LAYERS[i]]))
	m.set_shader_parameter("layer_hgain", hg)
	var at: Dictionary = cfg["antitile"]
	m.set_shader_parameter("antitile", Vector4(float(at["strength"]), float(at["scale_m"]), float(at["ratio"]), 0.0))
	var la_flags := PackedFloat32Array()
	for i in TerrainSplat.LAYERS.size():
		la_flags.append(float((at["layers"] as Dictionary)[TerrainSplat.LAYERS[i]]))
	m.set_shader_parameter("layer_anti", la_flags)
	var md: Dictionary = cfg["meadow"]
	m.set_shader_parameter("meadow", Vector4(float(md["strength"]), float(md["scale_m"]), float(md["strength2"]), float(md["scale2_m"])))
	m.set_shader_parameter("meadow_dry", _v3(md["dry_tint"]))
	m.set_shader_parameter("meadow_lush", _v3(md["lush_tint"]))
	var dt: Dictionary = cfg["detail"]
	m.set_shader_parameter("detail_tex", texture_or(String(dt["texture"]), "flat_normal"))
	m.set_shader_parameter("detail_cfg", Vector4(float(dt["scale_m"]), float(dt["strength"]), float(dt["fade_near_m"]), float(dt["fade_far_m"])))
	var e: Dictionary = cfg["edge"]
	m.set_shader_parameter("edge_scale_m", float(e["scale_m"]))
	m.set_shader_parameter("edge_distort_m", float(e["distort_m"]))
	m.set_shader_parameter("edge_breakup", float(e["breakup"]))
	m.set_shader_parameter("mask_warp", Vector4(float(e["mask_amp"]), float(e["mask_sharp"]), float(e["mask_scale_m"]), float(e["mask_scale2_m"])))
	var p: Dictionary = cfg["patches"]
	m.set_shader_parameter("patches", Vector4(float(p["scale_m"]), float(p["threshold"]), float(p["softness"]), float(p["strength"])))
	var g: Dictionary = cfg["grade"]
	m.set_shader_parameter("grade", Vector4(float(g["saturation"]), float(g["brightness"]), float(g["contrast"]), 0.0))
	var ot := ViewUtil.color(cfg["outer"]["tint"])
	m.set_shader_parameter("outer_tint", ot)
	m.set_shader_parameter("water_normal", texture_or(String(water["normal_texture"]), "flat_normal"))
	m.set_shader_parameter("water_noise", texture_or(String(water["noise_texture"]), "grey_half"))
	m.set_shader_parameter("water_shallow", ViewUtil.color(water["shallow_color"]))
	m.set_shader_parameter("water_deep", ViewUtil.color(water["deep_color"]))
	m.set_shader_parameter("water_foam", ViewUtil.color(water["foam_color"]))
	m.set_shader_parameter("water_misc", Vector4(float(water["scale_m"]), float(water["normal_strength"]), float(water["roughness"]),
		float(water["specular"])))
	m.set_shader_parameter("water_misc2", Vector4(float(water["opacity_shallow"]), float(water["opacity_deep"]), float(water["shore_foam"]),
		float(water["noise_tint"])))
	var sp: Array = water["speed_mps"]
	m.set_shader_parameter("water_speed", Vector2(float(sp[0]), float(sp[1])))
	return m


## The road structure uniforms (`map.terrain.road`); [param has_track] = the splat has picture C, otherwise the shader keeps it off.
static func _set_road(m: ShaderMaterial, cfg: Dictionary, has_track: bool) -> void:
	var r: Dictionary = cfg["road"]
	var on := 1.0 if (bool(r["enabled"]) and has_track) else 0.0
	m.set_shader_parameter("road_a", Vector4(on, float(cfg["splat"]["track"]["max_lat_m"]), float(r["rut_pos_m"]), float(r["rut_width_m"])))
	m.set_shader_parameter("road_b", Vector4(float(r["wander_m"]), float(r["wander_scale_m"]), float(r["break"]), float(r["rut_depth_m"])))
	m.set_shader_parameter("road_c", Vector4(float(r["centre_width_m"]), float(r["centre_strength"]), float(r["outer_pos_m"]), float(r["outer_strength"])))
	m.set_shader_parameter("road_d", Vector4(float(r["rut_darken"]), float(r["dust"]), float(r["dust_scale_m"]), 0.0))
	m.set_shader_parameter("road_e", Vector4(float(r["fade_near_m"]), float(r["fade_far_m"]), float(r["fade_min"]), float(r["width_var"])))
	m.set_shader_parameter("road_f", Vector4(float(r["gauge_var_m"]), float(r["gauge_scale_m"]), float(r["break_floor"]), 0.0))
	var st: Dictionary = r.get("street", {})   # village streets: crisp-ish edge, no ruts, a kerb, dark stone; off unless the object has all of its keys
	if _has_all(st, ["edge_share", "noise_share", "kerb_dark", "tint", "tint_mix", "cobble", "cobble_scale_m", "mottle_keep"]):
		m.set_shader_parameter("street_cfg", Vector4(1.0 if has_track else 0.0, float(st["edge_share"]), float(st["noise_share"]), float(st["kerb_dark"])))
		m.set_shader_parameter("street_tint", _v3(st["tint"]))
		m.set_shader_parameter("street_misc", Vector4(float(st["tint_mix"]), float(st["cobble"]), maxf(float(st["cobble_scale_m"]), 0.05), float(st["mottle_keep"])))
	else:
		m.set_shader_parameter("street_cfg", Vector4(0.0, 1.0, 1.0, 0.0))
	m.set_shader_parameter("street_stone", Vector4(maxf(float(st.get("stone_cell_m", 0.0)), 0.0), float(st.get("stone_joint", 0.1)), float(st.get("stone_joint_dark", 0.5)), float(st.get("stone_var", 0.2))))
	var sq: Dictionary = r.get("square", {})   # the market square's paving (kind `square` of splat.track.kinds): an even stone pattern, lighter than the street cobble
	var k_square := float(cfg["splat"]["track"].get("kinds", {}).get("square", 0))
	if k_square > 0.0 and _has_all(sq, ["tint", "tint_mix", "cell_m", "joint", "joint_dark", "stone_var", "fade_near_m", "fade_far_m"]):
		m.set_shader_parameter("square_cfg", Vector4(1.0 if has_track else 0.0, maxf(float(sq["cell_m"]), 0.2), float(sq["joint"]), float(sq["joint_dark"])))
		m.set_shader_parameter("square_misc", Vector4(float(sq["tint_mix"]), float(sq["stone_var"]), float(sq["fade_near_m"]), float(sq["fade_far_m"])))
		m.set_shader_parameter("square_tint", _v3(sq["tint"]))
		m.set_shader_parameter("paving_misc", Vector4(float(sq.get("street_macro", 0.1)), float(sq.get("macro", 0.1)), float(sq.get("gutter_dark", 0.45)), 0.0))
		m.set_shader_parameter("square_cut", (float(cfg["splat"]["track"]["kinds"].get("street", 100)) + k_square) * 0.5 / 255.0)
	else:
		m.set_shader_parameter("square_cfg", Vector4(0.0, 1.0, 0.0, 0.0))
	if r.has("main"):   # the main road: pale gravel, clean edges, subtle tracks (off without the `main` object)
		var mn: Dictionary = r["main"]
		m.set_shader_parameter("main_cfg", Vector4(1.0 if has_track else 0.0, float(mn["edge_share"]), float(mn["noise_share"]), float(mn["hblend_share"])))
		m.set_shader_parameter("main_misc", Vector4(float(mn["rut_share"]), float(mn["tint_mix"]), float(mn["verge_dark"]), 0.0))
		m.set_shader_parameter("main_tint", _v3(mn["tint"]))
	else:
		m.set_shader_parameter("main_cfg", Vector4(0.0, 1.0, 1.0, 1.0))
	var ln: Dictionary = r.get("lane", {})   # wave lanes: a defined edge and a verge line (off unless the object has all of its keys)
	if _has_all(ln, ["edge_share", "noise_share", "hblend_share", "verge_dark"]):
		m.set_shader_parameter("lane_cfg", Vector4(float(ln["edge_share"]), float(ln["noise_share"]), float(ln["hblend_share"]), float(ln["verge_dark"])))
		m.set_shader_parameter("lane_on", 1.0 if has_track else 0.0)
	else:
		m.set_shader_parameter("lane_on", 0.0)
	# the kind-byte split points: midpoints between the kinds of road (0), street, main road and lane (`splat.track.kinds`, `TerrainSplat.LANE_KIND`)
	var kinds: Dictionary = cfg["splat"]["track"].get("kinds", {})
	var k_street := float(kinds.get("street", 100))
	var k_main := float(kinds.get("road_main", 180))
	if not (0.0 < k_street and k_street < k_main and k_main < float(TerrainSplat.LANE_KIND)):
		push_error("TerrainView: splat.track.kinds must order road (0) < street < road_main < lane (%d)" % TerrainSplat.LANE_KIND)
	m.set_shader_parameter("kind_cuts", Vector4(k_street * 0.5, (k_street + k_main) * 0.5, (k_main + float(TerrainSplat.LANE_KIND)) * 0.5, 0.0) / 255.0)
	if r.has("edge"):   # irregular road borders (off without the `edge` object)
		var re: Dictionary = r["edge"]
		m.set_shader_parameter("road_edge", Vector4(float(re["distort_mult"]), maxf(float(re["scale_m"]), 0.1), float(re["amp_m"]), float(re["breakup_mult"])))
	else:
		m.set_shader_parameter("road_edge", Vector4(1.0, 7.0, 0.0, 1.0))
	m.set_shader_parameter("rut_tint", _v3(r["rut_tint"]))
	m.set_shader_parameter("centre_tint", _v3(r["centre_tint"]))


static func _has_all(d: Dictionary, keys: Array) -> bool:
	for k: String in keys:
		if not d.has(k):
			return false
	return true


static func _v3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## The texture at [param path], or the placeholder [param kind] when the file is not there.
static func texture_or(path: String, kind: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else placeholder(kind)


## Generated stand-ins for missing art: `grey` (soft noise around 0.5, tiles), `grey_half` (flat 0.5), `flat_normal` (a flat tangent normal).
static func placeholder(kind: String) -> Texture2D:
	if _placeholders.has(kind):
		return _placeholders[kind]
	var img: Image
	match kind:
		"grey":
			var n := FastNoiseLite.new()
			n.seed = 5
			n.frequency = 0.05
			n.fractal_octaves = 3
			img = n.get_seamless_image(64, 64)
			img.adjust_bcs(1.0, 0.35, 1.0)
		"flat_normal":
			img = Image.create(4, 4, false, Image.FORMAT_RGB8)
			img.fill(Color(0.5, 0.5, 1.0))
		_:
			img = Image.create(4, 4, false, Image.FORMAT_L8)
			img.fill(Color(0.5, 0.5, 0.5))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_placeholders[kind] = tex
	return tex

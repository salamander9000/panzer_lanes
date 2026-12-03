class_name TerrainView
extends Node3D
## The terrain of a map (`world.json` `map.terrain`, `map.water_shader`): ONE flat mesh over the map bounds and the outer margin, drawn by
## `shaders/terrain.gdshader` from a splat map rasterised at load ([TerrainSplat]). Textures, tiling, grading, water look: all data;
## a texture file that is missing falls back to a generated placeholder, so swapping art is a data / file edit. View only.
##
## One draw call, no shadow casting (the ground only receives), the textures filter with mipmaps + anisotropy (shader hints, the
## import settings: `tools/ground_texture_imports.sh`). The only CPU work is the splat at load ([member build_ms]).

const SHADER_PATH: String = "res://game/view/shaders/terrain.gdshader"
## Mean (linear) brightness of the generated grey placeholder (sRGB 0.5).
const PLACEHOLDER_LINEAR: float = 0.214

## The splat map of the map drawn (null before [method build]).
var splat: TerrainSplat = null
## Milliseconds the splat rasterisation took.
var build_ms: float = 0.0
## The ground / water material.
var material: ShaderMaterial = null

static var _placeholders: Dictionary = {}


## Draws [param map] with [param world_cfg] (= `world.json`; reads `map.terrain`, `map.water_shader`, `ground.outer_margin_m`).
func build(map: MapDef, world_cfg: Dictionary) -> void:
	var cfg: Dictionary = world_cfg["map"]["terrain"]
	var t0 := Time.get_ticks_usec()
	splat = TerrainSplat.rasterise(map, cfg)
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


## The terrain material for [param splat] with the data [param cfg] (`map.terrain`) and [param water] (`map.water_shader`).
static func make_material(splat: TerrainSplat, cfg: Dictionary, water: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SHADER_PATH) as Shader
	m.set_shader_parameter("splat_a", ImageTexture.create_from_image(splat.image_a()))
	m.set_shader_parameter("splat_b", ImageTexture.create_from_image(splat.image_b()))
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
	var e: Dictionary = cfg["edge"]
	m.set_shader_parameter("edge_scale_m", float(e["scale_m"]))
	m.set_shader_parameter("edge_distort_m", float(e["distort_m"]))
	m.set_shader_parameter("edge_breakup", float(e["breakup"]))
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

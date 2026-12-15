class_name GarageArt
extends RefCounted
## The art layer of the modular garage (design/specs/modular_garage.md "Models and stand-ins", ADR 0065): which model / variant part each
## slot of a build shows, independently per slot (hull, turret, gun, casemate), and the assembled model. Pure view code: no rules, the
## sim never reads it; the mapping is `data/view/garage_playground.json` (`factions.<f>.starter|hull|turret|gun|casemate`).
##
## An entry is `{slot, family, tier, model, part, art_id, stand_in, label, name}` (`part` = a mesh node of `<model>_variants.glb`, ""
## = the base model's own). A casemate entry is `{slot: "casemate", proxy: true, label, name, stand_in: true}` (the wedge proxy) or
## `{slot: "casemate", art_id, name, hull: {...}, turret: {...}}` (a real superstructure that replaces hull and turret).
## Allies: models listed in the view's `allied_paint.ids` get the unified olive albedo atlas
## (`assets/textures/tanks/<id>/<id>_albedo_olive.png`) on a *duplicated* body material of the garage instance; shared resources and
## the match are never touched; a missing file is skipped (warned once).

const VIEW_PATH: String = "res://data/view/garage_playground.json"
const VISUAL_SLOTS: Array[String] = ["hull", "turret", "gun"]
const STARTER_FAMILY: String = "light"

## Missing olive files already warned about.
static var _warned: Dictionary = {}

var _view: Dictionary
## model id -> Texture2D (null when the file is missing)
var _paint_tex: Dictionary = {}
## "<model>|<source material instance id>" -> the duplicated material
var _paint_mat: Dictionary = {}


## [param view]: the parsed view data; empty = read [constant VIEW_PATH].
func _init(view: Dictionary = {}) -> void:
	_view = view
	if _view.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(VIEW_PATH))
		if parsed is Dictionary:
			_view = parsed
		else:
			push_error("GarageArt: %s missing or not an object" % VIEW_PATH)


## The view data in use.
func view() -> Dictionary:
	return _view


## The resolved visual of ([param slot] hull / turret / gun / casemate, [param family], [param tier] 0..5) for [param faction]
## ("axis" / "allies"); `{}` for engine / radio, an unknown family or an out of range tier. Tier 0 is the starter of the light family; a
## tier 0 of another family (the sim forbids it) gives the starter too. Casemate has no tier 0 and no light family.
func entry(faction: String, slot: String, family: String, tier: int) -> Dictionary:
	var fac: Dictionary = (_view.get("factions", {}) as Dictionary).get(faction, {})
	if slot == "casemate":
		var rows: Array = (fac.get("casemate", {}) as Dictionary).get(family, [])
		if tier < 1 or tier >= rows.size() or not rows[tier] is Dictionary:
			return {}
		return _resolve_casemate(rows[tier] as Dictionary, family, tier)
	if slot not in VISUAL_SLOTS:
		return {}
	if tier <= 0:
		var start: Variant = (fac.get("starter", {}) as Dictionary).get(slot, null)
		return _resolve(start as Dictionary, slot, STARTER_FAMILY, 0) if start is Dictionary else {}
	var rows2: Array = ((fac.get(slot, {}) as Dictionary).get(family, []) as Array)
	if tier >= rows2.size() or not rows2[tier] is Dictionary:
		return {}
	return _resolve(rows2[tier] as Dictionary, slot, family, tier)


## The casemate entry that goes with the hull (`family`, `tier`); the casemate follows the hull. `{}` for a light hull (no casemate art).
func casemate_entry(faction: String, hull_family: String, hull_tier: int) -> Dictionary:
	return entry(faction, "casemate", hull_family, hull_tier)


## The tank for [param build] (the sim's pending build `{hull: {family, tier}, turret: {...}, gun: {...}, engine, radio, casemate: bool}`):
## the root "Tank" (front = -Z, origin = hull centre on the ground) with metas `hull_id`, `turret_id`, `gun_id` (model ids), `casemate`
## (bool), `art_ids` (`{hull, turret, gun, casemate}`: audit ids); its Hull / Turret / Gun nodes carry `garage_source` and `garage_art_id`.
## A casemate on a hull without casemate art (or a light hull) is the wedge proxy. Null when a slot has no visual.
func build(faction: String, build_dict: Dictionary) -> Node3D:
	var h := _slot_entry(faction, "hull", build_dict)
	var t := _slot_entry(faction, "turret", build_dict)
	var g := _slot_entry(faction, "gun", build_dict)
	var wants_casemate := bool(build_dict.get("casemate", false))
	if h.is_empty() or g.is_empty() or (t.is_empty() and not wants_casemate):
		return null
	var root: Node3D = null
	var ce := {}
	if wants_casemate:
		ce = casemate_entry(faction, str((build_dict.get("hull", {}) as Dictionary).get("family", "")), int((build_dict.get("hull", {}) as Dictionary).get("tier", 0)))
		if ce.is_empty():
			ce = {"proxy": true}
		if bool(ce.get("proxy", false)):
			var look: Dictionary = (_view.get("casemate", {}) as Dictionary).duplicate()
			var paint := _paint_of(faction)
			if str(paint.get("proxy_color", "")) != "":
				look["flat_color"] = str(paint["proxy_color"])
			root = GarageBuilder.build_casemate_parts(_spec(h), _spec(g), look)
		else:
			root = GarageBuilder.build_parts(ce["hull"] as Dictionary, ce["turret"] as Dictionary, _spec(g))
	else:
		root = GarageBuilder.build_parts(_spec(h), _spec(t), _spec(g))
	if root == null:
		return null
	var art := {"hull": str(h["art_id"]), "turret": str(t.get("art_id", "")), "gun": str(g["art_id"]), "casemate": ""}
	if wants_casemate:
		art["casemate"] = str(ce.get("art_id", "proxy"))
		if not bool(ce.get("proxy", false)):
			art["hull"] = str((ce["hull"] as Dictionary).get("art_id", ""))
			art["turret"] = str((ce["turret"] as Dictionary).get("art_id", ""))
			root.set_meta("turret_id", str((ce["turret"] as Dictionary).get("model", "")))
	root.set_meta("casemate", wants_casemate)
	root.set_meta("art_ids", art)
	var real_cm := wants_casemate and not bool(ce.get("proxy", false))   # kits of what is shown (GarageKits); the wedge proxy has no turret part
	var hull_spec := _spec(ce["hull"] if real_cm else h)
	var turret_spec := {}
	if real_cm:
		turret_spec = _spec(ce["turret"])
	elif not wants_casemate:
		turret_spec = _spec(t)
	GarageKits.attach(root, hull_spec, turret_spec, _view.get("kits", {}))
	if faction == "allies":
		apply_paint(root, faction)
	return root


## One line per visible slot for the caption under the model: "Hull: Panzer III", a placeholder with its label
## ("Gun: Panzer II (repeat of starter)"), the casemate instead of the turret when it is on.
func caption_lines(faction: String, build_dict: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var hull_b: Dictionary = build_dict.get("hull", {})
	var ce := {}
	if bool(build_dict.get("casemate", false)):
		ce = casemate_entry(faction, str(hull_b.get("family", "")), int(hull_b.get("tier", 0)))
		if ce.is_empty():
			ce = {"proxy": true, "name": "Casemate", "label": str((_view.get("casemate", {}) as Dictionary).get("label", "Casemate: proxy")), "stand_in": true}
	var h := _slot_entry(faction, "hull", build_dict)
	if not ce.is_empty() and not bool(ce.get("proxy", false)):
		out.append("Hull: " + str(ce.get("name", "")) + " (casemate hull)")
		out.append("Casemate: " + str(ce.get("name", "")))
	else:
		out.append("Hull: " + _line(h))
		out.append("Turret: " + _line(_slot_entry(faction, "turret", build_dict)) if ce.is_empty() else "Casemate: " + _line(ce))
	out.append("Gun: " + _line(_slot_entry(faction, "gun", build_dict)))
	return out


## Applies the unified Allied olive to [param root] (a tank from [method build]): every mesh node whose `garage_source` model is listed in
## `allied_paint.ids` and has the texture file gets, on every surface using that model's own albedo atlas, a duplicate of the material
## with `albedo_map` swapped (surface override on the garage's node; the shared material is untouched). Tracks (another material) stay.
## Returns how many surfaces were repainted.
func apply_paint(root: Node, faction: String) -> int:
	var paint := _paint_of(faction)
	var ids: Array = paint.get("ids", [])
	if ids.is_empty():
		return 0
	var n := 0
	var todo: Array[Node] = [root]
	while not todo.is_empty():
		var node: Node = todo.pop_back()
		todo.append_array(node.get_children())
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.has_meta("garage_source"):
			continue
		var model := str(mi.get_meta("garage_source"))
		if model not in ids:
			continue
		var tex := _olive(paint, model)
		if tex == null:
			continue
		var atlas := "res://assets/textures/tanks/%s/%s_albedo.png" % [model, model]
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s) as ShaderMaterial
			if src == null:
				continue
			var base := src.get_shader_parameter("albedo_map") as Texture2D
			if base == null or base.resource_path != atlas:
				continue
			var key := "%s|%d" % [model, src.get_instance_id()]
			if not _paint_mat.has(key):
				var dup := src.duplicate() as ShaderMaterial
				dup.set_shader_parameter("albedo_map", tex)
				_paint_mat[key] = dup
			mi.set_surface_override_material(s, _paint_mat[key])
			n += 1
	return n


# --- helpers ----------------------------------------------------------------------------------------------------------

func _slot_entry(faction: String, slot: String, build_dict: Dictionary) -> Dictionary:
	var p: Dictionary = build_dict.get(slot, {})
	return entry(faction, slot, str(p.get("family", "")), int(p.get("tier", 0)))


func _paint_of(faction: String) -> Dictionary:
	return (_view.get("allied_paint", {}) as Dictionary) if faction == "allies" else {}


## `{model, part, art_id}` of an entry for the builder.
func _spec(e: Dictionary) -> Dictionary:
	return {"model": str(e.get("model", "")), "part": str(e.get("part", "")), "art_id": str(e.get("art_id", ""))}


func _resolve(raw: Dictionary, slot: String, family: String, tier: int) -> Dictionary:
	var model := str(raw.get("model", ""))
	var art := str(raw.get("art_id", model))
	var out := {
		"slot": slot, "family": family, "tier": tier, "model": model, "part": str(raw.get("part", "")), "art_id": art,
		"stand_in": bool(raw.get("stand_in", false)), "label": str(raw.get("label", "")), "name": _name(raw, art, model),
	}
	if bool(raw.get("own_transform", false)):
		out["own_transform"] = true
	return out


func _resolve_casemate(raw: Dictionary, family: String, tier: int) -> Dictionary:
	var look: Dictionary = _view.get("casemate", {})
	if bool(raw.get("proxy", false)):
		return {"slot": "casemate", "family": family, "tier": tier, "proxy": true, "stand_in": true,
			"label": str(look.get("label", "Casemate: proxy")), "name": "Casemate proxy", "art_id": "proxy"}
	var art := str(raw.get("art_id", ""))
	return {"slot": "casemate", "family": family, "tier": tier, "proxy": false, "stand_in": false, "label": "", "art_id": art,
		"name": _name(raw, art, art), "hull": _resolve(raw["hull"] as Dictionary, "hull", family, tier),
		"turret": _resolve(raw["turret"] as Dictionary, "turret", family, tier)}


func _name(raw: Dictionary, art: String, model: String) -> String:
	if raw.has("name"):
		return str(raw["name"])
	var names: Dictionary = _view.get("names", {})
	return str(names.get(art, names.get(model, model)))


func _line(e: Dictionary) -> String:
	if e.is_empty():
		return str(_view.get("no_visual", "no visual part"))
	return str(e.get("name", "")) + mark(e)


## The mark after an entry's name: " (<label>)" for a placeholder (" (stand-in)" when it has no label), "" for real art.
static func mark(e: Dictionary) -> String:
	var label := str(e.get("label", ""))
	if label == "" and bool(e.get("stand_in", false)):
		label = "stand-in"
	return (" (" + label + ")") if label != "" else ""


## The olive texture of [param model] (cached, null when the file is missing; warned once). Falls back to reading the PNG directly when
## the file is not imported yet.
func _olive(paint: Dictionary, model: String) -> Texture2D:
	if _paint_tex.has(model):
		return _paint_tex[model]
	var path := str(paint.get("texture", "res://assets/textures/tanks/%s/%s_albedo_olive.png")) % [model, model]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	elif FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null:
			tex = ImageTexture.create_from_image(img)
	if tex == null and not _warned.has(path):
		_warned[path] = true
		push_warning("GarageArt: no olive texture %s, %s keeps its own paint" % [path, model])
	_paint_tex[model] = tex
	return tex

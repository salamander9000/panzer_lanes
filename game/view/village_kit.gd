class_name VillageKit
extends RefCounted
## The village kit r2 (glbs under `res://assets/models/world/village/`, manifest `data/view/village_kit.json`, contract: the village-kit task) as a drop-in: when the
## manifest and its glbs are there, [method apply] adds the props to the world kit config and lets the look rules use the kit's variants; when the manifest is missing, or
## a glb is not delivered yet, nothing changes (the old props and rules stay, a forced `prop` falls back to the look's rule). No rules here, no numbers of the game:
## only which glbs exist and what the manifest says about them.
##
## Manifest (read tolerantly; every key optional unless said):
## `dir` (default `res://assets/models/world/village/`), `props`: `{id: {fair, shadows, range_m, dir, height_m, broken}}` (an entry whose glb is missing is skipped;
## a key it omits comes from `world.json map.kit.village_kit_defaults`: `tall_height_m`, `fair_tall` / `fair_low`, `shadows`, `range_tall_m` / `range_low_m`; a tile prop no deeper
## than `thin_tile_depth_m` is a fence and gets `max_thickness_m` = `thin_tile_max_thickness_m`), `broken` = a glb id (a wall tile: the rubble tile) or
## `{xn: id, xp: id}` (a house: the broken glb whose remnant stands at local -X / +X), `looks_suggested`: `{look: rule}` merged into `kit.looks.<look>` when every prop id
## the rule names exists.

## The manifest file.
const DEFAULT_PATH: String = "res://data/view/village_kit.json"
const DEFAULT_DIR: String = "res://assets/models/world/village/"
## The ids a look rule names (keys of a rule whose value is a prop id, or a list of them).
const RULE_KEYS: PackedStringArray = ["prop", "props", "variants", "low", "low_alt", "high", "narrow", "ruin"]

## Where [method load_manifest] reads from (tests point it at a fixture).
static var manifest_path: String = DEFAULT_PATH


## The manifest as a dictionary in the form [method normalise] gives; `{}` when the file is missing or not a JSON object.
static func load_manifest(path: String = "") -> Dictionary:
	var p := manifest_path if path == "" else path
	if not FileAccess.file_exists(p):
		return {}
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return normalise(parsed) if parsed is Dictionary else {}   # the one place the real schema is converted: everything else reads the normalised form


## The manifest in the shape [method apply] reads: `{dir, props: {id: {fair, shadows, range_m, dir, height_m, broken, remnant_box}}, looks_suggested}`. The real manifest
## (`assets`: a list of `{id, glb, part, fit, footprint_m, height_m, blocks, segment_m, front_axis, breakable, broken: {xn, xp} | {tile}, remnant_box: {xn, xp}, kit_props_entry:
## {fair, shadows, range_m}}`) is converted; the older `props` dictionary form passes through.
static func normalise(manifest: Dictionary) -> Dictionary:
	if not (manifest.get("assets") is Array):
		return manifest
	var props: Dictionary = {}
	for a: Variant in manifest["assets"]:
		if not (a is Dictionary) or not (a as Dictionary).has("id"):
			continue
		var e: Dictionary = {}
		var kpe: Variant = (a as Dictionary).get("kit_props_entry")
		if kpe is Dictionary:
			e.merge(kpe)
		e["height_m"] = float((a as Dictionary).get("height_m", 0.0))
		e["fit"] = String((a as Dictionary).get("fit", ""))
		if (a as Dictionary).get("footprint_m") is Array:
			e["footprint_m"] = a["footprint_m"]
		if (a as Dictionary).get("glb") is String:
			e["dir"] = String(a["glb"]).get_base_dir() + "/"
		if (a as Dictionary).get("broken") != null:
			e["broken"] = a["broken"]
		if (a as Dictionary).get("remnant_box") != null:
			e["remnant_box"] = a["remnant_box"]
		if (a as Dictionary).get("anim_nodes") is Dictionary:
			e["anim_nodes"] = a["anim_nodes"]
		props[String(a["id"])] = e
	return {"dir": manifest.get("dir", DEFAULT_DIR), "props": props, "looks_suggested": manifest.get("looks_suggested", {})}


## True when [param manifest] has props to merge (then [method apply] returns a copy, otherwise the very same dictionary).
static func is_active(manifest: Dictionary) -> bool:
	return not manifest.is_empty() and manifest.get("props") is Dictionary


## [param kit] (= `world.json map.kit`) with the manifest merged in: a deep copy (the data dictionary is never touched); [param kit] itself when the manifest is not
## [method is_active].
static func apply(kit: Dictionary, manifest: Dictionary) -> Dictionary:
	if not is_active(manifest):
		return kit
	var out: Dictionary = kit.duplicate(true)
	var props: Dictionary = out["props"]
	var dir := String(manifest.get("dir", DEFAULT_DIR))
	var defaults: Dictionary = kit["village_kit_defaults"]
	var added: Dictionary = {}
	var ids: Dictionary = {}   # the village kit props that exist: the ids of the manifest whose glb is there
	var remnants: Dictionary = {}
	var anim_nodes: Dictionary = {}
	for id: String in manifest["props"]:
		var e: Dictionary = manifest["props"][id] if manifest["props"][id] is Dictionary else {}
		var pdir := String(e.get("dir", dir))
		if not ResourceLoader.exists(pdir + id + ".glb"):
			continue
		ids[id] = true
		var thin_tile: bool = String(e.get("fit", "")) == "tile" and e.get("footprint_m") is Array and float((e["footprint_m"] as Array)[1]) <= float(defaults["thin_tile_depth_m"])
		if props.has(id):   # an entry of world.json wins key by key (a thickness cap, a tint); the manifest only says where the glb is
			if not (props[id] as Dictionary).has("dir"):
				props[id]["dir"] = pdir
			if thin_tile and not (props[id] as Dictionary).has("max_thickness_m"):
				props[id]["max_thickness_m"] = float(defaults["thin_tile_max_thickness_m"])
			continue
		var tall := float(e.get("height_m", 0.0)) >= float(defaults["tall_height_m"])
		props[id] = {"fair": bool(e.get("fair", defaults["fair_tall"] if tall else defaults["fair_low"])), "shadows": bool(e.get("shadows", defaults["shadows"])),
			"range_m": float(e.get("range_m", defaults["range_tall_m"] if tall else defaults["range_low_m"])), "dir": pdir}
		if id.ends_with("_broken") and String(e.get("fit", "")) == "tile":   # the rubble tile of a wall: a lighter, warmer stone so the breach reads at the play camera
			props[id]["tint"] = _broken_tile_tint(id, defaults)
		if thin_tile:   # a fence: drawn at most this deep whatever its box (no plank-like posts)
			props[id]["max_thickness_m"] = float(defaults["thin_tile_max_thickness_m"])
		added[id] = e
	for id: String in ids:
		var ee: Dictionary = manifest["props"][id] if manifest["props"][id] is Dictionary else {}
		if ee.has("remnant_box"):
			remnants[id] = ee["remnant_box"]
		if ee.get("anim_nodes") is Dictionary:
			anim_nodes[id] = ee["anim_nodes"]
		added[id] = ee
	for id: String in added:   # a broken glb the manifest names but does not list as a prop of its own is loaded too
		var bdir := String((added[id] as Dictionary).get("dir", dir))   # the broken glbs live next to the intact one
		for b in broken_ids(added[id]):
			if not props.has(b) and ResourceLoader.exists(bdir + b + ".glb"):
				props[b] = {"fair": bool(defaults["fair_tall"]), "shadows": bool(defaults["shadows"]), "range_m": float(defaults["range_tall_m"]), "dir": bdir,
					"tint": _broken_house_tint(b, defaults)}   # a charred ruin is lifted a little so it does not read as a black slab
	var looks: Dictionary = out["looks"]
	var suggested: Dictionary = manifest.get("looks_suggested", {}) if manifest.get("looks_suggested") is Dictionary else {}
	for look: String in suggested:
		if not (suggested[look] is Dictionary):
			continue
		var rule: Dictionary = (looks.get(look, {}) as Dictionary).duplicate(true)
		for k: String in suggested[look]:
			rule[k] = suggested[look][k]
		if _ids_exist(rule, props):
			looks[look] = rule
	out["village_kit"] = {"broken": _broken_table(manifest), "ids": ids, "remnant_box": remnants, "anim_nodes": anim_nodes}
	return out


## The broken-state glb ids of a manifest entry (or of one `broken` value): a string, a list, or `{xn, xp}`.
static func broken_ids(entry: Variant) -> Array[String]:
	var out: Array[String] = []
	var b: Variant = entry.get("broken") if entry is Dictionary else entry
	if b is String:
		out.append(b)
	elif b is Array:
		for x: Variant in b:
			out.append(String(x))
	elif b is Dictionary:
		for k: String in b:
			out.append(String(b[k]))
	return out


## The tint of the rubble tile [param id]: `village_kit_defaults.broken_tile_tint`, or the entry of `broken_tile_tint_by_prop` whose key the id starts with (a brick wall's rubble stays
## brick-coloured instead of the lighter, warmer stone buff).
static func _broken_tile_tint(id: String, defaults: Dictionary) -> Array:
	var by_prop: Dictionary = defaults.get("broken_tile_tint_by_prop", {})
	for k: String in by_prop:
		if id.begins_with(k):
			return by_prop[k]
	return defaults["broken_tile_tint"]


## The tint of the broken glb [param id]: `village_kit_defaults.broken_house_tint`, or the entry of `broken_house_tint_by_prop` whose key the id starts with (a barn whose charred
## frame is darker than the rest).
static func _broken_house_tint(id: String, defaults: Dictionary) -> Array:
	var by_prop: Dictionary = defaults.get("broken_house_tint_by_prop", {})
	for k: String in by_prop:
		if id.begins_with(k):
			return by_prop[k]
	return defaults["broken_house_tint"]


## `{prop id: broken value}` of the manifest (the value as written: a glb id or `{xn, xp}`).
static func _broken_table(manifest: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for id: String in manifest.get("props", {}):
		var e: Variant = manifest["props"][id]
		if e is Dictionary and (e as Dictionary).has("broken"):
			out[id] = e["broken"]
	return out


static func _ids_exist(rule: Dictionary, props: Dictionary) -> bool:
	for k in RULE_KEYS:
		if not rule.has(k):
			continue
		var v: Variant = rule[k]
		if v is String and not props.has(v):
			return false
		if v is Array:
			for x: Variant in v:
				if not props.has(String(x)):
					return false
	return true


## The broken glb to draw for the destructible prop [param prop_id] on a house whose remnant stands at local x = [param remnant_local_x] (< 0: -X side, `xn`), or for a tile (the
## string value / `<id>_broken`). `""` when the kit has none: the caller keeps its own dressing. [param kit] is the merged kit config ([method apply]), [param props] the loaded props.
static func broken_for(kit: Dictionary, prop: KitProp, remnant_local_x: float, props: Dictionary) -> String:
	var table: Dictionary = (kit.get("village_kit", {}) as Dictionary).get("broken", {})
	var b: Variant = table.get(prop.id)
	if b == null and not prop.broken_ids.is_empty():
		b = prop.broken_ids[0] if prop.broken_ids.size() == 1 else prop.broken_ids
	if b is Dictionary and (b as Dictionary).has("tile"):   # a wall span: the rubble tile
		var tid := String((b as Dictionary)["tile"])
		return tid if props.has(tid) else ""
	if b is Dictionary:
		var side := "xn" if remnant_local_x < 0.0 else "xp"
		var id := String((b as Dictionary).get(side, ""))
		return id if props.has(id) else ""
	if b is String:
		return b if props.has(b) else ""
	if b is Array:   # the glb names both sides in a list: the one ending in `_xn` / `_xp`
		var suffix := "_xn" if remnant_local_x < 0.0 else "_xp"
		for x: Variant in b:
			if String(x).ends_with(suffix) and props.has(String(x)):
				return String(x)
		return ""
	var guess := prop.id + "_broken"   # the contract's name for a wall tile
	if props.has(guess):
		return guess
	guess = prop.id + ("_broken_xn" if remnant_local_x < 0.0 else "_broken_xp")
	return guess if props.has(guess) else ""

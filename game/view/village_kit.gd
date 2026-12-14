class_name VillageKit
extends RefCounted
## The village kit r2 (glbs under `res://assets/models/world/village/`, manifest `data/view/village_kit.json`, contract: the village-kit task) as a drop-in: when the
## manifest and its glbs are there, [method apply] adds the props to the world kit config and lets the look rules use the kit's variants; when the manifest is missing, or
## a glb is not delivered yet, nothing changes (the old props and rules stay, a forced `prop` falls back to the look's rule). No rules here, no numbers of the game:
## only which glbs exist and what the manifest says about them.
##
## Manifest (read tolerantly; every key optional unless said):
## `dir` (default `res://assets/models/world/village/`), `props`: `{id: {fair, shadows, range_m, dir, height_m, broken}}` (an entry whose glb is missing is skipped;
## a key it omits comes from `world.json map.kit.village_kit_defaults`: `tall_height_m`, `fair_tall` / `fair_low`, `shadows`, `range_tall_m` / `range_low_m`), `broken` = a glb id (a wall tile: the rubble tile) or
## `{xn: id, xp: id}` (a house: the broken glb whose remnant stands at local -X / +X), `looks_suggested`: `{look: rule}` merged into `kit.looks.<look>` when every prop id
## the rule names exists.

## The manifest file.
const DEFAULT_PATH: String = "res://data/view/village_kit.json"
const DEFAULT_DIR: String = "res://assets/models/world/village/"
## The ids a look rule names (keys of a rule whose value is a prop id, or a list of them).
const RULE_KEYS: PackedStringArray = ["prop", "props", "variants", "low", "low_alt", "high", "narrow", "ruin"]

## Where [method load_manifest] reads from (tests point it at a fixture).
static var manifest_path: String = DEFAULT_PATH


## The manifest as a dictionary; `{}` when the file is missing or not a JSON object.
static func load_manifest(path: String = "") -> Dictionary:
	var p := manifest_path if path == "" else path
	if not FileAccess.file_exists(p):
		return {}
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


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
	for id: String in manifest["props"]:
		var e: Dictionary = manifest["props"][id] if manifest["props"][id] is Dictionary else {}
		var pdir := String(e.get("dir", dir))
		if props.has(id) or not ResourceLoader.exists(pdir + id + ".glb"):
			continue
		var tall := float(e.get("height_m", 0.0)) >= float(defaults["tall_height_m"])
		props[id] = {"fair": bool(e.get("fair", defaults["fair_tall"] if tall else defaults["fair_low"])), "shadows": bool(e.get("shadows", defaults["shadows"])),
			"range_m": float(e.get("range_m", defaults["range_tall_m"] if tall else defaults["range_low_m"])), "dir": pdir}
		added[id] = e
	for id: String in added:   # a broken glb the manifest names but does not list as a prop of its own is loaded too
		for b in broken_ids(added[id]):
			if not props.has(b) and ResourceLoader.exists(dir + b + ".glb"):
				props[b] = {"fair": bool(defaults["fair_tall"]), "shadows": bool(defaults["shadows"]), "range_m": float(defaults["range_tall_m"]), "dir": dir}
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
	out["village_kit"] = {"broken": _broken_table(manifest)}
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

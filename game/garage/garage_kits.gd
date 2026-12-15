class_name GarageKits
extends RefCounted
## The cosmetic `Kit_*` parts of the modular garage (design/specs/modular_garage.md "Kits (as built)", bug B382). The match draws a kit
## (skirts, track links, front plates, stowage) when a hull step of the tank lists its part in `model_parts` ([VariantAssembly.assemble]); the
## garage has no hull steps, so it shows the kits **the match draws on that hull / turret variant**: for every tank that has a model
## (`data/view/models.json`: tank id -> scene) it reads the tank's hull steps and, per (model, hull variant) and (model, turret variant), takes
## the union of their `model_parts` (the variant a step draws = its `model.hull` / `model.turret`, else the configuration's, else the base one).
## A kit goes on only where its `for` matches the shown variant of the *same model* (a Pz IV skirt never lands on a Tiger hull) and the
## variant has no `no_kit_parts` entry for it (a casemate has no turret skirt). Pure view code: no rules, no numbers; the data are the match's.
##
## Kit nodes are `MeshInstance3D`s named like the glb node (`Kit_*`) under the garage's `Hull` / `Turret` with the glb transform, tagged with
## the metas `garage_source` (model id), `garage_art_id` (the slot's art id) and `garage_kit` (true), so the Allied olive pass repaints them.

const TANKS_DIR: String = "res://data/tanks"
const MODELS_PATH: String = "res://data/view/models.json"

## Parsed once: `[{model, hull: raw hull variant, turret: raw turret variant, parts: Array[String]}]`, in tank-id then step order.
static var _steps: Array = []
static var _steps_ready: bool = false


## Adds the kits to [param root] (a garage tank): the hull kits of [param hull_spec] on its `Hull` node, the turret kits of [param turret_spec]
## on its `Turret` node. Specs are `{model, part, art_id}` ([GarageArt]); an empty [param turret_spec] (a wedge proxy casemate) adds no turret kit.
## [param cfg] is the view's `kits` block (`enabled`: false adds nothing). Returns the added nodes.
static func attach(root: Node3D, hull_spec: Dictionary, turret_spec: Dictionary, cfg: Dictionary = {}) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if root == null or not bool(cfg.get("enabled", true)):
		return out
	_add(root, "Hull", hull_spec, out)
	if not turret_spec.is_empty():
		_add(root, "Turret", turret_spec, out)
	return out


## The `Kit_*` node names that belong on [param attach_node] ("Hull" / "Turret") of a part of [param model] shown as [param part] ("" = the base
## model's own part, else a `Hull_*` / `Turret_*` node name of its variants glb), in the order of the tank data's `model_parts`. Empty when the
## model has no variants glb or no kit fits. Unlike the match ([method VariantAssembly.assemble] skips a kit when the hull *or* the turret variant
## in use lists it in `no_kit_parts`), only the variant of the shown part itself is checked: the garage mixes parts of different models, so a
## hull kit does not depend on whichever turret sits on it (and the turret's kit not on the hull).
static func kit_nodes(model: String, part: String, attach_node: String) -> PackedStringArray:
	var out := PackedStringArray()
	var parts := VariantAssembly.load_parts(VariantAssembly.variants_path(GarageBuilder.scene_path(model)))
	if parts.is_empty():
		return out
	var prefix := "Hull_" if attach_node == "Hull" else "Turret_"
	var variant := _variant_of(parts, prefix, part)
	var listed := _kit_parts(model, attach_node, variant, parts, prefix)
	for kit_part: String in listed:
		if VariantAssembly.no_kit_part(parts.get(prefix + variant, {}), kit_part):
			continue
		var found := _find_kit(parts, kit_part, variant, attach_node)
		if found != "" and found not in out:
			out.append(found)
	return out


# --- helpers ----------------------------------------------------------------------------------------------------------

static func _add(root: Node3D, attach_node: String, spec: Dictionary, out: Array[MeshInstance3D]) -> void:
	var model := str(spec.get("model", ""))
	var parent := root.find_child(attach_node, true, false) as Node3D
	if model == "" or parent == null:
		return
	var parts := VariantAssembly.load_parts(VariantAssembly.variants_path(GarageBuilder.scene_path(model)))
	for node_name: String in kit_nodes(model, str(spec.get("part", "")), attach_node):
		var kp: Dictionary = parts[node_name]
		var mi := MeshInstance3D.new()
		mi.name = node_name
		mi.mesh = kp["mesh"]
		mi.transform = kp["transform"]
		mi.set_meta("garage_source", model)
		mi.set_meta("garage_art_id", str(spec.get("art_id", model)))
		mi.set_meta("garage_kit", true)
		parent.add_child(mi)
		out.append(mi)


## The variant name the shown part stands for: its extras `variant`, the base variant for the base model's own part.
static func _variant_of(parts: Dictionary, prefix: String, part: String) -> String:
	if part != "" and parts.has(part):
		return str(((parts[part] as Dictionary)["extras"] as Dictionary).get("variant", part.trim_prefix(prefix)))
	return _canonical(parts, prefix, "")


## The variant [VariantAssembly] would draw for the data's [param raw] variant ("" or one without a model = the base variant of the prefix).
static func _canonical(parts: Dictionary, prefix: String, raw: String) -> String:
	if raw != "" and parts.has(prefix + raw):
		return raw
	var names: Array = parts.keys()
	names.sort()
	for n: String in names:
		if n.begins_with(prefix) and bool(((parts[n] as Dictionary)["extras"] as Dictionary).get("base", false)):
			return str(((parts[n] as Dictionary)["extras"] as Dictionary).get("variant", "base"))
	return "base"


## The `model_parts` the match draws on variant [param variant] of [param model]: the union over every hull step of every tank drawn with that
## model whose hull (attach "Hull") or turret (attach "Turret") variant is it.
static func _kit_parts(model: String, attach_node: String, variant: String, parts: Dictionary, prefix: String) -> Array[String]:
	var out: Array[String] = []
	for s: Variant in _all_steps():
		var step := s as Dictionary
		if str(step["model"]) != model:
			continue
		var raw := str(step["hull"] if attach_node == "Hull" else step["turret"])
		if _canonical(parts, prefix, raw) != variant:
			continue
		for p: String in (step["parts"] as Array[String]):
			if p not in out:
				out.append(p)
	return out


## The `Kit_*` node of [param kit_part] with `for` = [param variant] and the attach node, "" when there is none.
static func _find_kit(parts: Dictionary, kit_part: String, variant: String, attach_node: String) -> String:
	var names: Array = parts.keys()
	names.sort()
	for n: String in names:
		var ex: Dictionary = (parts[n] as Dictionary)["extras"]
		if str(ex.get("slot", "")) != "kit" or str(ex.get("variant", "")) != kit_part:
			continue
		if str(ex.get("attach", "Hull")) == attach_node and str(ex.get("for", "base")) == variant:
			return n
	return ""


static func _all_steps() -> Array:
	if _steps_ready:
		return _steps
	_steps_ready = true
	var models: Dictionary = (_read_json(MODELS_PATH).get("models", {}) as Dictionary)
	var dirs := DirAccess.get_directories_at(TANKS_DIR)
	dirs.sort()
	for d: String in dirs:
		var files := DirAccess.get_files_at(TANKS_DIR + "/" + d)
		files.sort()
		for f: String in files:
			if f.get_extension() != "json":
				continue
			var t := _read_json(TANKS_DIR + "/" + d + "/" + f)
			var entry: Variant = models.get(str(t.get("id", "")))
			if not entry is Dictionary:
				continue   # no model: the tank draws its greybox
			var model := str((entry as Dictionary).get("scene", "")).get_file().get_basename()
			_add_tank_steps(t, model)
	return _steps


static func _add_tank_steps(t: Dictionary, model: String) -> void:
	var seen := {}   # (hull, turret, parts) already added for this tank: several configurations often draw the same step
	for cfg: Dictionary in TankConfigs.list(t):
		if TankConfigs.is_planned(cfg):
			continue
		var cm: Dictionary = cfg.get("model", {}) if cfg.get("model") is Dictionary else {}
		for step: Dictionary in TankConfigs.hulls(t):
			if not step.get("model_parts") is Array or (step["model_parts"] as Array).is_empty():
				continue
			var sm: Dictionary = step.get("model", {}) if step.get("model") is Dictionary else {}
			var kit_parts: Array[String] = []
			for p: Variant in step["model_parts"]:
				kit_parts.append(str(p))
			var hull_v := str(sm.get("hull", cm.get("hull", "")))
			var turret_v := str(sm.get("turret", cm.get("turret", "")))
			var key := "%s|%s|%s" % [hull_v, turret_v, ",".join(kit_parts)]
			if seen.has(key):
				continue
			seen[key] = true
			_steps.append({"model": model, "hull": hull_v, "turret": turret_v, "parts": kit_parts})


static func _read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed as Dictionary if parsed is Dictionary else {}

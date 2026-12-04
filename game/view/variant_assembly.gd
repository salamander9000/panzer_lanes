class_name VariantAssembly
extends RefCounted
## Builds the model of a loadout from the base glb and its `<id>_variants.glb` parts (ADR 0025, art_style "Upgrade
## variants"). The view only draws: which parts a loadout needs comes from the [TankDef] (`loadout.gun`, `model_hull`,
## `model_turret`, `model_parts`), the parts and their extras (`slot`, `variant`, `attach`, `for`, `turret`, `base`) from
## the variants glb. Same recipe as `assets/source/tanks/check_variants.gd`:
## - `Hull.mesh` <- `Hull_<model_hull>`, `Turret.mesh` + transform <- `Turret_<model_turret>`;
## - `Gun` mesh + transform <- the gun part, `Muzzle` transform <- its `Muzzle_<gun id>`. The gun part is the one posed
##   for the turret variant in use, a top-level node `Gun_<gun id>_<turret variant>` (extras `slot` gun, `variant` the
##   gun id, `turret` the turret variant; e.g. the Jagdpanzer IV's mount), else `Gun_<gun id>`;
## - every `model_parts` entry: the `Kit_*` node with `variant` = the part and `for` = the hull (attach `Hull`) or turret
##   (attach `Turret`) variant in use, added as a mesh under its attach node. A `Hull_<v>` / `Turret_<v>` part with extras
##   `no_kit_parts: [<part>, ...]` deliberately has no model for those parts (a casemate has no turret skirt): nothing is
##   added and no note is logged; the data (the hull step stays buyable, its armour counts) is not touched.
## - a gun part's muzzle is its child `Muzzle_<extras variant>`, else its only child named `Muzzle_*` (the glTF importer
##   makes node names unique, so a second gun of the same id gets `Muzzle_<gun id>2`).
## A loadout whose gun has no model (a Pz IV with the 105): the closest barrel of the tank's guns is drawn and the
## `Muzzle` node is put on the **sim's** muzzle point, so flash and tracers still start where the shell does.

## variants scene path -> {part name -> {extras, mesh, transform, muzzle?}}; the scene is read once.
static var _parts_cache: Dictionary = {}
## Notes already logged (one `push_warning` per distinct note).
static var _warned: Dictionary = {}


## `res://.../<id>_variants.glb` of the base model scene [param scene_path] (`res://.../<id>.glb`).
static func variants_path(scene_path: String) -> String:
	return scene_path.get_basename() + "_variants." + scene_path.get_extension()


## The parts of the variants scene at [param path] (top-level mesh nodes): `name` -> `{extras: Dictionary, mesh: Mesh,
## transform: Transform3D, muzzle: Transform3D}` (`muzzle` only for guns, the `Muzzle_*` child in the gun's frame).
## Cached; `{}` when the scene is missing (the tank then only draws its base model).
static func load_parts(path: String) -> Dictionary:
	if _parts_cache.has(path):
		return _parts_cache[path]
	var parts: Dictionary = {}
	var ps: PackedScene = load(path) as PackedScene if ResourceLoader.exists(path) else null
	if ps != null:
		var scene: Node = ps.instantiate()
		for c in scene.get_children():
			var mi := c as MeshInstance3D
			if mi == null:
				continue
			var extras: Variant = mi.get_meta("extras", {}) if mi.has_meta("extras") else {}
			var part: Dictionary = {
				"extras": extras if extras is Dictionary else {},
				"mesh": mi.mesh,
				"transform": mi.transform,
			}
			var variant := str((part["extras"] as Dictionary).get("variant", ""))
			var mz := find_muzzle(mi, variant)
			if mz != null:
				part["muzzle"] = mz.transform
			parts[String(mi.name)] = part
		scene.free()
	_parts_cache[path] = parts
	return parts


## The muzzle node of gun part [param gun_part]: the child `Muzzle_<variant>` when there is one, else its only child whose
## name starts with `Muzzle_` (the importer renames a second `Muzzle_<gun id>` to `Muzzle_<gun id>2`); null when there is
## none or the choice is ambiguous.
static func find_muzzle(gun_part: Node, variant: String) -> Node3D:
	var exact := gun_part.get_node_or_null("Muzzle_" + variant) as Node3D
	if exact != null:
		return exact
	var found: Node3D = null
	for c in gun_part.get_children():
		if c is Node3D and String(c.name).begins_with("Muzzle_"):
			if found != null:
				return null
			found = c as Node3D
	return found


## True when the hull / turret part [param part] lists [param kit_part] in its extras `no_kit_parts`: that variant has no
## model for it by design.
static func no_kit_part(part: Dictionary, kit_part: String) -> bool:
	var listed: Variant = (part.get("extras", {}) as Dictionary).get("no_kit_parts", [])
	if listed is Array or listed is PackedStringArray:
		for p: Variant in listed:
			if str(p) == kit_part:
				return true
	return false


## What the def needs from the parts: `gun`, `hull`, `turret` (variant names, "" = the base one), `kit_parts`,
## `barrel_length_m`, `pivot_offset_m`, `muzzle_height_m` (the sim's muzzle, used when a gun has no model).
static func spec_of(def: TankDef) -> Dictionary:
	return {
		"gun": str(def.loadout.get("gun", "")),
		"hull": def.model_hull,
		"turret": def.model_turret,
		"kit_parts": Array(def.model_parts),
		"barrel_length_m": def.barrel_length_m,
		"pivot_offset_m": def.pivot_offset_m,
		"muzzle_height_m": def.muzzle_height_m,
	}


## Swaps / attaches the parts for [param spec] ([method spec_of]) on [param root], an instance of the base glb (nodes
## `Hull` > `Turret` > `Gun` > `Muzzle`). Returns `{hull, turret, gun_exact, turret_exact, kits, notes}`: the hull and
## turret variants in use, whether the gun and the turret were found as asked, the kit nodes added, and what is missing
## (each note is logged once with `push_warning`).
static func assemble(root: Node3D, parts: Dictionary, spec: Dictionary) -> Dictionary:
	var report: Dictionary = {"hull": "", "turret": "", "gun_exact": true, "turret_exact": true, "kits": [], "notes": []}
	var hull := root.find_child("Hull", true, false) as MeshInstance3D
	var tur := root.find_child("Turret", true, false) as MeshInstance3D
	var gun := root.find_child("Gun", true, false) as MeshInstance3D
	var mz := root.find_child("Muzzle", true, false) as Node3D
	if hull == null or tur == null or gun == null or mz == null:
		_note(report, "base model lacks Hull / Turret / Gun / Muzzle: nothing swapped")
		return report
	var hull_extras: Variant = hull.get_meta("extras", {})
	var tank_id := str((hull_extras as Dictionary).get("tank_id", root.name)) if hull_extras is Dictionary else String(root.name)
	# hull
	var hvar := str(spec.get("hull", ""))
	if hvar != "":
		if parts.has("Hull_" + hvar):
			hull.mesh = parts["Hull_" + hvar]["mesh"]
		else:
			_note(report, "%s: no Hull_%s model, the base hull is drawn" % [tank_id, hvar])
			hvar = ""
	if hvar == "":
		hvar = _base_variant(parts, "Hull_")
	report["hull"] = hvar
	# turret
	var tvar := str(spec.get("turret", ""))
	if tvar != "":
		if parts.has("Turret_" + tvar):
			var tp: Dictionary = parts["Turret_" + tvar]
			tur.mesh = tp["mesh"]
			tur.transform = tp["transform"]
		else:
			_note(report, "%s: no Turret_%s model, the base turret is drawn" % [tank_id, tvar])
			report["turret_exact"] = false
			tvar = ""
	if tvar == "":
		tvar = _base_variant(parts, "Turret_")
	report["turret"] = tvar
	# gun and muzzle
	var gun_id := str(spec.get("gun", ""))
	var gun_part := _gun_part(parts, gun_id, tvar)
	if gun_part != "":
		var gp: Dictionary = parts[gun_part]
		gun.mesh = gp["mesh"]
		gun.transform = gp["transform"]
		if gp.has("muzzle"):
			mz.transform = gp["muzzle"]
	else:
		report["gun_exact"] = false
		_note(report, "%s: no Gun_%s model, the closest barrel is drawn and the muzzle sits on the sim's point" % [tank_id, gun_id])
		var sub := _closest_gun(parts, tvar, float(spec.get("barrel_length_m", 0.0)))
		if sub != "":
			var sp: Dictionary = parts[sub]
			gun.mesh = sp["mesh"]
			gun.transform = sp["transform"]
		# the muzzle on the sim's point, in the gun's frame: the sim measures the barrel from its pivot (`pivot_offset_m` ahead of the hull
		# centre; the hull centre itself for a casemate), the model's turret node is where the model put its ring / mount (a casemate's
		# mount sits well ahead of the hull centre), so the point in that frame is -(pivot + barrel) minus the node's own z
		var in_turret := Vector3(0.0, float(spec.get("muzzle_height_m", 0.0)) - tur.position.y,
			-(float(spec.get("pivot_offset_m", 0.0)) + float(spec.get("barrel_length_m", 0.0))) - tur.position.z)
		mz.transform = Transform3D(Basis.IDENTITY, gun.transform.affine_inverse() * in_turret)
	# kits
	for kit_part: Variant in spec.get("kit_parts", []):
		if no_kit_part(parts.get("Hull_" + hvar, {}), str(kit_part)) or no_kit_part(parts.get("Turret_" + tvar, {}), str(kit_part)):
			continue   # this hull / turret variant deliberately has no model for the part
		var node_name := _find_kit(parts, str(kit_part), hvar, tvar)
		if node_name == "":
			_note(report, "%s: no Kit_ model for part '%s' on hull %s / turret %s" % [tank_id, str(kit_part), hvar, tvar])
			continue
		var kp: Dictionary = parts[node_name]
		var attach := str((kp["extras"] as Dictionary).get("attach", "Hull"))
		var parent: Node3D = tur if attach == "Turret" else hull
		var mi := MeshInstance3D.new()
		mi.name = node_name
		mi.mesh = kp["mesh"]
		mi.transform = kp["transform"]
		parent.add_child(mi)
		(report["kits"] as Array).append(mi)
	return report


# --- helpers --------------------------------------------------------------------------------------------------------

## Variant name of the base part among the nodes starting with [param prefix] (extras `base`); "base" when there are
## no variants of that slot.
static func _base_variant(parts: Dictionary, prefix: String) -> String:
	var names: Array = parts.keys()
	names.sort()
	for n: String in names:
		if n.begins_with(prefix) and bool((parts[n]["extras"] as Dictionary).get("base", false)):
			return str((parts[n]["extras"] as Dictionary).get("variant", "base"))
	return "base"


## Name of the gun part for [param gun_id] on the turret variant [param tvar]: a `Gun_<gun id>_<turret variant>` style node
## (extras `slot` gun, `variant` = the gun id, `turret` = [param tvar]) when there is one, else `Gun_<gun id>`, "" when the
## variants scene has neither.
static func _gun_part(parts: Dictionary, gun_id: String, tvar: String) -> String:
	var names: Array = parts.keys()
	names.sort()
	for n: String in names:
		if n == "Gun_" + gun_id:
			continue
		var ex: Dictionary = parts[n]["extras"]
		if str(ex.get("slot", "")) == "gun" and str(ex.get("variant", "")) == gun_id and str(ex.get("turret", "base")) == tvar:
			return n
	if not parts.has("Gun_" + gun_id):
		return ""
	# the plain part is the fallback for a turret that has no gun of its own, but not on a turret with its own guns when the plain part was
	# posed for another one (the Panther's KwK 42 on the Jagdpanther's mount hangs two metres off it): that is a stand-in case
	var plain_turret := str((parts["Gun_" + gun_id]["extras"] as Dictionary).get("turret", "base"))
	if plain_turret != tvar and _turret_has_guns(parts, tvar):
		return ""
	return "Gun_" + gun_id


## True when some gun part of the variants scene is posed for the turret variant [param tvar] (extras `slot` gun, `turret` = [param tvar]).
static func _turret_has_guns(parts: Dictionary, tvar: String) -> bool:
	for n: String in parts:
		var ex: Dictionary = (parts[n] as Dictionary)["extras"]
		if str(ex.get("slot", "")) == "gun" and str(ex.get("turret", "base")) == tvar:
			return true
	return false


## Name of the `Kit_*` node of model part [param part] that fits the hull / turret variant in use, "" when none.
static func _find_kit(parts: Dictionary, part: String, hvar: String, tvar: String) -> String:
	var names: Array = parts.keys()
	names.sort()
	for n: String in names:
		var ex: Dictionary = parts[n]["extras"]
		if str(ex.get("slot", "")) != "kit" or str(ex.get("variant", "")) != part:
			continue
		var want := tvar if str(ex.get("attach", "Hull")) == "Turret" else hvar
		if str(ex.get("for", "base")) == want:
			return n
	return ""


## The gun node (of the turret variant [param tvar]) whose barrel is the longest not past [param barrel_m]; the shortest
## when all are longer; "" when the turret has none. A barrel past the sim's muzzle would draw the gun longer than it fires.
static func _closest_gun(parts: Dictionary, tvar: String, barrel_m: float) -> String:
	var best := ""
	var best_len := -1.0
	var shortest := ""
	var shortest_len := INF
	var names: Array = parts.keys()
	names.sort()
	for n: String in names:
		var p: Dictionary = parts[n]
		var ex: Dictionary = p["extras"]
		if str(ex.get("slot", "")) != "gun" or str(ex.get("turret", "base")) != tvar or not p.has("muzzle"):
			continue
		var length := -((p["transform"] as Transform3D) * (p["muzzle"] as Transform3D).origin).z
		if length <= barrel_m + 0.001 and length > best_len:
			best = n
			best_len = length
		if length < shortest_len:
			shortest = n
			shortest_len = length
	return best if best != "" else shortest


static func _note(report: Dictionary, msg: String) -> void:
	(report["notes"] as Array).append(msg)
	if not _warned.has(msg):
		_warned[msg] = true
		push_warning("VariantAssembly: " + msg)

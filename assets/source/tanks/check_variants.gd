extends SceneTree
## Contract check of a tank's model variants (ADR 0025), headless:
##   godot --headless --path . --import
##   godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- <tank id> [--proposal <res:// json>]
## Loads the scene of the tank (data/view/models.json `models.<id>.scene`, else res://assets/models/tanks/<id>.glb: a conversion that is
## its own tank, e.g. jagdpanzer_iv / brummbaer -> pz4g.glb or m10 -> m4_75.glb, names the glb of the tank it is built on) and its
## `<scene name>_variants.glb`, assembles every loadout (each built configuration x
## each of its `guns` x each kit of the family's `upgrades.kits` on / off, ADR 0028; Hull_ / Turret_ variants when the
## variants glb has them) the way the view ([VariantAssembly]) does: Hull.mesh from Hull_<variant>, Turret.mesh from
## Turret_<configuration model.turret>, Gun mesh + transform from
## the gun part, Muzzle transform from Muzzle_<gun>, Kit_<model part> nodes (extras `for` matching the hull / turret
## variant) added under their `attach` node. Per combination: node contract (names, parents), Turret origin on the
## data ring, ring-to-muzzle vs the data barrel length (2 cm; the configuration's `shape.muzzle.barrel_length_m`, else
## data/guns/<gun>.json `barrel_length_m`, else the tank's `shape.muzzle`, as the sim composes it), triangle count. One line per
## combination; exit code 1 on any failure.
## The gun part is the node posed for the turret variant in use (`Gun_<gun>_<turret variant>`: extras `slot` gun,
## `variant` the gun id, `turret` that variant), else `Gun_<gun>` (same lookup as [VariantAssembly]).
## A gun part's muzzle is its child `Muzzle_<extras variant>`, else its only `Muzzle_*` child (the importer renames a
## second `Muzzle_<gun id>` to `Muzzle_<gun id>2`; [method VariantAssembly.find_muzzle]). A `Hull_<v>` / `Turret_<v>` part
## with extras `no_kit_parts: [<part>, ...]` has no model for those kit parts by design (a casemate: no turret skirt): not
## a failure, the combo line says "none by design: <parts>".
## Hull / turret variants: the base ones are the Hull_ / Turret_ nodes with extras `base` (no variant nodes: "base").
## A kit selects a hull variant through its data `model.hull`. `--proposal <json>`: the file's `data_proposal`
## ({"guns": {id: {key: value}}, "kits": {id: {...}}}) is merged over the data in memory, to check the data changes
## a model needs before they are made (data/ itself is never written). A `tank` block in the proposal replaces those
## top-level keys of the tank file (e.g. `shape`, `configurations`), or stands in for a tank file that does not exist yet,
## e.g. `-- pz2 --proposal res://assets/source/tanks/specs/pz2_variants.json`.
## `--data <path>`: read the tank data from that file instead of data/tanks/*/<id>.json (a provisional file for a
## model built before its data lands); a proposal's `tank` block still applies on top.
## A configuration's own `shape.turret` keys replace the tank's for its ring check, and the kits in its `exclude_kits` are not
## combined with it (TankConfigs.loadout_problems). (The M10's own turret ring is the tank data of `m10` now.)
## Casemates (data `turret.casemate` true or no `shape.turret`, e.g. stug3): the Turret node is the gun mount, so there
## is no ring to check (its origin, the traverse pivot, is printed instead), and the muzzle is measured forward from
## the HULL CENTRE (the sim puts a casemate's muzzle barrel_length_m straight ahead of the hull centre), with its
## height and lateral offset printed. A configuration with `"casemate": true` in a turreted family is checked this way for that
## configuration only (none ships any more: the Jagdpanzer IV and the Brummbär are casemate tanks of their own, ADR 0026 amendment
## 2026-12-01), against the same barrel precedence as above. A configuration whose `model.hull` / `model.turret` name parts the glb does not have yet,
## or a casemate one with no `model.hull` of its own (it still draws the greybox), is SKIPped (model pending), not failed.

const TOL := 0.02
var failures := 0
var proposal := {}  # data_proposal of --proposal: {"guns": {id: {...}}, "kits": {id: {...}}}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("usage: -- <tank id>")
		quit(2)
		return
	var tank_id: String = args[0]
	var pi := args.find("--proposal")
	if pi >= 0 and pi + 1 < args.size():
		var pf := _json(args[pi + 1])
		proposal = pf.get("data_proposal", {})
		print("CHECK %s: data proposal from %s applied in memory: %s" % [tank_id, args[pi + 1], JSON.stringify(proposal)])
	var data := _tank_data(tank_id)
	var di := args.find("--data")
	if di >= 0 and di + 1 < args.size():
		# a provisional tank data file (absolute or res:// path) for a model whose data/tanks file has not landed yet
		data = _json(args[di + 1])
		print("CHECK %s: tank data from %s (provisional, not data/tanks)" % [tank_id, args[di + 1]])
	if proposal.get("tank") is Dictionary:
		# the proposal's `tank` keys replace the data file's (e.g. the model-measured shape); a stand-in without a file
		if data.is_empty():
			print("CHECK %s: no data/tanks/*/%s.json, using the proposal's data_proposal.tank as a stand-in" % [tank_id, tank_id])
		for k in proposal["tank"]:
			data[k] = proposal["tank"][k]
	if data.is_empty():
		_fail("no data/tanks/*/%s.json" % tank_id)
		quit(1)
		return
	var scene_path := _scene_path(tank_id)
	var variants_path := VariantAssembly.variants_path(scene_path)
	var base_scene: PackedScene = load(scene_path) as PackedScene if ResourceLoader.exists(scene_path) else null
	var var_scene: PackedScene = load(variants_path) as PackedScene if ResourceLoader.exists(variants_path) else null
	if base_scene == null or var_scene == null:
		_fail("cannot load %s / %s (run godot --import first)" % [scene_path, variants_path])
		quit(1)
		return
	var variants: Node = var_scene.instantiate()
	var parts := {}  # node name -> node
	for c in variants.get_children():
		parts[String(c.name)] = c
	var shape: Dictionary = data["shape"]
	var casemate: bool = not shape.has("turret") or (data.get("turret", {}) is Dictionary and bool(data.get("turret", {}).get("casemate", false)))
	var ring_y: float = 0.0 if casemate else float(shape["turret"]["ring_height_m"])
	var pivot: float = 0.0 if casemate else float(shape["turret"]["pivot_offset_m"])
	if casemate:
		print("CHECK %s: casemate (Turret = gun mount, no ring check; muzzle measured from the hull centre)" % tank_id)

	var configs: Array = []  # built configurations: [id, guns, turret variant ("" = base), hull variant ("" = base), casemate, own barrel (-1 = none), own shape.turret keys, exclude_kits]
	for c: Dictionary in TankConfigs.list(data):
		if TankConfigs.is_planned(c):
			continue
		var cm: Dictionary = c.get("model", {}) if c.get("model") is Dictionary else {}
		var cshape: Dictionary = c.get("shape", {}) if c.get("shape") is Dictionary else {}
		var cmuz: Dictionary = cshape.get("muzzle", {}) if cshape.get("muzzle") is Dictionary else {}
		configs.append([String(c["id"]), TankConfigs.gun_ids(c), str(cm.get("turret", "")) if cm.get("turret") is String else "",
			str(cm.get("hull", "")) if cm.get("hull") is String else "", c.get("casemate") is bool and bool(c["casemate"]),
			float(cmuz["barrel_length_m"]) if cmuz.get("barrel_length_m") is float or cmuz.get("barrel_length_m") is int else -1.0,
			cshape.get("turret", {}) if cshape.get("turret") is Dictionary else {},   # [6] the configuration's own shape.turret keys
			Array(c.get("exclude_kits", [])) if c.get("exclude_kits") is Array else []])   # [7] kits it cannot use
	var kits: Array = []  # [kit id, model parts, kit model block]
	for kid in TankConfigs.family_ids(data, "kit"):
		var kd := _with_proposal("kits", kid, _json("res://data/kits/%s.json" % kid))
		kits.append([kid, kd.get("model_parts", []), kd.get("model", {})])
	print("CHECK %s: configurations %s, kits %s, variant nodes %s" % [tank_id, configs.map(func(c): return "%s%s" % [c[0], c[1]]),
		kits.map(func(k): return k[0]), parts.keys()])
	for name in parts:
		var ex := _extras(parts[name])
		if ex.is_empty():
			_fail("%s has no extras (slot / variant / attach)" % name)
	var base_hull := _base_variant(parts, "Hull_")
	var base_turret := _base_variant(parts, "Turret_")
	var lines := 0
	var skipped := 0
	for cfg in configs:
		var tvar: String = cfg[2] if cfg[2] != "" else base_turret
		var chull: String = cfg[3] if cfg[3] != "" else base_hull
		# the configuration's shape.turret keys replace the tank's one by one (TankDef.compose): its own ring height / pivot
		var cfg_ring_y: float = float(cfg[6].get("ring_height_m", ring_y)) if not casemate else ring_y
		var cfg_pivot: float = float(cfg[6].get("pivot_offset_m", pivot)) if not casemate else pivot
		var cfg_casemate: bool = casemate or cfg[4]   # the tank is a casemate, or this configuration is (a turreted family's TD)
		if cfg[4] and not casemate and cfg[3] == "":
			print("SKIP  %-34s casemate configuration with no model.hull of its own (greybox, model pending)" % cfg[0])
			skipped += 1
			continue
		if cfg[3] != "" and cfg[3] != base_hull and not parts.has("Hull_" + cfg[3]):
			print("SKIP  %-34s no Hull_%s in the variants glb (model pending)" % [cfg[0], cfg[3]])
			skipped += 1
			continue
		if cfg_casemate and not casemate:
			print("CHECK %s: configuration %s is a casemate (Turret = gun mount, no ring check; muzzle measured from the hull centre)" % [tank_id, cfg[0]])
		for gun in cfg[1]:
			var gun_name := _gun_part(parts, gun, tvar)
			if gun_name == "" and not parts.has("Turret_" + tvar) and tvar != base_turret:
				# the configuration's gun and turret have no model at all yet: a gap in the art, not a contract failure
				print("SKIP  %-34s no Gun_%s and no Turret_%s in the variants glb (model pending)" % [cfg[0] + " " + gun, gun, tvar])
				skipped += 1
				continue
			if gun_name == "":
				if tvar != base_turret and not parts.has("Turret_" + tvar):
					print("SKIP  %-34s no Turret_%s in the variants glb (model pending)" % [cfg[0] + " " + gun, tvar])
					skipped += 1
				else:
					_fail("%s: no Gun_%s in the variants glb" % [cfg[0], gun])
				continue
			if tvar != base_turret and not parts.has("Turret_" + tvar):
				print("SKIP  %-34s no Turret_%s in the variants glb (model pending)" % [cfg[0] + " " + gun, tvar])
				skipped += 1
				continue
			var gun_node: Node3D = parts[gun_name]
			var gturret := String(_extras(gun_node).get("turret", "base"))
			for mask in range(1 << kits.size()):
				var excluded := false
				for i in kits.size():
					if mask & (1 << i) and cfg[7].has(kits[i][0]):
						excluded = true   # the configuration's exclude_kits: not a loadout of the game
				if excluded:
					continue
				var on: Array = []
				var hvar := chull
				var turret_var := tvar
				for i in kits.size():
					if mask & (1 << i):
						on.append(kits[i])
						if kits[i][2].has("hull"):
							hvar = String(kits[i][2]["hull"])
						if kits[i][2].has("turret"):
							turret_var = String(kits[i][2]["turret"])
				var tank: Node3D = base_scene.instantiate()
				var label := "%s/%s %s" % [cfg[0], gun, "+".join(on.map(func(k): return k[0])) if not on.is_empty() else "no kits"]
				var errs := _assemble(tank, parts, gun, gun_name, turret_var, hvar, on)
				if gturret != turret_var:
					errs.append("%s is posed for turret '%s', the loadout uses '%s'" % [gun_name, gturret, turret_var])
				errs.append_array(_contract(tank, cfg_ring_y, cfg_pivot, gun, cfg_casemate))
				var tris := _tris(tank)
				var mz: Node3D = tank.get_node_or_null("Hull/Turret/Gun/Muzzle")
				var gn: Node3D = tank.get_node_or_null("Hull/Turret/Gun")
				var tn: Node3D = tank.get_node_or_null("Hull/Turret")
				var dist := 0.0
				var extra := ""
				if mz and gn:
					var local := gn.transform * mz.position  # muzzle in the Turret frame (origin = ring pivot)
					dist = -local.z  # forward (glTF -Z) from the ring pivot, gun at rest
					if cfg_casemate and tn:
						var hl := tn.transform * local  # muzzle in the Hull frame (origin = hull centre on the ground)
						dist = -hl.z  # forward from the hull centre
						extra = "  casemate muzzle: height %.3f, lateral %+.3f (right +), pivot (x %+.3f, h %.3f, fwd %.3f)" % [hl.y, hl.x, tn.position.x, tn.position.y, -tn.position.z]
				var gd := _with_proposal("guns", gun, _json("res://data/guns/%s.json" % gun))
				# the sim's precedence (TankDef.compose, B105 / B136): configuration shape.muzzle > gun file > tank shape.muzzle
				var want: float = cfg[5] if cfg[5] > 0.0 else gd.get("barrel_length_m", float(data["shape"]["muzzle"]["barrel_length_m"]))
				if absf(dist - want) > TOL:
					errs.append("muzzle %.3f m from the %s, data barrel_length_m %.3f" % [dist, "hull centre" if cfg_casemate else "ring", want])
				var status := "ok" if errs.is_empty() else "FAIL " + "; ".join(errs)
				if not none_by_design.is_empty():
					status += "  (none by design: %s)" % ", ".join(none_by_design)
				if not errs.is_empty():
					failures += 1
				print("COMBO %-40s hull %-5s turret %-5s tris %6d  muzzle %.3f (data %.3f)  %s%s" % [label, hvar, turret_var, tris, dist, want, status, extra])
				lines += 1
				tank.free()
	variants.free()
	print("CHECK %s: %d combinations, %d failures, %d configurations skipped (no model yet)" % [tank_id, lines, failures, skipped])
	quit(1 if failures > 0 or lines == 0 else 0)


## The model scene of [param tank_id]: `models.<id>.scene` of data/view/models.json, else `res://assets/models/tanks/<id>.glb` (a model
## not listed there yet).
func _scene_path(tank_id: String) -> String:
	var models: Dictionary = _json("res://data/view/models.json").get("models", {})
	if models.get(tank_id) is Dictionary and (models[tank_id] as Dictionary).get("scene") is String:
		return String((models[tank_id] as Dictionary)["scene"])
	return "res://assets/models/tanks/%s.glb" % tank_id


var none_by_design: Array = []   # kit parts the loadout's hull / turret variant has no model for by design (per _assemble)


func _no_kit_part(parts: Dictionary, part_name: String, kit_part: String) -> bool:
	if not parts.has(part_name):
		return false
	var listed: Variant = _extras(parts[part_name]).get("no_kit_parts", [])
	if listed is Array or listed is PackedStringArray:
		for p in listed:
			if String(p) == kit_part:
				return true
	return false


func _assemble(tank: Node3D, parts: Dictionary, gun: String, gun_name: String, tvar: String, hvar: String, on: Array) -> Array:
	var errs: Array = []
	none_by_design = []
	var hull: MeshInstance3D = tank.get_node_or_null("Hull")
	var tur: MeshInstance3D = tank.get_node_or_null("Hull/Turret")
	var g: MeshInstance3D = tank.get_node_or_null("Hull/Turret/Gun")
	var mz: Node3D = tank.get_node_or_null("Hull/Turret/Gun/Muzzle")
	if hull == null or tur == null or g == null or mz == null:
		return ["base glb lacks Hull/Turret/Gun/Muzzle"]
	if parts.has("Hull_" + hvar):
		hull.mesh = parts["Hull_" + hvar].mesh
		if not parts["Hull_" + hvar].transform.is_equal_approx(Transform3D.IDENTITY):
			errs.append("Hull_%s is not at the Hull frame origin" % hvar)
	elif hvar != "base":
		errs.append("no Hull_%s" % hvar)
	if parts.has("Turret_" + tvar):
		tur.mesh = parts["Turret_" + tvar].mesh
		tur.transform = parts["Turret_" + tvar].transform
	elif tvar != "base":
		errs.append("no Turret_%s" % tvar)
	var gv: MeshInstance3D = parts[gun_name]
	g.mesh = gv.mesh
	g.transform = gv.transform
	var mv: Node3D = VariantAssembly.find_muzzle(gv, String(_extras(gv).get("variant", gun)))
	if mv == null:
		errs.append("%s has no Muzzle_%s" % [gun_name, gun])
	else:
		mz.transform = mv.transform
	for k in on:
		for mp in k[1]:
			var found := false
			if _no_kit_part(parts, "Hull_" + hvar, String(mp)) or _no_kit_part(parts, "Turret_" + tvar, String(mp)):
				none_by_design.append("%s/%s" % [k[0], mp])
				continue
			for name in parts:
				var ex := _extras(parts[name])
				if String(ex.get("slot", "")) != "kit" or String(ex.get("variant", "")) != String(mp):
					continue
				var att := String(ex.get("attach", ""))
				var want := hvar if att == "Hull" else tvar
				if String(ex.get("for", "base")) != want:
					continue
				var parent: Node = hull if att == "Hull" else (tur if att == "Turret" else null)
				if parent == null:
					errs.append("%s: attach %s unknown" % [name, att])
					continue
				var dup: Node3D = parts[name].duplicate()
				parent.add_child(dup)
				found = true
			if not found:
				errs.append("kit %s: no Kit_ node for model part %s" % [k[0], mp])
	return errs


func _contract(tank: Node3D, ring_y: float, pivot: float, gun: String, casemate := false) -> Array:
	var errs: Array = []
	var want := {"Hull": tank, "Hull/Turret": "Hull", "Hull/Turret/Gun": "Hull/Turret", "Hull/Turret/Gun/Muzzle": "Hull/Turret/Gun",
		"Hull/TrackL": "Hull", "Hull/TrackR": "Hull", "Hull/WheelsL": "Hull", "Hull/WheelsR": "Hull"}
	for path in want:
		var n := tank.get_node_or_null(path)
		if n == null:
			errs.append("missing " + path)
			continue
		var p = want[path]
		var expected: Node = p if p is Node else tank.get_node_or_null(p)
		if n.get_parent() != expected:
			errs.append("%s has the wrong parent" % path)
	var tur: Node3D = tank.get_node_or_null("Hull/Turret")
	if tur and not casemate:
		if absf(tur.position.y - ring_y) > TOL or absf(-tur.position.z - pivot) > TOL:
			errs.append("Turret origin (%.3f, %.3f) not on the data ring (h %.3f, pivot %.3f)" % [tur.position.y, -tur.position.z, ring_y, pivot])
	return errs


## The gun part of [param gun] for turret variant [param tvar]: `Gun_<gun>_<variant>` style node posed for it, else
## `Gun_<gun>`, "" when neither exists (the lookup of [VariantAssembly]).
func _gun_part(parts: Dictionary, gun: String, tvar: String) -> String:
	var names: Array = parts.keys()
	names.sort()
	for n in names:
		if n == "Gun_" + gun:
			continue
		var ex := _extras(parts[n])
		if String(ex.get("slot", "")) == "gun" and String(ex.get("variant", "")) == gun and String(ex.get("turret", "base")) == tvar:
			return n
	return "Gun_" + gun if parts.has("Gun_" + gun) else ""


func _base_variant(parts: Dictionary, prefix: String) -> String:
	for name in parts:
		if String(name).begins_with(prefix) and bool(_extras(parts[name]).get("base", false)):
			return String(_extras(parts[name]).get("variant", "base"))
	return "base"


func _with_proposal(kind: String, id: String, d: Dictionary) -> Dictionary:
	var patch: Dictionary = proposal.get(kind, {}).get(id, {})
	for k in patch:
		d[k] = patch[k]
	return d


func _tris(n: Node) -> int:
	var t := 0
	if n is MeshInstance3D and n.mesh:
		var m: Mesh = n.mesh
		for s in m.get_surface_count():
			var arr := m.surface_get_arrays(s)
			var idx = arr[Mesh.ARRAY_INDEX]
			t += (idx.size() if idx != null and idx.size() > 0 else arr[Mesh.ARRAY_VERTEX].size()) / 3
	for c in n.get_children():
		t += _tris(c)
	return t


func _extras(n: Node) -> Dictionary:
	return n.get_meta("extras", {}) if n.has_meta("extras") else {}


func _tank_data(tank_id: String) -> Dictionary:
	var d := DirAccess.open("res://data/tanks")
	if d == null:
		return {}
	for nation in d.get_directories():
		var p := "res://data/tanks/%s/%s.json" % [nation, tank_id]
		if FileAccess.file_exists(p):
			return _json(p)
	return {}


func _json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var v = JSON.parse_string(f.get_as_text())
	return v if v is Dictionary else {}


func _fail(msg: String) -> void:
	failures += 1
	print("FAIL " + msg)

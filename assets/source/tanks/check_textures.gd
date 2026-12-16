extends SceneTree
## Baked-texture contract check of a tank's models (ADR 0035 follow-up: per-tank albedo / normal / ORM on a unique UV atlas),
## headless:
##   godot --headless --path . --import
##   godot --headless --path . --script res://assets/source/tanks/check_textures.gd -- <tank id> [<tank id> ...]
## Per tank id <id>, for res://assets/models/tanks/<id>.glb and <id>_variants.glb (imported, so the .import mapping of the
## materials is what is checked):
##  - every body surface (all meshes but the track ones: node names starting with "Track") has the EXTERNAL material
##    res://assets/textures/tanks/<id>/<id>_body.tres (not an embedded copy named <id>_body), a UV channel with all UVs in
##    0..1 (a unique atlas does not tile), tangents (the normal map needs them: glb import meshes/ensure_tangents);
##    UV2 (the old palette UV) is only reported;
##  - the tracks keep res://assets/textures/tanks/tank_track.tres and a UV channel;
##  - <id>_body.tres and <id>_body_camo.tres load and use the baked shader (tank_baked.gdshader);
##  - the textures <id>_albedo.png, <id>_albedo_camo.png, <id>_normal.png, <id>_orm.png exist and are imported as VRAM
##    compressed (compress/mode 2) with mipmaps, the normal map flagged as a normal map (compress/normal_map 1), none
##    larger than 2048 px; prints each one's size and VRAM (the .ctex size = compressed data + all mips; a texture that is
##    not VRAM compressed is counted as RGBA8 + mips);
##  - the assembled tank like the game builds it (every built configuration x its guns, without and with each kit:
##    TankDef.compose + VariantAssembly.assemble): all body surfaces keep the body material, and the number of mesh
##    surfaces (= draw calls of the main pass; the shadow pass draws them again) is printed, min / max over the loadouts.
## The detail texture (tank_detail.png, shared by every tank) is not counted. Exit code 1 on any failure.
## Garage-only models (`gx_*` ids with no data/tanks file and no data/view/models.json entry; the modular garage's game-design
## models): the same checks, except that a missing `<id>_variants.glb` is only noted (a casemate tank has none) and the assembled
## loadout check is skipped (no tank data). A real tank still fails without its variants glb.

const BODY_DIR := "res://assets/textures/tanks/"
const TRACK_MAT := "res://assets/textures/tanks/tank_track.tres"
const BAKED_SHADER := "res://assets/textures/tanks/tank_baked.gdshader"
const MAX_TEX_PX := 2048
const UV_EPS := 0.001

var failures := 0


func _initialize() -> void:
	var ids := OS.get_cmdline_user_args()
	if ids.is_empty():
		push_error("usage: -- <tank id> [<tank id> ...]")
		quit(2)
		return
	var db := DataDB.new()
	var errors := db.load_dir("res://data")
	if not errors.is_empty():
		push_error("data problems: %s" % [errors])
		quit(2)
		return
	for id in ids:
		_check_tank(db, id)
	print("check_textures: %d failure(s)" % failures)
	quit(1 if failures > 0 else 0)


func _fail(msg: String) -> void:
	failures += 1
	print("FAIL  " + msg)


func _check_tank(db: DataDB, id: String) -> void:
	print("== %s" % id)
	var body_path := "%s%s/%s_body.tres" % [BODY_DIR, id, id]
	var camo_path := "%s%s/%s_body_camo.tres" % [BODY_DIR, id, id]
	for p in [body_path, camo_path]:
		var m := load(p) as ShaderMaterial if ResourceLoader.exists(p) else null
		if m == null:
			_fail("%s: does not load as a ShaderMaterial (missing file or missing textures it points to)" % p)
		elif m.shader == null or m.shader.resource_path != BAKED_SHADER:
			_fail("%s: not on %s" % [p, BAKED_SHADER])
	var vram := _check_textures(id)
	var base_path := "res://assets/models/tanks/%s.glb" % id
	var var_path := "res://assets/models/tanks/%s_variants.glb" % id
	var base_scene: PackedScene = load(base_path) as PackedScene if ResourceLoader.exists(base_path) else null
	var var_scene: PackedScene = load(var_path) as PackedScene if ResourceLoader.exists(var_path) else null
	# A garage-only model (gx_*, no data/tanks file, no entry in data/view/models.json) may have no variants glb (a casemate
	# tank, a one-gun hull): that is not a failure. Every other id keeps both files mandatory.
	var garage_only := _is_garage_only(db, id)
	if base_scene == null or (var_scene == null and not garage_only):
		_fail("cannot load %s.glb / %s_variants.glb (run godot --import first)" % [id, id])
		return
	var base := base_scene.instantiate()
	print("  %s.glb" % id)
	_check_meshes(base, id, body_path, false)
	base.free()
	if var_scene != null:
		var variants := var_scene.instantiate()
		print("  %s_variants.glb" % id)
		_check_meshes(variants, id, body_path, false)
		variants.free()
	else:
		print("  (garage-only model without %s_variants.glb: variants check skipped)" % id)
	_check_assembled(db, id, body_path, base_scene)
	print("  texture VRAM of one %s: %.2f MB (albedo + normal + ORM) / with the camo albedo %.2f MB" % [id, vram[0] / 1048576.0, vram[1] / 1048576.0])


## A garage-only model: a `gx_*` id (design/specs/modular_garage.md) that has neither a data/tanks file nor an entry in
## data/view/models.json. Only this relaxes the "_variants.glb must exist" check; every texture / mesh check stays.
func _is_garage_only(db: DataDB, id: String) -> bool:
	if not id.begins_with("gx_") or db.has_tank(id):
		return false
	return not (db.view("models").get("models", {}) as Dictionary).has(id)


## Walks [param root]; checks every mesh surface. [param quiet]: no per-mesh lines (the assembled check). Returns the number
## of mesh surfaces seen.
func _check_meshes(root: Node, id: String, body_path: String, quiet: bool) -> int:
	var surfaces := 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var track := String(mi.name).begins_with("Track")
		for s in mi.mesh.get_surface_count():
			surfaces += 1
			var mat := mi.get_active_material(s)
			var arrays := mi.mesh.surface_get_arrays(s)
			var problems: Array[String] = []
			var want := TRACK_MAT if track else body_path
			if mat == null:
				problems.append("no material (want %s)" % want)
			elif mat.resource_path != want:
				problems.append("material '%s' at '%s', want the external %s" % [mat.resource_name, mat.resource_path, want])
			var uv: Variant = arrays[Mesh.ARRAY_TEX_UV]
			if uv == null or (uv as PackedVector2Array).is_empty():
				problems.append("no UV")
			elif not track:
				var lo := Vector2(INF, INF)
				var hi := Vector2(-INF, -INF)
				for p in (uv as PackedVector2Array):
					lo = lo.min(p)
					hi = hi.max(p)
				if lo.x < -UV_EPS or lo.y < -UV_EPS or hi.x > 1.0 + UV_EPS or hi.y > 1.0 + UV_EPS:
					problems.append("UV outside 0..1 (%s .. %s): not an atlas" % [lo, hi])
			if not track:
				var tan: Variant = arrays[Mesh.ARRAY_TANGENT]
				if tan == null or (tan as PackedFloat32Array).is_empty():
					problems.append("no tangents")
			for pr in problems:
				_fail("%s surface %d: %s" % [mi.name, s, pr])
			if not quiet:
				var uv2: Variant = arrays[Mesh.ARRAY_TEX_UV2]
				print("    %-22s s%d %-5s %-34s UV2 %s%s" % [mi.name, s, "track" if track else "body",
					mat.resource_path.get_file() if mat != null else "-", "yes" if uv2 != null and not (uv2 as PackedVector2Array).is_empty() else "no",
					""])
	return surfaces


## The four textures of [param id]: existence, import settings, size. Returns [VRAM bytes without the camo albedo, with it].
func _check_textures(id: String) -> Array[float]:
	var sum := 0.0
	var camo := 0.0
	for kind in ["albedo", "albedo_camo", "normal", "orm"]:
		var path := "%s%s/%s_%s.png" % [BODY_DIR, id, id, kind]
		if not FileAccess.file_exists(path):
			_fail("%s: missing" % path)
			continue
		var cf := ConfigFile.new()
		if cf.load(path + ".import") != OK:
			_fail("%s: no .import file (run godot --import)" % path)
			continue
		var mode := int(cf.get_value("params", "compress/mode", 0))
		var mips := bool(cf.get_value("params", "mipmaps/generate", false))
		var nmap := int(cf.get_value("params", "compress/normal_map", 0))
		if mode != 2:
			_fail("%s: compress/mode %d, want 2 (VRAM compressed)" % [path, mode])
		if not mips:
			_fail("%s: mipmaps/generate is off" % path)
		if kind == "normal" and nmap != 1:
			_fail("%s: compress/normal_map %d, want 1 (enabled)" % [path, nmap])
		var tex := load(path) as Texture2D
		if tex == null:
			_fail("%s: does not load" % path)
			continue
		var w := tex.get_width()
		var h := tex.get_height()
		if w > MAX_TEX_PX or h > MAX_TEX_PX:
			_fail("%s: %dx%d is larger than %d px" % [path, w, h, MAX_TEX_PX])
		var bytes := float(w * h * 4) * 4.0 / 3.0   # RGBA8 + mips: the estimate for a texture that is not VRAM compressed
		var how := "RGBA8 estimate"
		var ctex := ""   # a VRAM texture is imported per format (path.bptc / path.s3tc / ...): the desktop GPU takes BPTC first
		for key in ["path.bptc", "path.s3tc", "path"]:
			if cf.has_section_key("remap", key):
				ctex = String(cf.get_value("remap", key))
				break
		if mode == 2 and ctex != "" and FileAccess.file_exists(ctex):
			bytes = float(FileAccess.get_file_as_bytes(ctex).size())
			how = ".ctex size"
		print("  %-16s %4dx%-4d mips %-5s mode %d  %6.2f MB (%s)" % [kind, w, h, str(mips), mode, bytes / 1048576.0, how])
		if kind == "albedo_camo":
			camo = bytes
		else:
			sum += bytes
	return [sum, sum + camo]


func _check_assembled(db: DataDB, id: String, body_path: String, base_scene: PackedScene) -> void:
	if not db.has_tank(id):
		print("  (no data/tanks/*/%s.json: assembled check skipped)" % id)
		return
	var t := db.tank(id)
	var rules := SimRules.from_dicts(db.rules("sim"), db.rules("armour"))
	var parts := VariantAssembly.load_parts(VariantAssembly.variants_path("res://assets/models/tanks/%s.glb" % id))
	var kits: Array = [""]
	kits.append_array(Array(TankConfigs.family_ids(t, "kit")))
	var lo := 1 << 30
	var hi := 0
	var worst := ""
	var count := 0
	var failed_before := failures
	for cfg: Dictionary in TankConfigs.list(t):
		if TankConfigs.is_planned(cfg):
			continue
		for gun in TankConfigs.gun_ids(cfg):
			for kit: String in kits:
				var loadout := {"configuration": str(cfg["id"]), "gun": gun}
				if kit != "":
					loadout["kit"] = kit
				if not TankConfigs.loadout_problems(t, loadout).is_empty():
					continue
				var def := TankDef.compose(db, id, loadout, rules)
				var root := base_scene.instantiate()
				VariantAssembly.assemble(root, parts, VariantAssembly.spec_of(def))
				var surfaces := _check_meshes(root, id, body_path, true)
				root.free()
				count += 1
				if surfaces < lo:
					lo = surfaces
				if surfaces > hi:
					hi = surfaces
					worst = "%s/%s kit '%s'" % [loadout["configuration"], gun, kit]
				if failures > failed_before:   # one loadout's problems are enough to read; do not print thousands of lines
					print("  (stopping the assembled check at %s/%s kit '%s')" % [loadout["configuration"], gun, kit])
					return
	print("  assembled tanks: %d loadouts, mesh surfaces (draw calls) per tank %d .. %d (most: %s)" % [count, lo, hi, worst])

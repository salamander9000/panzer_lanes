extends SceneTree
## Seam check for the modular garage (game/garage/garage_fit.gd): builds ~10 sample tanks with the fit off ("before") and on ("after"), renders them as
## orthographic side views (the whole tank, and a close-up on the gun seat) and a 3/4 view (one compare PNG per sample), composes a numbered before / after
## sheet, and writes a CSV report of every combination of the data (`data/view/garage_playground.json`, rules from `data/garage/playground.json`).
## Run through tools/garage_side_views.sh (Xvfb :99, software Vulkan; a few minutes). Options after `--`:
##   --out=<dir>      output folder (default /data/panzer_lanes/review/garage_seams)
##   --csv-only       only the CSV (no rendering; works headless)
##   --no-csv         only the images
##   --tier=<n>       only the builds in which some part (hull, turret, gun, or the casemate's hull) is of tier n, incl. the mixed older / newer
##                    rows and the casemates, so the sheet and the CSV of a new tier stay small (e.g. `--tier=4`); the old free mix and the fixed
##                    "tiny turret" / "free mix" samples are left out. Without it: every combination, as before.

const C = preload("res://tests/unit/garage_seam_combos.gd")

const CELL: Vector2i = Vector2i(640, 360)
const RENDER_SIZE: Vector2i = Vector2i(960, 540)
const CAP_M: float = 0.8

var _out: String = "/data/panzer_lanes/review/garage_seams"
var _csv_only: bool = false
var _no_csv: bool = false
## Only the builds with a part of this tier (-1 = all).
var _tier: int = -1
var _art: GarageArt
var _view: SubViewport
var _holder: Node3D
var _cam: Camera3D
var _rows: Array[Dictionary] = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a == "--csv-only":
			_csv_only = true
		elif a == "--no-csv":
			_no_csv = true
		elif a.begins_with("--tier="):
			var v := a.substr(7)
			if not v.is_valid_int() or int(v) < 0:
				push_error("garage_side_views: --tier needs a whole number (0-5), got '%s'" % v)
				quit(2)
				return
			_tier = int(v)
	_art = GarageArt.new()
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	if not _no_csv:
		_collect_rows()
		_write_csv()
	if not _csv_only:
		await _render_all()
	quit(0)


# --- the combinations ---------------------------------------------------------------------------------------------------

## One build of a kind: `{kind: "art", faction, build}` (through GarageArt) or `{kind: "free", hull, turret, gun}` (the old free-mix demo).
func _make(spec: Dictionary) -> Node3D:
	if str(spec["kind"]) == "free":
		return GarageBuilder.build(str(spec["hull"]), str(spec["turret"]), str(spec["gun"]))
	return _art.build(str(spec["faction"]), spec["build"])


## Builds [param spec] with the fit off then on: `{before: {seams}, after: {seams, fit}}`.
func _measure(spec: Dictionary) -> Dictionary:
	var out := {}
	for on: bool in [false, true]:
		GarageFit.enabled = on
		var tank := _make(spec)
		if tank == null:
			GarageFit.enabled = true
			return {}
		var s := C.seams(tank, CAP_M)
		if on:
			s["fit"] = tank.get_meta("garage_fit")
		out["after" if on else "before"] = s
		tank.free()
	GarageFit.enabled = true
	return out


func _collect_rows() -> void:
	var rules := C.incompatible()
	for f: String in C.FACTIONS:
		var hulls := C.parts(_art, f, "hull")
		var turrets := C.parts(_art, f, "turret")
		var guns := C.parts(_art, f, "gun")
		var mid := {"family": "medium", "tier": 3 if f == "axis" else 2}
		for t in turrets:
			for h in hulls:
				if not _wanted([h, t]):
					continue
				_add_row("turret on hull", f, "hull=%s turret=%s" % [h["art_id"], t["art_id"]],
					{"kind": "art", "faction": f, "build": C.build_dict(h, t, {"family": "light", "tier": 0})})
			for g in guns:
				if C.turret_gun_ok(rules, t, g) and _wanted([t, g]):
					_add_row("gun on turret", f, "turret=%s gun=%s" % [t["art_id"], g["art_id"]],
						{"kind": "art", "faction": f, "build": C.build_dict(mid, t, g)})
		for c in C.casemates(_art, f):
			for g in guns:
				if C.casemate_gun_ok(rules, g) and _wanted([c, g]):
					var hl := {"family": c["family"], "tier": c["tier"]}
					_add_row("casemate", f, "%s gun=%s" % [c["art_id"], g["art_id"]],
						{"kind": "art", "faction": f, "build": C.build_dict(hl, {"family": "light", "tier": 0}, g, true)})
	# the old free mix (garage.gd): every hull / turret / gun role of both factions (no tiers: not part of a --tier run)
	for f: String in GarageScene.FACTIONS:
		if _tier >= 0:
			break
		var ids: Array[String] = []
		for role: String in GarageScene.ROLES:
			ids.append(str((GarageScene.FACTIONS[f] as Dictionary)[role]))
		for h in ids:
			for t in ids:
				for g in ids:
					_add_row("free mix", f, "hull=%s turret=%s gun=%s" % [h, t, g], {"kind": "free", "hull": h, "turret": t, "gun": g})


## True when no `--tier` is set or some of [param parts] (items of [method garage_seam_combos.parts] / `casemates`) is of that tier.
func _wanted(parts: Array) -> bool:
	if _tier < 0:
		return true
	for p: Dictionary in parts:
		if _tier in (p.get("tiers", [p["tier"]]) as Array):
			return true
	return false


func _add_row(category: String, faction: String, name: String, spec: Dictionary) -> void:
	var m := _measure(spec)
	if m.is_empty():
		return
	_rows.append({"category": category, "faction": faction, "name": name, "spec": spec, "m": m})


func _cm(m: float) -> String:
	return "%.1f" % (m * 100.0)


func _write_csv() -> void:
	var path := _out.path_join("seams_report.csv")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("cannot write " + path)
		return
	f.store_line("category,faction,combo,upper_hull_gap_before_cm,upper_hull_gap_after_cm,gun_gap_before_cm,gun_gap_after_cm,"
		+ "mantlet_overhang_before_cm,mantlet_overhang_after_cm,turret_drop_m,gun_slide_m,mantlet_k,mantlet_floored,gun_burial_m,fallbacks,capped")
	for r in _rows:
		var b: Dictionary = r["m"]["before"]
		var a: Dictionary = r["m"]["after"]
		var fit: Dictionary = a["fit"]
		var ob := "" if is_inf(float(b["mantlet_over"])) else _cm(float(b["mantlet_over"]))
		var oa := "" if is_inf(float(a["mantlet_over"])) else _cm(float(a["mantlet_over"]))
		f.store_line("%s,%s,%s,%s,%s,%s,%s,%s,%s,%.3f,%.3f,%.2f,%s,%.2f,%s,%s" % [r["category"], r["faction"], r["name"],
			_cm(b["upper_hull"]), _cm(a["upper_hull"]), _cm(b["gun_upper"]), _cm(a["gun_upper"]), ob, oa,
			float(fit["drop"]), float(fit["slide"]), float(fit["mantlet_k"]), str(fit["mantlet_floored"]), float(fit["burial"]),
			";".join(fit["fallbacks"]), ";".join(fit["capped"])])
	f.close()
	print("garage_side_views: wrote %s (%d rows)" % [path, _rows.size()])


# --- samples ------------------------------------------------------------------------------------------------------------

## The row of [param category] (names starting with [param prefix]) with the biggest [param key] gap before the fit, ties by how far the fit had to move.
func _worst(category: String, key: String, faction: String = "", prefix: String = "") -> Dictionary:
	var best := {}
	var best_v := -INF
	for r in _rows:
		if r["category"] != category or (faction != "" and r["faction"] != faction) or not str(r["name"]).begins_with(prefix):
			continue
		var fit: Dictionary = r["m"]["after"]["fit"]
		var v: float = float(r["m"]["before"][key]) + 0.01 * (float(fit["drop"]) + float(fit["slide"]))
		if v > best_v:
			best_v = v
			best = r
	return best


func _mantlet_worst(faction: String) -> Dictionary:
	var best := {}
	var best_v := -INF
	for r in _rows:
		if r["category"] != "gun on turret" or r["faction"] != faction:
			continue
		var v: float = r["m"]["before"]["mantlet_over"]
		if v > best_v:
			best_v = v
			best = r
	return best


func _find(category: String, faction: String, needle: String) -> Dictionary:
	for r in _rows:
		if r["category"] == category and r["faction"] == faction and needle in str(r["name"]):
			return r
	return {}


## The samples: `{title, spec, m}`. The worst gaps of the report, the B383 mantlets, a real casemate, a wedge, an Allied olive build, a tiny turret on a heavy hull.
func _samples() -> Array[Dictionary]:
	var picks: Array[Dictionary] = []
	var seen := {}
	var add := func(title: String, r: Dictionary) -> void:
		if r.is_empty() or seen.has(r["name"] + r["category"]):
			return
		seen[r["name"] + r["category"]] = true
		picks.append({"title": "%s: %s %s" % [title, r["faction"], r["name"]], "spec": r["spec"], "m": r["m"]})
	add.call("worst gun gap", _worst("gun on turret", "gun_upper", "axis"))
	add.call("worst gun gap, Allied olive", _worst("gun on turret", "gun_upper", "allies"))
	add.call("worst turret gap (wedge on the hull)", _worst("casemate", "upper_hull", "", "wedge"))
	add.call("worst turret gap (turret on the hull)", _worst("turret on hull", "upper_hull"))
	add.call("B383 mantlet", _mantlet_worst("axis"))
	add.call("B383 mantlet, Allies", _mantlet_worst("allies"))
	add.call("real casemate", _worst("casemate", "gun_upper", "axis", "casemate"))
	add.call("wedge proxy", _worst("casemate", "gun_upper", "axis", "wedge"))
	add.call("wedge proxy, Allied olive", _worst("casemate", "gun_upper", "allies", "wedge"))
	if _tier >= 0:
		return picks   # the fixed samples below are not about a tier
	var tiny := {"kind": "art", "faction": "axis", "build": C.build_dict({"family": "heavy", "tier": 3}, {"family": "light", "tier": 0}, {"family": "light", "tier": 0})}
	picks.append({"title": "tiny turret on a heavy hull (size contrast stays): axis Tiger hull, Pz II turret + gun", "spec": tiny, "m": _measure(tiny)})
	var free := {"kind": "free", "hull": "pz2", "turret": "pz2", "gun": "tiger1"}
	picks.append({"title": "B383 free mix: Pz II hull + turret, Tiger gun", "spec": free, "m": _measure(free)})
	return picks


# --- rendering ----------------------------------------------------------------------------------------------------------

func _render_all() -> void:
	_view = SubViewport.new()
	_view.size = RENDER_SIZE
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_2X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	_holder = Node3D.new()
	_view.add_child(_holder)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.65, 0.68)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.87, 0.9)
	env.ambient_light_energy = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	_view.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.2
	_view.add_child(sun)
	sun.look_at_from_position(Vector3(14, 22, 10), Vector3.ZERO)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.near = 0.1
	_cam.far = 200.0
	_view.add_child(_cam)
	_cam.current = true
	var samples := _samples() if not _rows.is_empty() else _samples_without_report()
	if samples.is_empty():
		print("garage_side_views: no build to show (tier filter %d)" % _tier)
		return
	var sheet_rows: Array[Dictionary] = []
	var idx := 0
	for s in samples:
		idx += 1
		var tag := "%02d" % idx
		var m: Dictionary = s["m"]
		if m.is_empty():
			continue
		var imgs := {}
		for state: String in ["before", "after"]:
			GarageFit.enabled = state == "after"
			var tank := _make(s["spec"])
			GarageFit.enabled = true
			_holder.add_child(tank)
			var box := _tank_box(tank)
			var upper := C.upper_of(tank)
			var focus := GarageFit.relative_transform(C.node(tank, "Gun") as Node3D, tank).origin
			imgs[state + "_side"] = await _shot(box.get_center(), Vector3(40.0, 0.0, 0.0), maxf(box.size.y * 1.25, maxf(box.size.x * 0.5 * 0.75 + 0.5, box.size.z / 1.78 * 1.12)))
			imgs[state + "_zoom"] = await _shot(focus + Vector3(0.0, -0.3, -0.3), Vector3(40.0, 0.0, 0.0), 2.4)
			imgs[state + "_3q"] = await _shot(box.get_center(), Vector3(26.0, 17.0, -30.0), maxf(box.size.z * 0.75, 5.0))
			tank.queue_free()
			await process_frame
		var slug := "".join(Array(str(s["title"]).to_lower().split("")).map(func(c: String) -> String: return c if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") else "_")).substr(0, 48)
		_save_compare(imgs, _out.path_join("%s_%s.png" % [tag, slug]))
		var b: Dictionary = m["before"]
		var a: Dictionary = m["after"]
		var fit: Dictionary = a["fit"]
		sheet_rows.append({"title": "%s  %s" % [tag, s["title"]], "imgs": imgs,
			"detail": "gun gap %s -> %s cm   turret gap %s -> %s cm   drop %.1f cm   slide %.1f cm   mantlet k %.2f%s   mantlet overhang %s -> %s cm   %s" % [
				_cm(b["gun_upper"]), _cm(a["gun_upper"]), _cm(b["upper_hull"]), _cm(a["upper_hull"]), float(fit["drop"]) * 100.0,
				float(fit["slide"]) * 100.0, float(fit["mantlet_k"]), " (floored)" if fit["mantlet_floored"] else "",
				"-" if is_inf(float(b["mantlet_over"])) else _cm(b["mantlet_over"]), "-" if is_inf(float(a["mantlet_over"])) else _cm(a["mantlet_over"]),
				"fallbacks: " + ",".join(fit["fallbacks"]) if not (fit["fallbacks"] as Array).is_empty() else ""]})
	await _compose_sheet(sheet_rows)


func _samples_without_report() -> Array[Dictionary]:
	_collect_rows()
	return _samples()


func _tank_box(tank: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for n in tank.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var b := GarageFit.relative_transform(mi, tank) * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


## One picture of the tank in the holder: camera at [param target] + [param offset] looking at [param target], orthographic height [param size].
func _shot(target: Vector3, offset: Vector3, size: float) -> Image:
	_cam.size = size
	_cam.look_at_from_position(target + offset, target, Vector3.UP)
	for i in 2:
		await process_frame
	await RenderingServer.frame_post_draw
	return _view.get_texture().get_image()


## One PNG per sample: 3 rows (side view, close-up, 3/4 view), before on the left, after on the right.
func _save_compare(imgs: Dictionary, path: String) -> void:
	var w := (imgs["before_side"] as Image).get_width()
	var h := (imgs["before_side"] as Image).get_height()
	var img := Image.create(w * 2 + 8, h * 3 + 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.1, 0.1, 0.1))
	var row := 0
	for view: String in ["side", "zoom", "3q"]:
		for col in 2:
			var src: Image = imgs[("before_" if col == 0 else "after_") + view]
			src.convert(Image.FORMAT_RGBA8)
			img.blit_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), Vector2i(col * (w + 8), row * (h + 8)))
		row += 1
	img.save_png(path)


## The sheet: one row per sample: title + numbers, then side before | side after | close-up before | close-up after.
func _compose_sheet(rows: Array[Dictionary]) -> void:
	var row_h := CELL.y + 56
	var sheet := SubViewport.new()
	sheet.size = Vector2i(CELL.x * 4 + 50, row_h * rows.size() + 20)
	sheet.disable_3d = true
	sheet.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sheet)
	var bg := ColorRect.new()
	bg.color = Color(0.13, 0.14, 0.16)
	bg.size = Vector2(sheet.size)
	sheet.add_child(bg)
	var y := 10
	for r in rows:
		var title := Label.new()
		title.text = str(r["title"])
		title.position = Vector2(10, y)
		title.add_theme_font_size_override("font_size", 22)
		title.add_theme_color_override("font_color", Color(1, 0.85, 0.35))
		sheet.add_child(title)
		var detail := Label.new()
		detail.text = str(r["detail"])
		detail.position = Vector2(10, y + 26)
		detail.add_theme_font_size_override("font_size", 17)
		sheet.add_child(detail)
		var imgs: Dictionary = r["imgs"]
		var x := 10
		for k: String in ["before_side", "after_side", "before_zoom", "after_zoom"]:
			var img: Image = (imgs[k] as Image).duplicate()
			img.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
			var tr := TextureRect.new()
			tr.texture = ImageTexture.create_from_image(img)
			tr.position = Vector2(x, y + 52)
			sheet.add_child(tr)
			var tag := Label.new()
			tag.text = k.replace("_", " ")
			tag.position = Vector2(x + 6, y + 54)
			tag.add_theme_font_size_override("font_size", 16)
			tag.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			sheet.add_child(tag)
			x += CELL.x + 10
		y += row_h
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var out := _out.path_join("00_before_after_sheet.png")
	sheet.get_texture().get_image().save_png(out)
	print("garage_side_views: wrote ", out)

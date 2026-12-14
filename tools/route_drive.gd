extends SceneTree
## Route-drive validation CLI (see tools/route_drive_lib.gd for the rules): drives big hulls along routes of a map and prints a pass / fail table.
## Run: `tools/route_drive.sh --map lanes_03 --routes design/proposals/maps/lanes_03.plan.json [--png]` (headless).
## Options (after `--`): `--data DIR` (res://data; any data dir, e.g. a scratch copy under out/ holding the OLD map) `--map ID` `--routes FILE` (a JSON list of
## `{id, kind, points: [[x, z], ...], width_m}` or an object with `drive_routes`) `--endpoints-only` (plan a path between the first and last point per hull)
## `--only id,id` (routes) `--cases fwd,rev,back,long,off+,off-,pass` `--out PREFIX` (writes PREFIX.json and PREFIX.txt; default out/route_drive/<map>) `--wide ID --long ID`
## (override the hull picks) `--baseline RESULT.json` (the original case set of an earlier run: counted first as "X/N pass", extras and baseline cases that were not run now
## listed separately; a missing baseline case is never a pass). A route with `"pass": false` is a designed single-track lane: run in full, listed in its own section, its
## failures counted. Exit code 1 when a case fails (the table says which), 2 on a usage / data problem.

const Lib := preload("res://tools/route_drive_lib.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var data := "res://data"
	var map_id := ""
	var routes_file := ""
	var endpoints := false
	var only: PackedStringArray = []
	var cases: Array = []
	var out := ""
	var hulls: Dictionary = {}
	var baseline_file := ""
	var i := 0
	while i < args.size():
		var a := args[i]
		match a:
			"--data":
				i += 1
				data = args[i]
			"--map":
				i += 1
				map_id = args[i]
			"--routes":
				i += 1
				routes_file = args[i]
			"--endpoints-only":
				endpoints = true
			"--only":
				i += 1
				only = args[i].split(",", false)
			"--cases":
				i += 1
				cases = Array(args[i].split(",", false))
			"--out":
				i += 1
				out = args[i]
			"--baseline":
				i += 1
				baseline_file = args[i]
			"--wide":
				i += 1
				hulls["wide"] = args[i]
			"--long":
				i += 1
				hulls["long"] = args[i]
			_:
				printerr("route_drive: unknown option %s" % a)
				quit(2)
				return
		i += 1
	if map_id == "" or routes_file == "":
		printerr("usage: route_drive.sh --map ID --routes FILE [--data DIR] [--endpoints-only] [--only a,b] [--cases fwd,rev,...] [--out PREFIX] [--png]")
		quit(2)
		return
	data = _res_path(data)
	routes_file = _res_path(routes_file)
	var db := DataDB.new()
	var errors := db.load_dir(data)
	if not errors.is_empty():
		printerr("data problems in %s: %s" % [data, errors])
		quit(2)
		return
	if not db.has_map(map_id):
		printerr("route_drive: no map '%s' in %s" % [map_id, data])
		quit(2)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(routes_file))
	var routes: Array = Lib.routes_of(parsed)
	if routes.is_empty():
		printerr("route_drive: no routes in %s" % routes_file)
		quit(2)
		return
	if not only.is_empty():
		routes = routes.filter(func(r: Dictionary) -> bool: return only.has(String(r["id"])))
	if hulls.size() < 2:
		var picked := Lib.pick_hulls(db)
		for k: String in picked:
			if not hulls.has(k):
				hulls[k] = picked[k]
	var baseline: Array = []
	if baseline_file != "":   # the "route|case" keys of an earlier result: the original case set, counted first
		var prev: Variant = JSON.parse_string(FileAccess.get_file_as_string(_res_path(baseline_file)))
		if prev is Dictionary:
			for c: Dictionary in (prev as Dictionary).get("cases", []):
				baseline.append("%s|%s" % [c["route"], c["case"]])
	var res := Lib.run_all(db, map_id, routes, endpoints, cases, hulls, baseline)
	res["data"] = data
	res["map_file"] = ProjectSettings.globalize_path("%s/maps/%s.json" % [data, map_id])
	res["routes_file"] = routes_file
	var text := Lib.format_table(res)
	print(text)
	out = _res_path(out if out != "" else "out/route_drive/%s" % map_id)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out).get_base_dir())
	if not FileAccess.file_exists("res://out/.gdignore"):
		FileAccess.open("res://out/.gdignore", FileAccess.WRITE).close()   # Godot would import the files of out/
	var f := FileAccess.open(out + ".json", FileAccess.WRITE)
	f.store_string(JSON.stringify(res))
	f.close()
	var t := FileAccess.open(out + ".txt", FileAccess.WRITE)
	t.store_string(text + "\n")
	t.close()
	print("wrote %s.json / .txt" % out)
	quit(0 if int(res["summary"]["failed"]) == 0 else 1)


## A path relative to the project (`out/x`) as `res://out/x`; absolute and `res://` paths stay.
static func _res_path(p: String) -> String:
	return p if p.begins_with("/") or p.begins_with("res://") or p.begins_with("user://") else "res://" + p

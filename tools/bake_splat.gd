extends SceneTree
## Bakes the terrain splat of maps to `assets/maps/splat/<map_id>.res` ([TerrainSplatBake]): rasterises with the default look (no look presets,
## `data/view/world.json` as it is) and writes the pictures with the staleness key, so the game loads them instead of rasterising at map load.
## Run through `tools/bake_splat.sh [map_id ...]` (default: every `data/maps/*.json`), after every change of a map, of `map.terrain.splat` in
## world.json or of the rasteriser (then also bump `TerrainSplat.BAKE_VERSION`). Prints per map: size, rasterise ms, file bytes. Exit 1 on an error.


func _init() -> void:
	var db := DataDB.new()
	var errors := db.load_dir("res://data")
	if not errors.is_empty():
		printerr("data problems: ", errors)
		quit(1)
		return
	var rules := SimRules.from_dicts(db.rules("sim"), db.rules("armour"))
	var cfg: Dictionary = db.view("world")["map"]["terrain"]
	var ids := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			ids.append(a)
	if ids.is_empty():
		ids = db.map_ids()
	var failed := false
	for id in ids:
		if not db.has_map(id):
			printerr("bake_splat: unknown map '%s'" % id)
			failed = true
			continue
		var map := MapDef.from_dict(id, db.map(id), rules)
		var t0 := Time.get_ticks_usec()
		var splat := TerrainSplat.rasterise(map, cfg)
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0
		var err := TerrainSplatBake.save(splat, id, cfg["splat"])
		if err != OK:
			printerr("bake_splat: %s: cannot write %s (error %d)" % [id, TerrainSplatBake.path_for(id), err])
			failed = true
			continue
		var bytes := FileAccess.get_file_as_bytes(TerrainSplatBake.path_for(id)).size()
		print("baked %-12s %4d x %-4d px  picture C %-3s  rasterise %7.0f ms  %s  %.2f MB" % [id, splat.size.x, splat.size.y,
			"yes" if splat.c.size() > 0 else "no", ms, TerrainSplatBake.path_for(id), float(bytes) / 1048576.0])
	quit(1 if failed else 0)

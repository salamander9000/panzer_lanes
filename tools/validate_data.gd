extends SceneTree
## Validates the game data with DataDB (the only validator; the optional `view/audio.json` profiles also through AudioProfiles, `view/crew_voice.json` through CrewVoiceBanks). Run: tools/validate_data.sh [data_dir]
## Prints every problem, then a summary; exit code 1 on problems, 0 when clean.


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := args[0] if args.size() > 0 else "res://data"
	var db := DataDB.new()
	var errors := db.load_dir(dir)
	if errors.is_empty() and db.has_view("audio"):
		errors.append_array(AudioProfiles.validate(db.view("audio")))
	if errors.is_empty() and db.has_view("crew_voice"):   # files of the banks are NOT checked: the local-only ones may be absent
		var mix: Dictionary = (db.view("audio") as Dictionary).get("mix", {}) if db.has_view("audio") else {}
		errors.append_array(CrewVoiceBanks.validate(db.view("crew_voice"), mix))
	var pg_path := dir + "/garage/playground.json"   # the modular playground (optional, own loader: ModularPlayground)
	if FileAccess.file_exists(pg_path):
		var pg_data := ModularPlayground.load_data(pg_path)
		if pg_data.is_empty():
			errors.append("garage/playground.json: cannot be read as a JSON object")
		else:
			errors.append_array(ModularPlayground.validate_data(pg_data))
	var looks := LookPresets.validate_dir(dir + "/view/look_presets", db.view("world"))   # view-only look presets (data/README.md); unknown paths only warn
	errors.append_array(looks["errors"])
	for w in looks["warnings"]:
		print("warning: " + w)
	for e in errors:
		printerr("PROBLEM: " + e)
	if errors.is_empty():
		print("data OK (%d files: %d rules, %d tanks, %d guns, %d rosters, %d maps, %d ai, %d view) in %s" % [
			db.file_count(), db.rule_names().size(), db.tank_ids().size(), db.gun_ids().size(),
			int(db.has_roster("germany")) + int(db.has_roster("allies")),
			db.map_ids().size(), db.ai_names().size(), db.view_names().size(), dir])
		quit(0)
	else:
		printerr("data INVALID: %d problem(s) in %s (%d files read)" % [errors.size(), dir, db.file_count()])
		quit(1)

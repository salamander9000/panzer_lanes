extends GutTest
## The T1-T3 of the modular garage are complete (design/specs/modular_garage.md "Live component art", bug B382): every slot of both factions has its
## own art (no stand-in, no wedge proxy, no repeat of another tier), the garage-only `gx_*` models are well formed and named "(game design)", and
## every T1-T3 combination of interest builds. T4-T5 keep their labelled placeholders.

const FACTIONS: Array[String] = ["axis", "allies"]
const FAMILIES: Dictionary = {
	"hull": ["light", "medium", "heavy"],
	"turret": ["light", "medium", "heavy"],
	"gun": ["light", "medium", "heavy", "autocannon", "howitzer"],
}
const GAME_DESIGN: String = "(game design)"
const NODES: Array[String] = ["Hull", "Turret", "Gun", "Muzzle", "TrackL", "TrackR"]

var _art: GarageArt


func before_each() -> void:
	_art = GarageArt.new()


func _b(hull: Array, turret: Array, gun: Array, casemate: bool = false) -> Dictionary:
	return {"hull": {"family": hull[0], "tier": hull[1]}, "turret": {"family": turret[0], "tier": turret[1]},
		"gun": {"family": gun[0], "tier": gun[1]}, "engine": {"family": "standard", "tier": 0}, "radio": {"family": "standard", "tier": 0},
		"casemate": casemate}


## Every entry of the view that names a model: `{where, model, name}` (casemates through their hull and turret).
func _all_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f in FACTIONS:
		for slot: String in FAMILIES:
			for fam: String in FAMILIES[slot]:
				for tier in range(0, 6):
					var e := _art.entry(f, slot, fam, tier)
					if not e.is_empty():
						out.append({"where": "%s %s %s T%d" % [f, slot, fam, tier], "model": str(e["model"]), "name": str(e["name"])})
		for fam: String in ["medium", "heavy"]:
			for tier in range(1, 6):
				var ce := _art.casemate_entry(f, fam, tier)
				if ce.is_empty() or bool(ce.get("proxy", false)):
					continue
				for k: String in ["hull", "turret"]:
					out.append({"where": "%s casemate %s T%d %s" % [f, fam, tier, k], "model": str((ce[k] as Dictionary)["model"]), "name": str(ce["name"])})
	return out


func test_no_placeholder_left_at_t1_to_t3() -> void:
	var n := 0
	for f in FACTIONS:
		for slot: String in FAMILIES:
			for fam: String in FAMILIES[slot]:
				for tier in range(1, 4):
					var e := _art.entry(f, slot, fam, tier)
					var where := "%s %s %s T%d" % [f, slot, fam, tier]
					assert_false(e.is_empty(), where)
					assert_false(bool(e.get("stand_in", false)), "no stand-in: " + where)
					assert_eq(str(e.get("label", "")), "", "no label: " + where)
					n += 1
		for fam: String in ["medium", "heavy"]:
			for tier in range(1, 4):
				var ce := _art.casemate_entry(f, fam, tier)
				var where := "%s casemate %s T%d" % [f, fam, tier]
				assert_false(ce.is_empty(), where)
				assert_false(bool(ce.get("proxy", false)), "no wedge: " + where)
				assert_false(bool(ce.get("stand_in", false)), "no stand-in: " + where)
				n += 1
	assert_eq(n, 2 * (11 * 3 + 2 * 3))


func test_t4_and_t5_are_still_labelled_placeholders() -> void:
	for f in FACTIONS:
		assert_true(bool(_art.entry(f, "hull", "heavy", 4)["stand_in"]), f)
		assert_true(bool(_art.entry(f, "gun", "howitzer", 5)["stand_in"]), f)
		assert_true(bool(_art.casemate_entry(f, "heavy", 4)["proxy"]), f)
		assert_true(bool(_art.casemate_entry(f, "medium", 5)["proxy"]), f)


func test_no_two_tiers_of_a_family_share_the_same_art() -> void:
	for f in FACTIONS:
		for slot: String in FAMILIES:
			for fam: String in FAMILIES[slot]:
				var seen := {}
				for tier in range(0, 4):
					var e := _art.entry(f, slot, fam, tier)
					var key := "%s|%s" % [e["model"], e["part"]]
					assert_false(seen.has(key), "%s %s %s: T%d repeats T%s (%s)" % [f, slot, fam, tier, str(seen.get(key, "")), key])
					seen[key] = tier
		for fam: String in ["medium", "heavy"]:
			var seen_cm := {}
			for tier in range(1, 4):
				var key := str((_art.casemate_entry(f, fam, tier)["hull"] as Dictionary)["model"])
				assert_false(seen_cm.has(key), "%s casemate %s: T%d repeats the hull of T%s (%s)" % [f, fam, tier, str(seen_cm.get(key, "")), key])
				seen_cm[key] = tier


func test_every_gx_model_loads_with_the_node_contract() -> void:
	var gx := {}
	for e: Dictionary in _all_entries():
		if str(e["model"]).begins_with("gx_"):
			gx[str(e["model"])] = str(e["where"])
	var on_disk := {}
	for file: String in DirAccess.get_files_at("res://assets/models/tanks"):
		if file.begins_with("gx_") and file.ends_with(".glb") and not file.ends_with("_variants.glb"):
			on_disk[file.get_basename()] = true
	assert_gte(gx.size(), 15, "the garage-only models are wired")
	for id: String in on_disk:
		assert_true(gx.has(id), "%s is in assets/models/tanks but not wired into the garage" % id)
	for id: String in gx:
		var ps := load(GarageBuilder.scene_path(id)) as PackedScene
		assert_not_null(ps, "%s (%s) loads" % [id, gx[id]])
		if ps == null:
			continue
		var root := ps.instantiate()
		for n: String in NODES:
			assert_not_null(root.find_child(n, true, false), "%s has %s" % [id, n])
		root.free()


func test_every_gx_entry_is_named_game_design() -> void:
	var n := 0
	for e: Dictionary in _all_entries():
		if str(e["model"]).begins_with("gx_"):
			assert_true(str(e["name"]).ends_with(GAME_DESIGN), "%s: '%s' ends with %s" % [e["where"], e["name"], GAME_DESIGN])
			n += 1
	assert_gt(n, 20)
	# and nothing else claims the label
	for e: Dictionary in _all_entries():
		if not str(e["model"]).begins_with("gx_"):
			assert_false(str(e["name"]).ends_with(GAME_DESIGN), "%s: only gx models are game design" % e["where"])


func test_every_t1_to_t3_build_of_the_families_builds() -> void:
	var n := 0
	for f in FACTIONS:
		for fam: String in FAMILIES["hull"]:
			for tier in range(1, 4):
				for gun_fam: String in FAMILIES["gun"]:
					var tank := _art.build(f, _b([fam, tier], [fam, tier], [gun_fam, tier]))
					assert_not_null(tank, "%s %s T%d + %s gun" % [f, fam, tier, gun_fam])
					if tank != null:
						assert_eq((tank.get_meta("art_ids") as Dictionary)["hull"], _art.entry(f, "hull", fam, tier)["art_id"])
						tank.free()
					n += 1
	assert_eq(n, 2 * 3 * 3 * 5)


func test_every_t1_to_t3_casemate_builds_with_a_small_and_a_large_gun() -> void:
	var n := 0
	for f in FACTIONS:
		for fam: String in ["medium", "heavy"]:
			for tier in range(1, 4):
				for gun: Array in [["light", 1], ["heavy", 3]]:
					var tank := _art.build(f, _b([fam, tier], [fam, tier], gun, true))
					var where := "%s casemate %s T%d + %s T%d" % [f, fam, tier, gun[0], gun[1]]
					assert_not_null(tank, where)
					if tank != null:
						assert_true(bool(tank.get_meta("casemate")), where)
						assert_null(tank.find_child("Casemate", true, false), "real art, no wedge: " + where)
						assert_eq((tank.get_meta("art_ids") as Dictionary)["casemate"], _art.casemate_entry(f, fam, tier)["art_id"], where)
						tank.free()
					n += 1
	assert_eq(n, 2 * 2 * 3 * 2)

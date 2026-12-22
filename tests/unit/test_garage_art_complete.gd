extends GutTest
## The complete tiers of the modular garage (design/specs/modular_garage.md "Live component art", bug B382): every slot of both factions has its
## own art (no stand-in, no wedge proxy, no repeat of another tier, no recolour or rename of another tier or of the other faction's entry), the
## garage-only `gx_*` models are well formed and named "(game design)", and every combination of interest builds. Which tiers are complete is one
## constant, `COMPLETE_MAX_TIER` in tests/unit/garage_tiers.gd; every tier above it keeps its labelled placeholders (asserted; the check also runs
## on a synthetic placeholder tier, so it stays tested when none is left). The art ids of the tiers are the public garage contract, written out in
## tests/unit/garage_art_contract.gd.
##
## "Not a trivial recolour / rename / scaled copy" (the rule, measurable on the resolved mesh): two meshes are materially different when the triangle
## count differs by more than [constant TRIS_REL_MIN] of the larger one, OR the size-normalised AABB proportions (each axis / the longest axis of that
## mesh) differ by more than [constant PROPORTION_REL_MIN] of the larger one on some axis. A recolour keeps both; a uniformly scaled copy keeps both too
## (the size alone does not count), so it fails. Applied to: the entries of one faction, slot and family across the complete tiers (T0 starter
## included for light), and the Axis and Allied entry of the same slot, family and tier. Both also need different Mesh resources. A casemate (a hull +
## superstructure pair) differs when both of its meshes are different resources and at least one of the two differs materially.

const FACTIONS: Array[String] = ["axis", "allies"]
const FAMILIES: Dictionary = {
	"hull": ["light", "medium", "heavy"],
	"turret": ["light", "medium", "heavy"],
	"gun": ["light", "medium", "heavy", "autocannon", "howitzer"],
}
const GAME_DESIGN: String = "(game design)"
const NODES: Array[String] = ["Hull", "Turret", "Gun", "Muzzle", "TrackL", "TrackR"]
const T = preload("res://tests/unit/garage_tiers.gd")
const CONTRACT = preload("res://tests/unit/garage_art_contract.gd")
## The scene node whose mesh a slot shows.
const SLOT_NODE: Dictionary = {"hull": "Hull", "turret": "Turret", "gun": "Gun"}
## Materially different meshes: triangle count, relative to the larger of the two...
const TRIS_REL_MIN: float = 0.10
## ... or the size-normalised AABB proportions on some axis, relative to the larger of the two.
const PROPORTION_REL_MIN: float = 0.03
## The hull families that have a casemate.
const CASEMATE_FAMILIES: Array[String] = ["medium", "heavy"]

var _art: GarageArt


## Slot x family pairs (hull 3 + turret 3 + gun 5).
func _slot_families() -> int:
	var n := 0
	for slot: String in FAMILIES:
		n += (FAMILIES[slot] as Array).size()
	return n


## Entries per tier and faction: every slot family plus the casemates.
func _entries_per_tier() -> int:
	return _slot_families() + CASEMATE_FAMILIES.size()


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
				for tier in range(0, T.MAX_TIER + 1):
					var e := _art.entry(f, slot, fam, tier)
					if not e.is_empty():
						out.append({"where": "%s %s %s T%d" % [f, slot, fam, tier], "model": str(e["model"]), "name": str(e["name"])})
		for fam: String in CASEMATE_FAMILIES:
			for tier in range(1, T.MAX_TIER + 1):
				var ce := _art.casemate_entry(f, fam, tier)
				if ce.is_empty() or bool(ce.get("proxy", false)):
					continue
				for k: String in ["hull", "turret"]:
					out.append({"where": "%s casemate %s T%d %s" % [f, fam, tier, k], "model": str((ce[k] as Dictionary)["model"]), "name": str(ce["name"])})
	return out


func test_no_placeholder_left_in_the_complete_tiers() -> void:
	var n := 0
	for f in FACTIONS:
		for slot: String in FAMILIES:
			for fam: String in FAMILIES[slot]:
				for tier in T.complete_tiers():
					var e := _art.entry(f, slot, fam, tier)
					var where := "%s %s %s T%d" % [f, slot, fam, tier]
					assert_false(e.is_empty(), where)
					assert_false(bool(e.get("stand_in", false)), "no stand-in: " + where)
					assert_eq(str(e.get("label", "")), "", "no label: " + where)
					n += 1
		for fam: String in CASEMATE_FAMILIES:
			for tier in T.complete_tiers():
				var ce := _art.casemate_entry(f, fam, tier)
				var where := "%s casemate %s T%d" % [f, fam, tier]
				assert_false(ce.is_empty(), where)
				assert_false(bool(ce.get("proxy", false)), "no wedge: " + where)
				assert_false(bool(ce.get("stand_in", false)), "no stand-in: " + where)
				n += 1
	assert_eq(n, FACTIONS.size() * _entries_per_tier() * T.complete_tiers().size())


## Asserts that every entry of [param tiers] in [param art] is a labelled placeholder (casemates: the wedge); returns how many were checked.
func _check_placeholders(art: GarageArt, tiers: Array[int]) -> int:
	var n := 0
	for f in FACTIONS:
		for slot: String in FAMILIES:
			for fam: String in FAMILIES[slot]:
				for tier in tiers:
					var e := art.entry(f, slot, fam, tier)
					var where := "%s %s %s T%d" % [f, slot, fam, tier]
					assert_true(bool(e.get("stand_in", false)), "a placeholder: " + where)
					assert_ne(str(e.get("label", "")), "", "with its label: " + where)
					n += 1
		for fam: String in CASEMATE_FAMILIES:
			for tier in tiers:
				assert_true(bool(art.casemate_entry(f, fam, tier).get("proxy", false)), "wedge proxy: %s casemate %s T%d" % [f, fam, tier])
				n += 1
	return n


func test_tiers_above_the_complete_ones_are_labelled_placeholders() -> void:
	var n := _check_placeholders(_art, T.placeholder_tiers())
	assert_eq(n, FACTIONS.size() * _entries_per_tier() * T.placeholder_tiers().size())
	if not T.has_placeholders():
		pass_test("every tier is complete")
	else:
		assert_true(T.placeholder_tiers().has(T.MAX_TIER), "the top tier stays a placeholder until its art is built")


func test_a_synthetic_placeholder_tier_is_labelled_and_builds_the_wedge() -> void:
	var art := GarageArt.new(T.placeholder_view(_art.view()))
	var tiers: Array[int] = [T.PLACEHOLDER_TIER]
	assert_eq(_check_placeholders(art, tiers), 26)
	for f in FACTIONS:
		for fam: String in CASEMATE_FAMILIES:
			var tank := art.build(f, _b([fam, T.PLACEHOLDER_TIER], [fam, T.PLACEHOLDER_TIER], ["light", 1], true))
			assert_not_null(tank, "%s %s" % [f, fam])
			if tank != null:
				assert_not_null(tank.find_child("Casemate", true, false), "wedge: %s %s" % [f, fam])
				tank.free()


# --- the counts and the public contract -------------------------------------------------------------------------------

## Every visual assignment of the garage: the three starters of each faction and, per tier T1..T5, every slot family and casemate.
func _assignments(art: GarageArt) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f in FACTIONS:
		for slot: String in FAMILIES:
			out.append(art.entry(f, slot, "light", 0))
		for tier in range(1, T.MAX_TIER + 1):
			for slot: String in FAMILIES:
				for fam: String in FAMILIES[slot]:
					out.append(art.entry(f, slot, fam, tier))
			for fam: String in CASEMATE_FAMILIES:
				out.append(art.casemate_entry(f, fam, tier))
	return out


## Placeholders (stand-in or wedge proxy) among [param entries].
func _placeholder_count(entries: Array[Dictionary]) -> int:
	var n := 0
	for e in entries:
		if bool(e.get("stand_in", false)) or bool(e.get("proxy", false)):
			n += 1
	return n


func test_the_placeholders_among_all_136_assignments() -> void:
	var all := _assignments(_art)
	assert_eq(all.size(), 136, "13 entries x 5 tiers x 2 factions + 2 x 3 starters")
	for e in all:
		assert_false(e.is_empty())
	assert_eq(_placeholder_count(all), 26 * (T.MAX_TIER - T.COMPLETE_MAX_TIER), "none left once every tier is complete")
	# the counter sees a placeholder when there is one
	assert_eq(_placeholder_count(_assignments(GarageArt.new(T.placeholder_view(_art.view())))), 26)


func test_the_26_t5_assignments() -> void:
	assert_eq(CONTRACT.T5_SLOTS.size() + CONTRACT.T5_CASEMATES.size(), 26)
	var real := 0
	var placeholders := 0
	for f in FACTIONS:
		for slot: String in FAMILIES:
			for fam: String in FAMILIES[slot]:
				var e := _art.entry(f, slot, fam, 5)
				if bool(e.get("stand_in", false)):
					placeholders += 1
				else:
					real += 1
				if T.COMPLETE_MAX_TIER >= 5:
					assert_eq(e.get("art_id"), CONTRACT.T5_SLOTS["%s %s %s" % [f, slot, fam]], "%s %s %s T5" % [f, slot, fam])
		for fam: String in CASEMATE_FAMILIES:
			var ce := _art.casemate_entry(f, fam, 5)
			if bool(ce.get("proxy", false)):
				placeholders += 1
				continue
			real += 1
			if T.COMPLETE_MAX_TIER >= 5:
				assert_eq(_casemate_ids(ce), CONTRACT.T5_CASEMATES["%s %s" % [f, fam]], "%s casemate %s T5" % [f, fam])
	assert_eq([real, placeholders], [26, 0] if T.COMPLETE_MAX_TIER >= 5 else [0, 26])


func _casemate_ids(ce: Dictionary) -> String:
	return "%s|%s|%s" % [ce.get("art_id", ""), (ce.get("hull", {}) as Dictionary).get("art_id", ""), (ce.get("turret", {}) as Dictionary).get("art_id", "")]


func test_the_art_ids_of_t0_to_t4_are_unchanged() -> void:
	var n := 0
	for key: String in CONTRACT.SLOTS:
		var k := key.split(" ")
		var ids: Array = CONTRACT.SLOTS[key]
		var first := 0 if k[2] == "light" else 1
		assert_eq(ids.size(), 5 - first, key)
		for i in ids.size():
			assert_eq(_art.entry(k[0], k[1], k[2], first + i).get("art_id"), ids[i], "%s T%d" % [key, first + i])
			n += 1
	for key: String in CONTRACT.CASEMATES:
		var k := key.split(" ")
		var ids: Array = CONTRACT.CASEMATES[key]
		assert_eq(ids.size(), 4, key)
		for i in ids.size():
			assert_eq(_casemate_ids(_art.casemate_entry(k[0], k[1], i + 1)), ids[i], "%s casemate %s T%d" % [k[0], k[1], i + 1])
			n += 1
	assert_eq(n, 136 - 26)


func _source(e: Dictionary) -> String:
	return "%s|%s" % [e.get("model", ""), e.get("part", "")]


func test_the_models_and_parts_of_t0_to_t4_are_unchanged() -> void:
	var n := 0
	for key: String in CONTRACT.SLOTS:
		var k := key.split(" ")
		var want: Array = CONTRACT.SLOT_SOURCES[key]
		var first := 0 if k[2] == "light" else 1
		assert_eq(want.size(), 5 - first, key)
		for i in want.size():
			assert_eq(_source(_art.entry(k[0], k[1], k[2], first + i)), want[i], "%s T%d" % [key, first + i])
			n += 1
	for key: String in CONTRACT.CASEMATES:
		var k := key.split(" ")
		var want: Array = CONTRACT.CASEMATE_SOURCES[key]
		assert_eq(want.size(), 4, key)
		for i in want.size():
			var ce := _art.casemate_entry(k[0], k[1], i + 1)
			assert_eq("%s|%s" % [_source(ce.get("hull", {})), _source(ce.get("turret", {}))], want[i], "%s casemate %s T%d" % [k[0], k[1], i + 1])
			n += 1
	assert_eq(n, 136 - 26)


func test_no_two_tiers_of_a_family_share_the_same_art() -> void:
	for f in FACTIONS:
		for slot: String in FAMILIES:
			for fam: String in FAMILIES[slot]:
				var seen := {}
				for tier in range(0, T.COMPLETE_MAX_TIER + 1):
					var e := _art.entry(f, slot, fam, tier)
					var key := "%s|%s" % [e["model"], e["part"]]
					assert_false(seen.has(key), "%s %s %s: T%d repeats T%s (%s)" % [f, slot, fam, tier, str(seen.get(key, "")), key])
					seen[key] = tier
		for fam: String in CASEMATE_FAMILIES:
			var seen_cm := {}
			for tier in T.complete_tiers():
				var ce := _art.casemate_entry(f, fam, tier)
				var key := "%s|%s|%s" % [(ce["hull"] as Dictionary)["model"], (ce["hull"] as Dictionary)["part"], ce["art_id"]]
				assert_false(seen_cm.has(key), "%s casemate %s: T%d repeats the hull of T%s (%s)" % [f, fam, tier, str(seen_cm.get(key, "")), key])
				seen_cm[key] = tier


# --- not a trivial recolour / rename ----------------------------------------------------------------------------------

## The mesh an entry [param e] shows in [param slot]: the variants glb part, else the base model's own node mesh. Null when missing.
func _mesh_of(e: Dictionary, slot: String) -> Mesh:
	var part := str(e.get("part", ""))
	if part != "":
		return GarageBuilder.part_of(str(e["model"]), part, slot).get("mesh") as Mesh
	var ps := load(GarageBuilder.scene_path(str(e["model"]))) as PackedScene
	if ps == null:
		return null
	var root := ps.instantiate()
	var mi := root.find_child(str(SLOT_NODE[slot]), true, false) as MeshInstance3D
	var mesh: Mesh = mi.mesh if mi != null else null
	root.free()
	return mesh


@warning_ignore("integer_division")
func _triangles(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var idx: Variant = arrays[Mesh.ARRAY_INDEX]
		if idx != null and not (idx as PackedInt32Array).is_empty():
			n += (idx as PackedInt32Array).size() / 3
		else:
			n += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n


## The two measures `[largest relative difference of the size-normalised AABB proportions, relative triangle count difference]` between two meshes
## (0 = the same). The proportions are each AABB axis divided by the longest axis, so a uniformly scaled copy reads 0 on them.
func _difference(a: Mesh, b: Mesh) -> Array[float]:
	var pa := _proportions(a)
	var pb := _proportions(b)
	var prop := 0.0
	for i in 3:
		var big := maxf(pa[i], pb[i])
		if big > 0.0:
			prop = maxf(prop, absf(pa[i] - pb[i]) / big)
	var ta := _triangles(a)
	var tb := _triangles(b)
	return [prop, absf(ta - tb) / float(maxi(maxi(ta, tb), 1))]


## The AABB size of [param m] divided by its longest axis.
func _proportions(m: Mesh) -> Vector3:
	var size := m.get_aabb().size
	var longest := maxf(size.x, maxf(size.y, size.z))
	return size / longest if longest > 0.0 else Vector3.ZERO


## True when [param a] and [param b] are different Mesh resources.
func _distinct(a: Mesh, b: Mesh) -> bool:
	return a != null and b != null and a != b


func _materially_different(a: Mesh, b: Mesh) -> bool:
	var d := _difference(a, b)
	return d[0] > PROPORTION_REL_MIN or d[1] > TRIS_REL_MIN


## Why [param a] and [param b] (entries of one slot) are a trivial recolour / rename of each other; "" when they are not.
func _trivial(a: Dictionary, b: Dictionary, slot: String) -> String:
	var ma := _mesh_of(a, slot)
	var mb := _mesh_of(b, slot)
	if ma == null or mb == null:
		return "no mesh"
	if not _distinct(ma, mb):
		return "the same Mesh resource"
	if not _materially_different(ma, mb):
		var d := _difference(ma, mb)
		return "proportions differ by %.1f %% and triangles by %.1f %% (want > %.0f %% or > %.0f %%): a recolour or a scaled copy" % [d[0] * 100.0, d[1] * 100.0, PROPORTION_REL_MIN * 100.0, TRIS_REL_MIN * 100.0]
	return ""


func _trivial_casemate(a: Dictionary, b: Dictionary) -> String:
	var ha := _mesh_of(a["hull"], "hull")
	var hb := _mesh_of(b["hull"], "hull")
	var ta := _mesh_of(a["turret"], "turret")
	var tb := _mesh_of(b["turret"], "turret")
	if ha == null or hb == null or ta == null or tb == null:
		return "no mesh"
	if not _distinct(ha, hb) or not _distinct(ta, tb):
		return "the same Mesh resource (hull or superstructure)"
	if not _materially_different(ha, hb) and not _materially_different(ta, tb):
		return "neither hull nor superstructure differs materially"
	return ""


## Every pair of complete tiers `lo..hi` of every slot and family (the light family also has the T0 starter), as `[where, a, b, slot]`.
func _pairs(lo: int, hi: int) -> Array:
	var out: Array = []
	for f in FACTIONS:
		for slot: String in FAMILIES:
			for fam: String in FAMILIES[slot]:
				var tiers: Array[int] = []
				for t in range(lo, hi + 1):
					if t >= 1 or fam == "light":
						tiers.append(t)
				for i in tiers.size():
					for j in range(i + 1, tiers.size()):
						out.append(["%s %s %s T%d vs T%d" % [f, slot, fam, tiers[i], tiers[j]], _art.entry(f, slot, fam, tiers[i]),
							_art.entry(f, slot, fam, tiers[j]), slot])
	return out


func test_no_complete_tier_is_a_recolour_or_rename_of_another() -> void:
	var n := 0
	for p: Array in _pairs(0, T.COMPLETE_MAX_TIER):
		assert_eq(_trivial(p[1], p[2], p[3]), "", p[0])
		n += 1
	for f in FACTIONS:
		for fam: String in CASEMATE_FAMILIES:
			for i in range(1, T.COMPLETE_MAX_TIER + 1):
				for j in range(i + 1, T.COMPLETE_MAX_TIER + 1):
					assert_eq(_trivial_casemate(_art.casemate_entry(f, fam, i), _art.casemate_entry(f, fam, j)), "", "%s casemate %s T%d vs T%d" % [f, fam, i, j])
					n += 1
	# pairs: the light slot families (3 of them: hull, turret, gun) also pair with the T0 starter, every other slot family and the casemates do not
	var k := T.COMPLETE_MAX_TIER
	var light := 3
	var others := _entries_per_tier() - light
	assert_eq(n, FACTIONS.size() * (light * _choose2(k + 1) + others * _choose2(k)))


func _choose2(n: int) -> int:
	return n * (n - 1) / 2


func test_an_axis_entry_is_not_the_allied_one_of_the_same_slot_family_and_tier() -> void:
	var n := 0
	for slot: String in FAMILIES:
		for fam: String in FAMILIES[slot]:
			for tier in range(0, T.COMPLETE_MAX_TIER + 1):
				if tier == 0 and fam != "light":
					continue
				var ax := _art.entry("axis", slot, fam, tier)
				var al := _art.entry("allies", slot, fam, tier)
				assert_eq(_trivial(ax, al, slot), "", "%s %s T%d: Axis %s vs Allies %s" % [slot, fam, tier, ax["art_id"], al["art_id"]])
				n += 1
	for fam: String in CASEMATE_FAMILIES:
		for tier in T.complete_tiers():
			assert_eq(_trivial_casemate(_art.casemate_entry("axis", fam, tier), _art.casemate_entry("allies", fam, tier)), "", "casemate %s T%d: Axis vs Allies" % [fam, tier])
			n += 1
	assert_eq(n, _slot_families() * (T.COMPLETE_MAX_TIER + 1) - (_slot_families() - 3) + CASEMATE_FAMILIES.size() * T.COMPLETE_MAX_TIER)


## Every entry and casemate of [param tier] against the same slot and family of [param other].
func _assert_tier_differs(tier: int, other: int) -> void:
	var n := 0
	for f in FACTIONS:
		for slot: String in FAMILIES:
			for fam: String in FAMILIES[slot]:
				var a := _art.entry(f, slot, fam, other)
				var b := _art.entry(f, slot, fam, tier)
				assert_eq(_trivial(a, b, slot), "", "%s %s %s: T%d (%s) vs T%d (%s)" % [f, slot, fam, tier, b["art_id"], other, a["art_id"]])
				n += 1
		for fam: String in CASEMATE_FAMILIES:
			assert_eq(_trivial_casemate(_art.casemate_entry(f, fam, other), _art.casemate_entry(f, fam, tier)), "", "%s casemate %s: T%d vs T%d" % [f, fam, tier, other])
			n += 1
	assert_eq(n, FACTIONS.size() * _entries_per_tier())


func test_t4_is_not_a_recolour_or_rename_of_t3() -> void:
	if T.COMPLETE_MAX_TIER < 4:
		pass_test("T4 is not complete yet")
		return
	_assert_tier_differs(4, 3)


func test_t5_is_not_a_recolour_or_rename_of_t4_or_t3() -> void:
	if T.COMPLETE_MAX_TIER < 5:
		pass_test("T5 is not complete yet")
		return
	_assert_tier_differs(5, 4)
	_assert_tier_differs(5, 3)


func test_the_difference_measure_catches_a_recolour_and_a_scaled_copy() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(2.0, 1.0, 3.0)
	var same := BoxMesh.new()
	same.size = Vector3(2.0, 1.0, 3.0)
	var scaled := BoxMesh.new()
	scaled.size = box.size * 1.04   # uniformly scaled copy: same proportions, same triangles
	var big := BoxMesh.new()
	big.size = box.size * 3.0
	var wide := BoxMesh.new()
	wide.size = Vector3(2.0 * 1.06, 1.0, 3.0)   # proportions change (x / z 0.667 -> 0.707)
	var edge := BoxMesh.new()
	edge.size = Vector3(2.0, 1.0, 3.0 * 1.03)   # x / z and y / z shrink by 2.9 %: under the threshold
	assert_false(_distinct(box, box), "one resource is not distinct from itself")
	assert_true(_distinct(box, same))
	assert_false(_materially_different(box, same), "equal size and triangles: a recolour")
	assert_false(_materially_different(box, scaled), "a 4 % scaled copy is not a new model")
	assert_false(_materially_different(box, big), "a 3x scaled copy is not a new model")
	assert_true(_materially_different(box, wide), "other proportions are material")
	assert_false(_materially_different(box, edge), "just under 3 % is not material")
	var subdivided := BoxMesh.new()
	subdivided.size = box.size
	subdivided.subdivide_width = 2
	assert_true(_materially_different(box, subdivided), "more triangles on the same size is material (> 10 %)")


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


func test_every_complete_tier_build_of_the_families_builds() -> void:
	var n := 0
	for f in FACTIONS:
		for fam: String in FAMILIES["hull"]:
			for tier in T.complete_tiers():
				for gun_fam: String in FAMILIES["gun"]:
					var tank := _art.build(f, _b([fam, tier], [fam, tier], [gun_fam, tier]))
					assert_not_null(tank, "%s %s T%d + %s gun" % [f, fam, tier, gun_fam])
					if tank != null:
						assert_eq((tank.get_meta("art_ids") as Dictionary)["hull"], _art.entry(f, "hull", fam, tier)["art_id"])
						tank.free()
					n += 1
	assert_eq(n, FACTIONS.size() * (FAMILIES["hull"] as Array).size() * T.complete_tiers().size() * (FAMILIES["gun"] as Array).size())


func test_every_complete_casemate_builds_with_a_small_and_a_large_gun() -> void:
	var n := 0
	for f in FACTIONS:
		for fam: String in CASEMATE_FAMILIES:
			for tier in T.complete_tiers():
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
	assert_eq(n, FACTIONS.size() * CASEMATE_FAMILIES.size() * T.complete_tiers().size() * 2)   # x the two guns

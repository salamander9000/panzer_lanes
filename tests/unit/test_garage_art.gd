extends GutTest
## GarageArt / GarageBuilder.build_parts (design/specs/modular_garage.md "Models and stand-ins", ADR 0065): every slot resolves per faction /
## family / tier, every mapped variant part exists in its glb with the expected slot, mixed builds carry the right art ids, guns sit in
## their turret's mantlet and point forward, the Allied olive lands on duplicated materials only.

const T = preload("res://tests/unit/garage_tiers.gd")
const FACTIONS: Array[String] = ["axis", "allies"]
const FAMILIES: Dictionary = {
	"hull": ["light", "medium", "heavy"],
	"turret": ["light", "medium", "heavy"],
	"gun": ["light", "medium", "heavy", "autocannon", "howitzer"],
}

var _art: GarageArt


func before_each() -> void:
	_art = GarageArt.new()


## The art layer over a view with a synthetic placeholder tier (stand-ins and the wedge proxy), whatever the data still has.
func _placeholder_art() -> GarageArt:
	return GarageArt.new(T.placeholder_view(_art.view()))


func _b(hull: Array, turret: Array, gun: Array, casemate: bool = false) -> Dictionary:
	return {"hull": {"family": hull[0], "tier": hull[1]}, "turret": {"family": turret[0], "tier": turret[1]},
		"gun": {"family": gun[0], "tier": gun[1]}, "engine": {"family": "standard", "tier": 0}, "radio": {"family": "standard", "tier": 0},
		"casemate": casemate}


## Tank-frame transform of [param n] below [param root] (the root is the identity).
func _chain(n: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != root and cur != null:
		t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


func _node(tank: Node3D, name: String) -> Node3D:
	return tank.find_child(name, true, false) as Node3D


# --- resolution -------------------------------------------------------------------------------------------------------

func test_every_faction_slot_family_and_tier_resolves() -> void:
	var n := 0
	for f in FACTIONS:
		for slot: String in FAMILIES:
			for fam: String in FAMILIES[slot]:
				for tier in range(0, 6):
					var e := _art.entry(f, slot, fam, tier)
					assert_false(e.is_empty(), "%s %s %s T%d" % [f, slot, fam, tier])
					assert_ne(str(e.get("model", "")), "")
					assert_ne(str(e.get("name", "")), "")
					assert_ne(str(e.get("art_id", "")), "")
					if bool(e.get("stand_in", false)):
						assert_ne(str(e.get("label", "")), "", "a placeholder has a UI label: %s %s %s T%d" % [f, slot, fam, tier])
					n += 1
		for fam: String in ["medium", "heavy"]:
			for tier in range(1, 6):
				assert_false(_art.entry(f, "casemate", fam, tier).is_empty(), "casemate %s %s T%d" % [f, fam, tier])
	assert_eq(n, 2 * 11 * 6)


func test_starter_is_tier_zero_and_tolerates_other_families() -> void:
	assert_eq(_art.entry("axis", "hull", "light", 0)["model"], "pz2")
	assert_eq(_art.entry("allies", "gun", "light", 0)["model"], "stuart")
	assert_false(bool(_art.entry("axis", "turret", "light", 0)["stand_in"]))
	# the sim forbids (medium, 0); the art layer still gives the starter instead of crashing
	assert_eq(_art.entry("axis", "hull", "medium", 0)["model"], "pz2")
	assert_eq(_art.entry("allies", "gun", "howitzer", 0)["model"], "stuart")
	assert_true(_art.entry("axis", "casemate", "medium", 0).is_empty())
	assert_true(_art.entry("axis", "casemate", "light", 2).is_empty())


func test_no_entry_for_engine_radio_or_junk() -> void:
	assert_true(_art.entry("axis", "engine", "standard", 1).is_empty())
	assert_true(_art.entry("allies", "radio", "standard", 0).is_empty())
	assert_true(_art.entry("axis", "hull", "nonsense", 2).is_empty())
	assert_true(_art.entry("axis", "hull", "light", 9).is_empty())
	assert_true(_art.entry("nobody", "hull", "light", 1).is_empty())


func test_tables_follow_the_proposals() -> void:
	assert_eq(_art.entry("axis", "turret", "light", 1)["art_id"], "pz2.T02")
	assert_eq(_art.entry("axis", "turret", "light", 1)["part"], "Turret_f_37")
	assert_eq(_art.entry("axis", "turret", "light", 3)["part"], "Turret_l_50")
	assert_eq(_art.entry("allies", "turret", "light", 3)["part"], "Turret_m10")
	assert_eq(_art.entry("axis", "gun", "light", 1)["part"], "Gun_kwk36_l45_37")
	assert_eq(_art.entry("axis", "gun", "howitzer", 3)["part"], "Gun_stuh43_150")
	assert_eq(_art.entry("allies", "gun", "heavy", 3)["part"], "Gun_m3_90_m36")
	assert_eq(_art.entry("allies", "gun", "medium", 3)["part"], "Gun_m1a1_76")
	assert_eq(_art.entry("allies", "gun", "heavy", 1)["part"], "Gun_m7_3in")
	assert_eq(_art.entry("allies", "gun", "howitzer", 3)["part"], "Gun_m4_105")
	assert_eq(_art.entry("axis", "gun", "autocannon", 1)["part"], "Gun_gx_ac_ax1")
	assert_eq(_art.entry("axis", "hull", "light", 1)["model"], "gx_pz2_patrol")
	assert_false(bool(_art.entry("axis", "hull", "light", 1)["stand_in"]), "T1-T3 have no placeholders left")
	assert_eq(_art.entry("axis", "hull", "light", 2)["model"], "luchs")
	assert_eq(_art.entry("axis", "hull", "heavy", 1)["name"], "Early heavy (game design)")
	assert_eq(_art.entry("axis", "casemate", "medium", 2)["name"], "Jagdpanzer IV")
	assert_false(bool(_art.entry("allies", "casemate", "heavy", 2)["proxy"]))
	assert_eq(_art.entry("allies", "casemate", "heavy", 2)["art_id"], "gx_churchill_cm")
	var pa := _placeholder_art()
	var ph := T.PLACEHOLDER_TIER
	assert_true(bool(pa.entry("allies", "casemate", "heavy", ph)["proxy"]), "a placeholder tier keeps the wedge")
	assert_eq(pa.entry("allies", "casemate", "heavy", ph)["label"], "Casemate: proxy, no casemate model")


func test_every_variant_part_exists_in_its_glb_with_the_expected_slot() -> void:
	var checked := 0
	var view := _art.view()
	for f in FACTIONS:
		var fac: Dictionary = view["factions"][f]
		var entries: Array = [fac["starter"]["hull"], fac["starter"]["turret"], fac["starter"]["gun"]]
		for slot: String in FAMILIES:
			for fam: String in (fac[slot] as Dictionary):
				entries.append_array(fac[slot][fam])
		for fam: String in (fac["casemate"] as Dictionary):
			for c: Variant in fac["casemate"][fam]:
				if c is Dictionary and not bool((c as Dictionary).get("proxy", false)):
					entries.append(c["hull"])
					entries.append(c["turret"])
		for e: Variant in entries:
			if not e is Dictionary:
				continue
			var d := e as Dictionary
			assert_true(GarageBuilder.has_parts(str(d["model"])), "base model %s" % d["model"])
			var part := str(d.get("part", ""))
			if part == "":
				continue
			var slot_of := part.split("_")[0].to_lower()   # Hull_ / Turret_ / Gun_
			var p := GarageBuilder.part_of(str(d["model"]), part, slot_of)
			assert_false(p.is_empty(), "%s: %s.%s is a %s mesh in %s_variants.glb" % [d.get("art_id"), d["model"], part, slot_of, d["model"]])
			if not p.is_empty():
				assert_true(p["mesh"] is Mesh)
				if slot_of == "gun":
					assert_true(p.has("muzzle"), "%s has a Muzzle_* child" % part)
			checked += 1
	assert_gt(checked, 15)


func test_hull_turret_gun_parts_of_the_known_audit_ids() -> void:
	# audit id -> node name (inventory.json variant_parts, cross-checked with the glb extras)
	var known := {
		"pz2.T02": ["pz2", "Turret_f_37", "turret"], "pz2.G01": ["pz2", "Gun_kwk36_l45_37", "gun"],
		"luchs.T02": ["luchs", "Turret_l_50", "turret"], "luchs.G02": ["luchs", "Gun_kwk39_l60", "gun"],
		"m4_75.T02": ["m4_75", "Turret_m10", "turret"], "m4_75.G01": ["m4_75", "Gun_m1a1_76", "gun"],
		"m4_75.G03": ["m4_75", "Gun_m3_90_m36", "gun"], "m4_75.G04": ["m4_75", "Gun_m4_105", "gun"],
		"m4_75.G05": ["m4_75", "Gun_m7_3in", "gun"], "pz4g.G02": ["pz4g", "Gun_kwk40_l43", "gun"],
		"pz4g.G05": ["pz4g", "Gun_stuh43_150", "gun"], "pz4g.H02": ["pz4g", "Hull_jagdpanzer_iv", "hull"],
		"pz4g.T02": ["pz4g", "Turret_jagdpanzer_iv", "turret"], "pz4g.G04": ["pz4g", "Gun_kwk40_l48_jagdpanzer_iv", "gun"],
		"panther.H01": ["panther", "Hull_jagdpanther", "hull"], "panther.T02": ["panther", "Turret_jagdpanther", "turret"],
		"panther.G02": ["panther", "Gun_pak43_3_l71_jagdpanther", "gun"], "pz3.G01": ["pz3", "Gun_kwk37_l24", "gun"],
		"stug3.G03": ["stug3", "Gun_stuh42_105", "gun"], "crusader.G01": ["crusader", "Gun_qf3in_how", "gun"],
		"gx_pz2_patrol.G_ax1": ["gx_pz2_patrol", "Gun_gx_ac_ax1", "gun"], "gx_pz2_patrol.G_ax3": ["gx_pz2_patrol", "Gun_gx_ac_ax3", "gun"],
		"gx_stuart_patrol.G_al2": ["gx_stuart_patrol", "Gun_gx_ac_al2", "gun"], "gx_stuart_patrol.G_al3": ["gx_stuart_patrol", "Gun_gx_ac_al3", "gun"],
		"churchill.G02": ["churchill", "Gun_qf95_how", "gun"], "stuart.G01": ["stuart", "Gun_m2hb_twin", "gun"],
		"gx_ax_light4.G_ac4": ["gx_ax_light4", "Gun_gx_ac_ax4", "gun"], "gx_al_light4.G_ac4": ["gx_al_light4", "Gun_gx_ac_al4", "gun"],
		"gx_ax_heavy4.G_how4": ["gx_ax_heavy4", "Gun_gx_how_ax4", "gun"], "gx_al_heavy4.G_how4": ["gx_al_heavy4", "Gun_gx_how_al4", "gun"],
	}
	if T.COMPLETE_MAX_TIER >= 5:
		known.merge({
			"gx_ax_light5.G_ac5": ["gx_ax_light5", "Gun_gx_ac_ax5", "gun"], "gx_al_light5.G_ac5": ["gx_al_light5", "Gun_gx_ac_al5", "gun"],
			"gx_ax_heavy5.G_how5": ["gx_ax_heavy5", "Gun_gx_how_ax5", "gun"], "gx_al_heavy5.G_how5": ["gx_al_heavy5", "Gun_gx_how_al5", "gun"],
		})
	var in_view := {}
	for f in FACTIONS:
		var fac: Dictionary = _art.view()["factions"][f]
		for slot: String in FAMILIES:
			for fam: String in (fac[slot] as Dictionary):
				for e: Variant in fac[slot][fam]:
					if e is Dictionary and str((e as Dictionary).get("part", "")) != "":
						in_view[str(e["art_id"])] = [str(e["model"]), str(e["part"])]
		for fam: String in (fac["casemate"] as Dictionary):
			for c: Variant in fac["casemate"][fam]:
				if c is Dictionary and not bool((c as Dictionary).get("proxy", false)):
					for k: String in ["hull", "turret"]:
						if str(c[k].get("part", "")) != "":
							in_view[str(c[k]["art_id"])] = [str(c[k]["model"]), str(c[k]["part"])]
	for id: String in in_view:
		assert_true(known.has(id), "audit id %s is a known one" % id)
		if known.has(id):
			assert_eq(in_view[id], [known[id][0], known[id][1]], id)
	for id: String in known:
		var k: Array = known[id]
		assert_false(GarageBuilder.part_of(k[0], k[1], k[2]).is_empty(), "%s = %s.%s exists" % [id, k[0], k[1]])


# --- assembly ---------------------------------------------------------------------------------------------------------

func test_build_returns_hull_turret_gun_with_art_ids() -> void:
	var tank := _art.build("axis", _b(["light", 0], ["light", 0], ["light", 0]))
	assert_not_null(tank)
	assert_eq(tank.name, &"Tank")
	for pair: Array in [["Hull", "pz2"], ["Turret", "pz2"], ["Gun", "pz2"]]:
		var n := _node(tank, pair[0])
		assert_eq(n.get_meta("garage_art_id"), pair[1])
		assert_eq(n.get_meta("garage_source"), pair[1])
	assert_false(bool(tank.get_meta("casemate")))
	assert_not_null(_node(tank, "Muzzle"))
	tank.free()


func test_patrol_turret_on_a_panther_hull_sits_on_the_panther_ring() -> void:
	var tank := _art.build("axis", _b(["medium", 3], ["light", 1], ["light", 1]))
	var turret := _node(tank, "Turret") as MeshInstance3D
	var gun := _node(tank, "Gun") as MeshInstance3D
	assert_eq(_node(tank, "Hull").get_meta("garage_art_id"), "panther")
	assert_eq(turret.get_meta("garage_art_id"), "pz2.T02")
	assert_eq(gun.get_meta("garage_art_id"), "pz2.G01")
	assert_eq(turret.get_meta("garage_source"), "pz2")
	var panther := (load("res://assets/models/tanks/panther.glb") as PackedScene).instantiate()
	assert_eq(turret.position, (panther.find_child("Turret", true, false) as Node3D).position)
	panther.free()
	var parts := VariantAssembly.load_parts("res://assets/models/tanks/pz2_variants.glb")
	assert_eq(turret.mesh, parts["Turret_f_37"]["mesh"])
	assert_eq(gun.mesh, parts["Gun_kwk36_l45_37"]["mesh"])
	assert_eq(gun.transform, parts["Gun_kwk36_l45_37"]["transform"], "the gun is on the mount of the gun posed for f_37")
	assert_eq(_node(tank, "Muzzle").transform, parts["Gun_kwk36_l45_37"]["muzzle"])
	tank.free()


func test_open_scout_turret_with_the_heavy_sherman_gun() -> void:
	var tank := _art.build("allies", _b(["light", 2], ["light", 3], ["heavy", 3]))
	var turret := _node(tank, "Turret") as MeshInstance3D
	var gun := _node(tank, "Gun") as MeshInstance3D
	var parts := VariantAssembly.load_parts("res://assets/models/tanks/m4_75_variants.glb")
	assert_eq(turret.mesh, parts["Turret_m10"]["mesh"])
	assert_eq(gun.mesh, parts["Gun_m3_90_m36"]["mesh"])
	assert_eq(turret.get_meta("garage_art_id"), "m4_75.T02")
	assert_eq(gun.get_meta("garage_art_id"), "m4_75.G03")
	# the mount is the Gun posed for Turret_m10 (Gun_m7_3in), not the base Sherman's
	assert_eq(gun.transform, parts["Gun_m7_3in"]["transform"])
	assert_ne(gun.transform, parts["Gun_m3_75"]["transform"])
	tank.free()


func test_axis_casemates_t1_t2_t3_with_the_chosen_gun() -> void:
	var expect := {1: ["stug3", "stug3", null], 2: ["pz4g", "Hull_jagdpanzer_iv", "Turret_jagdpanzer_iv"], 3: ["panther", "Hull_jagdpanther", "Turret_jagdpanther"]}
	for tier: int in expect:
		var tank := _art.build("axis", _b(["medium", tier], ["medium", tier], ["medium", 2], true))
		assert_not_null(tank, "casemate T%d" % tier)
		assert_true(bool(tank.get_meta("casemate")))
		assert_eq(tank.get_meta("hull_id"), expect[tier][0])
		assert_eq(tank.get_meta("gun_id"), "pz4g")
		var hull := _node(tank, "Hull") as MeshInstance3D
		var turret := _node(tank, "Turret") as MeshInstance3D
		var gun := _node(tank, "Gun") as MeshInstance3D
		var art: Dictionary = tank.get_meta("art_ids")
		assert_eq(art["casemate"], ["stug3", "jagdpanzer_iv", "jagdpanther"][tier - 1])
		assert_eq(gun.get_meta("garage_art_id"), "pz4g")
		assert_null(_node(tank, "Casemate"), "real casemate art, no wedge")
		if tier > 1:
			var parts := VariantAssembly.load_parts("res://assets/models/tanks/%s_variants.glb" % expect[tier][0])
			assert_eq(hull.mesh, parts[expect[tier][1]]["mesh"])
			assert_eq(turret.mesh, parts[expect[tier][2]]["mesh"])
			assert_eq(turret.transform, parts[expect[tier][2]]["transform"], "the superstructure sits at its own transform")
			assert_eq(art["hull"], ["", "pz4g.H02", "panther.H01"][tier - 1])
		# the gun's muzzle is in front of the superstructure
		var muz := _chain(_node(tank, "Muzzle"), tank).origin
		var front := (_chain(turret, tank) * Vector3(0.0, 0.0, turret.get_aabb().position.z)).z
		assert_lt(muz.z, front - 0.3, "T%d muzzle in front of the casemate" % tier)
		tank.free()


func test_casemate_gun_posed_for_the_variant_when_no_other_choice() -> void:
	# the Jagdpanzer IV mount: gun transform of the gun posed for it (identity in its frame), whatever gun the player owns
	var tank := _art.build("axis", _b(["medium", 2], ["medium", 2], ["howitzer", 3], true))
	var parts := VariantAssembly.load_parts("res://assets/models/tanks/pz4g_variants.glb")
	var gun := _node(tank, "Gun") as MeshInstance3D
	assert_eq(gun.mesh, parts["Gun_stuh43_150"]["mesh"])
	assert_eq(gun.transform, parts["Gun_kwk40_l48_jagdpanzer_iv"]["transform"])
	tank.free()


func test_wedge_proxy_for_the_placeholder_tier_casemates() -> void:
	_art = _placeholder_art()
	var ph := T.PLACEHOLDER_TIER   # the synthetic placeholders are the old stand-ins (the T3 models of the families)
	for spec: Array in [["allies", "heavy", ph, "pershing"], ["allies", "medium", ph, "comet"], ["axis", "heavy", ph, "tiger1"], ["axis", "medium", ph, "panther"]]:
		var tank := _art.build(spec[0], _b([spec[1], spec[2]], [spec[1], spec[2]], ["light", 2], true))
		assert_not_null(tank, str(spec))
		assert_not_null(_node(tank, "Casemate"), "wedge on %s" % str(spec))
		assert_null(_node(tank, "Turret"))
		assert_eq(tank.get_meta("hull_id"), spec[3])
		assert_true(bool(tank.get_meta("casemate")))
		assert_eq((tank.get_meta("art_ids") as Dictionary)["casemate"], "proxy")
		tank.free()
	var al := _art.build("allies", _b(["heavy", ph], ["heavy", ph], ["light", 2], true))
	var wedge := _node(al, "Casemate") as MeshInstance3D
	var col := (wedge.material_override as StandardMaterial3D).albedo_color
	assert_true(col.is_equal_approx(Color.html(str(_art.view()["allied_paint"]["proxy_color"]))), "Allied wedge in the olive colour")
	al.free()
	var ax := _art.build("axis", _b(["heavy", ph], ["heavy", ph], ["light", 2], true))
	assert_false(((_node(ax, "Casemate") as MeshInstance3D).material_override as StandardMaterial3D).albedo_color.is_equal_approx(col), "Axis wedge keeps its own colour")
	ax.free()


func test_casemate_on_a_light_hull_degrades_to_the_wedge() -> void:
	var tank := _art.build("axis", _b(["light", 2], ["light", 2], ["light", 2], true))
	assert_not_null(tank)
	assert_not_null(_node(tank, "Casemate"))
	tank.free()


func test_non_light_tier_zero_does_not_crash() -> void:
	var tank := _art.build("allies", _b(["heavy", 0], ["medium", 0], ["howitzer", 0]))
	assert_not_null(tank)
	assert_eq(_node(tank, "Hull").get_meta("garage_art_id"), "stuart")
	tank.free()


func test_every_turret_gun_pair_has_the_gun_in_the_mantlet_and_pointing_forward() -> void:
	var seen := {}
	var n := 0
	for f in FACTIONS:
		var fac: Dictionary = _art.view()["factions"][f]
		var turrets: Array = []
		var guns: Array = []
		for fam: String in (fac["turret"] as Dictionary):
			for t: Variant in fac["turret"][fam]:
				if t is Dictionary:
					turrets.append(t)
		for fam: String in (fac["gun"] as Dictionary):
			for g: Variant in fac["gun"][fam]:
				if g is Dictionary:
					guns.append(g)
		for t: Dictionary in turrets:
			for g: Dictionary in guns:
				var key := "%s/%s/%s/%s" % [t["model"], t.get("part", ""), g["model"], g.get("part", "")]
				if seen.has(key):
					continue
				seen[key] = true
				var tank := GarageBuilder.build_parts({"model": "panther"}, t, g)
				assert_not_null(tank, key)
				if tank == null:
					continue
				var turret := _node(tank, "Turret") as MeshInstance3D
				var gun := _node(tank, "Gun") as MeshInstance3D
				assert_true(turret.get_aabb().grow(0.45).has_point(gun.position), "gun origin inside the turret's mantlet area: " + key)
				var muz := _chain(_node(tank, "Muzzle"), tank).origin
				var front := (_chain(turret, tank) * Vector3(0.0, 0.0, turret.get_aabb().position.z)).z
				assert_lt(muz.z, front - 0.1, "muzzle in front of the turret: " + key)
				tank.free()
				n += 1
	assert_gt(n, 200)


# --- captions ---------------------------------------------------------------------------------------------------------

func test_caption_lines_name_the_art_and_mark_placeholders() -> void:
	var lines := _art.caption_lines("axis", _b(["light", 1], ["light", 1], ["autocannon", 1]))
	assert_eq(lines.size(), 3)
	assert_eq(lines[0], "Hull: Panzer II Patrol (game design)")
	assert_eq(lines[1], "Turret: Panzer II Patrol")
	assert_eq(lines[2], "Gun: Light autocannon (game design)")
	_art = _placeholder_art()
	var pt := T.PLACEHOLDER_TIER
	var ph := _art.caption_lines("axis", _b(["heavy", pt], ["heavy", pt], ["light", 1]))   # a placeholder tier keeps its mark
	assert_eq(ph[0], "Hull: Tiger I (stand-in: later tier, art not built)")
	var cm := _art.caption_lines("axis", _b(["medium", 2], ["medium", 2], ["medium", 2], true))
	assert_eq(cm[1], "Casemate: Jagdpanzer IV")
	var px := _art.caption_lines("allies", _b(["heavy", pt], ["heavy", pt], ["medium", 1], true))
	assert_eq(px[1], "Casemate: Casemate proxy (Casemate: proxy, no casemate model)")


# --- Allied olive -----------------------------------------------------------------------------------------------------

## The view with the olive pattern pointed at a one-colour PNG in user:// for [param ids].
func _olive_view(ids: Array, make_files: bool) -> Dictionary:
	var view: Dictionary = _art.view().duplicate(true)
	var paint: Dictionary = view["allied_paint"]
	paint["texture"] = "user://garage_art_test_%s_%s.png"
	paint["ids"] = ids
	for id: String in ids:
		var path := "user://garage_art_test_%s_%s.png" % [id, id]
		if make_files:
			var img := Image.create(4, 4, false, Image.FORMAT_RGB8)
			img.fill(Color(0.3, 0.28, 0.16))
			img.save_png(path)
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	return view


func _surface_albedo_paths(tank: Node3D) -> Dictionary:
	var out := {}
	var todo: Array[Node] = [tank]
	while not todo.is_empty():
		var node: Node = todo.pop_back()
		todo.append_array(node.get_children())
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var ov := mi.get_surface_override_material(s) as ShaderMaterial
			var base := mi.mesh.surface_get_material(s) as ShaderMaterial
			out["%s/%d" % [mi.name, s]] = [str(mi.get_meta("garage_source", "")), ov != null,
				(ov.get_shader_parameter("albedo_map") as Texture2D).resource_path if ov != null else "",
				(base.get_shader_parameter("albedo_map") as Texture2D).resource_path if base != null and base.get_shader_parameter("albedo_map") != null else "",
				ov != base]
	return out


func test_allied_olive_is_a_duplicate_override_and_the_shared_material_is_untouched() -> void:
	var art := GarageArt.new(_olive_view(["churchill", "crusader"], true))
	var tank := art.build("allies", _b(["heavy", 2], ["medium", 1], ["heavy", 2]))   # churchill hull, crusader turret, pershing gun
	var shared := load("res://assets/textures/tanks/churchill/churchill_body.tres") as ShaderMaterial
	var info := _surface_albedo_paths(tank)
	var hull := _node(tank, "Hull") as MeshInstance3D
	var ov := hull.get_surface_override_material(0) as ShaderMaterial
	assert_not_null(ov, "churchill hull repainted")
	assert_ne(ov, hull.mesh.surface_get_material(0))
	assert_ne(ov, shared)
	assert_eq((ov.get_shader_parameter("albedo_map") as Texture2D).get_width(), 4)
	assert_eq((shared.get_shader_parameter("albedo_map") as Texture2D).resource_path, "res://assets/textures/tanks/churchill/churchill_albedo.png")
	assert_eq((hull.mesh.surface_get_material(0) as ShaderMaterial).get_shader_parameter("albedo_map"), shared.get_shader_parameter("albedo_map"))
	assert_not_null((_node(tank, "Turret") as MeshInstance3D).get_surface_override_material(0), "crusader turret repainted")
	assert_null((_node(tank, "Gun") as MeshInstance3D).get_surface_override_material(0), "pershing gun: no olive file")
	assert_null((_node(tank, "TrackL") as MeshInstance3D).get_surface_override_material(0), "tracks untouched")
	for k: String in info:
		if k.begins_with("Track"):
			assert_false(info[k][1], k)
	tank.free()
	# a fresh model of the same tank still has the original look
	var plain := GarageBuilder.build_parts({"model": "churchill"}, {"model": "churchill"}, {"model": "churchill"})
	assert_null((_node(plain, "Hull") as MeshInstance3D).get_surface_override_material(0))
	plain.free()


func test_allied_olive_applies_to_variant_parts_and_wedge_hulls() -> void:
	var art := GarageArt.new(T.placeholder_view(_olive_view(["m4_75", "comet"], true)))
	var tank := art.build("allies", _b(["medium", T.PLACEHOLDER_TIER], ["light", 3], ["medium", 3], true))   # comet wedge (synthetic placeholder), gun Gun_m1a1_76 (m4_75)
	assert_not_null(tank)
	assert_not_null((_node(tank, "Hull") as MeshInstance3D).get_surface_override_material(0))
	assert_not_null((_node(tank, "Gun") as MeshInstance3D).get_surface_override_material(0), "variant gun part of an olive model")
	tank.free()


func test_missing_olive_file_is_skipped_without_error() -> void:
	var art := GarageArt.new(_olive_view(["churchill"], false))
	var tank := art.build("allies", _b(["heavy", 2], ["heavy", 2], ["heavy", 2]))
	assert_not_null(tank)
	for k: String in _surface_albedo_paths(tank):
		assert_false(_surface_albedo_paths(tank)[k][1], k)
	tank.free()


func test_axis_gets_no_olive_even_when_listed() -> void:
	var art := GarageArt.new(_olive_view(["churchill", "pz2", "pz3"], true))
	var tank := art.build("axis", _b(["medium", 1], ["light", 0], ["light", 0]))
	for k: String in _surface_albedo_paths(tank):
		assert_false(_surface_albedo_paths(tank)[k][1], k)
	tank.free()


func test_real_olive_files_when_present_are_used() -> void:
	var paint: Dictionary = _art.view()["allied_paint"]
	var used := 0
	for id: String in paint["ids"]:
		if not FileAccess.file_exists(str(paint["texture"]) % [id, id]):
			continue
		used += 1
		var tank := GarageBuilder.build_parts({"model": id, "art_id": id}, {"model": id, "art_id": id}, {"model": id, "art_id": id})
		assert_gt(_art.apply_paint(tank, "allies"), 0, id)
		var ov := (_node(tank, "Hull") as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial
		assert_not_null(ov, id)
		assert_ne((ov.get_shader_parameter("albedo_map") as Texture2D).resource_path, "res://assets/textures/tanks/%s/%s_albedo.png" % [id, id])
		tank.free()
	pass_test("olive files present for %d listed ids (0 = artist's files not in yet)" % used)

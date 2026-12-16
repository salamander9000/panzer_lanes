extends RefCounted
## The part combinations of the modular garage, enumerated from the data (`data/view/garage_playground.json` through [GarageArt], compatibility from
## `data/garage/playground.json` > rules.incompatible), for tests/unit/test_garage_seams.gd and tools/garage_side_views.gd. Nothing is listed by hand,
## so every entry that is added later is covered: [method parts] lists every distinct hull / turret / gun entry of every tier (T0-T5) and
## the tests cross them completely (every turret on every hull, every allowed gun on every turret, every casemate with every allowed gun), so a T4
## hull meets the T0-T3 turrets, a T4 turret the T0-T3 guns and a T4 gun the T0-T3 turrets automatically. No class_name: use `preload("res://tests/unit/garage_seam_combos.gd")`.

const FACTIONS: Array[String] = ["axis", "allies"]
const SLOT_FAMILIES: Dictionary = {
	"hull": ["light", "medium", "heavy"],
	"turret": ["light", "medium", "heavy"],
	"gun": ["light", "medium", "heavy", "autocannon", "howitzer"],
}
const DATA_PATH: String = "res://data/garage/playground.json"


## `rules.incompatible` of the playground data: [{mount, gun, ...}].
static func incompatible() -> Array:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	return ((parsed as Dictionary).get("rules", {}) as Dictionary).get("incompatible", []) as Array


## True when mount family [param mount] (light / medium / heavy / casemate) cannot carry gun family [param gun].
static func denied(rules: Array, mount: String, gun: String) -> bool:
	for r: Variant in rules:
		if str((r as Dictionary).get("mount", "")) == mount and str((r as Dictionary).get("gun", "")) == gun:
			return true
	return false


## The distinct parts of [param slot] for [param faction]: `{key: "model|part", art_id, family, tier, families: every family it appears in, tiers: every
## tier it appears at}`; the first family / tier of each is the one to build it with. The shared T0 starter counts as light T0.
static func parts(art: GarageArt, faction: String, slot: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var by_key := {}
	for fam: String in SLOT_FAMILIES[slot]:
		for tier in range(0, 6):
			if tier == 0 and fam != "light":
				continue
			var e := art.entry(faction, slot, fam, tier)
			if e.is_empty():
				continue
			var key := "%s|%s" % [e["model"], e["part"]]
			if not by_key.has(key):
				by_key[key] = {"key": key, "art_id": str(e["art_id"]), "family": fam, "tier": tier, "families": [fam], "tiers": [tier]}
				out.append(by_key[key])
			else:
				if fam not in (by_key[key]["families"] as Array):
					(by_key[key]["families"] as Array).append(fam)
				if tier not in (by_key[key]["tiers"] as Array):
					(by_key[key]["tiers"] as Array).append(tier)
	return out


## The distinct casemates for [param faction]: `{key, art_id, family (hull), tier (hull), real: bool}`; a real casemate is its own hull + superstructure
## model, the rest are the wedge proxy on the hull of that family / tier (one per distinct hull).
static func casemates(art: GarageArt, faction: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	for fam: String in ["medium", "heavy"]:
		for tier in range(1, 6):
			var ce := art.casemate_entry(faction, fam, tier)
			if ce.is_empty():
				continue
			var real := not bool(ce.get("proxy", false))
			var h := art.entry(faction, "hull", fam, tier)
			var key := ("real:" + str(ce["art_id"])) if real else ("wedge:%s|%s" % [h["model"], h["part"]])
			if seen.has(key):
				continue
			seen[key] = true
			out.append({"key": key, "art_id": ("casemate " + str(ce["art_id"])) if real else ("wedge on " + str(h["art_id"])),
				"family": fam, "tier": tier, "real": real})
	return out


## The first casemate of [param faction] that is still the wedge proxy (`{family, tier}`), or `{}` when every casemate has real art.
static func wedge_casemate(art: GarageArt, faction: String) -> Dictionary:
	for c in casemates(art, faction):
		if not bool(c["real"]):
			return {"family": c["family"], "tier": c["tier"]}
	return {}


## The build dictionary of the sim shape `{hull, turret, gun, engine, radio, casemate}` for [method GarageArt.build].
static func build_dict(hull: Dictionary, turret: Dictionary, gun: Dictionary, casemate: bool = false) -> Dictionary:
	return {"hull": {"family": hull["family"], "tier": hull["tier"]}, "turret": {"family": turret["family"], "tier": turret["tier"]},
		"gun": {"family": gun["family"], "tier": gun["tier"]}, "engine": {"family": "standard", "tier": 0},
		"radio": {"family": "standard", "tier": 0}, "casemate": casemate}


## True when some family of [param turret] (a [method parts] item) can carry some family of [param gun].
static func turret_gun_ok(rules: Array, turret: Dictionary, gun: Dictionary) -> bool:
	for m: String in turret["families"]:
		for g: String in gun["families"]:
			if not denied(rules, m, g):
				return true
	return false


## True when some family of [param gun] fits a casemate.
static func casemate_gun_ok(rules: Array, gun: Dictionary) -> bool:
	for g: String in gun["families"]:
		if not denied(rules, "casemate", g):
			return true
	return false


## The first node called [param name] below [param root] (a Node3D).
static func node(root: Node, name: String) -> Node3D:
	return root.find_child(name, true, false) as Node3D


## The part that sits on the hull in a built tank: the wedge `Casemate`, else the `Turret` (a real superstructure is a `Turret` too).
static func upper_of(tank: Node) -> MeshInstance3D:
	var c := node(tank, "Casemate")
	return (c if c != null else node(tank, "Turret")) as MeshInstance3D


## The seams of a built tank (see [GarageFit]): `{upper_hull: gap of the turret / casemate underside to the hull, gun_upper: gap of the gun's seat to the
## turret / casemate (both read 0 when touching or sunk in by up to the seating overlap), mantlet_over: how far the mantlet wings overhang the turret's sides (negative = they fit; -INF = no mantlet)}`, all metres.
## [param cap] is the farthest gap measured (a bigger one reads as [param cap]).
static func seams(tank: Node3D, cap: float = 1.0) -> Dictionary:
	var hull := node(tank, "Hull") as MeshInstance3D
	var upper := upper_of(tank)
	var gun := node(tank, "Gun") as MeshInstance3D
	var m := GarageFit.mantlet_measure(upper, gun)
	var over := -INF
	if str(m["state"]) == "measured":
		over = maxf(float(m["wing_pos"]) - float(m["avail_pos"]), float(m["wing_neg"]) - float(m["avail_neg"]))
	return {"upper_hull": _seated(GarageFit.turret_gap(hull, upper, tank, cap)), "gun_upper": _seated(GarageFit.gun_gap(upper, gun, tank, cap)),
		"mantlet_over": over}


## A part sunk by the seating overlap reads as touching (0), not as 1 cm.
static func _seated(gap: float) -> float:
	return 0.0 if gap <= GarageFit.OVERLAP_M + 0.0005 else gap

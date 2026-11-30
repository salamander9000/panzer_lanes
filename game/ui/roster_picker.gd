class_name RosterPicker
extends RefCounted
## The model of the tank pickers (start panel, pause-menu loadout, the bot's tank): which families of the rosters
## (`data/rosters/<side>.json`, ADR 0026) a player may list, per tier and side, and which configurations each has. Pure data, no
## nodes; the [LoadoutPanel] fills its lists from it and holds no rule of its own.
##
## **Built or planned.** A roster entry `{id}` without `planned` is a built family: its tank file exists, its configurations come
## from the file ([method SandboxSettings.configurations]; a planned configuration in the file is listed but not selectable). An
## entry with `planned: true` is a family that is not built: it is listed (name, nation, its planned configurations from the roster)
## but not selectable ("later"). A tank file that no roster lists (the Phase 1 duel tanks Pz IV H, Tiger I) is still offered, as a
## built family of its file's tier (`in_roster` false), so the old duel loadouts keep working.

## Short nation tags of the pickers' texts.
const _NATION_TAGS: Dictionary = {"germany": "DE", "usa": "US", "uk": "UK"}
const _SIDE_ORDER: Array[String] = ["allies", "germany"]


## Every family of [param side]'s roster in tier then roster order, then the side's tank files the roster does not list (by
## tier, id). Entry: `{id, side, tier, name, nation, built, selectable, in_roster, note, configurations}`; `configurations` is
## `[{id, name, role, price, planned, selectable, e}]` (the shape of [method SandboxSettings.configurations]; for a planned
## family `e` is the raw E ability id of the roster entry and everything is `planned` / not selectable). A side without a roster
## lists just its tank files.
static func families(db: DataDB, side: String) -> Array[Dictionary]:
	return families_of(db, side, db.roster(side) if db.has_roster(side) else {})


## [method families] over an explicit roster dictionary [param roster] (`{tiers: [{tier, families: [...]}]}`), so tests can
## try entries the data does not have.
static func families_of(db: DataDB, side: String, roster: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: Dictionary = {}
	var tiers: Array = roster.get("tiers", []) if roster.get("tiers") is Array else []
	for entry: Variant in tiers:
		if not (entry is Dictionary) or not ((entry as Dictionary).get("families") is Array):
			continue
		var tier := int((entry as Dictionary).get("tier", 0))
		for f: Variant in (entry as Dictionary)["families"]:
			if not (f is Dictionary) or not ((f as Dictionary).get("id") is String):
				continue
			var fam: Dictionary = f
			var id := str(fam["id"])
			if seen.has(id):
				continue
			seen[id] = true
			var planned := fam.get("planned") is bool and bool(fam["planned"])
			if planned:
				out.append(_planned_family(db, side, tier, fam))
			elif db.has_tank(id):
				out.append(_built_family(db, side, tier, id, true))
			# a built entry without a tank file is a data error the validator reports; the picker just skips it
	var extra: Array[Dictionary] = []
	for id in db.tank_ids(side):
		if not seen.has(id):
			extra.append(_built_family(db, side, int(db.tank(id).get("tier", 0)), id, false))
	extra.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["tier"]) < int(b["tier"]) or (int(a["tier"]) == int(b["tier"]) and str(a["id"]) < str(b["id"])))
	out.append_array(extra)
	return out


## The families of both sides: allies first, then germany (each as [method families]).
static func all_families(db: DataDB) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for side in _SIDE_ORDER:
		out.append_array(families(db, side))
	return out


## The families of [param side] at [param tier] (a subset of [method families], same order).
static func families_at(db: DataDB, side: String, tier: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f in families(db, side):
		if int(f["tier"]) == tier:
			out.append(f)
	return out


## The entry of family [param id] over both sides, or an empty dictionary.
static func find(db: DataDB, id: String) -> Dictionary:
	for f in all_families(db):
		if f["id"] == id:
			return f
	return {}


## Picker text of a family: "T2 US · Sherman M4" and "  (later)" for one that is not built.
static func family_text(f: Dictionary) -> String:
	var tag := str(_NATION_TAGS.get(str(f.get("nation", "")), str(f.get("side", "")).to_upper()))
	var text := "T%d %s · %s" % [int(f["tier"]), tag, f["name"]]
	if not bool(f["built"]):
		text += "  (later)"
	return text


## Picker text of a configuration (`SandboxSettings.configurations` entry): "name  [role, E ability]", "(later)" when it is planned.
static func config_text(db: DataDB, c: Dictionary) -> String:
	var text := "%s  [%s, E %s]" % [c["name"], c["role"], SandboxSettings.ability_name(db, str(c["e"]))]
	if bool(c["planned"]):
		text += "  (later)"
	return text


static func _built_family(db: DataDB, side: String, tier: int, id: String, in_roster: bool) -> Dictionary:
	var t := db.tank(id)
	return {
		"id": id, "side": side, "tier": tier, "name": str(t.get("name", id)), "nation": str(t.get("nation", "")),
		"built": true, "selectable": true, "in_roster": in_roster, "note": "",
		"configurations": SandboxSettings.configurations(db, id),
	}


static func _planned_family(db: DataDB, side: String, tier: int, fam: Dictionary) -> Dictionary:
	var configs: Array[Dictionary] = []
	var legacy: Dictionary = db.abilities().get("legacy_ids", {})
	for c: Variant in fam.get("configurations", []):
		if not (c is Dictionary):
			continue
		var ab: Dictionary = (c as Dictionary).get("abilities", {}) if (c as Dictionary).get("abilities") is Dictionary else {}
		var e := str(ab.get("E", ""))
		configs.append({
			"id": str((c as Dictionary).get("id", "")), "name": str((c as Dictionary).get("name", (c as Dictionary).get("id", ""))),
			"role": str((c as Dictionary).get("role", "")), "price": 0, "planned": true, "selectable": false,
			"e": str(legacy.get(e, e)),
		})
	return {
		"id": str(fam["id"]), "side": side, "tier": tier, "name": str(fam.get("name", fam["id"])),
		"nation": str(fam.get("nation", "")), "built": false, "selectable": false, "in_roster": true,
		"note": str(fam.get("note", "")), "configurations": configs,
	}

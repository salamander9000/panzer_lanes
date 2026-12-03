class_name TankConfigs
extends RefCounted
## Chassis families and their configurations (ADR 0026, 0028). A tank file is a family; its `configurations` array (see
## `data/README.md`) lists the ways to field it. A tank file **without** `configurations` has one implicit
## configuration, `stock`, built from its top-level `role`, `abilities`, `upgrades.guns` (or just its `gun`) at price 0.
## Pure static helpers over raw tank dictionaries: the validator ([DataDB]) and [TankDef] share these, so the rules
## (what a loadout may name) live in one place.

## Id of the implicit configuration of a tank without `configurations`.
const IMPLICIT_ID: String = "stock"
## Keys of a loadout. `hull` (a hull step id of the family's `hulls`) and `ammo` (a round id of the fitted gun) belong to the upgrade tree
## (progression overhaul); "" or absent = hull step 1 / the gun's default round.
const LOADOUT_KEYS: Array[String] = ["configuration", "gun", "kit", "engine", "hull", "ammo"]
## The loadout keys that may be "" (= the default: step 1 / the default round).
const OPTIONAL_KEYS: Array[String] = ["hull", "ammo"]


## True when tank data [param t] has an explicit `configurations` array.
static func has_explicit(t: Dictionary) -> bool:
	return t.get("configurations") is Array


## Every configuration of tank data [param t] (dictionaries, planned ones included, in file order): the explicit
## `configurations`, else the one implicit `stock` configuration.
static func list(t: Dictionary) -> Array:
	var out: Array = []
	if has_explicit(t):
		for c: Variant in t["configurations"]:
			if c is Dictionary:
				out.append(c)
		return out
	var guns: Array = []
	var up: Variant = t.get("upgrades")
	if up is Dictionary and (up as Dictionary).get("guns") is Array:
		guns = (up as Dictionary)["guns"]
	else:
		guns = [{"gun": str(t.get("gun", "")), "price": 0, "stock": true, "requires": null}]
	var abilities: Variant = t.get("abilities")
	out.append({
		"id": IMPLICIT_ID, "name": str(t.get("name", "")), "role": str(t.get("role", "")), "price": 0, "stock": true,
		"abilities": abilities if abilities is Dictionary else {}, "guns": guns,
	})
	return out


## The configuration [param config_id] of [param t], or an empty dictionary.
static func get_config(t: Dictionary, config_id: String) -> Dictionary:
	for c: Dictionary in list(t):
		if str(c.get("id", "")) == config_id:
			return c
	return {}


## True for a configuration that is not built yet (`"planned": true`).
static func is_planned(c: Dictionary) -> bool:
	return c.get("planned") is bool and bool(c["planned"])


## Id of the stock configuration (the built one with `stock: true`; `stock` for a tank without `configurations`); "" if
## there is none (invalid data).
static func stock_id(t: Dictionary) -> String:
	for c: Dictionary in list(t):
		if not is_planned(c) and c.get("stock") is bool and bool(c["stock"]):
			return str(c.get("id", ""))
	return ""


## Id of the stock gun of configuration [param config_id] (its `guns` entry with `stock: true`); the tank's `gun` when
## the configuration or a stock entry is missing.
static func stock_gun_id(t: Dictionary, config_id: String) -> String:
	var c := get_config(t, config_id)
	if c.get("guns") is Array:
		for e: Variant in c["guns"]:
			if e is Dictionary and e.get("stock") is bool and bool(e["stock"]):
				return str(e.get("gun", ""))
	return str(t.get("gun", ""))


## Ids of the guns of configuration [param c] (`guns` entries).
static func gun_ids(c: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if c.get("guns") is Array:
		for e: Variant in c["guns"]:
			if e is Dictionary and e.get("gun") is String:
				out.append(str(e["gun"]))
	return out


## The hull steps of tank data [param t] (`hulls`, in order; empty for a tank without them).
static func hulls(t: Dictionary) -> Array:
	var out: Array = []
	if t.get("hulls") is Array:
		for h: Variant in t["hulls"]:
			if h is Dictionary:
				out.append(h)
	return out


## Index (0 = step 1) of hull step [param hull_id] in [param t]'s `hulls`; -1 when there is none ("" and a tank without hulls included).
static func hull_index(t: Dictionary, hull_id: String) -> int:
	var list := hulls(t)
	for i in list.size():
		if str((list[i] as Dictionary).get("id", "")) == hull_id:
			return i
	return -1


## The rounds of the gun-line entry of [param gun_id] in configuration [param config_id] that can be unlocked (`ammo` of the entry: `{id, xp, fee}`
## in shop order); empty when the entry has none.
static func entry_rounds(t: Dictionary, config_id: String, gun_id: String) -> Array:
	var out: Array = []
	var cfg := get_config(t, config_id)
	if cfg.get("guns") is Array:
		for e: Variant in cfg["guns"]:
			if e is Dictionary and str(e.get("gun", "")) == gun_id and e.get("ammo") is Array:
				for r: Variant in e["ammo"]:
					if r is Dictionary:
						out.append(r)
	return out


## The "fully upgraded" loadout of tank data [param t] (sandbox / batch `full`): the last hull step (`hull`, only for a tank with `hulls`), the
## line's `upgrade` (a built configuration with `slot: "upgrade"`, else a gun-line entry with `slot: "upgrade"` of any built configuration; none
## = the stock configuration and gun) and the gun's default round (no `ammo` key). Always has `configuration` and `gun`. Valid by construction
## ([method loadout_problems] empty); `{}` for a tank without any configuration data.
static func full_loadout(t: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var config_id := stock_id(t)
	var gun_id := stock_gun_id(t, config_id)
	var found := false
	for c: Dictionary in list(t):   # an upgrade configuration first
		if not is_planned(c) and str(c.get("slot", "")) == "upgrade":
			config_id = str(c.get("id", ""))
			gun_id = _first_gun_id(c)
			found = true
			break
	if not found:
		for c: Dictionary in list(t):
			if is_planned(c) or not (c.get("guns") is Array):
				continue
			for e: Variant in c["guns"]:
				if e is Dictionary and str(e.get("slot", "")) == "upgrade":
					config_id = str(c.get("id", ""))
					gun_id = str(e.get("gun", ""))
					found = true
					break
			if found:
				break
	if config_id == "":
		return out
	out["configuration"] = config_id
	out["gun"] = gun_id if gun_id != "" else _first_gun_id(get_config(t, config_id))
	var steps := hulls(t)
	if not steps.is_empty():
		out["hull"] = str((steps[steps.size() - 1] as Dictionary).get("id", ""))
	return out


## [param loadout] with its `full` marker expanded: [method full_loadout] of [param t] with the explicit keys laid over it (explicit wins; the full
## gun is dropped when an explicit `configuration` differs from the full one, so it never names a gun of another configuration). Without the
## marker the loadout is returned as it is (a copy); the marker never stays in the result.
static func resolve_full(t: Dictionary, loadout: Dictionary) -> Dictionary:
	var out: Dictionary = loadout.duplicate()
	if not out.erase("full"):
		return out
	var full := full_loadout(t)
	if out.has("configuration") and full.has("configuration") and str(out["configuration"]) != str(full["configuration"]):
		full.erase("gun")
	return full.merged(out, true)


## The gun of configuration [param c] that comes with it: its `stock` entry, else the first entry ("" for none).
static func _first_gun_id(c: Dictionary) -> String:
	var ids := gun_ids(c)
	if c.get("guns") is Array:
		for e: Variant in c["guns"]:
			if e is Dictionary and e.get("stock") is bool and bool(e["stock"]):
				return str(e.get("gun", ""))
	return ids[0] if not ids.is_empty() else ""


## Ids of the family-wide upgrade list [param key] (`kit` or `engine`) of tank data [param t] (`upgrades.kits` /
## `upgrades.engines`).
static func family_ids(t: Dictionary, key: String) -> PackedStringArray:
	var out := PackedStringArray()
	var up: Variant = t.get("upgrades")
	if up is Dictionary and (up as Dictionary).get(key + "s") is Array:
		for e: Variant in (up as Dictionary)[key + "s"]:
			if e is Dictionary and e.get(key) is String:
				out.append(str(e[key]))
	return out


## Problems with [param loadout] (`{configuration?, gun?, kit?, engine?, hull?, ammo?}` ids) for tank data [param t] (empty = fine):
## - unknown keys, ids that are not non-empty strings (`hull` and `ammo` may be "" = the default);
## - `configuration` must be a built configuration of the tank (absent = the stock one);
## - `gun` must be in that configuration's `guns` (absent = its stock gun; a tank without `configurations`: its
##   `upgrades.guns`, else its own `gun`);
## - `kit` / `engine` must be in the family's `upgrades` lists and not in the configuration's `exclude_kits` /
##   `exclude_engines`.
## - `hull` must be a hull step id of the tank's `hulls` (a tank without `hulls` has none to name);
## - `ammo` must be a round of the fitted gun: its default round (`default_ammo` of the gun file, from [param guns]: gun id -> gun data; without
##   the gun's data only the rounds listed in the entry's `ammo` pass) or one listed in that gun-line entry's `ammo`.
## - [param tank_ids] (optional: the ids of every tank): an unknown configuration whose id is a tank gets the hint that it is a
##   tank of its own now (ADR 0026 amendment 2026-12-01: the Jagdpanzer IV, Brummbär and M10 left their parent families), so an old
##   `configuration=m10` on the Sherman says "pick tank m10".
## The shop rules (`requires`, price) are not checked: they are the shop's, not the setup's.
static func loadout_problems(t: Dictionary, loadout: Dictionary, tank_ids: PackedStringArray = PackedStringArray(),
		guns: Dictionary = {}) -> PackedStringArray:
	var out := PackedStringArray()
	for key: Variant in loadout:
		if not (key is String) or not LOADOUT_KEYS.has(key):
			out.append("unknown loadout key '%s' (only %s)" % [str(key), ", ".join(LOADOUT_KEYS)])
	var ids_ok: Dictionary = {}
	for key: String in LOADOUT_KEYS:
		if not loadout.has(key):
			continue
		var id: Variant = loadout[key]
		if id is String and id == "" and OPTIONAL_KEYS.has(key):
			continue   # "" = the default hull / round
		if not (id is String) or id == "":
			out.append("loadout %s must be an id string, got %s" % [key, str(id)])
			continue
		ids_ok[key] = true
	var explicit := has_explicit(t)
	var config_id := stock_id(t)
	var cfg: Dictionary = {}
	if ids_ok.has("configuration"):
		config_id = str(loadout["configuration"])
		cfg = get_config(t, config_id)
		if cfg.is_empty():
			var names := PackedStringArray()
			for c: Dictionary in list(t):
				names.append(str(c.get("id", "")))
			if tank_ids.has(config_id):
				out.append("configuration '%s' is now its own tank (ADR 0026 amendment): pick tank %s (this tank has the configurations: %s)" % [
					config_id, config_id, ", ".join(names)])
			else:
				out.append("configuration '%s' does not exist (the tank has: %s)" % [config_id, ", ".join(names)])
		elif is_planned(cfg):
			out.append("configuration '%s' is planned, not built yet" % config_id)
			cfg = {}
	else:
		cfg = get_config(t, config_id)
	if ids_ok.has("gun") and (not ids_ok.has("configuration") or not cfg.is_empty()):
		var gun := str(loadout["gun"])
		if not gun_ids(cfg).has(gun):
			if explicit:
				out.append("gun '%s' is not in the guns of configuration '%s'" % [gun, config_id])
			else:
				out.append("gun '%s' is not in its upgrades.guns" % gun)
	for key: String in ["kit", "engine"]:
		if not ids_ok.has(key):
			continue
		var id := str(loadout[key])
		if not family_ids(t, key).has(id):
			out.append("%s '%s' is not in its upgrades.%ss" % [key, id, key])
		elif not cfg.is_empty() and cfg.get("exclude_%ss" % key) is Array and (cfg["exclude_%ss" % key] as Array).has(id):
			out.append("%s '%s' is excluded by configuration '%s'" % [key, id, config_id])
	if ids_ok.has("hull"):
		var hull_id := str(loadout["hull"])
		if hulls(t).is_empty():
			out.append("hull '%s': the tank has no hull steps" % hull_id)
		elif hull_index(t, hull_id) < 0:
			var names := PackedStringArray()
			for h: Dictionary in hulls(t):
				names.append(str(h.get("id", "")))
			out.append("hull '%s' is not a hull step of the tank (it has: %s)" % [hull_id, ", ".join(names)])
	if ids_ok.has("ammo") and (not ids_ok.has("configuration") or not cfg.is_empty()):
		var round_id := str(loadout["ammo"])
		var fitted := str(loadout["gun"]) if ids_ok.has("gun") else stock_gun_id(t, config_id)
		var listed := false
		for r: Dictionary in entry_rounds(t, config_id, fitted):
			if str(r.get("id", "")) == round_id:
				listed = true
		var is_default := guns.has(fitted) and str((guns[fitted] as Dictionary).get("default_ammo", "ap")) == round_id
		if not listed and not is_default:
			out.append("ammo '%s' is not a round of gun '%s' in configuration '%s' (its default round or one listed in the gun entry's ammo)" % [
				round_id, fitted, config_id])
	return out

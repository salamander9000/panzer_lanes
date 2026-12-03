class_name UpgradeTree
extends RefCounted
## The pure view model of the shop's Upgrades tab as the tank's tree (progression overhaul, `hud.json` `shop.tree`): [method rows] turns
## the sim's [method Shop.upgrade_offers] into display rows (hull steps, configurations, guns with their rounds indented under them).
## **No rules here**: every state is the sim's `reason` of the offer; the numbers a node changes come from the data read-only
## (hull steps: the composed def of each step, guns: the gun file and the tank's reload share, rounds: the offer). Tested in
## tests/unit/test_upgrade_tree.gd.
##
## A row is `{key, kind, depth, name, numbers, tag, xp_text, xp_ok, gold_text, gold_ok, state_text, look, clickable, action, send_kind,
## send_id, tip}` (`kind` = hull / configuration / gun / ammo), a heading `{key, kind: "head" / "xp", text}`.
## `look` is a [ShopModel] state (active = fitted / loaded, owned, buyable, locked); a click sends `action` with `send_kind` and `send_id`
## (the sim's `Shop.check` has the last word).


## The rows for [param offers] (`Shop.upgrade_offers`) of the active tank. [param db] = the data, [param cfg] = `hud.json` `shop`,
## [param rules] = the match's [SimRules] (the hull steps are composed with them), [param gold] = the tank's gold.
static func rows(offers: Dictionary, db: DataDB, cfg: Dictionary, rules: SimRules, gold: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not db.has_tank(str(offers["family"])):
		return out
	var data := db.tank(str(offers["family"]))
	var tree: Dictionary = cfg["tree"]
	var xp := float(offers["tank_xp"])
	var sec: Dictionary = cfg["sections"]
	var body: Array[Dictionary] = []
	var hulls: Array = offers["hulls"]
	if not hulls.is_empty():
		body.append({"key": "head|hull", "kind": "head", "text": str(sec["hull"])})
		var stats := hull_stats(db, str(offers["family"]), str(offers["configuration"]), hulls, rules)
		for i in hulls.size():
			body.append(_hull_row(hulls, i, data, stats, tree, cfg, xp, gold))
	var configs: Array = offers["configurations"]
	if configs.size() > 1:
		body.append({"key": "head|configuration", "kind": "head", "text": str(sec["configuration"])})
		for c: Dictionary in configs:
			body.append(_config_row(c, db, data, tree, cfg, xp, gold))
	var guns: Array = offers["guns"]
	if not guns.is_empty():
		body.append({"key": "head|gun", "kind": "head", "text": str(sec["gun"])})
		var reload_mult := _reload_mult(data, str(offers["configuration"]))
		for g: Dictionary in guns:
			body.append(_gun_row(g, db, tree, cfg, reload_mult, xp, gold))
			var rounds: Array = g.get("rounds", [])
			if rounds.size() > 1:   # a gun with only its standard round has nothing to choose
				for r: Dictionary in rounds:
					body.append(_round_row(r, g, db, tree, cfg, xp, gold))
	for r in body:
		if r["kind"] != "head" and r["look"] == ShopModel.LOCKED and r["state_text"] != "":
			r["tip"] = "%s: %s" % [r["name"], r["state_text"]]   # the reason in full (the state column clips a long gun name)
	if _has_xp_costs(body):
		out.append({"key": "xp", "kind": "xp", "text": str(tree["tank_xp"]) % int(floorf(xp + OwnedFamily.XP_EPS))})
	out.append_array(body)
	return out


static func _has_xp_costs(body: Array[Dictionary]) -> bool:
	for r in body:
		if r["kind"] != "head" and int(r.get("xp_cost", 0)) > 0:
			return true
	return false


# --- numbers ------------------------------------------------------------------------------------------------------------------

## The numbers of every hull step in [param hulls] (the offers' `hulls`) of tank [param tank_id] in configuration [param config_id]: one
## `{front, side, rear, hp, speed_pct}` per step, read from the **composed def** of that step ([method TankDef.compose] with the loadout
## `hull`; step 1 = the family's own numbers): effective armour mm square-on (the one call of [method Armour.expected], the same as
## [TankStats] and the cluster), `max_hp`, and the top-speed change against step 1 in percent. No armour or HP logic of its own.
static func hull_stats(db: DataDB, tank_id: String, config_id: String, hulls: Array, rules: SimRules) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ar := AbilityRules.from_db(db, rules.tick_hz, rules.range_scale, rules.sight_scale)
	var base_speed := 0.0
	for i in hulls.size():
		var loadout := {"configuration": config_id, "hull": str((hulls[i] as Dictionary)["id"]) if i > 0 else ""}
		var d := TankDef.compose(db, tank_id, loadout, rules, 1.0, {}, ar)
		if i == 0:
			base_speed = d.max_fwd_mps
		var s := {"hp": d.max_hp, "speed_pct": roundi((d.max_fwd_mps / base_speed - 1.0) * 100.0) if base_speed > 0.0 else 0}
		for face: String in ["front", "side", "rear"]:
			s[face] = roundi(float(Armour.expected(d.gun, 0.0, d, face, 0.0, rules.armour)["effective_mm"]))
		out.append(s)
	return out


## "F 78 (+18)  S 45  R 38  HP 600 (+60)  speed -3%": step [param index] of [param stats] ([method hull_stats]), with the change against the
## step before in brackets.
static func hull_text(stats: Array[Dictionary], index: int, formats: Dictionary) -> String:
	var s := stats[index]
	var prev: Dictionary = stats[index - 1] if index > 0 else {}
	var parts: Array = []
	for key: String in ["front", "side", "rear", "hp"]:
		parts.append(int(s[key]))
		parts.append(str(formats["delta"]) % (int(s[key]) - int(prev[key])) if not prev.is_empty() and int(s[key]) != int(prev[key]) else "")
	var text := str(formats["hull"]) % [parts[0], parts[1], parts[2], parts[3], parts[4], parts[5], parts[6], parts[7]]
	if int(s["speed_pct"]) != 0:
		text += str(formats["speed"]) % int(s["speed_pct"])
	return text


## A number for a readout without trailing zeros: 3, 3.5 (one decimal).
static func num1(v: float) -> String:
	return ("%.1f" % v).trim_suffix(".0")


## "dmg 140  reload 4.1 s  pen 108": [param gun_id]'s damage and penetration (whole numbers, like the cluster's) and its reload (times the tank's [param reload_mult]) and the penetration of its standard
## round [param pen] (-1 = unknown, shows the gun file's own default round). A magazine gun shows its rounds and the clip reload.
static func gun_text(db: DataDB, gun_id: String, reload_mult: float, pen: float, formats: Dictionary) -> String:
	if not db.has_gun(gun_id):
		return str(formats["none"])
	var d := db.gun(gun_id)
	var dmg := float(d["damage"])
	var reload := float(d["reload_s"]) * reload_mult
	if pen < 0.0:
		var rounds: Dictionary = d["ammo"]
		var def_id := str(d.get("default_ammo", "ap"))
		var r: Dictionary = rounds.get(def_id, {})
		pen = float(r.get("pen_mm", 0.0))
		dmg *= float(r.get("damage_mult", 1.0))
	var mag: Variant = d.get("magazine")
	if mag is Dictionary:
		return str(formats["gun_mag"]) % [str(roundi(dmg)), int((mag as Dictionary)["rounds"]), num1(reload), str(roundi(pen))]
	return str(formats["gun"]) % [str(roundi(dmg)), num1(reload), str(roundi(pen))]


## The reload share of the tank's configuration [param config_id]: its `reload_mult`, else the family's, else 1.
static func _reload_mult(data: Dictionary, config_id: String) -> float:
	var c := TankConfigs.get_config(data, config_id)
	return float(c.get("reload_mult", data.get("reload_mult", 1.0)))


# --- rows ---------------------------------------------------------------------------------------------------------------------

static func _hull_row(hulls: Array, i: int, data: Dictionary, stats: Array[Dictionary], tree: Dictionary, cfg: Dictionary, xp: float, gold: int) -> Dictionary:
	var h: Dictionary = hulls[i]
	var fitted := bool(h["fitted"])
	var owned := bool(h["owned"])
	var reason := str(h["reason"])
	var look := ShopModel.ACTIVE if fitted else (ShopModel.OWNED if owned else (ShopModel.BUYABLE if reason == "" else ShopModel.LOCKED))
	var prev_name := str((hulls[i - 1] as Dictionary)["name"]) if i > 0 else ""
	var row := _row("hull|%s" % h["id"], "hull", 0, str(h["name"]), hull_text(stats, i, tree["formats"]), str(h["tag"]), tree)
	_costs(row, int(h["xp"]), int(h["fee"]), owned, reason, xp, gold, tree)
	_state(row, look, reason, str(h["action"]), "hull", str(h["id"]), {"requires_name": prev_name}, xp, gold, cfg, tree)
	row["tip"] = str(h["name"])   # (the data `note` is a free reference text, not a label)
	return row


static func _config_row(c: Dictionary, db: DataDB, data: Dictionary, tree: Dictionary, cfg: Dictionary, xp: float, gold: int) -> Dictionary:
	var id := str(c["id"])
	var stock_gun := TankConfigs.stock_gun_id(data, id)
	var planned := bool(c["planned"])
	var numbers := str((tree["formats"] as Dictionary)["none"])   # a planned configuration has no numbers yet
	if stock_gun != "" and not planned:
		numbers = gun_text(db, stock_gun, _reload_mult(data, id), -1.0, tree["formats"])
	var row := _row("configuration|%s" % id, "configuration", 0, "%s (%s)" % [c["name"], c["role"]], numbers, str(c["tag"]), tree)
	var owned := bool(c["owned"])
	var reason := str(c["reason"])
	if not planned:
		_costs(row, int(c["xp"]), int(c["price"]), owned, reason, xp, gold, tree)
	var look := ShopModel.offer_state(c)
	var requires := {"requires_name": ""}
	_state(row, look, reason, str(c["action"]), "configuration", id, requires, xp, gold, cfg, tree)
	row["tip"] = "%s (%s)" % [c["name"], c["role"]]
	return row


static func _gun_row(g: Dictionary, db: DataDB, tree: Dictionary, cfg: Dictionary, reload_mult: float, xp: float, gold: int) -> Dictionary:
	var id := str(g["id"])
	var pen := -1.0
	for r: Dictionary in g.get("rounds", []):
		if bool(r["default"]):
			pen = float(r["pen"])
	var row := _row("gun|%s" % id, "gun", 0, str(g["name"]), gun_text(db, id, reload_mult, pen, tree["formats"]), str(g["tag"]), tree)
	var owned := bool(g["owned"])
	var reason := str(g["reason"])
	_costs(row, int(g["xp"]), int(g["price"]), owned, reason, xp, gold, tree)
	var req_id := str(g["requires"])
	var req_name := str(db.gun(req_id).get("name", req_id)) if req_id != "" and db.has_gun(req_id) else req_id
	_state(row, ShopModel.offer_state(g), reason, str(g["action"]), "gun", id, {"requires_name": req_name}, xp, gold, cfg, tree)
	row["tip"] = SandboxSettings.gun_line(db, id)
	return row


static func _round_row(r: Dictionary, g: Dictionary, db: DataDB, tree: Dictionary, cfg: Dictionary, xp: float, gold: int) -> Dictionary:
	var gun_id := str(g["id"])
	var rid := str(r["id"])
	var src: Dictionary = (db.gun(gun_id)["ammo"] as Dictionary).get(rid, {})
	var fmt: Dictionary = tree["formats"]
	var tag := str(src.get("tag", ""))
	var numbers := str(fmt["round"]) % [str(roundi(float(r["pen"]))), str(roundi(float(r["damage"])))]
	var row := _row("ammo|%s/%s" % [gun_id, rid], "ammo", 1, str(r["name"]), numbers, tag, tree)
	if bool(r["default"]):
		row["tag"] = str(tree["round_default_tag"])
	var owned := bool(r["owned"])
	var reason := str(r["reason"])
	_costs(row, int(r["xp"]), int(r["fee"]), owned, reason, xp, gold, tree)
	var fitted := bool(g["equipped"])
	var loaded := bool(r["loaded"]) and fitted   # only the fitted gun has a round loaded (the offer's `loaded` is the round last used in another gun)
	var look := ShopModel.ACTIVE if loaded else (ShopModel.OWNED if owned and reason == "" else (ShopModel.LOCKED if owned or reason != "" else ShopModel.BUYABLE))
	_state(row, look, reason, str(r["action"]), "ammo", str(r["shop_id"]), {"requires_name": str(g["name"])}, xp, gold, cfg, tree)
	if bool(r["default"]) and not bool(g["owned"]):
		row["state_text"] = ""   # the standard round of a gun you do not own yet: nothing to say
		row["look"] = ShopModel.LOCKED
		row["clickable"] = false
	row["loaded"] = loaded
	row["tip"] = "%s: %s" % [r["name"], str(r["round_kind"]).to_upper()]
	return row


static func _row(key: String, kind: String, depth: int, name: String, numbers: String, tag: String, tree: Dictionary) -> Dictionary:
	return {"key": key, "kind": kind, "depth": depth, "name": name, "numbers": numbers, "tag": (tree["tags"] as Dictionary).get(tag, tag),
			"xp_text": "", "xp_ok": true, "gold_text": "", "gold_ok": true, "xp_cost": 0, "fee": 0, "state_text": "", "look": ShopModel.LOCKED,
			"clickable": false, "action": "", "send_kind": "", "send_id": "", "tip": ""}


## The XP and gold columns of an unowned node: "XP 45 / 60" (the tank's XP against the cost; a node that is not next yet shows the plain cost),
## "180 g"; both coloured by whether you have it. An owned node shows none.
static func _costs(row: Dictionary, xp_cost: int, fee: int, owned: bool, reason: String, xp: float, gold: int, tree: Dictionary) -> void:
	row["xp_cost"] = xp_cost
	row["fee"] = fee
	if owned:
		return
	var f: Dictionary = tree["formats"]
	if xp_cost > 0:
		row["xp_ok"] = xp + OwnedFamily.XP_EPS >= float(xp_cost)
		row["xp_text"] = str(f["xp_cost"]) % xp_cost if reason == "requires" else str(f["xp_have"]) % [int(floorf(xp + OwnedFamily.XP_EPS)), xp_cost]
	if fee > 0:
		row["gold_ok"] = gold >= fee
		row["gold_text"] = str(f["gold"]) % fee
	elif xp_cost == 0:
		row["gold_text"] = str(f["free"])


## Look, text and click of a row from the sim's [param reason]: fitted / loaded, equip / load, buy, or the reason in words. [param action] is what a
## click sends ("" = nothing to click), with [param kind] / [param id].
static func _state(row: Dictionary, look: String, reason: String, action: String, kind: String, id: String, ctx: Dictionary, xp: float, gold: int,
		cfg: Dictionary, tree: Dictionary) -> void:
	var states: Dictionary = tree["states"]
	row["look"] = look
	row["action"] = action
	row["send_kind"] = kind
	row["send_id"] = id
	var text := ""
	match look:
		ShopModel.ACTIVE:
			text = str(states["loaded"] if row["kind"] == "ammo" else states["fitted"])
		ShopModel.OWNED:
			text = str(states["owned"]) if action == "" else str(states["load"] if row["kind"] == "ammo" else states["equip"])
		ShopModel.BUYABLE:
			text = str(states["buy"])
		_:
			var c := ctx.duplicate()
			c["need_gold"] = maxi(int(row["fee"]) - gold, 0)
			c["need_xp"] = maxi(ceili(float(row["xp_cost"]) - xp - OwnedFamily.XP_EPS), 0)
			text = ShopModel.reason_text(reason, cfg["reasons"], c) if reason != "" else str(states["owned"])
	row["state_text"] = text
	row["clickable"] = (look == ShopModel.OWNED or look == ShopModel.BUYABLE) and action != ""

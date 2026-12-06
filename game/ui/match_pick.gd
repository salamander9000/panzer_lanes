class_name MatchPick
extends RefCounted
## The start panel's tank pick in Mode Match (ADR 0036): you start in a tier 0 family in its stock configuration and buy the rest at the
## HQ, so the player's tank list shows only the tier 0 families of both sides (read from the rosters through [RosterPicker]; the pick
## decides your side). Pure list helpers, no nodes and no rules; the shop itself is the sim's.


## The tier 0 families a match can start in: built, selectable, tier 0 in the roster; allies first, then germany (roster order).
static func tier0_families(db: DataDB) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f in RosterPicker.all_families(db):
		if int(f["tier"]) == 0 and bool(f["built"]) and bool(f["selectable"]) and bool(f["in_roster"]):
			out.append(f)
	return out


## Ids of [method tier0_families].
static func tier0_ids(db: DataDB) -> PackedStringArray:
	var out := PackedStringArray()
	for f in tier0_families(db):
		out.append(str(f["id"]))
	return out


## The side (`allies` / `germany`) of the tank [param tank_id] ("" when unknown).
static func side_of(db: DataDB, tank_id: String) -> String:
	return str(db.tank(tank_id).get("side", "")) if db.has_tank(tank_id) else ""


## The first tier 0 family of a side other than [param side] ("" when there is none).
static func opposite_tier0(db: DataDB, side: String) -> String:
	for f in tier0_families(db):
		if str(f["side"]) != side:
			return str(f["id"])
	return ""


## Match mode needs two sides: when the opponent's tank is on the player's side it is replaced by the first tier 0 family of the other
## side (the opponent's configuration goes back to stock). Returns the new tank id, "" when nothing changed.
static func fix_opponent(db: DataDB, settings: SandboxSettings) -> String:
	var side := side_of(db, settings.player.tank_id)
	if side == "" or side_of(db, settings.bot.tank_id) != side:
		return ""
	var other := opposite_tier0(db, side)
	if other == "":
		return ""
	SandboxSettings.set_tank(db, settings.bot, other)
	SandboxSettings.set_loadout(db, settings.bot, {})
	return other


## Puts the seat into [param tank_id] in its stock configuration and stock gun (the match start; the crew stays).
## False when the tank is unknown.
static func set_stock_tank(db: DataDB, seat: SandboxSettings.Seat, tank_id: String) -> bool:
	if not db.has_tank(tank_id):
		return false
	seat.tank_id = tank_id
	SandboxSettings.set_loadout(db, seat, {})
	return true


## The command line's choice for the player's seat, in the one order that works (B302): `--tank=` first (the family in its stock configuration), then
## `--loadout-player=` over that tank (checked against it, not against the tank that was picked before). Either may be empty. Returns the problems as
## texts for the start error line (`unknown tank 'x'`, `--loadout-player: ...`); the loadout is left alone when the tank is unknown.
static func apply_cli_player(db: DataDB, seat: SandboxSettings.Seat, tank_arg: String, loadout_arg: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if tank_arg != "" and not set_stock_tank(db, seat, tank_arg):
		out.append("unknown tank '%s'" % tank_arg)
		return out
	if not loadout_arg.is_empty():
		for problem in SandboxSettings.set_loadout_arg(db, seat, loadout_arg):
			out.append("--loadout-player: %s" % problem)
	return out

class_name SandboxSettings
extends RefCounted
## The tank sandbox's choices (roadmap 2.5): for the player seat and the bot / target seat a tank, configuration, gun, hull step,
## round (kit and engine for a tank without upgrade tree), crew level and skill ranks, plus the switches (abilities on, the bot uses
## them, pen spread). Pure data and lists, no
## nodes: the [LoadoutPanel] only edits a [SandboxSettings.Seat] through the setters here, and a seat built that way is
## valid by construction (what a configuration, gun, hull, round, kit or engine may be comes from [TankConfigs], the crew cap is the
## [method Match.check_setup] rule: ranks spent <= level - 1). The same class builds the readout texts, every number from `data/`.
##
## The duel keeps one instance for the whole session: the start panel and the pause menu edit it, [method apply_to_setup]
## turns it into the [MatchSetup], [method apply_to_match] applies the pen spread to the built match, and the duel
## reads [member bot_abilities] for the bot controller.


## One seat's choices. Ids only; use the `SandboxSettings.set_*` statics to change them so the combination stays valid.
class Seat extends RefCounted:
	var tank_id: String = ""
	## Configuration id (`stock` for a tank without `configurations`).
	var configuration: String = ""
	var gun: String = ""
	## "" = no kit / no engine.
	var kit: String = ""
	var engine: String = ""
	## Hull step id of the tank's `hulls` ("" = step 1; the seat then owns the steps up to it, [method Economy.setup_tank]).
	var hull: String = ""
	## Round id of the fitted gun ("" = the gun's default round).
	var ammo: String = ""
	## Crew level 1..`crew.json max_level`.
	var level: int = 1
	## Skill id -> rank (only ranks above 0 are kept).
	var ranks: Dictionary = {}

	## The loadout dictionary [method MatchSetup.add_seat] takes: always the configuration and the gun, the kit / engine /
	## hull / round only when one is chosen.
	func loadout() -> Dictionary:
		var out: Dictionary = {"configuration": configuration, "gun": gun}
		if kit != "":
			out["kit"] = kit
		if engine != "":
			out["engine"] = engine
		if hull != "":
			out["hull"] = hull
		if ammo != "":
			out["ammo"] = ammo
		return out

	func duplicate_seat() -> Seat:
		var s := Seat.new()
		s.tank_id = tank_id
		s.configuration = configuration
		s.gun = gun
		s.kit = kit
		s.engine = engine
		s.hull = hull
		s.ammo = ammo
		s.level = level
		s.ranks = ranks.duplicate()
		return s


## The player's seat (seat 0 of the setup).
var player: Seat = Seat.new()
## The opponent's seat (seat 1): the still target or a bot, depending on the duel's opponent choice.
var bot: Seat = Seat.new()
## `MatchSetup.abilities_enabled`: false = every ability use is refused.
var abilities_enabled: bool = true
## The bot controller uses its abilities (`BotController.use_abilities`, set by the duel).
var bot_abilities: bool = false
## `MatchSetup.crew_xp`: false in the sandbox, levels only change here.
var crew_xp: bool = false
## Pen spread switch: on = [member pen_spread_frac_on] is applied to the match's `armour.pen_spread_frac`, off = 0 (B081:
## off does not fall back to the data value, which is 0.10 now). Starts on (`view/sandbox.json pen_spread`).
var pen_spread: bool = true
## The "pen spread on" value (`view/duel.json sandbox_pen_spread_frac`).
var pen_spread_frac_on: float = 0.0


## The settings the duel starts with: the tanks and loadouts of `view/duel.json` (`default_player_tank`,
## `default_target_tank`, `default_loadouts`), the switches and the crew level of `view/sandbox.json` when it exists
## (`abilities_enabled`, `bot_abilities`, `crew_xp`, `crew_level`, `pen_spread`; on when the key is missing).
static func defaults(db: DataDB) -> SandboxSettings:
	var s := SandboxSettings.new()
	var duel: Dictionary = db.view("duel") if db.has_view("duel") else {}
	set_tank(db, s.player, str(duel.get("default_player_tank", "")))
	set_tank(db, s.bot, str(duel.get("default_target_tank", "")))
	s.pen_spread_frac_on = float(duel.get("sandbox_pen_spread_frac", 0.0))
	if db.has_view("sandbox"):
		var sb: Dictionary = db.view("sandbox")
		s.abilities_enabled = bool(sb.get("abilities_enabled", s.abilities_enabled))
		s.bot_abilities = bool(sb.get("bot_abilities", s.bot_abilities))
		s.crew_xp = bool(sb.get("crew_xp", s.crew_xp))
		s.pen_spread = bool(sb.get("pen_spread", s.pen_spread))
		var lvl := int(sb.get("crew_level", 1))
		set_level(db, s.player, lvl)
		set_level(db, s.bot, lvl)
	return s


## Adds the two seats to [param setup] (the player first = seat 0, the bot = seat 1, teams [param player_team] /
## [param bot_team]) with their loadouts and crews, and sets `abilities_enabled` and `crew_xp`. The map and start stay
## the caller's.
func apply_to_setup(setup: MatchSetup, player_team: int = 0, bot_team: int = 1) -> void:
	for pair: Array in [[player_team, player], [bot_team, bot]]:
		var seat: Seat = pair[1]
		setup.add_seat(int(pair[0]), seat.tank_id, seat.loadout())
		setup.set_seat_crew(setup.seats.size() - 1, seat.level, seat.ranks)
	setup.abilities_enabled = abilities_enabled
	setup.crew_xp = crew_xp


## The pen spread fraction the sandbox wants: [member pen_spread_frac_on] when the switch is on, else 0.
func pen_spread_frac() -> float:
	return pen_spread_frac_on if pen_spread else 0.0


## Applies the pen spread to a built match like `tools/duel_batch.gd` does (`m.rules.armour.pen_spread_frac`): on = the
## sandbox value, off = 0 written explicitly (the data value of `rules/armour.json` is 0.10 by default).
func apply_to_match(m: Match) -> void:
	m.rules.armour.pen_spread_frac = pen_spread_frac()


# --- seat editing (every setter keeps the seat valid) ---------------------------------------------------------------

## The default loadout of [param tank_id] (`view/duel.json default_loadouts`; {} = the stock configuration).
static func default_loadout(db: DataDB, tank_id: String) -> Dictionary:
	if db.has_view("duel"):
		var all: Variant = db.view("duel").get("default_loadouts")
		if all is Dictionary and (all as Dictionary).get(tank_id) is Dictionary:
			return ((all as Dictionary)[tank_id] as Dictionary).duplicate()
	return {}


## Picks [param tank_id] (an unknown id is ignored) and resets the configuration, gun, kit and engine to its duel default
## loadout. The crew stays.
static func set_tank(db: DataDB, seat: Seat, tank_id: String) -> void:
	if not db.has_tank(tank_id):
		return
	seat.tank_id = tank_id
	var problems := set_loadout(db, seat, default_loadout(db, tank_id))
	if not problems.is_empty():   # a bad default: fall back to the stock configuration
		set_loadout(db, seat, {})


## Sets the whole loadout of the seat's tank from [param loadout] (`{configuration?, gun?, kit?, engine?, hull?, ammo?}`, absent =
## stock configuration / its stock gun / none / hull step 1 / the default round; a `full` marker is expanded first,
## [method TankConfigs.resolve_full]). Returns the problems ([method TankDef.check_loadout]'s rules); the seat is unchanged
## when there are any.
static func set_loadout(db: DataDB, seat: Seat, loadout: Dictionary) -> PackedStringArray:
	var t := db.tank(seat.tank_id)
	var lo := TankConfigs.resolve_full(t, loadout)
	var problems := TankConfigs.loadout_problems(t, lo, db.tank_ids(), _gun_data(db) if lo.has("ammo") else {})
	if not problems.is_empty():
		return problems
	var config_id := str(lo.get("configuration", TankConfigs.stock_id(t)))
	seat.configuration = config_id
	seat.gun = str(lo.get("gun", config_gun(db, seat.tank_id, config_id)))
	seat.kit = str(lo.get("kit", ""))
	seat.engine = str(lo.get("engine", ""))
	seat.hull = str(lo.get("hull", ""))
	seat.ammo = str(lo.get("ammo", ""))
	return PackedStringArray()


static func _gun_data(db: DataDB) -> Dictionary:
	var out: Dictionary = {}
	for gun_id in db.gun_ids():
		out[gun_id] = db.gun(gun_id)
	return out


## The gun that comes with configuration [param config_id]: its stock entry, else its first gun ("" for none).
static func config_gun(db: DataDB, tank_id: String, config_id: String) -> String:
	var t := db.tank(tank_id)
	var ids := guns(db, tank_id, config_id)
	var stock := TankConfigs.stock_gun_id(t, config_id)
	if ids.has(stock) or ids.is_empty():
		return stock
	return ids[0]


## Like the duel's `--loadout-*` rule: an [param arg] naming a configuration or a gun (or `full`) replaces the tank's default
## loadout, otherwise its other keys (kit, engine, hull, ammo) are merged over it. Returns the problems; the seat is unchanged when there are any.
static func set_loadout_arg(db: DataDB, seat: Seat, arg: Dictionary) -> PackedStringArray:
	var base := default_loadout(db, seat.tank_id)
	var replaces := arg.has("configuration") or arg.has("gun") or arg.has("full")
	var loadout: Dictionary = arg.duplicate() if replaces else base.merged(arg, true)
	return set_loadout(db, seat, loadout)


## Picks configuration [param config_id] (a planned or unknown one is refused, false): the gun goes back to its stock gun,
## the round to the default and a kit / engine the configuration excludes is dropped. The hull step stays.
static func set_configuration(db: DataDB, seat: Seat, config_id: String) -> bool:
	var t := db.tank(seat.tank_id)
	var cfg := TankConfigs.get_config(t, config_id)
	if cfg.is_empty() or TankConfigs.is_planned(cfg):
		return false
	seat.configuration = config_id
	seat.gun = config_gun(db, seat.tank_id, config_id)
	seat.ammo = ""
	if not kits(db, seat.tank_id, config_id).has(seat.kit):
		seat.kit = ""
	if not engines(db, seat.tank_id, config_id).has(seat.engine):
		seat.engine = ""
	return true


## Picks gun [param gun_id] of the seat's configuration; false (unchanged) when the configuration does not have it. The round goes back to
## the gun's default.
static func set_gun(db: DataDB, seat: Seat, gun_id: String) -> bool:
	if not guns(db, seat.tank_id, seat.configuration).has(gun_id):
		return false
	if gun_id != seat.gun:
		seat.ammo = ""
	seat.gun = gun_id
	return true


## Picks hull step [param hull_id] ("" = step 1); false (unchanged) when the tank has no such step.
static func set_hull(db: DataDB, seat: Seat, hull_id: String) -> bool:
	if hull_id != "" and TankConfigs.hull_index(db.tank(seat.tank_id), hull_id) < 0:
		return false
	seat.hull = "" if TankConfigs.hull_index(db.tank(seat.tank_id), hull_id) == 0 else hull_id   # step 1 is the plain tank
	return true


## Picks round [param round_id] of the fitted gun ("" = its default round); false (unchanged) when the gun-line entry does not list it.
static func set_ammo(db: DataDB, seat: Seat, round_id: String) -> bool:
	if round_id != "" and not round_ids(db, seat.tank_id, seat.configuration, seat.gun).has(round_id):
		return false
	seat.ammo = round_id
	return true


## Picks kit [param kit_id] ("" = none); false (unchanged) when the family does not offer it for this configuration.
static func set_kit(db: DataDB, seat: Seat, kit_id: String) -> bool:
	if kit_id != "" and not kits(db, seat.tank_id, seat.configuration).has(kit_id):
		return false
	seat.kit = kit_id
	return true


## Picks engine [param engine_id] ("" = none); false (unchanged) when not offered.
static func set_engine(db: DataDB, seat: Seat, engine_id: String) -> bool:
	if engine_id != "" and not engines(db, seat.tank_id, seat.configuration).has(engine_id):
		return false
	seat.engine = engine_id
	return true


## Sets the crew level (clamped to 1..max); ranks above the new cap are removed, the last skills in the list first.
static func set_level(db: DataDB, seat: Seat, level: int) -> void:
	seat.level = clampi(level, 1, max_level(db))
	var order := skill_ids(db)
	order.reverse()
	for id: String in order:
		if ranks_spent(seat) <= seat.level - 1:
			break
		var over := ranks_spent(seat) - (seat.level - 1)
		var rank := int(seat.ranks.get(id, 0))
		var cut := mini(rank, over)
		if cut > 0:
			_store_rank(seat, id, rank - cut)


## Sets the rank of skill [param skill_id], clamped to 0..max rank and to the points left (level - 1 - the ranks spent
## on the other skills); returns the rank that was set. An unknown or not implemented skill sets nothing (0).
static func set_rank(db: DataDB, seat: Seat, skill_id: String, rank: int) -> int:
	if not skill_ids(db).has(skill_id):
		return 0
	var others := ranks_spent(seat) - int(seat.ranks.get(skill_id, 0))
	var cap := mini(max_rank(db, skill_id), maxi(seat.level - 1 - others, 0))
	var applied := clampi(rank, 0, cap)
	_store_rank(seat, skill_id, applied)
	return applied


static func _store_rank(seat: Seat, skill_id: String, rank: int) -> void:
	if rank <= 0:
		seat.ranks.erase(skill_id)
	else:
		seat.ranks[skill_id] = rank


## Ranks spent by [param seat].
static func ranks_spent(seat: Seat) -> int:
	var n := 0
	for id: Variant in seat.ranks:
		n += int(seat.ranks[id])
	return n


## Skill points the seat can still spend: level - 1 - ranks spent.
static func points_left(seat: Seat) -> int:
	return seat.level - 1 - ranks_spent(seat)


# --- the lists the panel offers -----------------------------------------------------------------------------------

## `crew.json max_level`.
static func max_level(db: DataDB) -> int:
	return int(db.crew().get("max_level", 1))


## Implemented skills of `crew.json`, in file order.
static func skill_ids(db: DataDB) -> PackedStringArray:
	var out := PackedStringArray()
	var skills: Dictionary = db.crew().get("skills", {})
	for id: String in skills:
		if bool((skills[id] as Dictionary).get("implemented", true)):
			out.append(id)
	return out


## Highest rank of a skill (the length of its rank arrays).
static func max_rank(db: DataDB, skill_id: String) -> int:
	var skill: Dictionary = (db.crew().get("skills", {}) as Dictionary).get(skill_id, {})
	return CrewRules.max_rank_of(skill) if not skill.is_empty() else 0


## Tank ids the panel offers: allies, then germany, each sorted (every tank with a data file; the built families have
## their configurations, the other duel tanks the implicit stock one).
static func tank_ids(db: DataDB) -> PackedStringArray:
	var out := PackedStringArray()
	for side in ["allies", "germany"]:
		out.append_array(db.tank_ids(side))
	return out


## The configurations of [param tank_id] in file order: `{id, name, role, price, planned, selectable, e}` (`e` = the E
## ability id after the `legacy_ids` mapping, "" for none).
static func configurations(db: DataDB, tank_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t := db.tank(tank_id)
	var legacy: Dictionary = db.abilities().get("legacy_ids", {})
	for c: Dictionary in TankConfigs.list(t):
		var ab: Dictionary = c.get("abilities", {}) if c.get("abilities") is Dictionary else {}
		var e := str(ab.get("E", ""))
		e = str(legacy.get(e, e))
		var planned := TankConfigs.is_planned(c)
		out.append({
			"id": str(c.get("id", "")), "name": str(c.get("name", c.get("id", ""))), "role": str(c.get("role", "")),
			"price": int(c.get("price", 0)), "planned": planned, "selectable": not planned, "e": e,
		})
	return out


## Gun ids of the configuration (its `guns` line, stock gun first as in the file).
static func guns(db: DataDB, tank_id: String, config_id: String) -> PackedStringArray:
	return TankConfigs.gun_ids(TankConfigs.get_config(db.tank(tank_id), config_id))


## The hull steps of the tank in order: `{id, name, step}` (`step` 1-based; empty for a tank without `hulls`).
static func hull_steps(db: DataDB, tank_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var steps := TankConfigs.hulls(db.tank(tank_id))
	for i in steps.size():
		var h: Dictionary = steps[i]
		out.append({"id": str(h.get("id", "")), "name": str(h.get("name", h.get("id", ""))), "step": i + 1})
	return out


## Ids of the rounds [param gun_id] can additionally load on this tank (`ammo` of its gun-line entry, shop order; the default round is the
## "" choice and not in the list).
static func round_ids(db: DataDB, tank_id: String, config_id: String, gun_id: String) -> PackedStringArray:
	var out := PackedStringArray()
	for r: Dictionary in TankConfigs.entry_rounds(db.tank(tank_id), config_id, gun_id):
		out.append(str(r.get("id", "")))
	return out


## Display name of round [param round_id] of gun [param gun_id] (`GunDef.round_name`: the round's `name`, else its kind in capitals); "" = the gun's
## default round.
static func round_name(db: DataDB, gun_id: String, round_id: String = "") -> String:
	if not db.has_gun(gun_id):
		return round_id.to_upper() if round_id != "" else "default"
	return GunDef.from_dict(gun_id, db.gun(gun_id), readout_rules(db)).round_name(round_id)


## Kit ids of the family's `upgrades.kits` the configuration does not exclude.
static func kits(db: DataDB, tank_id: String, config_id: String) -> PackedStringArray:
	return _family_choices(db, tank_id, config_id, "kit")


## Engine ids of the family's `upgrades.engines` the configuration does not exclude.
static func engines(db: DataDB, tank_id: String, config_id: String) -> PackedStringArray:
	return _family_choices(db, tank_id, config_id, "engine")


static func _family_choices(db: DataDB, tank_id: String, config_id: String, key: String) -> PackedStringArray:
	var t := db.tank(tank_id)
	var cfg := TankConfigs.get_config(t, config_id)
	var excluded: Array = cfg.get("exclude_%ss" % key, []) if cfg.get("exclude_%ss" % key) is Array else []
	var out := PackedStringArray()
	for id in TankConfigs.family_ids(t, key):
		if not excluded.has(id):
			out.append(id)
	return out


## Every list for [param tank_id] (and the configuration [param config_id], "" = the stock one; [param gun_id], "" = that configuration's gun, for
## the rounds): `{configurations, guns, kits, engines, hulls, rounds}` (`hulls` = [method hull_steps], `rounds` = [method round_ids]).
static func choices(db: DataDB, tank_id: String, config_id: String = "", gun_id: String = "") -> Dictionary:
	var cid := config_id if config_id != "" else TankConfigs.stock_id(db.tank(tank_id))
	var gid := gun_id if gun_id != "" else config_gun(db, tank_id, cid)
	return {
		"configurations": configurations(db, tank_id), "guns": guns(db, tank_id, cid),
		"kits": kits(db, tank_id, cid), "engines": engines(db, tank_id, cid),
		"hulls": hull_steps(db, tank_id), "rounds": round_ids(db, tank_id, cid, gid),
	}


# --- readouts (all numbers from data) -----------------------------------------------------------------------------

## A number without trailing zeros: 76, 3.5, 11.03.
static func num(v: float) -> String:
	return str(int(roundf(v))) if is_equal_approx(v, roundf(v)) else String.num(v, 2)


## "7.5 cm KwK 40 L/43: pen 110 mm, dmg 100, reload 4 s, 235 m/s, flat, range 50 m" (the flat pen of its default ammo, ADR 0045, APCR
## appended; the range is the preset's, [param preset]; "arcs x3" = gravity multiplier of an arcing gun, ADR 0027).
static func gun_line(db: DataDB, gun_id: String, short: bool = false, preset: String = RangePresets.DEFAULT, round_id: String = "") -> String:
	if not db.has_gun(gun_id):
		return gun_id
	var d := db.gun(gun_id)
	return "%s: %s" % [d.get("name", gun_id), gun_numbers(db, gun_id, short, preset, round_id)]


## "Tungsten-core shot: pen 150, dmg 100" (the numbers of round [param round_id] of the gun, "" = its default round; the name is the round's data
## name, else its kind in capitals): the round selector's option text.
static func round_line(db: DataDB, gun_id: String, round_id: String = "") -> String:
	if not db.has_gun(gun_id):
		return round_name(db, gun_id, round_id)
	var g := GunDef.from_dict(gun_id, db.gun(gun_id), readout_rules(db))
	return "%s: pen %s, dmg %s" % [g.round_name(round_id), num(g.pen_of(round_id)), num(g.base_damage(round_id))]


## The rules a readout composes tanks and guns with: the engagement-range preset [param preset] (range, sight and arc gravity as in a match, ADR 0045).
static func readout_rules(db: DataDB, preset: String = RangePresets.DEFAULT) -> SimRules:
	return SimRules.from_dicts(db.rules("sim"), db.rules("armour"), RangePresets.scale_of(db, preset), RangePresets.arc_gravity_mult_of(db, preset),
		RangePresets.sight_scale_of(db, preset))


## The numbers part of [method gun_line]; [param short] (for option texts, which must not clip) keeps only pen and damage.
static func gun_numbers(db: DataDB, gun_id: String, short: bool = false, preset: String = RangePresets.DEFAULT, round_id: String = "") -> String:
	var d := db.gun(gun_id)
	var g := GunDef.from_dict(gun_id, d, readout_rules(db, preset))
	var shown := g.default_ammo if round_id == "" else round_id   # the round the numbers are about
	var per_round := " x%d" % g.mag_rounds if g.mag_rounds > 0 else ""   # a magazine gun: damage is per round (ADR 0033)
	if short:
		return "pen %s, dmg %s%s" % [num(g.pen_of(shown)), num(g.base_damage(shown)), per_round]
	var reload_text := "reload %s s" % num(g.reload_s)
	if g.mag_rounds > 0:
		reload_text = "%d rounds every %s s, clip reload %s s" % [g.mag_rounds, num(g.mag_interval_s), num(g.reload_s)]
	var text := "pen %s mm, dmg %s%s, %s, %s m/s, %s, range %s m" % [
		num(g.pen_of(shown)), num(g.base_damage(shown)), per_round, reload_text,
		num(g.shell_speed_mps), ("arcs x%s" % num(g.gravity_mult)) if g.arcing else "flat", num(g.max_range_m)]
	if g.ammo.has("apcr") and (round_id == "" or round_id != "apcr"):   # a chosen APCR round is the main numbers already
		text += ", APCR %s mm" % num(g.pen_of("apcr"))
	return text


## "Front plates: +10 mm front, speed x0.97, accel x0.95".
static func kit_line(db: DataDB, kit_id: String) -> String:
	if kit_id == "":
		return "no kit"
	var d := db.kit(kit_id)
	var adds := PackedStringArray()
	var armour: Dictionary = d.get("armour_add", {})
	for face: String in armour:
		adds.append("+%s mm %s" % [num(float(armour[face])), face])
	return "%s: %s, speed x%s, accel x%s" % [d.get("name", kit_id), ", ".join(adds),
		num(float(d.get("speed_mult", 1.0))), num(float(d.get("accel_mult", 1.0)))]


## "HL 120 ...: speed x1.05, accel x1.1, turn x1.05".
static func engine_line(db: DataDB, engine_id: String) -> String:
	if engine_id == "":
		return "no engine upgrade"
	var d := db.engine(engine_id)
	return "%s: speed x%s, accel x%s, turn x%s" % [d.get("name", engine_id), num(float(d.get("speed_mult", 1.0))),
		num(float(d.get("accel_mult", 1.0))), num(float(d.get("turn_mult", 1.0)))]


## "Vision Port Shot (30 s cooldown): the next shot is tighter; ..." ("" for an empty id).
static func ability_line(db: DataDB, ability_id: String) -> String:
	var table: Dictionary = db.abilities().get("abilities", {})
	if ability_id == "" or not table.has(ability_id):
		return ""
	var a: Dictionary = table[ability_id]
	return "%s (%s s cooldown): %s" % [a.get("name", ability_id), num(float(a.get("cooldown_s", 0))), player_note(str(a.get("note", "")))]


## The player-facing start of an ability `note` from `abilities.json`: the role prefix ("Light Q. ") dropped, everything from
## "refused" on and anything in parentheses cut, then the first sentence only.
static func player_note(note: String) -> String:
	var s := note
	var re := RegEx.new()
	re.compile("^[A-Za-z]+ Q\\.\\s+")
	s = re.sub(s, "")
	var cut := s.find("refused")
	if cut >= 0:
		s = s.substr(0, cut)
	re.compile("\\s*\\([^)]*\\)")
	s = re.sub(s, "", true)
	cut = s.find(". ")
	if cut >= 0:
		s = s.substr(0, cut)
	s = s.strip_edges()
	while s.ends_with(";") or s.ends_with(",") or s.ends_with("."):
		s = s.substr(0, s.length() - 1).strip_edges()
	return s + "." if s != "" else ""


## Display name of an ability id ("" = "none").
static func ability_name(db: DataDB, ability_id: String) -> String:
	var table: Dictionary = db.abilities().get("abilities", {})
	if ability_id == "" or not table.has(ability_id):
		return "none"
	return str((table[ability_id] as Dictionary).get("name", ability_id))


## One line for a skill from `crew.json`: "Fast Loader (loader): reload x0.96 / 0.92 / 0.88".
static func skill_line(db: DataDB, skill_id: String, preset: String = RangePresets.DEFAULT) -> String:
	var skills: Dictionary = db.crew().get("skills", {})
	if not skills.has(skill_id):
		return skill_id
	var s: Dictionary = skills[skill_id]
	var parts := PackedStringArray()
	var ranks: Dictionary = s.get("ranks", {})
	for key: String in ranks:
		var vals := PackedStringArray()
		for v: Variant in ranks[key]:
			vals.append(num(float(v) * _sight_factor(key, db, preset)))
		parts.append(_effect_text(key, " / ".join(vals)))
	return "%s (%s): %s" % [s.get("name", skill_id), s.get("member", "?"), ", ".join(parts)]


## The same for the rank the seat has picked: "Fast Loader 2: reload x0.92".
static func skill_pick_line(db: DataDB, skill_id: String, rank: int, preset: String = RangePresets.DEFAULT) -> String:
	var skills: Dictionary = db.crew().get("skills", {})
	if not skills.has(skill_id) or rank <= 0:
		return ""
	var s: Dictionary = skills[skill_id]
	var parts := PackedStringArray()
	var ranks: Dictionary = s.get("ranks", {})
	for key: String in ranks:
		var arr: Array = ranks[key]
		parts.append(_effect_text(key, num(float(arr[clampi(rank, 1, arr.size()) - 1]) * _sight_factor(key, db, preset))))
	return "%s %d: %s" % [s.get("name", skill_id), rank, ", ".join(parts)]


## The sight factor of the preset for the crew effect [param key] (`sight_add_m` is a sight number, [member RangePresets.sight_scale_of]); 1 for the others.
static func _sight_factor(key: String, db: DataDB, preset: String) -> float:
	return RangePresets.sight_scale_of(db, preset) if key == "sight_add_m" else 1.0


## A crew.json effect key and its value text as a short phrase (display only): `reload_mult` + "0.96" -> "reload x0.96",
## `sight_add_m` + "4" -> "sight +4 m", `prep_add_s` -> "prep +1 s", `regen_frac_s` -> "regen 0.0015 of max HP/s".
static func _effect_text(key: String, values: String) -> String:
	var table: Dictionary = {"_mult": ["x", ""], "_add_s": ["+", " s"], "_add_m": ["+", " m"], "_frac_s": ["", " of max HP/s"]}
	for suffix: String in table:
		if key.ends_with(suffix):
			var pre_post: Array = table[suffix]
			return "%s %s%s%s" % [key.trim_suffix(suffix).replace("_", " "), pre_post[0], values, pre_post[1]]
	return "%s %s" % [key.replace("_", " "), values]


## Composed-tank readout of [param seat]: role, HP, speed, face armour (kit included), the gun line, the sight, Q and E with their
## unlock levels, the crew's picks. Composed by [method TankDef.compose] with the crew ranks under the range preset [param preset], so it
## shows exactly what the match builds (gun range and sight included).
static func tank_readout(db: DataDB, seat: Seat, preset: String = RangePresets.DEFAULT) -> String:
	var rules := readout_rules(db, preset)
	var def := TankDef.compose(db, seat.tank_id, seat.loadout(), rules, 1.0, seat.ranks)
	var unlock: Dictionary = db.abilities().get("unlock_level", {})
	var lines := PackedStringArray()
	lines.append("%s, HP %d, %s m/s (reverse %s), turn %s deg/s" % [def.role, def.max_hp, num(def.max_fwd_mps),
		num(def.max_rev_mps), num(rad_to_deg(def.turn_rad_s))])
	var faces := PackedStringArray()
	for face: String in ["front", "side", "rear"]:   # effective mm square-on (the plate's slope counted): the numbers of the Alt plate and the cluster
		if def.plates.has(face):
			faces.append("%s %d" % [face, roundi(float(Armour.expected(def.gun, 0.0, def, face, 0.0, rules.armour)["effective_mm"]))])
	lines.append("armour mm (effective, square-on): %s, roof %s" % [", ".join(faces), num(def.roof_mm)])
	lines.append("Gun: " + gun_line(db, seat.gun, false, preset, seat.ammo))
	lines.append("Round: " + def.gun.round_name(seat.ammo))
	lines.append("Sight %s m, gun range %s m" % [num(def.vision_m), num(def.gun.max_range_m)])
	var steps := hull_steps(db, seat.tank_id)
	if not steps.is_empty():   # a tree tank: the hull step instead of kit and engine
		var idx := maxi(TankConfigs.hull_index(db.tank(seat.tank_id), seat.hull), 0)
		lines.append("Hull: step %d of %d, %s" % [idx + 1, steps.size(), steps[idx]["name"]])
	else:
		lines.append("Kit: " + kit_line(db, seat.kit))
		lines.append("Engine: " + engine_line(db, seat.engine))
	lines.append("Q (from crew level %d): %s" % [int(unlock.get("Q", 1)), ability_line(db, def.ability_q) if def.ability_q != "" else "none"])
	lines.append("E (from crew level %d): %s" % [int(unlock.get("E", 1)), ability_line(db, def.ability_e) if def.ability_e != "" else "none"])
	var picks := PackedStringArray()
	for id in skill_ids(db):
		var line := skill_pick_line(db, id, int(seat.ranks.get(id, 0)), preset)
		if line != "":
			picks.append(line)
	if not picks.is_empty():
		lines.append("Crew: " + "; ".join(picks))
	return "\n".join(lines)

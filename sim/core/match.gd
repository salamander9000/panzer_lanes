class_name Match
extends RefCounted
## One deterministic match: builds the typed defs once, owns the [MatchState] and steps it one tick at a time.
##
## [codeblock]
## var setup := MatchSetup.new()
## setup.map_id = "duel_arena"
## setup.start = "headon"
## setup.add_seat(0, "pz4h")
## setup.add_seat(1, "m4_75", {"gun": "m3_75"})   # optional loadout: configuration, gun, hull, ammo ids
## var m := Match.new(db, setup, 1234)
## var events: Array[SimEvent] = m.step({0: TankCommand.make(1.0), 1: cmd1})
## [/codeblock]
##
## Same data + setup + seed + command stream always gives the same events and [method state_hash].

## Problems found while setting the match up (unknown map / tank / start, not enough starts); empty = ok. With
## errors the match has no tanks.
var errors: PackedStringArray = PackedStringArray()
var rules: SimRules = null
## Tank defs by seat index (= tank id in the match), each composed from the tank data and the seat loadout.
var defs: Array[TankDef] = []
var state: MatchState = MatchState.new()
## Every event since tick 0.
var event_log: Array[SimEvent] = []
var seed_value: int = 0
## False: [member event_log] is not appended to (long batches); [method step] still returns the events.
var keep_log: bool = true
## Optional timing hook for the perf tools (`tools/perf_match.gd`, the desktop probe): when set, [method step] calls `profiler.mark(&"m.<phase>")` at
## the end of each phase and the object reads the clock; the sim itself never does. Null (the default) = no cost and no effect on the state.
var profiler: Object = null
## What [method _compose_seat] needs to build a seat's def again (crew picks change it): the data, the seats, the
## reverse-steering override of the setup.
var _db: DataDB = null
var _seats: Array[Dictionary] = []
var _reverse_override: int = -1


## [param db] must be loaded and valid. [param seed] seeds the match's only random stream (also when the setup has
## errors). [param p_keep_log] false skips the event log.
func _init(db: DataDB, setup: MatchSetup, p_seed: int, p_keep_log: bool = true) -> void:
	seed_value = p_seed
	keep_log = p_keep_log
	state.rng.seed = p_seed
	errors = Match.check_setup(db, setup)
	if not errors.is_empty():
		return
	rules = SimRules.from_dicts(db.rules("sim"), db.rules("armour"), RangePresets.scale_of(db, setup.range_preset), RangePresets.arc_gravity_mult_of(db, setup.range_preset), RangePresets.sight_scale_of(db, setup.range_preset))   # ADR 0043: sight, gun range and lobs follow the preset
	state.ability_rules = AbilityRules.from_db(db, rules.tick_hz, rules.range_scale, rules.sight_scale)
	state.crew_rules = CrewRules.from_db(db, rules.tick_hz)
	state.abilities_enabled = setup.abilities_enabled
	state.crew_xp = setup.crew_xp or (setup.match_rules and not setup.skirmish)   # a match always earns crew XP (ADR 0036); a skirmish follows the setup
	state.map = MapDef.from_dict(setup.map_id, db.map(setup.map_id), rules)
	Scenery.setup(state, db)   # destructible scenery (only a map with `breakable` obstacles): hit points and rules; a fresh MapDef per match, so a second match starts intact
	var tank_defs: Dictionary = {}
	var scenario := setup.start
	if scenario == "random":
		var names := state.map.start_names()
		scenario = names[state.rng.randi_range(0, names.size() - 1)]
	state.start_name = scenario
	var entries: Array = state.map.starts[scenario]
	if setup.start_jitter_m > 0.0 or setup.start_jitter_deg > 0.0:
		entries = Match.jitter_starts(state.map, entries, setup.start_jitter_m, setup.start_jitter_deg, setup.start_jitter_seed)
	_db = db
	_reverse_override = setup.reverse_steer_inverted_override
	var used: Dictionary = {}   # team -> number of seats placed
	for i in setup.seats.size():
		var seat: Dictionary = setup.seats[i]
		_seats.append(seat.duplicate(true))   # the shop changes a seat's tank and loadout: not the setup's dictionary
		var def_key := Match.def_key(seat)
		if not tank_defs.has(def_key):
			tank_defs[def_key] = _compose_seat(seat, seat.get("crew_ranks", {}))
		var team: int = seat["team"]
		var k: int = used.get(team, 0)
		used[team] = k + 1
		var entry := Match._nth_start(entries, team, k)
		var def: TankDef = tank_defs[def_key]
		defs.append(def)
		var tank := TankState.spawn(i, team, def, entry["pos"], entry["heading"])
		tank.crew.level = int(seat.get("crew_level", 1))
		var seat_ranks: Dictionary = seat.get("crew_ranks", {})
		for skill: String in seat_ranks:
			tank.crew.ranks[skill] = int(seat_ranks[skill])
		state.tanks.append(tank)
	if setup.match_rules:
		MatchWorld.setup(state, db, rules, setup.skirmish, setup.waves, setup.depot_start)
		var economy := EconomyRules.from_db(db, rules.tick_hz, rules.sight_scale) if state.match_rules.economy_on else null   # a skirmish has no gold
		if economy != null:
			Economy.setup_tanks(state, economy)


## The def cache key of a seat: tank, loadout (configuration, gun), penetration multiplier and crew ranks (seats that match share one def).
## A seat with a `hull` or `ammo` in its loadout gets them appended (`|hull=<id>`, `|ammo=<id>`) **only when set**: seats without them keep the key they
## always had, and two seats with the same hull and round share a def. The same for the seat's `items` (the sorted ids of the stat items it carries): `|items=<ids>`. (A shared def is never mutated: a per-seat change makes another def.)
static func def_key(seat: Dictionary) -> String:
	var loadout: Dictionary = seat.get("loadout", {})
	var key := "%s|%s|%s|%s|%s" % [seat["tank_id"], loadout.get("configuration", ""), loadout.get("gun", ""),
			str(float(seat.get("pen_mult", 1.0))), Crew.ranks_key(seat.get("crew_ranks", {}))]
	if str(loadout.get("hull", "")) != "":
		key += "|hull=" + str(loadout["hull"])
	if str(loadout.get("ammo", "")) != "":
		key += "|ammo=" + str(loadout["ammo"])
	var items: Array = seat.get("items", [])
	if not items.is_empty():   # stat items (ADR 0040): the sorted ids of the carried ones, only when there are some
		key += "|items=" + ",".join(PackedStringArray(items))
	return key


## Builds the def of tank [param t] again from its seat and its current crew ranks (after a skill pick); hp stays. A deployed tank
## ([method Abilities.is_deployed]) gets its deployed def (the gun of the `deployed` block), any other the mobile one.
func _recompose(t: TankState) -> void:
	var def := _compose_seat(_seats[t.id], t.crew.ranks, Abilities.is_deployed(t))
	defs[t.id] = def
	t.def = def


## Artillery mode (ADR 0051): every tank whose gun does not match its Deploy phase gets the other composed definition: the deployed one exactly
## while [method Abilities.is_deployed] (deploying and packing use the mobile gun and cannot fire), the mobile one otherwise (packed up, or dead:
## death clears the status). Called after the ability requests (packing starts) and after the status step (deploying ends, death).
func _sync_deploy_defs() -> void:
	for t in state.tanks:
		if t.def.gun == null:
			continue   # (a def built by hand may have no gun)
		var want := Abilities.is_deployed(t)
		if want != t.def.gun.deployed:
			_swap_deploy_def(t)


## Composes the def of [param t] again for its current Deploy phase ([method _recompose]); a reload in progress carries over as a fraction of
## the new gun's reload time (the deployed reload is longer), a magazine is clamped to the new size.
func _swap_deploy_def(t: TankState) -> void:
	var old_gun := t.def.gun
	var frac := clampf(t.reload_left_s / old_gun.reload_s, 0.0, 1.0) if old_gun.reload_s > 0.0 else 0.0
	_recompose(t)
	t.reload_left_s = frac * t.def.gun.reload_s
	t.mag_left = mini(t.mag_left, t.def.gun.mag_rounds)


## The shop changed tank [param t]: its seat gets the family [param tank_id] with [param loadout], the def is composed again (crew
## ranks kept), hp: full when [param full_hp], else the same fraction of the new max hp (at least 1). Sends `equipped {tank, tank_id,
## loadout, hp, max_hp}` (the loadout has `hull` / `ammo` only when set). The gun comes loaded (full magazine) only when the family or the gun changed; any other swap (a hull step,
## a configuration with the same gun) keeps the reload state (a magazine is clamped to the new size), so swapping is no free reload.
## A swap that changes the max hp cancels a running repair kit (`item_ended` reason `swap`).
func _equip(t: TankState, tank_id: String, loadout: Dictionary, full_hp: bool, events: Array[SimEvent]) -> void:
	var frac := float(t.hp) / float(maxi(t.max_hp, 1))
	var old_gun_id: String = t.def.gun.id if t.def.gun != null else ""
	var old_family := t.tank_id
	_seats[t.id]["tank_id"] = tank_id
	_seats[t.id]["loadout"] = loadout.duplicate()
	_recompose(t)
	if t.def.max_hp != t.max_hp:
		Items.cancel_repair(state, t, "swap", events)   # (before hp changes: the report of the healed part uses it)
	t.tank_id = tank_id
	t.max_hp = t.def.max_hp
	t.hp = t.max_hp if full_hp else clampi(roundi(frac * float(t.max_hp)), 1, t.max_hp)
	var new_gun_id: String = t.def.gun.id if t.def.gun != null else ""
	if tank_id != old_family or new_gun_id != old_gun_id:
		t.mag_left = t.def.gun.mag_rounds if t.def.gun != null else 0
		t.reload_left_s = 0.0
	elif t.def.gun != null:
		t.mag_left = mini(t.mag_left, t.def.gun.mag_rounds)
	var lo: Dictionary = t.def.loadout.duplicate()
	for key: String in TankConfigs.OPTIONAL_KEYS:   # hull / ammo only when set: a loadout without them has just `configuration` and `gun`
		if str(lo.get(key, "")) == "":
			lo.erase(key)
	events.append(SimEvent.new(state.tick, &"equipped", {"tank": t.id, "tank_id": tank_id, "loadout": lo, "hp": t.hp, "max_hp": t.max_hp}))


## The stat items ([StatMods]) a tank carries, sorted ids of the kind `stat` in its slots (a seat's `items`).
func _carried_stat_items(t: TankState) -> Array:
	var out: Array = []
	if t.econ == null or state.economy == null:
		return out
	for id in t.econ.slot_item:
		var it := state.economy.item(id) if id != "" else null
		if it != null and it.kind == ItemDef.KIND_STAT:
			out.append(id)
	out.sort()
	return out


## An item buy / sell may have changed the stat items [param t] carries: when its list differs from the seat's `items`, the seat gets the new list, the
## def is composed again ([method _recompose]: mobile or deployed) and the hp keeps its **fraction** exactly like [method _equip] (rounded, at least 1,
## never above the new max: a purchase never kills or heals beyond it); a changed max hp cancels a running repair kit (`item_ended` reason `swap`);
## a reload in progress carries over as a fraction of the new reload time (not the wait between two rounds of a magazine burst, `mag_interval_s`, which no item changes). No event of its own (`bought` was sent by the shop).
func _sync_items(t: TankState, events: Array[SimEvent]) -> void:
	var carried := _carried_stat_items(t)
	if carried == (_seats[t.id].get("items", []) as Array):
		return
	var frac := float(t.hp) / float(maxi(t.max_hp, 1))
	var old_gun := t.def.gun
	var reload_frac := 0.0
	var rescale := old_gun != null and old_gun.reload_s > 0.0 \
			and not (old_gun.mag_rounds > 0 and t.mag_left > 0)   # between the rounds of a burst the wait is `mag_interval_s`, which no item changes
	if rescale:
		reload_frac = clampf(t.reload_left_s / old_gun.reload_s, 0.0, 1.0)
	if carried.is_empty():
		_seats[t.id].erase("items")
	else:
		_seats[t.id]["items"] = carried
	_recompose(t)
	if t.def.max_hp != t.max_hp:
		Items.cancel_repair(state, t, "swap", events)
		t.max_hp = t.def.max_hp
		t.hp = clampi(roundi(frac * float(t.max_hp)), 1, t.max_hp)
	if rescale and t.def.gun != null and t.def.gun.reload_s != old_gun.reload_s:
		t.reload_left_s = reload_frac * t.def.gun.reload_s


## Composes the def of [param seat] (tank, loadout, pen multiplier, stat items) with the crew [param ranks] (skill id -> rank); [param deployed]: the deployed def.
func _compose_seat(seat: Dictionary, ranks: Dictionary, deployed: bool = false) -> TankDef:
	var composed := TankDef.compose(_db, seat["tank_id"], seat.get("loadout", {}), rules,
			float(seat.get("pen_mult", 1.0)), ranks, state.ability_rules, deployed, seat.get("items", []))
	if _reverse_override >= 0:
		composed.reverse_steer_inverted = _reverse_override == 1
	return composed


## Problems with [param setup] against [param db] (empty = fine): unknown map, tank or start scenario, no seats, a seat
## team that is not the integer 0 or 1, an invalid seat loadout ([method TankDef.check_loadout]), a pen multiplier
## that is not positive, an unknown range preset, an unknown waves profile of a lane match, a depot start outside -1..1, a skirmish without
## `match_rules`, a reverse-steering override outside -1..1,
## or fewer start entries in the scenario than seats of a team.
static func check_setup(db: DataDB, setup: MatchSetup) -> PackedStringArray:
	var out := PackedStringArray()
	if not db.has_map(setup.map_id):
		out.append("unknown map '%s'" % setup.map_id)
		return out
	if setup.seats.is_empty():
		out.append("no seats")
	if not RangePresets.has(db, setup.range_preset):
		out.append("unknown range preset '%s' (%s)" % [setup.range_preset, ", ".join(RangePresets.ids(db))])
	if not (setup.start_jitter_m >= 0.0) or not (setup.start_jitter_deg >= 0.0) or is_inf(setup.start_jitter_m) or is_inf(setup.start_jitter_deg):
		out.append("start jitter must be a finite number >= 0, got %s m / %s deg" % [str(setup.start_jitter_m), str(setup.start_jitter_deg)])
	if setup.reverse_steer_inverted_override < -1 or setup.reverse_steer_inverted_override > 1:
		out.append("reverse_steer_inverted_override must be -1, 0 or 1, got %d" % setup.reverse_steer_inverted_override)
	for seat in setup.seats:
		if not db.has_tank(seat["tank_id"]):
			out.append("unknown tank '%s'" % seat["tank_id"])
		else:
			out.append_array(TankDef.check_loadout(db, seat["tank_id"], seat.get("loadout", {})))
		if float(seat.get("pen_mult", 1.0)) <= 0.0:
			out.append("seat pen multiplier must be above 0, got %s" % str(seat.get("pen_mult")))
		var team: Variant = seat["team"]
		if typeof(team) != TYPE_INT or (team != 0 and team != 1):
			out.append("seat team must be the integer 0 or 1, got %s" % str(team))
		out.append_array(_check_seat_crew(db, seat))
	if setup.match_rules and not setup.skirmish and db.has_rules("match") and not MatchRules.wave_profile_ids(db.rules("match")).has(setup.waves):
		out.append("unknown waves '%s' (%s)" % [setup.waves, ", ".join(MatchRules.wave_profile_ids(db.rules("match")))])
	if setup.depot_start < -1 or setup.depot_start > 1:
		out.append("depot_start must be -1 (the map's owners), 0 or 1, got %d" % setup.depot_start)
	if setup.skirmish and not setup.match_rules:
		out.append("skirmish needs match_rules (a skirmish is the match core with the rules of rules/skirmish.json)")
	if setup.match_rules:
		var teams: Array[int] = []
		for seat in setup.seats:
			if typeof(seat["team"]) == TYPE_INT and not teams.has(int(seat["team"])):
				teams.append(int(seat["team"]))
		var per_team: Array[int] = [0, 0]
		for seat in setup.seats:
			if typeof(seat["team"]) == TYPE_INT and (seat["team"] == 0 or seat["team"] == 1):
				per_team[int(seat["team"])] += 1
		out.append_array(MatchWorld.check(db, setup.map_id, teams, setup.skirmish, per_team))
	if not out.is_empty():
		return out
	var starts: Dictionary = db.map(setup.map_id)["starts"]
	var scenarios: Array[String] = []
	if setup.start == "random":
		for k: String in starts:
			scenarios.append(k)
	elif starts.has(setup.start):
		scenarios.append(setup.start)
	else:
		out.append("map '%s' has no start '%s'" % [setup.map_id, setup.start])
	for scenario in scenarios:
		for team in [0, 1]:
			var need := 0
			for seat in setup.seats:
				if seat["team"] == team:
					need += 1
			var have := 0
			for entry: Dictionary in starts[scenario]:
				if int(entry["team"]) == team:
					have += 1
			if need > have:
				out.append("start '%s' has %d places for team %d, %d seats" % [scenario, have, team, need])
	return out


## Problems with the crew of one seat ([method MatchSetup.set_seat_crew]): level 1..`crew.max_level`, known implemented
## skill ids, each rank 1..max rank, ranks spent at most `level - 1`. A seat without crew data is level 1, no ranks.
static func _check_seat_crew(db: DataDB, seat: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var level: Variant = seat.get("crew_level", 1)
	var ranks: Variant = seat.get("crew_ranks", {})
	var crew := db.crew()
	var max_level := int(crew.get("max_level", 1))
	if typeof(level) != TYPE_INT or level < 1 or level > max_level:
		out.append("seat crew level must be a whole number 1..%d, got %s" % [max_level, str(level)])
		return out
	if not (ranks is Dictionary):
		out.append("seat crew ranks must be a dictionary skill -> rank")
		return out
	var skills: Dictionary = crew.get("skills", {})
	var spent := 0
	var keys: Array = (ranks as Dictionary).keys()
	keys.sort()
	for key: Variant in keys:
		var skill := str(key)
		var rank: Variant = ranks[key]
		if not skills.has(skill):
			out.append("seat crew: unknown skill '%s'" % skill)
			continue
		if not bool((skills[skill] as Dictionary).get("implemented", true)):
			out.append("seat crew: skill '%s' is not implemented yet" % skill)
			continue
		var max_rank := CrewRules.max_rank_of(skills[skill])
		if typeof(rank) != TYPE_INT or rank < 1 or rank > max_rank:
			out.append("seat crew: skill '%s' rank must be 1..%d, got %s" % [skill, max_rank, str(rank)])
			continue
		spent += int(rank)
	if spent > int(level) - 1:
		out.append("seat crew: %d ranks spent but level %d allows %d" % [spent, int(level), int(level) - 1])
	return out


## Tries per start place to find a jittered spot that is clear (then the place keeps its map position and heading offset only).
const JITTER_TRIES: int = 8
## A jittered spot must be this far (m) from every obstacle / water box (a hull is about 7 m long), from the map edge and from the jittered
## places drawn before it ([constant JITTER_SEPARATION_M]); structural margins of the hook, not game rules.
const JITTER_CLEARANCE_M: float = 5.0
const JITTER_SEPARATION_M: float = 9.0


## The start places [param entries] (`{team, pos, heading}` in file order, [member MapDef.starts]) moved by a deterministic jitter, as new
## dictionaries (the map is not changed): one offset per **place**, in file order, so a place gets the same offset whichever tank stands on it.
## Per place the position moves uniformly within +-[param jitter_m] in x and z and the heading within +-[param jitter_deg] degrees. A spot
## inside an obstacle or water box inflated by [constant JITTER_CLEARANCE_M], outside the map bounds shrunk by it, or within
## [constant JITTER_SEPARATION_M] of an earlier jittered place is drawn again, up to [constant JITTER_TRIES] times; when none is clear the
## place keeps its map position (and still gets the heading offset). Small values are always safe on `duel_arena` / `mid_duel` / `bridge_duel`;
## the multi-tank `hq` starts are 9-11 m apart, so use 0 there. The draws come from a local generator seeded with [param jitter_seed]: the
## same arguments always give the same places, and the match rng is never touched. Every attempt draws x, z and heading (3 draws).
static func jitter_starts(map: MapDef, entries: Array, jitter_m: float, jitter_deg: float, jitter_seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = jitter_seed
	var out: Array = []
	var placed: Array[Vector2] = []
	var blocks: PackedFloat64Array = map.obstacle_bounds()
	var waters: PackedFloat64Array = map.water_bounds()
	for e: Dictionary in entries:
		var base: Vector2 = e["pos"]
		var pos := base
		var heading_off := 0.0
		for attempt in JITTER_TRIES:
			var dx := rng.randf_range(-jitter_m, jitter_m)
			var dz := rng.randf_range(-jitter_m, jitter_m)
			var dh := rng.randf_range(-jitter_deg, jitter_deg)
			var cand := base + Vector2(dx, dz)
			if Match._start_spot_clear(map, cand, blocks, waters, placed):
				pos = cand
				heading_off = deg_to_rad(dh)
				break
			if attempt == JITTER_TRIES - 1:
				heading_off = deg_to_rad(dh)   # no clear spot: the map position, the last heading draw
		placed.append(pos)
		out.append({"team": int(e["team"]), "pos": pos, "heading": float(e["heading"]) + heading_off})
	return out


static func _start_spot_clear(map: MapDef, p: Vector2, blocks: PackedFloat64Array, waters: PackedFloat64Array, placed: Array[Vector2]) -> bool:
	var c := JITTER_CLEARANCE_M
	if p.x < map.bounds_min.x + c or p.y < map.bounds_min.y + c or p.x > map.bounds_max.x - c or p.y > map.bounds_max.y - c:
		return false
	for list in [blocks, waters]:
		var l: PackedFloat64Array = list
		for i in range(0, l.size(), 4):
			if p.x > l[i] - c and p.x < l[i + 2] + c and p.y > l[i + 1] - c and p.y < l[i + 3] + c:
				return false
	for q in placed:
		if p.distance_to(q) < JITTER_SEPARATION_M:
			return false
	return true


static func _nth_start(entries: Array, team: int, k: int) -> Dictionary:
	var n := 0
	for e: Dictionary in entries:
		if e["team"] == team:
			if n == k:
				return e
			n += 1
	return {}


## Advances the match by one tick and returns that tick's events (also appended to [member event_log]).
## [param commands]: tank id -> [TankCommand]; a tank without an entry keeps its throttle, steer and aim and does
## not fire. Dead tanks ignore commands. Non-finite throttle / steer count as 0, a non-finite aim point is ignored
## (the previous aim stays).
##
## Tick order:
## 1. store `prev_*` (interpolation), apply commands (clamp throttle / steer);
## 1b. ability requests by tank id (validated, `ability_refused` or activated; [Abilities]), then the derived
##    [AbilityMods] of every tank; crew picks (`crew_pick`, [method Crew.pick]; the picked tank's def is composed again);
##    (match mode with an economy) shop requests ([Shop.execute]; `bought` / `equipped` / `shop_refused`, the def is composed
##    again), then `use_item` ([Items.use]), one tank after the other in an order **rotated by the tick**: the first tank is
##    `tick % tank_count`, then ascending ids with a wrap. The requests of one tick are therefore not decided by tank id alone:
##    two tanks of a team asking for the last free slot of a team cap on the same tick win it on alternating ticks (deterministic);
## 0. (match mode) tanks whose `respawn_tick` is reached respawn ([Respawn]); after `state.winner` is set this function returns at
##    once: no events, no tick;
## 1c. (match mode, not in a skirmish) waves spawn and release ([Waves]);
## 2. movement of every living tank (by id); 2b. (match mode) the wave brain picks targets and the vehicles walk ([WaveBrain]);
## 3. collision: tank vs obstacle / wreck / bounds, then tank pairs i < j, [constant Collision.ITERATIONS] passes;
## 4. turret traverse (hull carry first);
## 3b. (match mode with spawn protection) respawned tanks that left their spawn zone or ran out of time lose it ([SpawnProtection]);
## 5. reload, dispersion bloom, fire (by id; two rng draws per shot: yaw error, then elevation error; the shell starts
##    at the muzzle, elevated through the aimed point of [ShellAim], see [Gun.update]); Sprint stops the shot, a prepared
##    shot / ambush are consumed / broken after it ([method Abilities.on_shot]);
## 5b. (match mode) weapons of wave units and structures fire ([UnitFire]);
## 6. every shell in id order (new ones too) sweeps its 3D tick segment: hits, damage at once (plus
##    the spread draws of the armour rules, when on), blinding by a Vision Port Shot, kills clear statuses and create wrecks;
## 6b. statuses ([method Abilities.step_statuses]): Observe / Ambush break on movement, healing (Repair Aura, Field Repairs),
##    expiry and Ambush arming -> active, smoke expiry; then the crew step ([method Crew.step]: XP -> levels, offers; no
##    pick timeout) and the mods are recomputed;
## 6b'. (skirmish, ADR 0043) the kill score of the shell phase decides the match ([Skirmish], `match_ended` reason `kill_score`; right after the shell phase);
## 6c. (match mode) income (depot pay, passive gold; [Economy]), depots ([Depots]), the respawn clock of tanks destroyed this tick;
## 7. wrecks past their lifetime are removed (`wreck_expired`), destroyed wave vehicles past `wave_wreck_s` (`unit_removed`);
## 8. `tick += 1`. Events carry the tick they happened in.
func step(commands: Dictionary = {}) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	if not errors.is_empty() or state.winner >= 0:
		return events
	var fire_cmd: Array[bool] = []
	var pf := profiler   # perf hook (null = off): marks below end a phase
	# 0 (match mode): tanks whose respawn time has come stand at their spawn again
	if state.match_mode:
		Respawn.step(state, events)
	if pf != null:
		pf.mark(&"m.respawn")
	# 1
	for t in state.tanks:
		t.prev_pos = t.pos
		t.prev_heading = t.heading
		t.prev_turret_yaw = t.turret_yaw
		var fire := false
		var cmd: Variant = commands.get(t.id)
		if t.alive and cmd is TankCommand:
			# non-finite input (NaN / inf from a buggy bot) must never reach the state
			var c: TankCommand = cmd
			t.throttle = clampf(c.throttle, -1.0, 1.0) if is_finite(c.throttle) else 0.0
			t.steer = clampf(c.steer, -1.0, 1.0) if is_finite(c.steer) else 0.0
			if is_finite(c.aim_point.x) and is_finite(c.aim_point.y):
				t.aim_point = c.aim_point
				t.has_aim = true
			fire = c.fire
		fire_cmd.append(fire)
	if pf != null:
		pf.mark(&"m.commands")
	# 1b: ability requests (handled once per command, by tank id, refusals included), then the derived mods
	for t in state.tanks:
		var ability_cmd: Variant = commands.get(t.id)
		if ability_cmd is TankCommand and (ability_cmd as TankCommand).ability != "":
			var ac: TankCommand = ability_cmd
			var target := ac.ability_target if is_finite(ac.ability_target.x) and is_finite(ac.ability_target.y) else Vector2.ZERO
			Abilities.request(state, t, ac.ability, target, rules, events)
		if ability_cmd is TankCommand and (ability_cmd as TankCommand).crew_pick != "":
			if Crew.pick(state, t, (ability_cmd as TankCommand).crew_pick, events):
				_recompose(t)
	if state.economy != null:   # 1b (match mode): shop requests, then item use, rotated by tick (see the step docs)
		var n_tanks := state.tanks.size()
		for k in n_tanks:
			var t := state.tanks[(state.tick + k) % n_tanks]
			var shop_cmd: Variant = commands.get(t.id)
			if not (shop_cmd is TankCommand):
				continue
			var sc: TankCommand = shop_cmd
			if sc.shop_action != "":
				var blocked := Abilities.shop_refusal(t, sc.shop_action, sc.shop_kind)   # artillery mode: no tank / gun change while not mobile
				if blocked != "":   # `deployed` comes after the shop's own not_match / dead / out_of_range (its reasons keep their order)
					var first := Shop.check(state, _db, t, sc.shop_action, sc.shop_kind, sc.shop_id, sc.shop_slot)
					if first == "not_match" or first == "dead" or first == "out_of_range":
						blocked = first
				if blocked != "":
					events.append(SimEvent.new(state.tick, &"shop_refused", {"tank": t.id, "action": sc.shop_action,
							"kind": sc.shop_kind, "id": sc.shop_id, "reason": blocked}))
				else:
					var res := Shop.execute(state, _db, t, sc.shop_action, sc.shop_kind, sc.shop_id, sc.shop_slot, events)
					if not res.is_empty():
						_equip(t, str(res["tank_id"]), res["loadout"], bool(res["full_hp"]), events)
					elif sc.shop_action == "buy_item" or sc.shop_action == "sell_item":
						_sync_items(t, events)
			if sc.use_item >= 0:
				Items.use(state, t, sc.use_item, events)
	_sync_deploy_defs()   # packing up starts: back to the mobile def
	Abilities.refresh_mods(state)
	if pf != null:
		pf.mark(&"m.abilities_shop")
	# 1c (match mode): waves spawn and leave the spawn
	if state.match_mode and state.match_rules.waves_on:
		Waves.step(state, rules, events)
	if pf != null:
		pf.mark(&"m.waves_spawn")
	# 2
	for t in state.tanks:
		if t.alive:
			Movement.step(t, rules)
	if pf != null:
		pf.mark(&"m.movement")
	# 2b (match mode): wave brain: targets, then the vehicles walk their lanes
	if state.match_mode:
		WaveBrain.step(state, rules)
	if pf != null:
		pf.mark(&"m.wave_brain")
	# 3
	Collision.resolve_all(state, rules, events)
	if pf != null:
		pf.mark(&"m.collision")
	if state.match_mode and state.match_rules.spawn_protection_on():
		SpawnProtection.step(state, events)   # left the spawn zone / ran out of time
	# 4, 5
	var turret_steps: Array[float] = []
	for t in state.tanks:
		turret_steps.append(Turret.step(t, rules) if t.alive else 0.0)
	for t in state.tanks:
		if not t.alive:
			continue
		var shell := Gun.update(t, fire_cmd[t.id], turret_steps[t.id], rules, state.rng, state)
		if shell != null:
			shell.id = state.next_shell_id
			state.next_shell_id += 1
			state.shells.append(shell)
			events.append(SimEvent.new(state.tick, &"shot_fired", {
				"tank": t.id, "shell": shell.id, "pos": SimEvent.vec(shell.pos), "dir": SimEvent.vec(shell.dir),
				"ammo": shell.ammo, "hit_height": shell.hit_height, "aim_target": shell.aim_target,
				"aim_height": shell.aim_height,
				"elevation_deg": shell.launch_elevation_deg, "reachable": shell.reachable, "clamped": shell.clamped,
				"prep": shell.prep,
			}))
			Abilities.on_shot(state, t, shell, events)
			Vision.reveal_shooter(state, t, shell, rules, events)   # a deployed shot shows the gun to the enemy
			SpawnProtection.on_shot(state, t, events)
	if pf != null:
		pf.mark(&"m.turret_gun")
	# 5b (match mode): structures step up with match time, then the weapons of wave units and structures
	if state.match_mode:
		Structures.step(state, events)
		UnitFire.step(state, rules, events)
	if pf != null:
		pf.mark(&"m.unit_fire")
	# 6
	var shell_events_from := events.size()
	Shells.step_all(state, rules, events)
	if pf != null:
		pf.mark(&"m.shells")
	if state.match_mode:
		Units.decide_winner(state, events)   # an HQ destroyed this phase: winner, or a draw when both fell
		if state.match_rules.skirmish:
			Skirmish.after_shell_phase(state, events, shell_events_from)   # the kill score of this phase: the win
		Economy.after_shell_phase(state, events, shell_events_from)   # wave gold, bounty, assists (after the whole phase)
	if pf != null:
		pf.mark(&"m.economy_winner")
	# 6b
	Abilities.step_statuses(state, rules, events)
	_sync_deploy_defs()   # deploying is over: the deployed def; a tank that died: the mobile one
	Items.step(state, events)   # repair kit heal / end, binoculars still timer (match mode)
	Crew.step(state, events)   # level-ups, offers (picks wait for their owner, ADR 0048)
	Abilities.refresh_mods(state)
	if pf != null:
		pf.mark(&"m.statuses_items_crew")
	# 6c (match mode): depot capture, the respawn clock of tanks destroyed this tick
	if state.match_mode:
		Economy.step_income(state, events)
		Depots.step(state, rules, events)
		Respawn.schedule(state, rules)
	if pf != null:
		pf.mark(&"m.income_depots")
	# 7
	var kept: Array[WreckState] = []
	for w in state.wrecks:
		if w.expires_tick >= 0 and state.tick >= w.expires_tick:
			events.append(SimEvent.new(state.tick, &"wreck_expired", {"tank": w.tank_id, "obstacle": w.id}))
		else:
			kept.append(w)
	state.wrecks = kept
	if state.match_mode:
		_expire_unit_wrecks(events)
	if pf != null:
		pf.mark(&"m.wreck_expiry")
	# 8
	state.tick += 1
	if keep_log:
		event_log.append_array(events)
	if pf != null:
		pf.mark(&"m.event_log")
	return events


## Match mode: destroyed wave vehicles past `wave_wreck_s` leave [member MatchState.units] (`unit_removed {unit}`); structures stay.
func _expire_unit_wrecks(events: Array[SimEvent]) -> void:
	var kept: Array[UnitState] = []
	for u in state.units:
		if not u.alive and not u.is_structure() and state.tick - u.death_tick >= state.match_rules.wave_wreck_ticks:
			events.append(SimEvent.new(state.tick, &"unit_removed", {"unit": u.id}))
		else:
			kept.append(u)
	state.units = kept


## Hash over every state field (tick, rng, tanks, shells, wrecks, contacts), for determinism tests and desync checks.
func state_hash() -> int:
	var ctx := HashCtx.new()
	state.hash_into(ctx)
	return ctx.digest()

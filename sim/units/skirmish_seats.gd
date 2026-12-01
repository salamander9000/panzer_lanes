class_name SkirmishSeats
extends RefCounted
## Seats of a skirmish (ADR 0043): like [MatchSeats] (seats interleave the teams, seat 0 is the player's on team 0, the k-th tank of a team
## starts and respawns on the k-th place of the map's `hq` start), but every tank that is not the player's takes a **tank of the chosen tier**
## from its side's roster in its stock loadout. Pure setup helper, no rules.
##
## **The tier pick:** the built families of the side in that tier (roster order, not `planned`, with a tank file) are shuffled by a stream
## seeded from the match seed and the team, then families with a role no earlier one has come first (so a team is role-mixed as far as
## the tier has roles), then the rest. The player's family (when it is in the tier) leads his team's list. The k-th seat of a team that is not
## the player's takes the next family of the list, round robin. Same data + seed -> the same tanks.

## Mixing constants of the pick stream seed (structural, any odd numbers do).
const SEED_MUL: int = 1000003
const SEED_TEAM: int = 7919


## A skirmish [MatchSetup] on [param map_id] with [param per_team] tanks per team. [param sides] = `[side of team 0, side of team 1]`;
## [param player_tank] is seat 0's tank id ("" = a bot plays seat 0 too, as in the batch: it takes a tank of the tier like the others); [param tier] the tier of every other seat's tank (0..5); [param p_seed] the match seed (the
## pick stream). [param start] is the map's start scenario (`hq`: the places the tanks respawn at). No loadouts and no crew: the caller
## sets the player's ([method MatchSetup.add_seat] data) and the crew.
static func make_setup(db: DataDB, map_id: String, per_team: int, sides: Array, player_tank: String, tier: int, p_seed: int,
		start: String = "hq") -> MatchSetup:
	var setup := MatchSetup.new()
	setup.map_id = map_id
	setup.start = start
	setup.match_rules = true
	setup.skirmish = true
	var lists: Array[PackedStringArray] = []
	var cursors: Array[int] = [0, 0]
	for team in 2:
		var list := pick_list(db, str(sides[team]), tier, p_seed, team)
		if team == 0 and player_tank != "":
			var at := list.find(player_tank)
			if at >= 0:
				list.remove_at(at)
				list.insert(0, player_tank)
				cursors[0] = 1   # the player's family is taken
		lists.append(list)
	for k in per_team:
		for team in 2:
			var seat := setup.seats.size()
			var tank_id := ""
			if seat == 0 and player_tank != "":
				tank_id = player_tank
			elif not (lists[team] as PackedStringArray).is_empty():
				var l: PackedStringArray = lists[team]
				tank_id = l[cursors[team] % l.size()]
				cursors[team] += 1
			setup.add_seat(team, tank_id)
	return setup


## The families of [param side] in [param tier], in the pick order of [param p_seed] and [param team] (see the class doc); empty when the
## tier has no built family.
static func pick_list(db: DataDB, side: String, tier: int, p_seed: int, team: int) -> PackedStringArray:
	var pool := tier_families(db, side, tier)
	var rng := RandomNumberGenerator.new()
	rng.seed = p_seed * SEED_MUL + (team + 1) * SEED_TEAM
	for i in range(pool.size() - 1, 0, -1):   # Fisher-Yates
		var j := rng.randi_range(0, i)
		var swap := pool[i]
		pool[i] = pool[j]
		pool[j] = swap
	var roles: Dictionary = {}
	var first := PackedStringArray()
	var rest := PackedStringArray()
	for id in pool:
		var role := str(db.tank(id).get("role", ""))
		if roles.has(role):
			rest.append(id)
		else:
			roles[role] = true
			first.append(id)
	first.append_array(rest)
	return first


## The built, selectable families of [param side] in [param tier] of its roster, in roster order (not `planned`, with a tank file).
static func tier_families(db: DataDB, side: String, tier: int) -> PackedStringArray:
	var out := PackedStringArray()
	for t: Dictionary in db.roster(side).get("tiers", []):
		if int(t.get("tier", -1)) != tier:
			continue
		for fam: Dictionary in t.get("families", []):
			var id := str(fam.get("id", ""))
			if not bool(fam.get("planned", false)) and db.has_tank(id):
				out.append(id)
	return out

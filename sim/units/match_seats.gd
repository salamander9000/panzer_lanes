class_name MatchSeats
extends RefCounted
## Seats of an NvN match (match-bots, B127). Seats interleave the teams: seat 2k is team 0's k-th tank, seat 2k + 1 team 1's,
## so seat 0 is the player and seat 1 the first opponent exactly as in the 1v1 match, and the k-th tank of a team starts and
## respawns on the k-th place of the map's `hq` start list ([method Respawn.spawn_point]). Every tank starts in a tier 0 family
## of its side, stock (ADR 0036). Pure setup helper, no rules.


## A match-mode setup on [param map_id] with [param per_team] tanks per team. [param sides] = `[side of team 0, side of team 1]`
## (`germany` / `allies`); [param overrides] = seat index -> tank id (e.g. the player's pick); the other seats take their
## side's tier 0 families in roster order, round robin by the tank's place in its team. [param start] is the map's start
## scenario (`hq`).
static func make_setup(db: DataDB, map_id: String, per_team: int, sides: Array, overrides: Dictionary = {},
		start: String = "hq") -> MatchSetup:
	var setup := MatchSetup.new()
	setup.map_id = map_id
	setup.start = start
	setup.match_rules = true
	setup.crew_xp = true
	for k in per_team:
		for team in 2:
			var seat := setup.seats.size()
			var tank_id := str(overrides.get(seat, ""))
			if tank_id == "":
				var fams := tier0_families(db, str(sides[team]))
				tank_id = fams[k % fams.size()] if not fams.is_empty() else ""
			setup.add_seat(team, tank_id)
	return setup


## The tier 0 families of [param side] that have a tank file, in roster order (not `planned`).
static func tier0_families(db: DataDB, side: String) -> PackedStringArray:
	var out := PackedStringArray()
	for tier: Dictionary in db.roster(side).get("tiers", []):
		if int(tier.get("tier", -1)) != 0:
			continue
		for fam: Dictionary in tier.get("families", []):
			var id := str(fam.get("id", ""))
			if not bool(fam.get("planned", false)) and db.has_tank(id):
				out.append(id)
	return out

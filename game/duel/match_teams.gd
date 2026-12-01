class_name MatchTeams
extends RefCounted
## The start panel's Teams option of Mode Match (`view/duel.json` `teams`, `default_teams`) and the setup it makes: seat 0 is the player
## (team 0), seat 1 the first opponent (team 1), the other seats alternate teams ([MatchSeats]) and take their side's tier 0 tanks.
## `1v1` is the match as before (the two picks of the [SandboxSettings]). Only composes a [MatchSetup]; every rule stays in the sim.

const SIDES: Array[String] = ["germany", "allies"]


## Tanks per team of a Teams id `NvN` (`5v5` -> 5); 1 for anything else.
static func per_team(id: String) -> int:
	var parts := id.split("v")
	if parts.size() == 2 and parts[0].is_valid_int() and parts[0] == parts[1]:
		return maxi(parts[0].to_int(), 1)
	return 1


## The ids of `duel.json` `teams`, in menu order.
static func ids(duel_cfg: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for c: Dictionary in duel_cfg.get("teams", []):
		out.append(str(c["id"]))
	return out


## True when [param id] is one of `duel.json` `teams`.
static func is_known(duel_cfg: Dictionary, id: String) -> bool:
	return ids(duel_cfg).has(id)


## The sides of teams 0 / 1: the player's tank side, and the other side for the opponent (its own pick when that is the other side).
static func sides_of(db: DataDB, settings: SandboxSettings) -> Array[String]:
	var own := MatchPick.side_of(db, settings.player.tank_id)
	if own == "":
		own = SIDES[0]
	var other := MatchPick.side_of(db, settings.bot.tank_id)
	if other == "" or other == own:
		other = SIDES[1] if own == SIDES[0] else SIDES[0]
	return [own, other]


## The [MatchSetup] of a `NvN` match on [param map_id]: seats interleave the teams, seat 0 = the player's tank (loadout and crew of
## [member SandboxSettings.player]), seat 1 = the opponent pick of [member SandboxSettings.bot] (on the other side), every other seat the
## stock tier 0 tanks of its side in roster order. [param per_team_count] 1 gives the two picks only (the 1v1 match, on [param player_team] / [param bot_team]; an NvN match always has the player
## on team 0). Match rules and crew XP are on.
static func make_setup(db: DataDB, settings: SandboxSettings, map_id: String, start: String, per_team_count: int,
		player_team: int = 0, bot_team: int = 1) -> MatchSetup:
	var setup: MatchSetup = null
	if per_team_count <= 1:
		setup = MatchSetup.new()
		setup.map_id = map_id
		setup.start = start
		setup.match_rules = true
		settings.apply_to_setup(setup, player_team, bot_team)   # `duel.json` player_team / target_team, like the duel path
		return setup
	setup = MatchSeats.make_setup(db, map_id, per_team_count, sides_of(db, settings),
		{0: settings.player.tank_id, 1: settings.bot.tank_id}, start)
	for pair: Array in [[0, settings.player], [1, settings.bot]]:
		var seat: SandboxSettings.Seat = pair[1]
		setup.seats[int(pair[0])]["loadout"] = seat.loadout()
		setup.set_seat_crew(int(pair[0]), seat.level, seat.ranks)
	setup.abilities_enabled = settings.abilities_enabled
	setup.crew_xp = settings.crew_xp
	return setup


## The name tag over a bot tank: "Bot 3 · heavy" (`hud.json` `name_tag`: `text` with the seat number, `role_text` appended with the role
## when the bot has one).
static func tag_text(tag_cfg: Dictionary, seat_id: int, role: String) -> String:
	var text := str(tag_cfg["text"]) % seat_id
	if role != "":
		text += str(tag_cfg["role_text"]) % role
	return text

class_name MatchSetup
extends RefCounted
## What to play: map, start scenario and seats. Seat index = order added = tank id in the match.

## Map id (`data/maps/<id>.json`).
var map_id: String = ""
## Start scenario name of the map (`headon`, `flank`, ...), or `random` to let the match rng pick one of the map's
## scenarios (sorted names).
var start: String = "random"
## Seats in order: `{"team": int, "tank_id": String, "loadout": Dictionary, "pen_mult": float}`.
var seats: Array[Dictionary] = []
## Per-match override of reverse steering for every seat: -1 = use the data (`reverse_steer_inverted` of the tank, else
## `reverse_steer_inverted_default`), 0 = never inverted, 1 = always inverted. Part of the setup, so the same setup
## gives the same match. Used by the duel pause menu (Phase 1 tests both settings).
var reverse_steer_inverted_override: int = -1
## False: every ability use is refused `disabled` (the duel sandbox switch, roadmap 2.4).
var abilities_enabled: bool = true
## True: crews earn XP from combat and level up (matches); false: levels only change through [method set_seat_crew].
var crew_xp: bool = false
## True: match mode (Phase 3 match core): the map's `bunker` / `hq` objectives become structure units, waves spawn on its lanes, depots
## can be captured, the HQ can be destroyed (and ends the match), destroyed tanks respawn. Default false: every other mode
## (duel, sandbox, free roam) behaves and hashes exactly as before. Needs `data/rules/match.json` and a map with lanes, HQs,
## depots and spawns (`lanes_01`, `front_01`).
var match_rules: bool = false
## True: skirmish (ADR 0043): the match core with the rules of `data/rules/skirmish.json` instead of `match.json`: no waves, structures, depots
## or gold (so no shop, items or tier-ups), a fixed respawn time at the map's `hq` start places and a kill score as the win condition.
## Needs `match_rules` too ([SkirmishSeats] sets both); crew XP follows [member crew_xp] like in the duel. Default false.
var skirmish: bool = false
## Engagement-range preset (ADR 0043, 0045, `data/rules/ranges.json`): `short` / `medium` / `long`. It scales every tank's and unit's sight, every gun's range
## (tanks, wave units, bunkers), the bots' distances and the ability distances at match build ([RangePresets]). `short` = the data as written (the game scale, every mode).
## [method Match.check_setup] refuses an unknown preset.
var range_preset: String = RangePresets.DEFAULT
## The waves of a lane match (ADR 0045, `data/rules/match.json`): `normal` (the waves of the file, the default), `off` (no waves: tanks, depots,
## bunkers and the HQ only) or an id of its `wave_profiles` (`light`: a few vehicles per lane, a long interval). Not used by the duel or a skirmish.
## [method Match.check_setup] refuses an unknown profile.
var waves: String = "normal"
## Test / review aid (not a game option): 0 or 1 = that team holds every depot from tick 0 (so its next wave on a lane that passes an enemy-side depot is
## a super wave, ADR 0042); -1 = every depot starts with the owner the map names. Only used by a lane match. [method Match.check_setup] refuses other values.
var depot_start: int = -1
## Start jitter (balance batches, `tools/batch.sh duel --jitter`): every start place of the chosen scenario moves by an offset drawn uniformly
## within +-[member start_jitter_m] metres in x and z and +-[member start_jitter_deg] degrees of heading, see [method Match.jitter_starts]. 0 / 0 (the default)
## = off: the start places are the map's, no draw happens and nothing hashes differently. The draws come from a local generator seeded with
## [member start_jitter_seed] (never from the match rng), so the jitter does not shift the match's random sequence. [method Match.check_setup] refuses negative values.
var start_jitter_m: float = 0.0
var start_jitter_deg: float = 0.0
## Seed of the jitter generator (same seed + same scenario = the same offsets per start place).
var start_jitter_seed: int = 0


## Adds a seat; its tank id in the match is the number of seats added before it. [param loadout] = `{configuration?, gun?,
## kit?, engine?}` ids (ADR 0019, 0026): the configuration of the tank's family, a gun of that configuration, a kit /
## engine of the family's `upgrades`; no `configuration` = the stock one, no `gun` = its stock gun, no kit / engine = none. An invalid loadout makes
## [method Match.check_setup] report an error and the match is not built (the shop rules `requires` and price are not
## checked here). The loadout is part of the setup, so the same setup gives the same match.
func add_seat(team: int, tank_id: String, loadout: Dictionary = {}) -> void:
	seats.append({"team": team, "tank_id": tank_id, "loadout": loadout.duplicate(), "pen_mult": 1.0})


## Scales the penetration of seat [param index]'s gun by [param mult] (a balance-batch knob, `--pen-mult-b`; 1 = data).
func set_seat_pen_mult(index: int, mult: float) -> void:
	seats[index]["pen_mult"] = mult


## Sets the crew of seat [param index] directly (sandbox): [param level] 1..max level and [param ranks] skill id -> rank.
## [method Match.check_setup] validates them (known implemented skills, rank 1..max, ranks spent <= level - 1).
func set_seat_crew(index: int, level: int, ranks: Dictionary = {}) -> void:
	seats[index]["crew_level"] = level
	seats[index]["crew_ranks"] = ranks.duplicate()

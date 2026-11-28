class_name MatchSetup
extends RefCounted
## What to play: map, start scenario and seats. Seat index = order added = tank id in the match.

## Map id (`data/maps/<id>.json`).
var map_id: String = ""
## Start scenario name of the map (`headon`, `flank`, ...), or `random` to let the match rng pick one of the map's
## scenarios (sorted names).
var start: String = "random"
## Seats in order: `{"team": int, "tank_id": String}`.
var seats: Array[Dictionary] = []
## Per-match override of reverse steering for every seat: -1 = use the data (`reverse_steer_inverted` of the tank, else
## `reverse_steer_inverted_default`), 0 = never inverted, 1 = always inverted. Part of the setup, so the same setup
## gives the same match. Used by the duel pause menu (Phase 1 tests both settings).
var reverse_steer_inverted_override: int = -1


## Adds a seat; its tank id in the match is the number of seats added before it.
func add_seat(team: int, tank_id: String) -> void:
	seats.append({"team": team, "tank_id": tank_id})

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


## Adds a seat; its tank id in the match is the number of seats added before it.
func add_seat(team: int, tank_id: String) -> void:
	seats.append({"team": team, "tank_id": tank_id})

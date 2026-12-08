class_name ObjectiveDef
extends RefCounted
## One map objective (data/README.md `maps/<id>.json` `objectives`): a circle on the map with a kind. Only `repair`
## has a rule so far (heals tanks inside, [method Abilities.step_statuses]); the others are markers for the game layer.

var id: String = ""
## `hq`, `depot`, `supply`, `repair`, `observation`, `bunker` or `spawn`.
var kind: StringName = &""
## Owning team (0 / 1), -1 = neutral (`null` in the file).
var team: int = -1
var pos: Vector2 = Vector2.ZERO
var radius_m: float = 0.0
var label: String = ""
## `repair` only: hp fraction of max hp healed per second inside the radius (0 = none).
var heal_frac_s: float = 0.0
## `bunker` only: ids of the same-team `depot` objectives this bunker gates (a front pillbox): while it lives the enemy cannot capture them
## ([method Depots.step]), and it never joins a depot ([method MatchWorld.setup]). Empty = an ordinary bunker.
var gates: PackedStringArray = PackedStringArray()


## True for a front pillbox (a bunker that gates depots).
func is_gate() -> bool:
	return kind == &"bunker" and not gates.is_empty()

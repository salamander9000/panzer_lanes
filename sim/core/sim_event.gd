class_name SimEvent
extends RefCounted
## One thing that happened in a tick, for the view, the logs and the determinism tests.
##
## `data` holds only ints, floats, strings, bools and arrays of them (a Vector2 is stored as `[x, z]`), so
## [method to_dict] is stable JSON. Event types of Phase 1: `shot_fired`, `shell_hit`, `shell_expired`,
## `tank_destroyed`, `collision`, `wreck_expired` (payloads: design/specs/architecture.md "As built").

var tick: int = 0
var type: StringName = &""
var data: Dictionary = {}


func _init(p_tick: int = 0, p_type: StringName = &"", p_data: Dictionary = {}) -> void:
	tick = p_tick
	type = p_type
	data = p_data


## `Vector2` -> `[x, z]` for event payloads.
static func vec(v: Vector2) -> Array:
	return [v.x, v.y]


## Plain dictionary `{tick, type, data}` with the `data` keys sorted; Vector2 values become `[x, z]`.
func to_dict() -> Dictionary:
	var keys: Array = data.keys()
	keys.sort()
	var out: Dictionary = {}
	for key: Variant in keys:
		out[str(key)] = _plain(data[key])
	return {"tick": tick, "type": String(type), "data": out}


static func _plain(v: Variant) -> Variant:
	if v is Vector2:
		return [(v as Vector2).x, (v as Vector2).y]
	if v is StringName:
		return String(v as StringName)
	if v is Array:
		var arr: Array = []
		for item: Variant in v:
			arr.append(_plain(item))
		return arr
	return v

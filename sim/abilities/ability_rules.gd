class_name AbilityRules
extends RefCounted
## Typed view of `data/abilities.json` plus the few crew numbers the ability code needs, built once per match (and kept
## in [member MatchState.ability_rules] so [Vision], [Gun] and [Shells] can read the status numbers). A data dir without
## `abilities.json` gives `available == false`: no tank has an ability, so every use is refused `no_ability` ([Abilities]).

## Field defaults are placeholders, overwritten by [method from_db]; they are unused while `available` is false.
## False when the data dir has no abilities file.
var available: bool = false
var tick_hz: int = 30
## Role -> Q ability id (`scout` counts as `light`).
var role_q: Dictionary = {}
## Old tank-data E id -> ability id.
var legacy_ids: Dictionary = {}
var unlock_q: int = 1
var unlock_e: int = 3
## A hull counts as stationary at or below this speed (m/s) and hull turn rate (rad/s).
var stationary_speed_mps: float = 0.2
var stationary_turn_rad_s: float = 0.0
## Lowest total recovery multiplier (crew x abilities) while an ability shortens the recovery.
var recovery_floor: float = 0.4
## Ability id -> its raw dictionary (`name`, `slot`, `effect`, `implemented`, `cooldown_s`, `lock_group`, `params`).
var table: Dictionary = {}
var blind_ticks: int = 90
var blind_sight_m: float = 20.0
var blind_immunity_ticks: int = 180
var ambush_sight_cap_m: float = 60.0
var smoke_inside_sight_m: float = 6.0
## Out-of-combat delay (ticks) before Field Repairs heal (`crew.json`).
var field_repairs_delay_ticks: int = 240


## Builds the rules from [param db] (which may lack the ability files) for a sim running at [param p_tick_hz]. [param range_scale] /
## [param sight_scale] are the match's engagement-range factors ([RangePresets], ADR 0043): the distances listed in `rules/ranges.json`
## `ability_scaled` (the Smoke Shell's range) are multiplied by the first, those of `sight_scaled` (Observe's sight bonus, the blind and ambush
## sight ranges) by the second; 1.0 = the data as written.
static func from_db(db: DataDB, p_tick_hz: int, range_scale: float = 1.0, sight_scale: float = 1.0) -> AbilityRules:
	var r := AbilityRules.new()
	r.tick_hz = p_tick_hz
	var d := db.abilities()
	if d.is_empty():
		return r
	r.available = true
	r.role_q = d["role_q"]
	r.legacy_ids = d["legacy_ids"]
	r.unlock_q = int(d["unlock_level"]["Q"])
	r.unlock_e = int(d["unlock_level"]["E"])
	r.stationary_speed_mps = float(d["stationary"]["max_speed_mps"])
	r.stationary_turn_rad_s = deg_to_rad(float(d["stationary"]["max_turn_dps"]))
	r.recovery_floor = float(d["recovery_mult_floor"])
	r.table = d["abilities"]
	var st: Dictionary = d["statuses"]
	if range_scale != 1.0 or sight_scale != 1.0:
		var table: Dictionary = (d["abilities"] as Dictionary).duplicate(true)
		st = (st as Dictionary).duplicate(true)
		for block: String in ["ability_scaled", "sight_scaled"]:
			var scale := range_scale if block == "ability_scaled" else sight_scale
			var scaled: Dictionary = db.rules("ranges").get(block, {})
			var params: Dictionary = scaled.get("params", {})
			for id: String in params:
				if table.has(id):
					(table[id] as Dictionary)["params"] = RangePresets.scaled_copy(table[id]["params"], params[id], scale)
			var status_keys: Dictionary = scaled.get("statuses", {})
			for id: String in status_keys:
				if st.has(id):
					st[id] = RangePresets.scaled_copy(st[id], status_keys[id], scale)
		r.table = table
	r.blind_ticks = r.ticks(float(st["blinded"]["duration_s"]))
	r.blind_sight_m = float(st["blinded"]["blind_sight_m"])
	r.blind_immunity_ticks = r.ticks(float(st["blinded"]["immunity_s"]))
	r.ambush_sight_cap_m = float(st["ambushed"]["sight_cap_m"])
	r.smoke_inside_sight_m = float(st["smoke"]["inside_sight_m"])
	var crew := db.crew()
	if not crew.is_empty():
		r.field_repairs_delay_ticks = r.ticks(float(crew["field_repairs_delay_s"]))
	return r


## Seconds -> whole ticks (rounded).
func ticks(seconds: float) -> int:
	return roundi(seconds * float(tick_hz))


## True when `abilities.json` has an ability [param id] (implemented or not).
func has_ability(id: String) -> bool:
	return table.has(id)


## The raw dictionary of ability [param id] (empty when unknown).
func ability(id: String) -> Dictionary:
	return table.get(id, {})


## Params dictionary of ability [param id] (empty when unknown).
func params(id: String) -> Dictionary:
	return ability(id).get("params", {})


## The crew level that unlocks ability [param id] in [param slot]: the ability's own `unlock_level` when it has one (Deploy: level 1), else
## the slot's (`unlock_level` of the file: Q 1, E 3). The one place [Abilities.refusal] and the HUD read.
func unlock_of(id: String, slot: String) -> int:
	var a := ability(id)
	if a.has("unlock_level"):
		return int(a["unlock_level"])
	return unlock_q if slot == "Q" else unlock_e


## Cooldown key of an ability: its lock group when it has one, else its id.
func cooldown_key(id: String) -> String:
	var a := ability(id)
	return str(a.get("lock_group", id))


## Q ability id of a tank role (`""` = none).
func q_for_role(role: String) -> String:
	return str(role_q.get("light" if role == "scout" else role, ""))


## E ability id of a configuration (`abilities.E` of [param config]; when it has none, of tank data [param tank_data],
## the family's own `abilities`), mapped through the legacy ids; `""` = none. An id the table does not know is returned
## as it is (the validator refuses it in real data).
func e_for_config(config: Dictionary, tank_data: Dictionary = {}) -> String:
	var e := _e_of(config)
	if e == "":
		e = _e_of(tank_data)
	return str(legacy_ids.get(e, e)) if e != "" else ""


func _e_of(holder: Dictionary) -> String:
	var ab: Variant = holder.get("abilities")
	if ab is Dictionary and (ab as Dictionary).get("E") is String:
		return str((ab as Dictionary)["E"])
	return ""

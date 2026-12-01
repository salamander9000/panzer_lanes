class_name RangePresets
extends RefCounted
## Engagement-range presets (ADR 0043; `data/rules/ranges.json`): two scale factors per preset, applied once at match build.
## [method scale_of] = `reach_m / reference_reach_m` ([member SimRules.range_scale]): every gun's `max_range_m` ([GunDef.from_dict]), the smoke shell range
## ([AbilityRules.from_db]), the bots' distance keys ([BotProfile.from_dict], [method scale_ability_rules]), the arc gravity.
## [method sight_scale_of] = `sight_m / reference_sight_m` ([member SimRules.sight_scale]): the sight of every tank, Eagle Eye, the binoculars, the
## sight-type ability numbers. On short and medium the sight is not below the gun reach (a 110 m gun shoots as far as it sees, ADR 0016).
## `long` is the data as written (both factors exactly 1.0 and nothing is touched), so existing modes keep their numbers and hashes.
## A data dir without `rules/ranges.json` has only `long`.

## The preset a [MatchSetup] has by default.
const DEFAULT: String = "long"


## True when [param preset] is a preset of the data (`long` always counts, also without the file).
static func has(db: DataDB, preset: String) -> bool:
	return preset == DEFAULT or presets(db).has(preset)


## The preset ids of the data, in the order of the file's `presets` block (empty without the file).
static func ids(db: DataDB) -> Array[String]:
	var out: Array[String] = []
	for id: String in presets(db):
		out.append(id)
	return out


## The `presets` block (id -> `{label, reach_m, sight_m, camera_fit}`), empty without the file.
static func presets(db: DataDB) -> Dictionary:
	return db.rules("ranges").get("presets", {})


## The scale factor of [param preset]: `reach_m / reference_reach_m` (exactly 1.0 for `long` and for an unknown preset).
static func scale_of(db: DataDB, preset: String) -> float:
	var d := db.rules("ranges")
	if preset == DEFAULT or not presets(db).has(preset):
		return 1.0
	return float(presets(db)[preset]["reach_m"]) / float(d["reference_reach_m"])


## The sight factor of [param preset]: `sight_m / reference_sight_m` (exactly 1.0 for `long` and for an unknown preset).
static func sight_scale_of(db: DataDB, preset: String) -> float:
	var d := db.rules("ranges")
	if preset == DEFAULT or not presets(db).has(preset):
		return 1.0
	return float(presets(db)[preset]["sight_m"]) / float(d["reference_sight_m"])


## The factor on the gravity of the arcing guns at [param preset]: `1 / scale ^ arc_gravity_exp` (`ranges.json`; exactly 1.0 for `long`). At a
## shorter reach a lob with the data gravity is nearly flat (45 m: ~8 deg, 3 m high, it cannot clear a 2.5 m wall), so the gravity grows
## with the inverse of the reach: the shell's arc keeps its shape in proportion to the range it flies.
static func arc_gravity_mult_of(db: DataDB, preset: String) -> float:
	var k := scale_of(db, preset)
	if k == 1.0:
		return 1.0
	return pow(k, -float(db.rules("ranges").get("arc_gravity_exp", 0.0)))


## True when the follow camera derives its default zoom from the sight at [param preset] (`camera_fit`; false = the fixed rectangles).
static func camera_fit(db: DataDB, preset: String) -> bool:
	return bool((presets(db).get(preset, {}) as Dictionary).get("camera_fit", false))


## The label of [param preset] for the start panel.
static func label_of(db: DataDB, preset: String) -> String:
	return str((presets(db).get(preset, {}) as Dictionary).get("label", preset))


## The preset a mode (`duel`, `match`, `skirmish`) starts with (`defaults`; `long` without an entry).
static func default_for(db: DataDB, mode: String) -> String:
	return str((db.rules("ranges").get("defaults", {}) as Dictionary).get(mode, DEFAULT))


## [param d] (a dictionary of numbers) with the keys listed in [param keys] multiplied by [param scale]; a copy, [param d] stays.
static func scaled_copy(d: Dictionary, keys: Array, scale: float) -> Dictionary:
	var out := d.duplicate(true)
	if scale == 1.0:
		return out
	for k: Variant in keys:
		if out.has(k) and (out[k] is float or out[k] is int):
			out[k] = float(out[k]) * scale
	return out


## The `ai/abilities.json` `rules` with the distances of `ranges.json` `ai_scaled.abilities` multiplied by [param scale] (a copy).
static func scale_ability_rules(db: DataDB, rules: Dictionary, scale: float) -> Dictionary:
	var out := rules.duplicate(true)
	if scale == 1.0:
		return out
	var table: Dictionary = (db.rules("ranges").get("ai_scaled", {}) as Dictionary).get("abilities", {})
	for id: String in table:
		if out.has(id):
			out[id] = scaled_copy(out[id], table[id], scale)
	return out

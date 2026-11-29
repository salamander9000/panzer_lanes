class_name CrewRules
extends RefCounted
## Typed view of `data/crew.json`, built once per match ([member MatchState.crew_rules]; not state, not hashed). A data dir
## without `crew.json` gives `available == false`: no XP, no offers, no skills.

## Field defaults are placeholders, overwritten by [method from_db]; they are unused while `available` is false.
## False when the data dir has no crew file.
var available: bool = false
var tick_hz: int = 30
var max_level: int = 1
## `xp_to_next[i]`: XP needed to go from level `i + 1` to `i + 2`.
var xp_to_next: Array[float] = []
## XP source (`damage_per_100`, `kill`, `assist`, `wave_kill`, `depot_capture`) -> amount.
var xp: Dictionary = {}
var assist_window_ticks: int = 300
var offer_count: int = 3
var pick_timeout_ticks: int = 360
## Skill id -> its raw dictionary (`member`, `name`, `implemented`, `ranks`, `abilities`).
var skills: Dictionary = {}
## Sorted ids of the implemented skills (the pool an offer is drawn from).
var offerable: Array[String] = []


## Builds the rules from [param db] (which may lack the crew file) for a sim running at [param p_tick_hz].
static func from_db(db: DataDB, p_tick_hz: int) -> CrewRules:
	var r := CrewRules.new()
	r.tick_hz = p_tick_hz
	var d := db.crew()
	if d.is_empty():
		return r
	r.available = true
	r.max_level = int(d["max_level"])
	for v: Variant in d["xp_to_next"]:
		r.xp_to_next.append(float(v))
	r.xp = d["xp"]
	r.assist_window_ticks = roundi(float(r.xp["assist_window_s"]) * float(p_tick_hz))
	r.offer_count = int(d["offer_count"])
	r.pick_timeout_ticks = roundi(float(d["pick_timeout_s"]) * float(p_tick_hz))
	r.skills = d["skills"]
	for id: String in r.skills:
		if r.is_implemented(id):
			r.offerable.append(id)
	r.offerable.sort()
	return r


## True when `crew.json` has a skill [param id] (implemented or not).
func has_skill(id: String) -> bool:
	return skills.has(id)


## True when skill [param id] exists and is not marked `implemented: false`.
func is_implemented(id: String) -> bool:
	return skills.has(id) and bool((skills[id] as Dictionary).get("implemented", true))


## Highest rank of skill [param id] (the length of its rank arrays); 0 for an unknown skill.
func max_rank(id: String) -> int:
	return max_rank_of(skills.get(id, {}))


## Highest rank of the skill dictionary [param skill] (a `crew.json` `skills` entry).
static func max_rank_of(skill: Dictionary) -> int:
	var out := 0
	var rk: Dictionary = skill.get("ranks", {})
	for stat: String in rk:
		out = maxi(out, (rk[stat] as Array).size())
	return out


## XP needed to go from level [param level] to the next (INF at the max level).
func needed(level: int) -> float:
	if level < 1 or level > xp_to_next.size():
		return INF
	return xp_to_next[level - 1]

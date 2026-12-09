class_name MatchRules
extends RefCounted
## Typed `data/rules/match.json` (seconds -> ticks), built once per match in match mode. See the file's `note` for every key.

var first_wave_ticks: int = 0
var wave_interval_ticks: int = 1
var release_spacing_ticks: int = 1
## Entries `{slot, count, every_n_waves, wave_offset, from_ticks, until_ticks}` in release order: `every_n_waves` 0 = every wave, else the 1-based waves `w` with
## `w % every_n_waves == wave_offset`; `from_ticks` (0 = from the start) <= the spawn tick < `until_ticks` (-1 = no end), ADR 0063.
var composition: Array[Dictionary] = []
var growth_slot: String = ""
var growth_every_ticks: int = 1
var growth_add_per_lane: int = 0
var growth_max_add: int = 0
## side -> {slot -> unit id}.
var sides: Dictionary = {}
var default_sides: Array[String] = []
## Objective kind -> unit def id, and objective label -> unit def id (wins over the kind).
var structure_kinds: Dictionary = {}
var structure_labels: Dictionary = {}
var capture_s: float = 1.0
var capture_decay_per_s: float = 0.0
## Fraction of max hp per second.
var depot_heal_per_s: float = 0.0
var progress_event_ticks: int = 1
var bunker_max_m: float = 0.0
var hq_needs_depot: bool = true
var respawn_s: Array[float] = []
## Respawn growth (ADR 0042): from `respawn_growth_after_s` of match time the respawn delay rises by `respawn_growth_per_min_s` per
## match minute, at most `respawn_growth_max_add_s` (0 = off, also when the key is absent).
var respawn_growth_after_s: float = 0.0
var respawn_growth_per_min_s: float = 0.0
var respawn_growth_max_add_s: float = 0.0
## Super waves (ADR 0042, [method Waves.super_lane]): off when `super_lane_reach_m` is 0 (also when the key is absent). A lane is
## super while the team holds an enemy-side depot within `super_lane_reach_m` of the lane path; its wave then gets the extra slots
## `super_add` (`{slot, count}` entries, appended to the composition) and its units `super_hp_mult` x hp / `super_damage_mult` x damage.
var super_lane_reach_m: float = 0.0
var super_add: Array[Dictionary] = []
var super_hp_mult: float = 1.0
var super_damage_mult: float = 1.0
## HQ fountain (ADR 0042, [method Depots.fountain_rate]): own living tanks within `fountain_radius_m` of their own living HQ heal
## `fountain_heal_per_s` (fraction of max hp per second) once `fountain_combat_delay_ticks` passed without combat. Off at radius 0.
var fountain_radius_m: float = 0.0
var fountain_heal_per_s: float = 0.0
var fountain_combat_delay_ticks: int = 0
## Radius (m) of the first respawn ring round a spawn point (tanks beyond the map's `hq` start entries).
var respawn_ring_m: float = 0.0
## Spawn protection (B193, [SpawnProtection]): a respawned tank takes no damage for `spawn_protect_ticks`, until it fires, or until it is
## farther than `spawn_protect_leave_m` from its spawn point. Off at 0 ticks (also when the `spawn_protection` key is absent).
var spawn_protect_ticks: int = 0
var spawn_protect_leave_m: float = 0.0
var wave_wreck_ticks: int = 0
var think_ticks: int = 1
var follow_gap_m: float = 0.0
## Lane columns side by side: a wave's units take slot k % fan_slots, slot 0 on the lane line, then alternately right / left,
## fan_spacing_m apart (a lane is 12 m wide). Each column keeps its own follow gap, so a stopped leader blocks only its column.
var fan_slots: int = 1
var fan_spacing_m: float = 0.0
## A unit with a target keeps walking until the target's near side is within this fraction of its weapon's `max_range_m`
## (it fires on the way), so the column behind it closes up and can shoot too.
var stop_range_frac: float = 1.0
var aim_tolerance_rad: float = 0.0
## Wave vehicles and tanks (ADR 0048, [WaveBrain]): a vehicle whose step a tank blocked for `pass_through_ticks` ticks in a row passes through
## that tank (no collision between them) until their footprints are `pass_clear_m` apart; 0 ticks = it never passes through. Before it
## gets that far it steers round: it looks `avoid_look_m` ahead along its path (hull grown by `avoid_margin_m`), and when a tank stands there picks the
## smallest lateral offset (steps of `avoid_step_m`, at most `avoid_max_offset_m`) whose corridor is free, moving sideways at most `avoid_slope` m per m walked.
var pass_through_ticks: int = 0
var pass_clear_m: float = 1.0
var avoid_look_m: float = 0.0
var avoid_slope: float = 0.5
var avoid_margin_m: float = 0.5
var avoid_max_offset_m: float = 0.0
var avoid_step_m: float = 1.0
## Skirmish (ADR 0043, `data/rules/skirmish.json`, [method from_skirmish]): `skirmish` true = the kill-score win, and the layers below
## are switched by the file's `features` (a skirmish has no structures or depots at all: [method MatchWorld.setup] builds none). In a lane match they are all on (the defaults) and nothing changes.
var skirmish: bool = false
var waves_on: bool = true
## The waves profile of the match (ADR 0045: `off`, `normal` or an id of `wave_profiles`); `waves_on` is false for `off`.
var waves_profile: String = "normal"
var economy_on: bool = true
## Seats of the larger team -> kills the first team needs (sorted keys through [method kills_to_win]).
var kill_score: Dictionary = {}


## The rules of a skirmish from `rules/skirmish.json` [param d]: the match core's respawn with one fixed delay for every tier, the feature
## switches, the kill score table. Everything the lane match needs and a skirmish does not (waves, structures, depots, brain) stays at its
## default; nothing reads it while the switches are off.
static func from_skirmish(d: Dictionary, tick_hz: int) -> MatchRules:
	var r := MatchRules.new()
	r.skirmish = true
	var f: Dictionary = d["features"]
	r.waves_on = bool(f["waves"])
	r.economy_on = bool(f["economy"])
	r.respawn_s.append(float(d["respawn_s"]))
	r.respawn_ring_m = float(d["respawn_ring_m"])
	r._read_spawn_protection(d, tick_hz)
	for k: String in d["kill_score"]:
		r.kill_score[int(k)] = int(d["kill_score"][k])
	return r


## Reads the optional `spawn_protection {duration_s, leave_radius_m}` block of [param d] (match or skirmish rules).
func _read_spawn_protection(d: Dictionary, tick_hz: int) -> void:
	var sp: Dictionary = d.get("spawn_protection", {})
	if sp.is_empty():
		return
	spawn_protect_ticks = maxi(roundi(float(sp["duration_s"]) * float(tick_hz)), 1)
	spawn_protect_leave_m = float(sp["leave_radius_m"])


## True when respawned tanks are spawn protected.
func spawn_protection_on() -> bool:
	return spawn_protect_ticks > 0


## Kills the first team needs to win a skirmish with [param per_team] seats in the larger team: the entry of `kill_score` for that size,
## else the entry of the largest smaller size, else the smallest entry.
func kills_to_win(per_team: int) -> int:
	var sizes: Array = kill_score.keys()
	sizes.sort()
	if sizes.is_empty():
		return 1
	var pick: int = sizes[0]
	for s: int in sizes:
		if s <= per_team:
			pick = s
	return int(kill_score[pick])


## The waves profile ids a match can take (ADR 0045): `off` (no waves), `normal` (the top-level keys of `rules/match.json`) and every id of its `wave_profiles`.
static func wave_profile_ids(d: Dictionary) -> Array[String]:
	var out: Array[String] = ["off", "normal"]
	for id: String in d.get("wave_profiles", {}):
		if not out.has(id):
			out.append(id)
	return out


## The rules of [param d] (`rules/match.json`) with the waves profile [param waves] (ADR 0045): `normal` = the file as written, `off` = no
## waves (the lane match without a stream of vehicles), any other id = the file with the keys of `wave_profiles[waves]` replacing the top-level
## ones (`super_waves`: only the keys the profile names). An unknown id is treated as `normal` ([method Match.check_setup] refuses it first).
static func from_dict(d: Dictionary, tick_hz: int, waves: String = "normal") -> MatchRules:
	var r := MatchRules.new()
	r.waves_profile = waves
	r.waves_on = waves != "off"
	var profile: Dictionary = (d.get("wave_profiles", {}) as Dictionary).get(waves, {})
	if not profile.is_empty():
		d = d.duplicate(true)
		for k: String in profile:
			if k == "super_waves" and d.has("super_waves"):
				for sk: String in profile[k]:
					d["super_waves"][sk] = profile[k][sk]
			else:
				d[k] = profile[k]
	var hz := float(tick_hz)
	r.first_wave_ticks = roundi(float(d["first_wave_s"]) * hz)
	r.wave_interval_ticks = maxi(roundi(float(d["wave_interval_s"]) * hz), 1)
	r.release_spacing_ticks = maxi(roundi(float(d["release_spacing_s"]) * hz), 1)
	for e: Dictionary in d["composition"]:
		r.composition.append({"slot": str(e["slot"]), "count": int(e["count"]), "every_n_waves": int(e.get("every_n_waves", 0)),
				"wave_offset": int(e.get("wave_offset", 0)), "from_ticks": roundi(float(e.get("from_s", 0.0)) * hz),
				"until_ticks": roundi(float(e["until_s"]) * hz) if e.has("until_s") else -1})
	var g: Dictionary = d["wave_growth"]
	r.growth_slot = str(g["slot"])
	r.growth_every_ticks = maxi(roundi(float(g["every_s"]) * hz), 1)
	r.growth_add_per_lane = int(g["add_per_lane"])
	r.growth_max_add = int(g["max_add"])
	for side: String in d["sides"]:
		var slots: Dictionary = {}
		for slot: String in d["sides"][side]:
			slots[slot] = str(d["sides"][side][slot])
		r.sides[side] = slots
	for s: String in d["default_sides"]:
		r.default_sides.append(s)
	var st: Dictionary = d["structures"]
	for k: String in st:
		if k != "labels":
			r.structure_kinds[k] = str(st[k])
	for label: String in st.get("labels", {}):
		r.structure_labels[label] = str(st["labels"][label])
	r.capture_s = float(d["capture_s"])
	r.capture_decay_per_s = float(d["capture_decay_per_s"])
	r.depot_heal_per_s = float(d["depot_heal_per_s"])
	r.progress_event_ticks = maxi(roundi(float(d["progress_event_s"]) * hz), 1)
	r.bunker_max_m = float(d["bunker_max_m"])
	r.hq_needs_depot = bool(d["hq_needs_depot"])
	for s: Variant in d["respawn_s"]:
		r.respawn_s.append(float(s))
	r.respawn_ring_m = float(d["respawn_ring_m"])
	r._read_spawn_protection(d, tick_hz)
	var rg: Dictionary = d.get("respawn_growth", {})
	if not rg.is_empty():
		r.respawn_growth_after_s = float(rg["after_s"])
		r.respawn_growth_per_min_s = float(rg["per_min_s"])
		r.respawn_growth_max_add_s = float(rg["max_add_s"])
	var sw: Dictionary = d.get("super_waves", {})
	if not sw.is_empty():
		r.super_lane_reach_m = float(sw["lane_reach_m"])
		for e: Dictionary in sw["add"]:
			r.super_add.append({"slot": str(e["slot"]), "count": int(e["count"])})
		r.super_hp_mult = float(sw["hp_mult"])
		r.super_damage_mult = float(sw["damage_mult"])
	var fo: Dictionary = d.get("fountain", {})
	if not fo.is_empty():
		r.fountain_radius_m = float(fo["radius_m"])
		r.fountain_heal_per_s = float(fo["heal_per_s"])
		r.fountain_combat_delay_ticks = roundi(float(fo["combat_delay_s"]) * hz)
	r.wave_wreck_ticks = roundi(float(d["wave_wreck_s"]) * hz)
	var b: Dictionary = d["brain"]
	r.think_ticks = maxi(roundi(float(b["think_s"]) * hz), 1)
	r.follow_gap_m = float(b["follow_gap_m"])
	r.fan_slots = int(b["fan_slots"])
	r.fan_spacing_m = float(b["fan_spacing_m"])
	r.stop_range_frac = float(b["stop_range_frac"])
	r.aim_tolerance_rad = deg_to_rad(float(b["aim_tolerance_deg"]))
	r.pass_through_ticks = roundi(float(b["pass_through_after_s"]) * hz)
	r.pass_clear_m = float(b["pass_clear_m"])
	r.avoid_look_m = float(b["avoid_look_m"])
	r.avoid_slope = float(b["avoid_slope"])
	r.avoid_margin_m = float(b["avoid_margin_m"])
	r.avoid_max_offset_m = float(b["avoid_max_offset_m"])
	r.avoid_step_m = float(b["avoid_step_m"])
	return r


## Every unit def id the rules can name (sides and structures), sorted, no duplicates.
func unit_ids() -> Array[String]:
	var seen: Dictionary = {}
	for side: String in sides:
		for slot: String in sides[side]:
			seen[sides[side][slot]] = true
	for k: String in structure_kinds:
		seen[structure_kinds[k]] = true
	for k: String in structure_labels:
		seen[structure_labels[k]] = true
	var out: Array[String] = []
	for k: String in seen:
		out.append(k)
	out.sort()
	return out


## The unit def id of an objective of [param kind] with [param label] (label overrides kind), "" when it is no structure.
func structure_def_id(kind: String, label: String) -> String:
	if structure_labels.has(label):
		return str(structure_labels[label])
	return str(structure_kinds.get(kind, ""))


## Slots of one lane of wave number [param wave] (0-based) spawned at [param spawn_tick], in release order: the base
## composition (entries with `every_n_waves` n only on the waves whose 1-based number w has `w % n == wave_offset`: offset 0 = every n-th wave, the 3rd, 6th, ...;
## entries with `from_s` / `until_s` only while the spawn tick lies in `[from, until)`, ADR 0063), plus the growth extras of the growth slot.
func wave_slots(wave: int, spawn_tick: int) -> Array[String]:
	@warning_ignore("integer_division")
	var extra := mini(spawn_tick / growth_every_ticks * growth_add_per_lane, growth_max_add)
	var out: Array[String] = []
	for e in composition:
		var n: int = e["every_n_waves"]
		if n > 0 and (wave + 1) % n != int(e["wave_offset"]):
			continue
		if spawn_tick < int(e["from_ticks"]) or (int(e["until_ticks"]) >= 0 and spawn_tick >= int(e["until_ticks"])):
			continue
		var count: int = e["count"]
		if e["slot"] == growth_slot:
			count += extra
		for i in count:
			out.append(e["slot"])
	return out


## Extra seconds on a respawn delay at match tick [param tick]: `clamp((match_s - after_s) / 60 * per_min_s, 0, max_add_s)`.
func respawn_growth_s(tick: int, tick_hz: int) -> float:
	if respawn_growth_per_min_s <= 0.0 or respawn_growth_max_add_s <= 0.0:
		return 0.0
	var match_s := float(tick) / float(tick_hz)
	return clampf((match_s - respawn_growth_after_s) / 60.0 * respawn_growth_per_min_s, 0.0, respawn_growth_max_add_s)


## Ticks until a tank of [param tier] that dies at match tick [param tick] respawns: `respawn_s[tier]` (the last entry serves
## higher tiers) plus [method respawn_growth_s].
func respawn_ticks(tier: int, tick_hz: int, tick: int = 0) -> int:
	var i := clampi(tier, 0, respawn_s.size() - 1)
	return maxi(roundi((respawn_s[i] + respawn_growth_s(tick, tick_hz)) * float(tick_hz)), 1)


## True when super waves are configured.
func super_on() -> bool:
	return super_lane_reach_m > 0.0


## True when the HQ fountain is configured.
func fountain_on() -> bool:
	return fountain_radius_m > 0.0 and fountain_heal_per_s > 0.0

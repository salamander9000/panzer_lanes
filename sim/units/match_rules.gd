class_name MatchRules
extends RefCounted
## Typed `data/rules/match.json` (seconds -> ticks), built once per match in match mode. See the file's `note` for every key.

var first_wave_ticks: int = 0
var wave_interval_ticks: int = 1
var release_spacing_ticks: int = 1
## Entries `{slot, count, every_n_waves}` (every_n_waves 0 = every wave), in release order.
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
## Radius (m) of the first respawn ring round a spawn point (tanks beyond the map's `hq` start entries).
var respawn_ring_m: float = 0.0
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


static func from_dict(d: Dictionary, tick_hz: int) -> MatchRules:
	var r := MatchRules.new()
	var hz := float(tick_hz)
	r.first_wave_ticks = roundi(float(d["first_wave_s"]) * hz)
	r.wave_interval_ticks = maxi(roundi(float(d["wave_interval_s"]) * hz), 1)
	r.release_spacing_ticks = maxi(roundi(float(d["release_spacing_s"]) * hz), 1)
	for e: Dictionary in d["composition"]:
		r.composition.append({"slot": str(e["slot"]), "count": int(e["count"]), "every_n_waves": int(e.get("every_n_waves", 0))})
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
	r.wave_wreck_ticks = roundi(float(d["wave_wreck_s"]) * hz)
	var b: Dictionary = d["brain"]
	r.think_ticks = maxi(roundi(float(b["think_s"]) * hz), 1)
	r.follow_gap_m = float(b["follow_gap_m"])
	r.fan_slots = int(b["fan_slots"])
	r.fan_spacing_m = float(b["fan_spacing_m"])
	r.stop_range_frac = float(b["stop_range_frac"])
	r.aim_tolerance_rad = deg_to_rad(float(b["aim_tolerance_deg"]))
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
## composition (entries with `every_n_waves` only on every n-th wave: 1-based wave number divisible by n), plus the growth
## extras of the growth slot.
func wave_slots(wave: int, spawn_tick: int) -> Array[String]:
	@warning_ignore("integer_division")
	var extra := mini(spawn_tick / growth_every_ticks * growth_add_per_lane, growth_max_add)
	var out: Array[String] = []
	for e in composition:
		var n: int = e["every_n_waves"]
		if n > 0 and (wave + 1) % n != 0:
			continue
		var count: int = e["count"]
		if e["slot"] == growth_slot:
			count += extra
		for i in count:
			out.append(e["slot"])
	return out


## Ticks until a tank of [param tier] respawns (the last entry serves higher tiers).
func respawn_ticks(tier: int, tick_hz: int) -> int:
	var i := clampi(tier, 0, respawn_s.size() - 1)
	return maxi(roundi(respawn_s[i] * float(tick_hz)), 1)

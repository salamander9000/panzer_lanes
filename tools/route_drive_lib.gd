class_name RouteDriveLib
extends RefCounted
## Route-drive validation (task island-villages round 2, design/specs/destructible_scenery.md "Verification"): **does a big hull actually drive this
## route?** Evidence by driving, not by area occupied. Used by `tools/route_drive.gd` (CLI, `tools/route_drive.sh`) and `tests/sim/test_route_drive.gd`.
##
## Each case is a fresh headless [Match] on the map (fresh [MapDef], all scenery intact); the tank is placed **once** at the start of the route and
## only driven by commands (a pure-pursuit controller at full throttle, steering by the heading error to a look-ahead point of the route). Nothing is
## teleported, nothing is repaired. The sim is the real one (collision, breakable trees / fences, bounds).
##
## **Cases per route:** `fwd` (widest hull, along the route), `rev` (the same hull along it reversed, driving forwards from the other end), `back` (the widest hull
## *reversing* along the route: the tank looks one way and the route runs backwards), `long` (the longest hull, forwards), `off+` / `off-` (widest hull on
## the route shifted right / left by `width_m / 2 - hull / 2 - 2 m` when the road is wide enough for that to be > 0.5 m) and **`pass`** (two widest hulls start at
## opposite ends, each keeps to its own right by `hull / 2 + 0.6 m`, they meet in the middle; both must get through).
## **Pass criteria** (all must hold, else the case fails with the reasons listed): every tank reaches the last point (within [constant REACH_M]) before
## `route length / (0.6 x top speed) + 10 s`; no span of more than [constant STALL_S] seconds below [constant STALL_SPEED_MPS] with throttle applied
## ([constant PAIR_STALL_S] while two hulls are in contact in the pass case); no `collision` event with an obstacle or the map edge (the breakable trees /
## fences a hull breaks by contact make no collision and are listed under `broken`; the shell-only walls and houses are solid and do count); in the pass case
## the tanks may touch each other but not stall.
## **Endpoints only:** a route with just its two end points gets a path planned on a 1 m grid with the hull's half-diagonal as clearance against every solid
## obstacle (low ones included; breakable trees and fences count as free: the hull breaks them) and the water; no path = the case fails with `no_path`. The `pass`
## case plans with the clearance of two hulls abreast (the half-diagonal + half a hull width + the pass gap): no such path = no two-way corridor = `no_path`, else the two hulls
## really drive it. `off+` / `off-` need a road width and are skipped without one.

const STALL_SPEED_MPS: float = 0.5
const STALL_S: float = 1.0
const PAIR_STALL_S: float = 2.0
const ABORT_STALL_S: float = 4.0   # a hull stuck this long ends the case early (the failure is clear)
const REACH_M: float = 4.0
const TIME_SPEED_FRAC: float = 0.6
const TIME_SLACK_S: float = 10.0
const PASS_GAP_M: float = 0.6
const OFFSET_MARGIN_M: float = 2.0
const TRACE_EVERY_S: float = 0.5

const CASES: Array[String] = ["fwd", "rev", "back", "long", "off+", "off-", "pass", "pass_kr"]
const KR_STEP_M: float = 2.0   # `pass_kr`: the path is sampled this often for the local free width
const KR_MARGIN_M: float = 1.0
const KR_SMOOTH_PASSES: int = 3


# --- picking the hulls ---------------------------------------------------------------------------------------------------------------

## `{wide: tank id, long: tank id}`: the widest and the longest hull of the data (ties: the first id).
static func pick_hulls(db: DataDB) -> Dictionary:
	var wide := ""
	var long_id := ""
	var w_best := -1.0
	var l_best := -1.0
	for id in db.tank_ids():
		var hull: Dictionary = (db.tank(id).get("shape", {}) as Dictionary).get("hull", {})
		if float(hull.get("width_m", 0.0)) > w_best:
			w_best = float(hull["width_m"])
			wide = id
		if float(hull.get("length_m", 0.0)) > l_best:
			l_best = float(hull["length_m"])
			long_id = id
	return {"wide": wide, "long": long_id}


# --- matches -------------------------------------------------------------------------------------------------------------------------

## A duel match on [param map_id] with one seat per entry of [param tank_ids] (team 0, then team 1, alternating); null when the map has no start scenario with enough
## places. The tanks stand at the scenario's places: the caller places them.
static func new_match(db: DataDB, map_id: String, tank_ids: Array) -> Match:
	var setup := MatchSetup.new()
	setup.map_id = map_id
	var map := db.map(map_id)
	var names: Array = (map["starts"] as Dictionary).keys()
	names.sort()
	var need := [0, 0]
	for i in tank_ids.size():
		need[i % 2] += 1
	for scenario: String in names:
		var have := [0, 0]
		for s: Dictionary in map["starts"][scenario]:
			have[int(s["team"])] += 1
		if have[0] >= need[0] and have[1] >= need[1]:
			setup.start = scenario
			break
	if setup.start == "":
		setup.start = names[0]
	for i in tank_ids.size():
		setup.add_seat(i % 2, String(tank_ids[i]))
	var m := Match.new(db, setup, 1)
	if not m.errors.is_empty():
		push_error("route_drive: match setup: %s" % str(m.errors))
		return null
	return m


static func place(t: TankState, pos: Vector2, heading: float) -> void:
	t.pos = pos
	t.prev_pos = pos
	t.heading = heading
	t.prev_heading = heading
	t.turret_yaw = heading
	t.prev_turret_yaw = heading
	t.speed = 0.0


# --- paths ---------------------------------------------------------------------------------------------------------------------------

static func length_of(pts: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i - 1].distance_to(pts[i])
	return total


static func reversed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(pts.size() - 1, -1, -1):
		out.append(pts[i])
	return out


## The polyline shifted [param offset_m] to the **right** of its direction of travel (negative = left): every vertex moves along the mitre of its two
## segments (the mitre capped at twice the offset).
static func offset_path(pts: PackedVector2Array, offset_m: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	for i in n:
		var d_in := (pts[i] - pts[i - 1]).normalized() if i > 0 else Vector2.ZERO
		var d_out := (pts[i + 1] - pts[i]).normalized() if i < n - 1 else Vector2.ZERO
		var d := (d_in + d_out).normalized() if d_in != Vector2.ZERO and d_out != Vector2.ZERO else (d_in if d_out == Vector2.ZERO else d_out)
		if d == Vector2.ZERO:
			d = d_in if d_in != Vector2.ZERO else d_out
		var right := SimMath.right(SimMath.heading_of(d))
		var scale := 1.0
		if d_in != Vector2.ZERO and d_out != Vector2.ZERO:
			scale = minf(1.0 / maxf(d.dot(d_out), 0.5), 2.0)
		out.append(pts[i] + right * offset_m * scale)
	return out


## The point [param ahead] metres of arc further along [param pts] than segment [param seg] at parameter position [param p] (clamped to the end).
static func point_ahead(pts: PackedVector2Array, seg: int, p: Vector2, ahead: float) -> Vector2:
	var at := p
	var i := seg
	var left := ahead
	while i < pts.size() - 1:
		var to_end := at.distance_to(pts[i + 1])
		if to_end >= left:
			return at + (pts[i + 1] - at).normalized() * left
		left -= to_end
		at = pts[i + 1]
		i += 1
	return pts[pts.size() - 1]


# --- the driver ----------------------------------------------------------------------------------------------------------------------

## Pure pursuit at full throttle over [member path]: forward = the tank's nose follows the route, `reverse` = the tank backs along it. At the end it stops (throttle 0).
class Driver extends RefCounted:
	var path: PackedVector2Array
	var reverse: bool = false
	var seg: int = 0
	var progress_m: float = 0.0
	var total_m: float = 0.0
	var slow_ticks: int = 0
	var stalled: bool = false
	var reached: bool = false

	func _init(p_path: PackedVector2Array, p_reverse: bool) -> void:
		path = p_path
		reverse = p_reverse
		total_m = RouteDriveLib.length_of(p_path)

	## `Vector2(throttle, steer)` for the tank [param t] this tick.
	func command(t: TankState) -> Vector2:
		# nearest point of the next few segments (the progress only moves forwards)
		var best := INF
		var best_seg := seg
		var best_p := path[seg]
		for i in range(seg, mini(seg + 12, path.size() - 1)):
			var a := path[i]
			var b := path[i + 1]
			var ab := b - a
			var u := clampf((t.pos - a).dot(ab) / maxf(ab.length_squared(), 1.0e-9), 0.0, 1.0)
			var q := a + ab * u
			var d := t.pos.distance_to(q)
			if d < best - 1.0e-6:
				best = d
				best_seg = i
				best_p = q
		seg = best_seg
		var done_m := 0.0
		for i in seg:
			done_m += path[i].distance_to(path[i + 1])
		progress_m = maxf(progress_m, done_m + path[seg].distance_to(best_p))
		# at the end: within REACH_M of the last point, or past it (the projection is on the last segment and its progress is at the end): the tank stops there
		reached = reached or t.pos.distance_to(path[path.size() - 1]) < RouteDriveLib.REACH_M or (seg >= path.size() - 2 and progress_m >= total_m - 1.0)
		if reached:
			return Vector2.ZERO
		var ahead := clampf(3.0 + 0.5 * absf(t.speed), 4.0, 9.0)
		var target := RouteDriveLib.point_ahead(path, seg, best_p, ahead)
		var want := SimMath.heading_of(target - t.pos)
		if reverse:
			want = SimMath.wrap_angle(want + PI)
		var err := SimMath.angle_diff(t.heading, want)
		var eff := clampf(err * 2.0, -1.0, 1.0)
		var steer := -eff if (reverse and t.def.reverse_steer_inverted) else eff
		var throttle := 1.0 if absf(err) < 1.0 else 0.35
		return Vector2(-throttle if reverse else throttle, steer)


# --- one drive -----------------------------------------------------------------------------------------------------------------------

## Drives the jobs `{tank: id, path: PackedVector2Array, reverse: bool}` (1 or 2, each starting at its path's first point, nose along the path - or against it when
## reversing) on a fresh match of [param map_id] for at most [param limit_s]; returns `{ok, reasons[], time_s, reached[], min_speed[], collisions[], broken[], stalls[],
## tank_touches, traces[]}` (one entry per job in the arrays; positions are `[x, z]`).
static func drive(db: DataDB, map_id: String, jobs: Array, limit_s: float, break_all: bool = false) -> Dictionary:
	var ids: Array = []
	for j: Dictionary in jobs:
		ids.append(j["tank"])
	var m := new_match(db, map_id, ids)
	if break_all and m != null:   # a SEPARATE kind of run: every breakable obstacle broken before the tanks move ([method Scenery.debug_break]: not replayable, never part of the baseline)
		for ob in m.state.map.obstacles.duplicate():
			if ob.breakable_kind != &"":
				Scenery.debug_break(m.state, ob, 0.0)
	var out := {"ok": false, "reasons": [], "time_s": 0.0, "reached": [], "min_speed": [], "collisions": [], "broken": [], "stalls": [], "tank_touches": 0, "traces": []}
	if m == null:
		out["reasons"].append("no_match")
		return out
	var drivers: Array[Driver] = []
	for i in jobs.size():
		var path: PackedVector2Array = jobs[i]["path"]
		var rev: bool = jobs[i].get("reverse", false)
		var dir := (path[1] - path[0]).normalized() if path.size() > 1 else Vector2(0, -1)
		var heading := SimMath.heading_of(-dir if rev else dir)
		place(m.state.tanks[i], path[0], heading)
		drivers.append(Driver.new(path, rev))
		out["reached"].append(false)
		out["min_speed"].append(INF)
		out["traces"].append([[path[0].x, path[0].y]])
	var dt := m.rules.dt
	var ticks := int(limit_s / dt)
	var trace_every := maxi(int(TRACE_EVERY_S / dt), 1)
	var warm := int(1.5 / dt)
	var stall_from: Array[int] = []
	var stall_in_pair: Array[bool] = []
	for i in jobs.size():
		stall_from.append(-1)
		stall_in_pair.append(false)
	var broken: Dictionary = {}
	var aim := Vector2.ZERO
	for tick in ticks:
		var cmds := {}
		for i in jobs.size():
			var c := drivers[i].command(m.state.tanks[i])
			cmds[i] = TankCommand.make(c.x, c.y, m.state.tanks[i].pos + SimMath.dir(m.state.tanks[i].heading) * 20.0 + aim, false)
		var events := m.step(cmds)
		for e in events:
			if e.type == &"collision":
				var kind := String(e.data["kind"])
				var who := int(e.data["a"])
				var at: Array = e.data["point"]
				if kind == "tank":
					out["tank_touches"] += 1
				else:
					(out["collisions"] as Array).append({"tank": who, "obstacle": String(e.data["obstacle"]) if kind == "obstacle" else "map_edge",
							"pos": [at[0], at[1]], "t_s": float(tick) * dt})
			elif e.type == &"scenery_broken":
				broken[String(e.data["id"])] = true
		var all_reached := true
		for i in jobs.size():
			var t := m.state.tanks[i]
			var d := drivers[i]
			if d.reached:
				out["reached"][i] = true
			if not bool(out["reached"][i]):
				all_reached = false
			if tick % trace_every == 0:
				(out["traces"][i] as Array).append([t.pos.x, t.pos.y])
			if tick >= warm and not bool(out["reached"][i]):
				out["min_speed"][i] = minf(float(out["min_speed"][i]), absf(t.speed))
			var pair_contact := false
			for key in m.state.contacts:
				if key.begins_with("t:"):
					pair_contact = true
			var slow := absf(t.speed) < STALL_SPEED_MPS and not bool(out["reached"][i])
			if slow:
				if stall_from[i] < 0:
					stall_from[i] = tick
				stall_in_pair[i] = stall_in_pair[i] or pair_contact
				var span := float(tick - stall_from[i]) * dt
				if span > (PAIR_STALL_S if stall_in_pair[i] else STALL_S) and not _stall_logged(out["stalls"], i, stall_from[i], dt):
					(out["stalls"] as Array).append({"tank": i, "pos": [t.pos.x, t.pos.y], "t_s": float(stall_from[i]) * dt, "dur_s": span, "pair": stall_in_pair[i]})
				for s: Dictionary in out["stalls"]:
					if int(s["tank"]) == i and absf(float(s["t_s"]) - float(stall_from[i]) * dt) < 1.0e-6:
						s["dur_s"] = span
						s["pos"] = [t.pos.x, t.pos.y]
				if span > ABORT_STALL_S:
					all_reached = true   # stuck for good: end the case
			else:
				stall_from[i] = -1
				stall_in_pair[i] = false
		out["time_s"] = float(tick + 1) * dt
		if all_reached:
			break
	for i in jobs.size():
		var t := m.state.tanks[i]
		(out["traces"][i] as Array).append([t.pos.x, t.pos.y])
		if float(out["min_speed"][i]) == INF:
			out["min_speed"][i] = 0.0
	out["broken"] = broken.keys()
	out["broken"].sort()
	var reasons: Array = out["reasons"]
	for i in jobs.size():
		if not bool(out["reached"][i]):
			reasons.append("tank %d did not reach the end in %.0f s (%.0f m left)" % [i, limit_s, maxf(drivers[i].total_m - drivers[i].progress_m, 0.0)])
	if not (out["stalls"] as Array).is_empty():
		reasons.append("stalled (%d span(s), longest %.1f s)" % [(out["stalls"] as Array).size(), _longest(out["stalls"])])
	if not (out["collisions"] as Array).is_empty():
		var seen: Array = []
		for c: Dictionary in out["collisions"]:
			if not seen.has(c["obstacle"]):
				seen.append(c["obstacle"])
		reasons.append("collision with %s" % ", ".join(PackedStringArray(seen)))
	out["ok"] = reasons.is_empty()
	return out


static func _stall_logged(stalls: Array, tank: int, from_tick: int, dt: float) -> bool:
	for s: Dictionary in stalls:
		if int(s["tank"]) == tank and absf(float(s["t_s"]) - float(from_tick) * dt) < 1.0e-6:
			return true
	return false


static func _longest(stalls: Array) -> float:
	var best := 0.0
	for s: Dictionary in stalls:
		best = maxf(best, float(s["dur_s"]))
	return best


# --- cases of a route ----------------------------------------------------------------------------------------------------------------

## The `{wide, long}` hull numbers `{id, length, width, fwd, rev}` the cases need.
static func hull_info(db: DataDB, tank_id: String) -> Dictionary:
	var d := db.tank(tank_id)
	var hull: Dictionary = (d["shape"] as Dictionary)["hull"]
	var mob: Dictionary = d["mobility"]
	return {"id": tank_id, "length": float(hull["length_m"]), "width": float(hull["width_m"]), "fwd": float(mob["max_fwd_mps"]), "rev": float(mob["max_rev_mps"])}


static func _limit_s(length_m: float, top_mps: float) -> float:
	return length_m / (TIME_SPEED_FRAC * top_mps) + TIME_SLACK_S


## Runs every case of [param route] `{id, kind, points: [[x, z], ...], width_m}`; [param cases] picks them (default [constant CASES]). With `endpoints_only` the
## route is planned between its first and last point per hull ([method plan]). Returns an array of case dictionaries
## `{route, kind, case, tank, ok, reasons, time_s, limit_s, length_m, min_speed, collisions, broken, stalls, tank_touches, traces, path}`.
static func run_route(db: DataDB, map_id: String, route: Dictionary, hulls: Dictionary, endpoints_only: bool = false, cases: Array = [], grid_cache: Dictionary = {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var brk: bool = bool(grid_cache.get("break_all", false))
	var wide := hull_info(db, hulls["wide"])
	var long_h := hull_info(db, hulls["long"])
	var want: Array = cases if not cases.is_empty() else CASES
	var base := PackedVector2Array()
	for p: Array in route["points"]:
		base.append(Vector2(float(p[0]), float(p[1])))
	var width_m := float(route.get("width_m", 0.0))
	var planned: Dictionary = {}
	for case_id: String in want:
		var hull: Dictionary = long_h if case_id == "long" else wide
		var path := base
		var note := ""
		if endpoints_only:
			var clear := 0.5 * Vector2(float(hull["length"]), float(hull["width"])).length()
			if case_id == "pass" or case_id == "pass_kr":
				clear += float(hull["width"]) * 0.5 + PASS_GAP_M   # a path two hulls abreast can use: the half-diagonal plus the offset of one of them
			var key := "%s|%.2f" % [hull["id"], clear]
			if not planned.has(key):
				planned[key] = plan(db, map_id, base[0], base[base.size() - 1], clear, 1.0, grid_cache)
			var pl: Dictionary = planned[key]
			if not bool(pl["ok"]):
				out.append(_failed(route, case_id, hull, "no_path: %s" % String(pl["note"]), base))
				continue
			path = pl["points"]
			note = String(pl.get("note", ""))
		var length := length_of(path)
		var narrow := narrowest(_map_of(db, map_id, grid_cache), path)
		var rec := {"route": String(route["id"]), "kind": String(route.get("kind", "")), "case": case_id, "tank": String(hull["id"]), "length_m": length, "width_m": width_m,
				"path": _pts_out(path), "note": note, "narrowest_m": narrow["m"], "narrowest_at": narrow["at"]}
		var result: Dictionary
		match case_id:
			"fwd":
				result = drive(db, map_id, [{"tank": hull["id"], "path": path}], _limit_s(length, float(hull["fwd"])), brk)
			"long":
				result = drive(db, map_id, [{"tank": hull["id"], "path": path}], _limit_s(length, float(hull["fwd"])), brk)
			"rev":
				result = drive(db, map_id, [{"tank": hull["id"], "path": reversed(path)}], _limit_s(length, float(hull["fwd"])), brk)
			"back":
				result = drive(db, map_id, [{"tank": hull["id"], "path": path, "reverse": true}], _limit_s(length, float(hull["rev"])), brk)
			"off+", "off-":
				var o := width_m * 0.5 - float(hull["width"]) * 0.5 - OFFSET_MARGIN_M
				if o <= 0.5:
					continue   # the road is too narrow for a lateral offset case
				result = drive(db, map_id, [{"tank": hull["id"], "path": offset_path(path, o if case_id == "off+" else -o)}], _limit_s(length, float(hull["fwd"])), brk)
				rec["offset_m"] = o if case_id == "off+" else -o
			"pass_kr":
				var kr := keep_right_paths(_map_of(db, map_id, grid_cache), path, float(hull["width"]), width_m)
				rec["offsets"] = [_pts_out(kr[0]), _pts_out(kr[1])]
				result = drive(db, map_id, [{"tank": hull["id"], "path": kr[0]}, {"tank": hull["id"], "path": kr[1]}], _limit_s(length, float(hull["fwd"])), brk)
			"pass":
				var o2 := float(hull["width"]) * 0.5 + PASS_GAP_M
				var a := offset_path(path, o2)
				var b := offset_path(reversed(path), o2)
				rec["offsets"] = [_pts_out(a), _pts_out(b)]
				result = drive(db, map_id, [{"tank": hull["id"], "path": a}, {"tank": hull["id"], "path": b}], _limit_s(length, float(hull["fwd"])), brk)
			_:
				continue
		for k: String in ["ok", "reasons", "time_s", "min_speed", "collisions", "broken", "stalls", "tank_touches", "traces", "reached"]:
			rec[k] = result[k]
		rec["limit_s"] = _limit_s(length, float(hull["rev"]) if case_id == "back" else float(hull["fwd"]))
		out.append(rec)
	return out


## The two paths of the **keep-right pass** (`pass_kr`, how players would drive): [param path] sampled every [constant KR_STEP_M]; each sample's offset to the right of the
## direction of travel is the local free half-width (distance to the nearest solid obstacle, water or low obstacle; breakable trees / fences not counted) minus half the hull width
## minus [constant KR_MARGIN_M], smoothed ([constant KR_SMOOTH_PASSES] passes of 1-2-1), never less than the declared-width pass offset (half a hull + [constant PASS_GAP_M]) and not
## more than the road's declared half-width minus half a hull minus the margin (three times the minimum when no width is declared). `[0]` = forwards, `[1]` = the other tank, which
## drives the reversed route keeping to **its** right.
static func keep_right_paths(map: MapDef, path: PackedVector2Array, hull_width: float, width_m: float) -> Array[PackedVector2Array]:
	var pts := resample(path, KR_STEP_M)
	var solid := solid_of(map)
	var base := hull_width * 0.5 + PASS_GAP_M
	var cap := maxf(base, width_m * 0.5 - hull_width * 0.5 - KR_MARGIN_M) if width_m > 0.0 else base * 3.0
	var offs := PackedFloat32Array()
	for p in pts:
		offs.append(clampf(clearance_at(solid, p) - hull_width * 0.5 - KR_MARGIN_M, base, cap))
	for _pass in KR_SMOOTH_PASSES:
		var sm := offs.duplicate()
		for i in offs.size():
			var lo := offs[maxi(i - 1, 0)]
			var hi := offs[mini(i + 1, offs.size() - 1)]
			sm[i] = maxf((lo + 2.0 * offs[i] + hi) * 0.25, base)
		offs = sm
	var back_offs := PackedFloat32Array()
	for i in range(offs.size() - 1, -1, -1):
		back_offs.append(offs[i])
	return [offset_path_var(pts, offs), offset_path_var(reversed(pts), back_offs)]


## [param pts] resampled so that no segment is longer than [param step_m] (the vertices stay).
static func resample(pts: PackedVector2Array, step_m: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if pts.is_empty():
		return out
	out.append(pts[0])
	for i in range(1, pts.size()):
		var n := maxi(int(ceil(pts[i - 1].distance_to(pts[i]) / step_m)), 1)
		for k in range(1, n + 1):
			out.append(pts[i - 1].lerp(pts[i], float(k) / float(n)))
	return out


## [method offset_path] with an own offset (m, right of the direction of travel) per vertex.
static func offset_path_var(pts: PackedVector2Array, offsets: PackedFloat32Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	for i in n:
		var d_in := (pts[i] - pts[i - 1]).normalized() if i > 0 else Vector2.ZERO
		var d_out := (pts[i + 1] - pts[i]).normalized() if i < n - 1 else Vector2.ZERO
		var d := (d_in + d_out).normalized() if d_in != Vector2.ZERO and d_out != Vector2.ZERO else (d_in if d_out == Vector2.ZERO else d_out)
		if d == Vector2.ZERO:
			d = d_in if d_in != Vector2.ZERO else d_out
		var scale := 1.0
		if d_in != Vector2.ZERO and d_out != Vector2.ZERO:
			scale = minf(1.0 / maxf(d.dot(d_out), 0.5), 2.0)
		out.append(pts[i] + SimMath.right(SimMath.heading_of(d)) * offsets[i] * scale)
	return out


## True for an obstacle every hull breaks by contact (round 3: a fence or a `tree_small`; a round-2 tree without a crush class): no obstacle for the planner, the clearance
## and the narrowest-spot questions. A `tree_large` and the walls need weight and speed (crush rules), so for clearance in the intact state they are solid; a broken tree stays in
## the map's list (`broken`) and is no obstacle at all.
static func is_contact_breakable(ob: ObstacleDef) -> bool:
	return ob.contact_break and not ob.broken


## The solid obstacles for clearance questions: every obstacle (low ones too) except the contact-breakable ones ([method is_contact_breakable]), and the water. The one list
## the planner's blocked grid, [method narrowest] and the keep-right offsets share.
static func solid_of(map: MapDef) -> Array[ObstacleDef]:
	var solid: Array[ObstacleDef] = []
	for ob in map.obstacles:
		if not is_contact_breakable(ob) and not ob.broken:
			solid.append(ob)
	solid.append_array(map.water)
	return solid


## Distance (m, capped at 49.5) from [param p] to the nearest of [param solid].
static func clearance_at(solid: Array[ObstacleDef], p: Vector2) -> float:
	var best := 49.5
	for ob in solid:
		var q := ob.poly
		if p.x < q.min_pt.x - best or p.x > q.max_pt.x + best or p.y < q.min_pt.y - best or p.y > q.max_pt.y + best:
			continue
		best = minf(best, Sweep.point_poly_distance(p, q))
	return best


## A [MapDef] of [param map_id] with the scenery flags set (`contact_break`, the crush rules: what [method Scenery.setup] does for a match), so that "breaks on any contact" is decided
## by the data's crush classes here too.
static func _new_map(db: DataDB, map_id: String) -> MapDef:
	var map := MapDef.from_dict(map_id, db.map(map_id), SimRules.from_dicts(db.rules("sim"), db.rules("armour")))
	if db.has_rules("scenery"):
		Scenery.flag_map(map, SceneryRules.from_dict(db.rules("scenery")))
	return map


static func _map_of(db: DataDB, map_id: String, cache: Dictionary) -> MapDef:
	if not cache.has("map|" + map_id):
		cache["map|" + map_id] = _new_map(db, map_id)
	return cache["map|" + map_id]


## The tightest spot of [param path]: `{m: twice the smallest distance (sampled every metre) from the path to a solid obstacle, a low one or the water - the free width for
## a hull centred on it, breakable trees and fences not counted; at: [x, z]}`. `m` is INF-capped at 99.
static func narrowest(map: MapDef, path: PackedVector2Array) -> Dictionary:
	var solid := solid_of(map)
	var best := 49.5
	var at := path[0]
	for i in range(1, path.size()):
		var seg_len := path[i - 1].distance_to(path[i])
		var n := maxi(int(ceil(seg_len)), 1)
		for k in n + 1:
			var p := path[i - 1].lerp(path[i], float(k) / float(n))
			for ob in solid:
				var q := ob.poly
				if p.x < q.min_pt.x - best or p.x > q.max_pt.x + best or p.y < q.min_pt.y - best or p.y > q.max_pt.y + best:
					continue
				var d := Sweep.point_poly_distance(p, q)
				if d < best:
					best = d
					at = p
	return {"m": snappedf(best * 2.0, 0.1), "at": [snappedf(at.x, 0.1), snappedf(at.y, 0.1)]}


static func _failed(route: Dictionary, case_id: String, hull: Dictionary, reason: String, pts: PackedVector2Array) -> Dictionary:
	return {"route": String(route["id"]), "kind": String(route.get("kind", "")), "case": case_id, "tank": String(hull["id"]), "ok": false, "reasons": [reason], "time_s": 0.0,
			"limit_s": 0.0, "length_m": length_of(pts), "narrowest_m": 0.0, "narrowest_at": [0.0, 0.0], "min_speed": [0.0], "collisions": [], "broken": [], "stalls": [], "tank_touches": 0, "traces": [_pts_out(pts)],
			"path": _pts_out(pts), "reached": [false], "width_m": float(route.get("width_m", 0.0)), "note": ""}


static func _pts_out(pts: PackedVector2Array) -> Array:
	var out: Array = []
	for p in pts:
		out.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01)])
	return out


## Runs [param routes] on [param map_id] of [param db]; the result `{map, hulls, cases: [..], summary: {...}}` is plain JSON data.
## **Nothing is excluded:** every case runs on every route; a route with `"pass": false` (a designed single-track lane) is run in full, including the opposing pass, its cases
## carry `single_track: true`, are listed in their own section and count as failures when they fail (the summary says how many of the failures are on such lanes).
## [param baseline]: `"route|case"` keys of an earlier run (the original case set): the summary counts that set first (`cases` = the baseline cases that were driven, `baseline_total`
## = its size). [param aliases]: old route id -> the route of the current plan that replaces it (the same connection); a baseline key `old|case` is answered by the case `new|case`
## and listed in `summary.aliases_used`. A baseline case whose (aliased) case was **not driven** is in `baseline_missing` and is never a pass. Cases no baseline key points at
## are `extra`, summed separately (`summary.extra`). [param break_all]: every breakable obstacle is broken before the tanks start ([method Scenery.debug_break]; a separate kind
## of run, `broken_at_start` is set in the result).
static func run_all(db: DataDB, map_id: String, routes: Array, endpoints_only: bool = false, cases: Array = [], hulls: Dictionary = {}, baseline: Array = [],
		aliases: Dictionary = {}, break_all: bool = false, baseline_routes: Dictionary = {}, match_m: float = 10.0) -> Dictionary:
	var h := hulls if not hulls.is_empty() else pick_hulls(db)
	var all: Array = []
	var cache: Dictionary = {"break_all": break_all}   # the blocked grids of the planner, per clearance (one map, one run)
	var single: Dictionary = {}
	for route: Dictionary in routes:
		single[String(route["id"])] = route.get("pass", true) == false
		all.append_array(run_route(db, map_id, route, h, endpoints_only, cases, cache))
	var by_key: Dictionary = {}
	for c: Dictionary in all:
		c["single_track"] = bool(single.get(String(c["route"]), false))
		c["extra"] = false
		by_key["%s|%s" % [c["route"], c["case"]]] = c
	var main := {"cases": 0, "passed": 0, "failed": 0, "failed_single_track": 0}
	var extra := {"cases": 0, "passed": 0, "failed": 0, "failed_single_track": 0}
	var missing: Array = []
	var used: Array = []
	var covered: Dictionary = {}
	var removed: Array = []   # baseline cases with no equivalent drive (strict endpoint matching): NOT run, never passes
	var matches := match_baseline_routes(baseline_routes, routes, match_m) if not baseline_routes.is_empty() else {}
	for key: String in baseline:
		var parts := key.split("|")
		var rid := parts[0]
		var target := String(aliases.get(rid, rid))
		if not baseline_routes.is_empty():   # strict mode: only a current route with matching endpoints answers a baseline route
			var m: Dictionary = matches[rid]
			if m["target"] == "":
				removed.append({"key": key, "reason": String(m["reason"])})
				continue
			target = String(m["target"])
			if not used.has("%s -> %s (%.1f m)" % [rid, target, float(m["dist"])]):
				used.append("%s -> %s (%.1f m)" % [rid, target, float(m["dist"])])
		var dk := "%s|%s" % [target, parts[1]]
		if baseline_routes.is_empty() and target != rid and not used.has("%s -> %s" % [rid, target]):
			used.append("%s -> %s" % [rid, target])
		if not by_key.has(dk):
			if baseline_routes.is_empty():
				missing.append(key)
			else:
				removed.append({"key": key, "reason": "no such case driven on %s" % target})
			continue
		covered[dk] = true
		var c: Dictionary = by_key[dk]
		main["cases"] += 1
		if bool(c["ok"]):
			main["passed"] += 1
		else:
			main["failed"] += 1
			if c["single_track"]:
				main["failed_single_track"] += 1
	for c: Dictionary in all:
		var dk := "%s|%s" % [c["route"], c["case"]]
		if baseline.is_empty():
			main["cases"] += 1 if not covered.has(dk) else 0
			if not covered.has(dk):
				if bool(c["ok"]):
					main["passed"] += 1
				else:
					main["failed"] += 1
					if c["single_track"]:
						main["failed_single_track"] += 1
			continue
		if covered.has(dk):
			continue
		c["extra"] = true
		extra["cases"] += 1
		if bool(c["ok"]):
			extra["passed"] += 1
		else:
			extra["failed"] += 1
			if c["single_track"]:
				extra["failed_single_track"] += 1
	var summary := main.duplicate()
	summary["baseline_total"] = baseline.size() if not baseline.is_empty() else int(main["cases"])
	summary["baseline_missing"] = missing
	summary["aliases_used"] = used
	summary["extra"] = extra
	if not baseline_routes.is_empty():
		summary["removed"] = removed
		summary["matches"] = used
		summary["match_m"] = match_m
	return {"map": map_id, "hulls": h, "endpoints_only": endpoints_only, "break_all": break_all, "cases": all, "summary": summary}


## Strict matching of the **baseline routes** `{old id: {a: [x, z], z: [x, z], kind}}` to the current [param routes]: a baseline route is answered by a current route only if
## it has the same `kind`, its two end points are within [param match_m] metres of the baseline's (same connection; the baseline's `rev` case covers the other direction, a
## reversed geometry counts) and the lane still takes two-way traffic (`pass` is not false). The nearest such route wins (the same id first on a tie). `{old id: {target, dist, reason}}`;
## `target` is "" when nothing matches (`reason` names the nearest candidate): those cases are REMOVED, not run and never passes.
static func match_baseline_routes(baseline_routes: Dictionary, routes: Array, match_m: float) -> Dictionary:
	var out: Dictionary = {}
	for rid: String in baseline_routes:
		var b: Dictionary = baseline_routes[rid]
		var ba := Vector2(float(b["a"][0]), float(b["a"][1]))
		var bz := Vector2(float(b["z"][0]), float(b["z"][1]))
		var best := ""
		var best_d := INF
		var near := ""
		var near_d := INF
		for r: Dictionary in routes:
			var pts: Array = r["points"]
			var ca := Vector2(float(pts[0][0]), float(pts[0][1]))
			var cz := Vector2(float(pts[pts.size() - 1][0]), float(pts[pts.size() - 1][1]))
			var d := minf(maxf(ba.distance_to(ca), bz.distance_to(cz)), maxf(ba.distance_to(cz), bz.distance_to(ca)))
			if String(r.get("kind", "")) == String(b["kind"]) and d < near_d:
				near = String(r["id"])
				near_d = d
			if d > match_m or String(r.get("kind", "")) != String(b["kind"]) or r.get("pass", true) == false:
				continue
			if d < best_d - 1.0e-6 or (absf(d - best_d) <= 1.0e-6 and String(r["id"]) == rid):
				best = String(r["id"])
				best_d = d
		var reason := "no current route of kind '%s' with both end points within %.0f m (nearest: %s, %.1f m)" % [b["kind"], match_m, near, near_d] if near != "" else "no current route of kind '%s'" % b["kind"]
		out[rid] = {"target": best, "dist": best_d if best != "" else 0.0, "reason": reason}
	return out


## The baseline routes (`{id: {a, z, kind}}`: first and last point of the path, kind) of an earlier result's cases.
static func baseline_routes_of(prev: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for c: Dictionary in prev.get("cases", []):
		var rid := String(c["route"])
		if not out.has(rid) and not (c["path"] as Array).is_empty():
			out[rid] = {"a": (c["path"] as Array)[0], "z": (c["path"] as Array)[(c["path"] as Array).size() - 1], "kind": String(c.get("kind", ""))}
	return out


## The routes of a routes file's parsed JSON: a list, or an object with `drive_routes`.
static func routes_of(parsed: Variant) -> Array:
	if parsed is Dictionary and (parsed as Dictionary).has("drive_routes"):
		return (parsed as Dictionary)["drive_routes"]
	return parsed if parsed is Array else []


## A text table of a [method run_all] result.
static func format_table(res: Dictionary) -> String:
	var lines: PackedStringArray = []
	var hulls: Dictionary = res["hulls"]
	lines.append("route drive: map %s, widest hull %s, longest %s%s%s" % [res["map"], hulls["wide"], hulls["long"], " (endpoints only: planned paths)" if res["endpoints_only"] else "",
			"  ** BROKEN-STATE RUN: every breakable obstacle broken before the start (Scenery.debug_break; a separate run, not the baseline) **" if res.get("break_all", false) else ""])
	var sections := [["", false, false], ["== single-track lanes (designed, `pass: false`): run in full, failures count ==", true, false],
			["== extra routes / cases (not in the baseline set) ==", false, true], ["== extra single-track lanes ==", true, true]]
	for sec: Array in sections:
		var members: Array = res["cases"].filter(func(x: Dictionary) -> bool: return bool(x.get("single_track", false)) == bool(sec[1]) and bool(x.get("extra", false)) == bool(sec[2]))
		if members.is_empty():
			continue
		if String(sec[0]) != "":
			lines.append("")
			lines.append(String(sec[0]))
		lines.append("%-30s %-6s %-12s %-5s %7s %7s %7s %6s  %s" % ["route", "case", "tank", "pass", "time_s", "limit_s", "minv", "gap_m", "failures"])
		_table_rows(lines, members)
	var s: Dictionary = res["summary"]
	lines.append("")
	lines.append("gap_m = free width of the path at its tightest spot (twice the distance to the nearest solid obstacle, water or low obstacle; breakable trees / fences not counted); the hull is 2.8-3.7 m wide")
	if s.has("removed"):
		lines.append("summary: %d/%d baseline driven-pass, %d fail, %d removed (listed below)  [%d baseline cases were driven; fails on designed single-track lanes: %d]" % [s["passed"], s["baseline_total"], s["failed"], (s["removed"] as Array).size(), s["cases"], s["failed_single_track"]])
		lines.append("baseline routes matched to a current route by END POINTS (same kind, both ends within %.0f m, two-way): %s" % [s["match_m"], "; ".join(PackedStringArray(s["matches"]))])
		var by_route: Dictionary = {}
		for rm: Dictionary in s["removed"]:
			var rk := String(rm["key"]).split("|")
			if not by_route.has(rk[0]):
				by_route[rk[0]] = {"cases": [], "reason": rm["reason"]}
			(by_route[rk[0]]["cases"] as Array).append(rk[1])
		if not by_route.is_empty():
			lines.append("REMOVED baseline cases (NOT run, NOT passes; no current route with matching end points):")
			for rid: String in by_route:
				lines.append("  %s: %s  -- %s" % [rid, ",".join(PackedStringArray(by_route[rid]["cases"])), by_route[rid]["reason"]])
	else:
		lines.append("summary: %d/%d pass, %d fail (of which %d on designed single-track lanes)" % [s["passed"], s["baseline_total"], s["failed"], s["failed_single_track"]])
	if not (s.get("aliases_used", []) as Array).is_empty():
		lines.append("route aliases applied to the baseline (old id -> the route that replaces it): %s" % ", ".join(PackedStringArray(s["aliases_used"])))
	if not (s["baseline_missing"] as Array).is_empty():
		lines.append("baseline cases NOT run now (renamed / removed routes; not counted as passes): %d: %s" % [(s["baseline_missing"] as Array).size(), ", ".join(PackedStringArray(s["baseline_missing"])).left(300)])
	var ex: Dictionary = s["extra"]
	if int(ex["cases"]) > 0:
		lines.append("extras (current drives no baseline case answers; unique current routes x cases): %d/%d pass, %d fail (of which %d on designed single-track lanes)" % [ex["passed"], ex["cases"], ex["failed"], ex["failed_single_track"]])
	return "\n".join(lines)


static func _table_rows(lines: PackedStringArray, members: Array) -> void:
	for c: Dictionary in members:
		var minv := 0.0
		if not (c["min_speed"] as Array).is_empty():
			minv = 1.0e9
			for v: float in c["min_speed"]:
				minv = minf(minv, v)
		var why: PackedStringArray = []
		for r in c["reasons"]:
			why.append(String(r))
		lines.append("%-30s %-6s %-12s %-5s %7.1f %7.1f %7.1f %6.1f  %s" % [String(c["route"]).left(30), c["case"], c["tank"], "PASS" if c["ok"] else "FAIL", float(c["time_s"]),
				float(c["limit_s"]), minv, float(c.get("narrowest_m", 0.0)), "; ".join(why)])
		for col: Dictionary in c["collisions"]:
			var at: Array = col["pos"]
			lines.append("      collision: tank %d with %s at (%.1f, %.1f) t=%.1f s" % [int(col["tank"]), col["obstacle"], float(at[0]), float(at[1]), float(col["t_s"])])
		for st: Dictionary in c["stalls"]:
			var at: Array = st["pos"]
			lines.append("      stall: tank %d at (%.1f, %.1f) from t=%.1f s for %.1f s%s" % [int(st["tank"]), float(at[0]), float(at[1]), float(st["t_s"]), float(st["dur_s"]), " (hulls touching)" if st["pair"] else ""])
		if not (c["broken"] as Array).is_empty():
			lines.append("      broke by contact: %s" % ", ".join(PackedStringArray(c["broken"])))


# --- planning ------------------------------------------------------------------------------------------------------------------------

## A path from [param a] to [param b] on a [param cell_m] grid keeping [param clearance_m] from every solid obstacle (low ones too; a breakable tree or fence is no
## obstacle), the water and the map edge. `{ok, points: PackedVector2Array (string-pulled), note}`. An end point inside the blocked area moves to the nearest free cell within
## 8 m (the note says so).
static func plan(db: DataDB, map_id: String, a: Vector2, b: Vector2, clearance_m: float, cell_m: float = 1.0, cache: Dictionary = {}) -> Dictionary:
	var map := _new_map(db, map_id)
	var lo := map.bounds_min
	var w := int(ceil((map.bounds_max.x - lo.x) / cell_m))
	var h := int(ceil((map.bounds_max.y - lo.y) / cell_m))
	var key := "%s|%.3f|%.3f" % [map_id, clearance_m, cell_m]
	var blocked: PackedByteArray = cache[key] if cache.has(key) else _blocked_grid(map, clearance_m, cell_m, w, h)
	cache[key] = blocked
	return _plan_on(blocked, w, h, lo, cell_m, a, b, clearance_m)


static func _blocked_grid(map: MapDef, clearance_m: float, cell_m: float, w: int, h: int) -> PackedByteArray:
	var lo := map.bounds_min
	var blocked := PackedByteArray()
	blocked.resize(w * h)
	for ob in solid_of(map):
		var p := ob.poly
		var x0 := maxi(int(floor((p.min_pt.x - clearance_m - lo.x) / cell_m)), 0)
		var x1 := mini(int(ceil((p.max_pt.x + clearance_m - lo.x) / cell_m)), w - 1)
		var y0 := maxi(int(floor((p.min_pt.y - clearance_m - lo.y) / cell_m)), 0)
		var y1 := mini(int(ceil((p.max_pt.y + clearance_m - lo.y) / cell_m)), h - 1)
		for cy in range(y0, y1 + 1):
			for cx in range(x0, x1 + 1):
				if blocked[cy * w + cx] == 0 and Sweep.point_poly_distance(lo + Vector2((cx + 0.5) * cell_m, (cy + 0.5) * cell_m), p) < clearance_m:
					blocked[cy * w + cx] = 1
	for cy in h:   # the map edge
		for cx in w:
			var c := lo + Vector2((cx + 0.5) * cell_m, (cy + 0.5) * cell_m)
			if c.x - lo.x < clearance_m or map.bounds_max.x - c.x < clearance_m or c.y - lo.y < clearance_m or map.bounds_max.y - c.y < clearance_m:
				blocked[cy * w + cx] = 1
	return blocked


static func _plan_on(blocked: PackedByteArray, w: int, h: int, lo: Vector2, cell_m: float, a: Vector2, b: Vector2, clearance_m: float) -> Dictionary:
	var note := ""
	var sa := _free_cell(blocked, w, h, lo, cell_m, a)
	var sb := _free_cell(blocked, w, h, lo, cell_m, b)
	if sa < 0 or sb < 0:
		return {"ok": false, "points": PackedVector2Array(), "note": "%s end blocked at clearance %.1f m (no free cell within 8 m)" % ["start" if sa < 0 else "goal", clearance_m]}
	if sa != _cell_of(lo, cell_m, w, h, a) or sb != _cell_of(lo, cell_m, w, h, b):
		note = "end point moved to a free cell"
	var cells := _astar(blocked, w, h, sa, sb)
	if cells.is_empty():
		return {"ok": false, "points": PackedVector2Array(), "note": "no path at clearance %.1f m" % clearance_m}
	var pts := PackedVector2Array()
	pts.append(a if sa == _cell_of(lo, cell_m, w, h, a) else _centre(lo, cell_m, w, sa))
	for c in cells:
		pts.append(_centre(lo, cell_m, w, c))
	pts.append(b if sb == _cell_of(lo, cell_m, w, h, b) else _centre(lo, cell_m, w, sb))
	return {"ok": true, "points": _string_pull(pts, blocked, w, h, lo, cell_m), "note": note}


static func _cell_of(lo: Vector2, cell_m: float, w: int, h: int, p: Vector2) -> int:
	var cx := clampi(int(floor((p.x - lo.x) / cell_m)), 0, w - 1)
	var cy := clampi(int(floor((p.y - lo.y) / cell_m)), 0, h - 1)
	return cy * w + cx


static func _centre(lo: Vector2, cell_m: float, w: int, idx: int) -> Vector2:
	return lo + Vector2((idx % w + 0.5) * cell_m, (idx / w + 0.5) * cell_m)


static func _free_cell(blocked: PackedByteArray, w: int, h: int, lo: Vector2, cell_m: float, p: Vector2) -> int:
	var home := _cell_of(lo, cell_m, w, h, p)
	if blocked[home] == 0:
		return home
	var best := -1
	var best_d := INF
	var r := int(ceil(8.0 / cell_m))
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var cx := home % w + dx
			var cy := home / w + dy
			if cx < 0 or cy < 0 or cx >= w or cy >= h or blocked[cy * w + cx] != 0:
				continue
			var d := float(dx * dx + dy * dy)
			if d < best_d:
				best_d = d
				best = cy * w + cx
	return best


## A* (8 neighbours, no corner cutting through blocked cells) from cell [param s] to [param g]; the cells of the path including both ends, empty when there is none.
static func _astar(blocked: PackedByteArray, w: int, h: int, s: int, g: int) -> PackedInt32Array:
	var n := w * h
	var gs := PackedFloat32Array()
	gs.resize(n)
	gs.fill(INF)
	var parent := PackedInt32Array()
	parent.resize(n)
	parent.fill(-1)
	var closed := PackedByteArray()
	closed.resize(n)
	var heap_f := PackedFloat32Array()
	var heap_i := PackedInt32Array()
	var gx := g % w
	var gy := g / w
	gs[s] = 0.0
	_push(heap_f, heap_i, _octile(s % w, s / w, gx, gy), s)
	var steps: Array[Vector3i] = [Vector3i(1, 0, 10), Vector3i(-1, 0, 10), Vector3i(0, 1, 10), Vector3i(0, -1, 10), Vector3i(1, 1, 14), Vector3i(1, -1, 14), Vector3i(-1, 1, 14), Vector3i(-1, -1, 14)]
	while not heap_i.is_empty():
		var cur := _pop(heap_f, heap_i)
		if closed[cur] != 0:
			continue
		closed[cur] = 1
		if cur == g:
			break
		var cx := cur % w
		var cy := cur / w
		for st in steps:
			var nx := cx + st.x
			var ny := cy + st.y
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var ni := ny * w + nx
			if blocked[ni] != 0 or closed[ni] != 0:
				continue
			if st.z == 14 and (blocked[cy * w + nx] != 0 or blocked[ny * w + cx] != 0):
				continue
			var ng := gs[cur] + float(st.z) * 0.1
			if ng < gs[ni]:
				gs[ni] = ng
				parent[ni] = cur
				_push(heap_f, heap_i, ng + _octile(nx, ny, gx, gy), ni)
	if parent[g] < 0 and s != g:
		return PackedInt32Array()
	var path := PackedInt32Array()
	var c := g
	while c >= 0:
		path.append(c)
		c = parent[c]
	path.reverse()
	return path


static func _octile(x: int, y: int, gx: int, gy: int) -> float:
	var dx := absi(x - gx)
	var dy := absi(y - gy)
	return float(maxi(dx, dy)) + 0.4142 * float(mini(dx, dy))


static func _push(hf: PackedFloat32Array, hi: PackedInt32Array, f: float, idx: int) -> void:
	hf.append(f)
	hi.append(idx)
	var i := hf.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if hf[p] <= hf[i]:
			break
		var tf := hf[p]
		hf[p] = hf[i]
		hf[i] = tf
		var ti := hi[p]
		hi[p] = hi[i]
		hi[i] = ti
		i = p


static func _pop(hf: PackedFloat32Array, hi: PackedInt32Array) -> int:
	var top := hi[0]
	var last := hf.size() - 1
	hf[0] = hf[last]
	hi[0] = hi[last]
	hf.resize(last)
	hi.resize(last)
	var i := 0
	while true:
		var l := 2 * i + 1
		var r := l + 1
		var m := i
		if l < last and hf[l] < hf[m]:
			m = l
		if r < last and hf[r] < hf[m]:
			m = r
		if m == i:
			break
		var tf := hf[m]
		hf[m] = hf[i]
		hf[i] = tf
		var ti := hi[m]
		hi[m] = hi[i]
		hi[i] = ti
		i = m
	return top


## Greedy string pulling: from each anchor the farthest vertex the straight line to which crosses no blocked cell (sampled every half cell).
static func _string_pull(pts: PackedVector2Array, blocked: PackedByteArray, w: int, h: int, lo: Vector2, cell_m: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if pts.is_empty():
		return out
	out.append(pts[0])
	var i := 0
	while i < pts.size() - 1:
		var j := pts.size() - 1
		while j > i + 1 and not _line_free(pts[i], pts[j], blocked, w, h, lo, cell_m):
			j -= 1
		out.append(pts[j])
		i = j
	return out


static func _line_free(a: Vector2, b: Vector2, blocked: PackedByteArray, w: int, h: int, lo: Vector2, cell_m: float) -> bool:
	var len := a.distance_to(b)
	var n := maxi(int(ceil(len / (cell_m * 0.5))), 1)
	for k in n + 1:
		var p := a.lerp(b, float(k) / float(n))
		var cx := int(floor((p.x - lo.x) / cell_m))
		var cy := int(floor((p.y - lo.y) / cell_m))
		if cx < 0 or cy < 0 or cx >= w or cy >= h or blocked[cy * w + cx] != 0:
			return false
	return true

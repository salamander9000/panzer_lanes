extends GutTest
## Flat-gun parity (ADR 0020, "Fast guns: their feel must not change versus ADR 0015"): over a seeded fuzz of shots with
## zero dispersion, the part hit by the 3D ballistic model (hull / turret / stopped by a low wall / miss) is compared
## with the OLD ADR 0015 + 0014 rule, re-implemented here as the reference ([method _old_rule]): the shell flies the
## straight line from the muzzle; its hit height is the aimed height of [ShellAim]; at or below the hull height it hits the
## hull (unless the ADR 0014 low-cover rule hides the hull), above it the turret when the line crosses the turret box and
## the height is at most the turret top, else it flies over. Real tanks, real flat guns, `duel_arena` data.
##
## Differences are only allowed where the two rules are defined differently by design, near a border:
## - the aimed height lies within 5 cm of a box edge (hull top, turret ring, turret top);
## - a low wall stands between the tanks and the 12 m low-cover border of the old rule is within 3 m of the gap, or the
##   shell's flight height at the wall is within 15 cm of the wall height (the new rule stops what flies below the wall);
## - the same part but another face: the target's sloped hull front (`shape.hull.front_inset_*`) cuts the top-front corner, so a
##   shot the old box took on its side can enter through the slanted front plane.
## Besides the part, the face and the horizontal impact angle `h` of the hit are compared with the old rule (same
## `Armour.face_hit` on the same box and line; `H_TOL_DEG` tolerance). A part / face / h difference is *explained* when
## it is near such a border, *unexplained* otherwise. Bounds: unexplained at most `MAX_UNEXPLAINED_FRAC` of the shots,
## explained at most `MAX_EXPLAINED_FRAC`. The rates and every case are printed.

const SHOTS: int = 500
## [tank, gun, configuration ("" = the tank has none or the stock one)]
const SHOOTERS: Array = [["pz4g", "kwk40_l48", "long_75"], ["pz4h", "kwk40_l48", ""],
	["m4_75", "m3_75", "gun_75"], ["m4_75", "m1a1_76", "gun_76"], ["tiger1", "kwk36_l56", ""]]
const TARGETS: Array = ["pz4g", "pz4h", "m4_75", "tiger1"]
const WALL_H: float = 1.0
const EDGE_TOL: float = 0.05
const WALL_BORDER_GAP: float = 3.0
const WALL_BORDER_H: float = 0.15
const H_TOL_DEG: float = 0.5
const MAX_UNEXPLAINED_FRAC: float = 0.05
const MAX_EXPLAINED_FRAC: float = 0.10

var _db: DataDB
var _matches: Dictionary = {}


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func _match_for(shooter: Array, target: String) -> Match:
	var key := "%s/%s/%s" % [shooter[0], shooter[1], target]
	if _matches.has(key):
		return _matches[key]
	var setup := MatchSetup.new()
	setup.map_id = "duel_arena"
	setup.start = "headon"
	var loadout: Dictionary = {"gun": shooter[1]} if _db.tank(shooter[0]).has("upgrades") else {}
	if shooter[2] != "":
		loadout["configuration"] = shooter[2]
	setup.add_seat(0, shooter[0], loadout)
	setup.add_seat(1, target)
	var m := Match.new(_db, setup, 1, false)
	assert_eq(m.errors, PackedStringArray())
	var g := m.defs[0].gun
	g.base_disp_rad = 0.0
	g.moving_add_rad = 0.0
	g.turret_turn_add_rad = 0.0
	_matches[key] = m
	return m


func _place(t: TankState, pos: Vector2, heading: float, turret_yaw: float) -> void:
	t.pos = pos
	t.heading = heading
	t.turret_yaw = turret_yaw
	t.speed = 0.0
	t.alive = true
	t.hp = t.max_hp
	t.reload_left_s = 0.0
	t.bloom_rad = 0.0


## The old rule: `{part, face, h_deg}` with part "hull" / "turret" / "low_cover" / "miss" for a shot from [param shooter] at
## [param target] (zero dispersion); face and the horizontal impact angle (degrees) are those of the box line hit.
func _old_rule(m: Match, shooter: TankState, target: TankState, aim: Dictionary, lows: Array[ConvexPoly]) -> Dictionary:
	var muzzle := shooter.muzzle()
	var end := muzzle + SimMath.dir(shooter.turret_yaw) * shooter.def.gun.max_range_m
	var hull := Armour.face_hit(target.hull_obb(), muzzle, end)
	var def := target.def
	var h: float = aim["height"]
	if h <= def.hull_height_m:
		if not hull["hit"]:
			return {"part": "miss", "face": "", "h_deg": 0.0}
		if Shells.low_cover_blocks(muzzle, hull["point"], lows, m.rules.low_cover_m):
			return {"part": "low_cover", "face": "", "h_deg": 0.0}
		return {"part": "hull", "face": hull["face"], "h_deg": rad_to_deg(float(hull["h"]))}
	if def.has_turret and h <= def.turret_top_m():
		var tur := Armour.face_hit(target.turret_obb(), muzzle, end)
		if tur["hit"]:
			return {"part": "turret", "face": tur["face"], "h_deg": rad_to_deg(float(tur["h"]))}
	return {"part": "miss", "face": "", "h_deg": 0.0}


## The new rule: fire the shot through [method Gun.update] and the shell sweep; returns the same vocabulary.
func _new_rule(m: Match, shooter: TankState, aim_point: Vector2) -> Dictionary:
	shooter.aim_point = aim_point
	shooter.has_aim = true
	m.state.shells.clear()
	m.state.wrecks.clear()
	var shell := Gun.update(shooter, true, 0.0, m.rules, m.state.rng, m.state)
	shell.id = 0
	m.state.shells.append(shell)
	var events: Array[SimEvent] = []
	var guard := 0
	while not m.state.shells.is_empty() and guard < 100:
		Shells.step_all(m.state, m.rules, events)
		guard += 1
	for e in events:
		if e.type == &"shell_hit":
			return {"part": e.data["part"], "face": e.data["face"], "h_deg": float(e.data["impact_deg"]), "event": e}
		if e.type == &"shell_expired" and e.data["reason"] == "low_cover":
			return {"part": "low_cover", "face": "", "h_deg": 0.0, "event": e}
	return {"part": "miss", "face": "", "h_deg": 0.0, "event": null}


func test_part_hit_matches_the_old_rule_for_every_flat_gun() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261130
	var mismatches: Array[String] = []   # explained differences (part, face or h)
	var unexplained: Array[String] = []
	var compared_faces := 0
	var face_mismatches := 0
	var worst_h := 0.0
	var counts := {"hull": 0, "turret": 0, "low_cover": 0, "miss": 0}
	var hull_down_shots := 0
	var roofs := 0
	for i in SHOTS:
		var shooter_cfg: Array = SHOOTERS[rng.randi_range(0, SHOOTERS.size() - 1)]
		var target_id: String = TARGETS[rng.randi_range(0, TARGETS.size() - 1)]
		var m := _match_for(shooter_cfg, target_id)
		var t0 := m.state.tanks[0]
		var t1 := m.state.tanks[1]
		var dist := rng.randf_range(20.0, 110.0)
		var bearing := rng.randf_range(-PI, PI)
		var start := Vector2(rng.randf_range(-40.0, 40.0), rng.randf_range(-40.0, 40.0))
		var target_pos := start + SimMath.dir(bearing) * dist
		if absf(target_pos.x) > 118.0 or absf(target_pos.y) > 118.0:
			target_pos = start - SimMath.dir(bearing) * dist   # stay inside the +-125 m map
		_place(t0, start, rng.randf_range(-PI, PI), 0.0)
		_place(t1, target_pos, rng.randf_range(-PI, PI), rng.randf_range(-PI, PI))
		# the turret points at the target from the pivot: the muzzle lies on that line
		t0.turret_yaw = SimMath.heading_of(target_pos - t0.pivot())
		var muzzle := t0.muzzle()
		var hull := Armour.face_hit(t1.hull_obb(), muzzle, target_pos)
		var wall_gap := -1.0
		var obstacles: Array[ObstacleDef] = []
		var lows: Array[ConvexPoly] = []
		if hull["hit"] and rng.randf() < 0.6:
			# a low wall across the line, `gap` metres before the hull entry (half of them inside the 12 m cover band)
			wall_gap = rng.randf_range(2.0, 10.0) if rng.randf() < 0.5 else rng.randf_range(10.0, 25.0)
			var line_dir := (target_pos - muzzle).normalized()
			var entry: Vector2 = hull["point"]
			var centre := entry - line_dir * (wall_gap + 0.5)
			if muzzle.distance_to(centre) > 6.0:
				var ob := ObstacleDef.new()
				ob.id = "w"
				ob.high = false
				ob.height_m = WALL_H
				ob.poly = Obb.make(centre, SimMath.heading_of(line_dir), 1.0, 14.0).to_poly()
				obstacles.append(ob)
				lows.append(ob.poly)
			else:
				wall_gap = -1.0
		m.state.map.obstacles = obstacles
		var aim := ShellAim.aim_at(m.state, t0, muzzle, target_pos, m.rules)
		if aim["hull_down"]:
			hull_down_shots += 1
		var old_res := _old_rule(m, t0, t1, aim, lows)
		var old: String = old_res["part"]
		var new_res := _new_rule(m, t0, target_pos)
		var got: String = new_res["part"]
		counts[got] = int(counts[got]) + 1
		if new_res["face"] == "roof":
			roofs += 1
		var same_part := got == old
		var same_face := true
		if same_part and (got == "hull" or got == "turret"):
			compared_faces += 1
			var dh := absf(float(new_res["h_deg"]) - float(old_res["h_deg"]))
			same_face = new_res["face"] == old_res["face"] and dh <= H_TOL_DEG
			if new_res["face"] == old_res["face"]:
				worst_h = maxf(worst_h, dh)
			if not same_face:
				face_mismatches += 1
		if same_part and same_face:
			continue
		# a difference: is it near a border?
		var h: float = aim["height"]
		var def := t1.def
		var near_edge := absf(h - def.hull_height_m) <= EDGE_TOL or absf(h - def.turret_ring_height_m) <= EDGE_TOL \
				or absf(h - def.turret_top_m()) <= EDGE_TOL
		# the sloped hull front (2026-11-30) cuts the top-front corner: a shot the old box took on its
		# side enters through the slanted front plane instead (same part, other face and angle) when it hits above the lean's start
		var slant: bool = same_part and not same_face and def.hull_front_top_inset_m > 0.0 \
				and got == "hull" and new_res["face"] == "front" and new_res["event"] != null \
				and float(new_res["event"].data["hit_height"]) > def.hull_front_inset_from_m
		var near_wall := false
		if wall_gap >= 0.0:
			var along := muzzle.distance_to(target_pos)
			var h_at_wall: float = def.muzzle_height_m
			# straight-line height at the wall between the muzzle height and the aimed height
			var frac := (along - def.hull_length_m * 0.5 - wall_gap) / along
			h_at_wall = lerpf(t0.def.muzzle_height_m, h, clampf(frac, 0.0, 1.0))
			near_wall = absf(wall_gap - m.rules.low_cover_m) <= WALL_BORDER_GAP or absf(h_at_wall - WALL_H) <= WALL_BORDER_H
		var line := "%s/%s -> %s d %.0f gap %.1f aimed %.2f hull_down %s: old %s %s %.1f deg, new %s %s %.1f deg" % [
			shooter_cfg[0], shooter_cfg[1], target_id, dist, wall_gap, h, aim["hull_down"], old, old_res["face"],
			old_res["h_deg"], got, new_res["face"], new_res["h_deg"]]
		mismatches.append(line)
		if not (near_edge or near_wall or slant):
			unexplained.append(line)
	gut.p(("flat-gun parity: %d shots; explained differences %d (%.1f %%), unexplained %d (%.1f %%); of %d hits with the same part, "
			+ "%d differ in face / h; worst h difference on equal faces %.3f deg; new outcomes %s, hull-down aims %d, roof hits %d") % [
		SHOTS, mismatches.size(), 100.0 * mismatches.size() / SHOTS, unexplained.size(), 100.0 * unexplained.size() / SHOTS,
		compared_faces, face_mismatches, worst_h, str(counts), hull_down_shots, roofs])
	for line in mismatches:
		gut.p("  explained: " + line)
	for line in unexplained:
		gut.p("  UNEXPLAINED: " + line)
	assert_gt(int(counts["hull"]), 100, "the fuzz hits hulls")
	assert_gt(int(counts["turret"]), 20, "and turrets (hull-down aims)")
	assert_gt(hull_down_shots, 20, "and has hull-down cases")
	assert_gt(compared_faces, 100, "faces and angles were compared on many hits")
	assert_lte(float(unexplained.size()) / SHOTS, MAX_UNEXPLAINED_FRAC, "unexplained differences stay rare")
	assert_lte(float(mismatches.size()) / SHOTS, MAX_EXPLAINED_FRAC, "and so do the explained border cases")
	assert_eq(roofs, 0, "aimed at the hull centre or the turret centre, nothing is hit through the roof")


func test_the_elevation_error_is_the_old_vertical_spread_for_flat_guns() -> void:
	# with dispersion: fly the shell through the live Shells sweep (the target removed after the shot so nothing stops it) and
	# read the height of its path at the aimed distance: it is off the aimed height by distance x tan(error), as the old hit
	# height was (to about 1 %: the gun's flat arc and the per-tick chords)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var worst := 0.0
	for i in 200:
		var cfg: Array = SHOOTERS[rng.randi_range(0, SHOOTERS.size() - 1)]
		var m := _match_for(cfg, "m4_75")
		var g := m.defs[0].gun
		g.base_disp_rad = deg_to_rad(0.4)
		var t0 := m.state.tanks[0]
		var t1 := m.state.tanks[1]
		var dist := rng.randf_range(20.0, 100.0)
		_place(t0, Vector2(0, 0), 0.0, 0.0)
		_place(t1, Vector2(0, -dist), PI, PI)
		m.state.map.obstacles = []
		m.state.shells.clear()
		m.state.wrecks.clear()
		t0.aim_point = t1.pos
		t0.has_aim = true
		var shell := Gun.update(t0, true, 0.0, m.rules, m.state.rng, m.state)
		g.base_disp_rad = 0.0
		shell.id = 0
		var d := shell.origin.distance_to(t1.pos)
		var solved := Ballistics.launch(g, m.rules, t0.def.muzzle_height_m, d, shell.aim_height)
		var err := deg_to_rad(shell.launch_elevation_deg) - float(solved["elevation_rad"])
		var old_dev := d * tan(err)
		t1.alive = false   # the shot is made (aim and hull-down are decided); now nothing may stop the flight
		m.state.shells.append(shell)
		var events: Array[SimEvent] = []
		var prev := Vector2(0.0, shell.origin_h)   # (horizontal distance flown, height)
		var h_at_d := NAN
		var guard := 0
		while not m.state.shells.is_empty() and guard < 200 and is_nan(h_at_d):
			Shells.step_all(m.state, m.rules, events)
			var cur := Vector2(shell.origin.distance_to(shell.pos), shell.height)
			if cur.x >= d:
				h_at_d = lerpf(prev.y, cur.y, (d - prev.x) / maxf(cur.x - prev.x, 1.0e-9))
			prev = cur
			guard += 1
		assert_false(is_nan(h_at_d), "%s: the shell flew past %.0f m" % [cfg, dist])
		t1.alive = true
		var dev := h_at_d - shell.aim_height
		worst = maxf(worst, absf(dev - old_dev) / maxf(absf(old_dev), 0.05))
		assert_almost_eq(dev, old_dev, 0.01 * absf(old_dev) + 0.003, "%s at %.0f m" % [cfg, dist])
	gut.p("worst relative difference of the path's vertical error vs the old rule: %.2f %%" % (100.0 * worst))

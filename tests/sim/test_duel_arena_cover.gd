extends GutTest
## B050: the hull-down walls of the shipped `duel_arena` map (data/maps/duel_arena.json). The bots fight 40-70 m
## apart (ADR 0016, engage_range_m 52-65); `wall_c` / `wall_c_m` stand beside the headon corridor, `wall_f` /
## `wall_f_m` in reach of the `flank` fight. For each wall a tank parked where the bot's cover search puts it
## (just behind the wall: back edge + half hull length + `cover_gap_m` 2 m) is hull-down against an enemy at a
## fight distance (45-70 m) on the plausible approach lines, by the sim's own test ([method ShellAim.hull_down], ADR
## 0014 / 0018, hull box of ADR 0030), while the turret stays visible (low walls do not block sight). The point
## symmetry of the whole map is in test_duel_arena.gd; here it is also checked that the pairs exist and that the
## mirrored seat is covered the same.

const COVER_GAP_M: float = 2.0   # data/ai/difficulty.json brain.cover_gap_m
const TANKS: Array[String] = ["pz4g", "m4_75", "tiger1"]

var _db: DataDB
var _map: MapDef


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray(), "res://data must validate")
	_map = MapDef.from_dict("duel_arena", _db.map("duel_arena"), SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))


func _obstacle(id: String) -> ObstacleDef:
	for ob in _map.obstacles:
		if ob.id == id:
			return ob
	return null


## A match on the live map with tank 0 = [param tank] and tank 1 = a gun-carrying `m4_75` (the shooter).
func _match(tank: String) -> Match:
	var s := MatchSetup.new()
	s.map_id = "duel_arena"
	s.start = "headon"
	s.add_seat(0, tank)
	s.add_seat(1, "m4_75")
	return Match.new(_db, s, 1)


## The spot a bot takes behind [param wall] (box centre [param c], heading [param heading_deg]) on its "forward" side:
## wall centre + forward x (half the wall's depth + half hull length + the cover gap).
func _spot(c: Vector2, heading_deg: float, depth_m: float, tank: String) -> Vector2:
	var def := _match(tank).defs[0]
	return c + SimMath.dir(deg_to_rad(heading_deg)) * (depth_m * 0.5 + def.hull_length_m * 0.5 + COVER_GAP_M)


## Places tank 0 at [param spot] facing [param enemy]; returns whether [param enemy] (a gun at that point) finds the
## hull hidden, and whether the line to the hull is free of sight blockers (turret visible).
func _check(tank: String, spot: Vector2, enemy: Vector2) -> Dictionary:
	var m := _match(tank)
	var t := m.state.tanks[0]
	t.pos = spot
	t.heading = SimMath.heading_of(enemy - spot)
	var down := ShellAim.hull_down(m.state.map, enemy, t, m.rules)
	var highs: Array[ConvexPoly] = []   # sight is blocked by high obstacles only (the sim passes just those)
	for ob in m.state.map.obstacles:
		if ob.high:
			highs.append(ob.poly)
	var no_wrecks: Array[WreckState] = []
	var blocked := Vision.segment_blocked(enemy, spot, highs, no_wrecks)
	var overlap := false
	var hull := t.hull_obb().to_poly()
	for ob in m.state.map.obstacles:
		if Collision.sat(hull, ob.poly)["hit"]:
			overlap = true
	return {"down": down, "sight_blocked": blocked, "overlap": overlap, "dist": enemy.distance_to(spot)}


## Checks hull-down for the spot / enemy list, and the point-mirrored list (the other seat), for all test tanks.
func _assert_cover(label: String, c: Vector2, heading_deg: float, depth_m: float, enemies: Array[Vector2]) -> void:
	for tank in TANKS:
		var spot := _spot(c, heading_deg, depth_m, tank)
		for sign_f in [1.0, -1.0]:
			for e in enemies:
				var r := _check(tank, spot * sign_f, e * sign_f)
				var what := "%s %s%s enemy %s" % [label, tank, " (mirrored seat)" if sign_f < 0.0 else "", str(e * sign_f)]
				assert_true(r["down"], what + ": hull-down at %.0f m" % r["dist"])
				assert_false(r["sight_blocked"], what + ": the turret is visible")
				assert_false(r["overlap"], what + ": the hull does not overlap an obstacle")
				assert_between(float(r["dist"]), 40.0, 75.0, what + ": a fight-band distance")


func test_new_walls_exist_as_low_mirrored_pairs() -> void:
	for pair in [["wall_c", "wall_c_m"], ["wall_f", "wall_f_m"]]:
		var a := _obstacle(pair[0])
		var b := _obstacle(pair[1])
		assert_not_null(a, pair[0])
		assert_not_null(b, pair[1])
		if a == null or b == null:
			continue
		assert_false(a.high, "%s is low" % a.id)
		assert_false(b.high, "%s is low" % b.id)
		assert_almost_eq(a.height_m, 1.0, 1e-6)
		assert_almost_eq(b.height_m, 1.0, 1e-6)
		assert_almost_eq(a.poly.centroid, -b.poly.centroid, Vector2(1e-3, 1e-3), "%s / %s are point mirrored" % [a.id, b.id])


func test_headon_wall_hides_the_hull_of_both_seats() -> void:
	# wall_c (9, 23) 8 x 1.2 m, facing the corridor (heading 0 = north): the north seat sits south of it, enemy down the
	# corridor at z = -15 .. -40 (where the bots stand in the batches)
	var enemies: Array[Vector2] = [Vector2(1, -15), Vector2(0, -25), Vector2(-3, -35), Vector2(2, -32)]
	_assert_cover("wall_c", Vector2(9, 23), 180.0, 1.2, enemies)


func test_flank_wall_hides_the_west_tank_from_the_north_tank() -> void:
	# wall_f (-25, 22) heading -15: the west tank (flank start team 1) sits on the -z side, the north tank (start at
	# (-12, 55), fighting at about (-18, 61)) shoots from the +z side
	var enemies: Array[Vector2] = [Vector2(-18, 61), Vector2(-12, 55), Vector2(-25, 65), Vector2(-14, 58)]
	_assert_cover("wall_f", Vector2(-25, 22), -15.0, 1.2, enemies)


func test_wall_does_not_hide_a_tank_from_the_open_side() -> void:
	# control: the same spots, the enemy on the wrong side of the wall: not hull-down
	for tank in TANKS:
		var m := _match(tank)
		var spot := _spot(Vector2(9, 23), 180.0, 1.2, tank)
		var r := _check(tank, spot, Vector2(2, 70))
		assert_false(r["down"], "%s: an enemy behind the wall sees the hull" % tank)
		var spot_f := _spot(Vector2(-25, 22), -15.0, 1.2, tank)
		var r2 := _check(tank, spot_f, Vector2(-20, -30))
		assert_false(r2["down"], "%s: an enemy on the open side of wall_f sees the hull" % tank)
		assert_not_null(m)


func test_corridor_between_the_headon_starts_is_still_clear_of_the_new_walls() -> void:
	# the new walls keep >= 4 m from the x = 0 line (the corridor test in test_duel_arena.gd covers the whole line)
	for id in ["wall_c", "wall_c_m"]:
		var ob := _obstacle(id)
		for p in ob.poly.points:
			assert_gt(absf(p.x), 4.0, "%s stays 4 m off the x = 0 corridor" % id)

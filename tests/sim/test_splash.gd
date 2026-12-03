extends GutTest
## Artillery mode, splash (design/specs/artillery.md "Splash", ADR 0051; sim/combat/shells.gd `_splash`, `_hit_tank`, `_damage_unit`): a shell of a gun
## with `splash_radius_m` (the deployed Brummbär: radius 6 m, 50 % of the damage at the centre falling linearly to 0 at the edge, damage 280 x 0.6
## = 168) hurts every enemy tank, wave vehicle and structure within the radius of where it ended, except the target it hit directly, through the
## same gates as a direct hit. The shells are made by hand (`_drop`: a shell that falls on the ground point a tick after it is added, with the
## deployed gun), the data is the real `lanes_01` match (tank 0 Brummbär at the west HQ of team 0, enemies placed on the open ground at z = 140).

const AT := Vector2(0, 140)   # the open ground the victims stand on
const R := 6.0

var _db: DataDB
var _gun: GunDef


func before_all() -> void:
	_db = EconomyTestUtil.load_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _m(enemy: String = "m4_75", crew_xp: bool = false) -> Match:
	var m := EconomyTestUtil.new_match(_db, [[0, "brummbaer"], [1, enemy]], 1, crew_xp)
	m.rules.armour.pen_spread_frac = 0.0
	m.rules.armour.damage_spread_frac = 0.0
	_gun = TankDef.compose(_db, "brummbaer", {}, m.rules, 1.0, {}, null, true).gun
	SimTestUtil.place(m, 0, Vector2(0, -140), 0.0)   # the shooter, far from the impacts
	SimTestUtil.place(m, 1, AT, 0.0)
	return m


## Adds a shell of [param gun] (default the deployed Brummbär gun) owned by tank [param owner] that lands on the ground at [param at] on the
## next tick (a crawl of 1 mm/s from 1 cm up: the impact is where it is put), or comes down on [param at] from [param height] when given.
func _drop(m: Match, at: Vector2, owner: int = 0, gun: GunDef = null, height: float = 0.01) -> ShellState:
	var s := ShellState.make(owner, at, height, Vector2(0, -1), 0.001, -30.0 if height > 0.5 else 0.0, 20.0)
	s.gun = gun if gun != null else _gun
	s.ammo = s.gun.default_ammo
	s.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(s)
	return s


## Steps until no shell is left (at most 60 ticks); returns the events.
func _settle(m: Match) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for i in 60:
		out.append_array(m.step({}))
		if m.state.shells.is_empty():
			break
	return out


func _splashes(ev: Array[SimEvent]) -> Array[SimEvent]:
	return SimTestUtil.of_type(ev, &"splash_hit")


## The shell lands `d` metres from the nearest point of tank [param id]'s hull on its right (east) side; returns the events.
func _beside(m: Match, id: int, d: float) -> Array[SimEvent]:
	var t := m.state.tanks[id]
	_drop(m, t.pos + Vector2(t.def.hull_width_m * 0.5 + d, 0.0))
	return _settle(m)


func _expected(d: float, face: String = "roof") -> int:
	return roundi(_gun.base_damage("he") * _gun.splash_damage_frac * (1.0 - d / R) * _armour_face(face))


func _armour_face(face: String) -> float:
	return _db.rules("armour")["face_damage_mult"][face]


# --- damage by distance ---------------------------------------------------------------------------------------------------

func test_splash_falls_linearly_from_the_centre_to_the_edge() -> void:
	var seen: Array[float] = []
	for d: float in [0.05, 3.0, 5.0, 5.9]:
		var m := _m()
		var hp0 := m.state.tanks[1].hp
		var sp := _splashes(_beside(m, 1, d))
		assert_eq(sp.size(), 1, "d = %s: one splash" % d)
		var e := sp[0].data
		assert_almost_eq(float(e["distance"]), d, 0.02, "the distance is to the nearest hull point")
		assert_eq(int(e["damage"]), _expected(float(e["distance"])), "d = %s: 168 x 0.5 x (1 - d / 6) x roof 1.15" % d)
		assert_eq(int(e["hp"]), hp0 - int(e["damage"]))
		assert_eq(m.state.tanks[1].hp, hp0 - int(e["damage"]))
		assert_eq(e["target_kind"], "tank")
		assert_eq(int(e["target"]), 1)
		assert_eq(int(e["unit"]), -1)
		assert_eq(int(e["owner"]), 0)
		seen.append(float(e["damage"]))
	assert_gt(seen[0], seen[1])
	assert_gt(seen[1], seen[2])
	assert_gt(seen[2], seen[3])
	assert_gt(seen[3], 0.0, "just inside the edge it still hurts")
	assert_almost_eq(seen[0], 168.0 * 0.5 * 1.15, 2.0, "the centre: half the shell damage on the roof plate")


func test_nothing_at_the_edge_or_outside() -> void:
	for d: float in [R, 6.05, 12.0]:
		var m := _m()
		var hp0 := m.state.tanks[1].hp
		var ev := _beside(m, 1, d)
		assert_true(_splashes(ev).is_empty(), "d = %s: outside the radius (the edge itself deals 0)" % d)
		assert_eq(m.state.tanks[1].hp, hp0)


func test_a_big_target_is_hit_by_what_bursts_beside_its_hull_not_its_centre() -> void:
	var m := _m()
	var t := m.state.tanks[1]
	var half_len := t.def.hull_length_m * 0.5
	assert_gt(half_len, 2.0)
	_drop(m, t.pos + Vector2(t.def.hull_width_m * 0.5 + 0.5, half_len))   # beside its front corner, 0.5 m off the hull
	var sp := _splashes(_settle(m))
	assert_eq(sp.size(), 1)
	assert_almost_eq(float(sp[0].data["distance"]), 0.5, 0.02)
	assert_gt(t.pos.distance_to(Vector2(sp[0].data["point"][0], sp[0].data["point"][1])), 3.0, "its centre is much farther than the hull is")


func test_the_height_of_the_burst_does_not_count() -> void:
	var m := _m()
	var t := m.state.tanks[1]
	# comes down 1.5 m beside the hull, from 8 m up (nothing in the way)
	_drop(m, t.pos + Vector2(t.def.hull_width_m * 0.5 + 1.5, 0.0), 0, null, 8.0)
	var sp := _splashes(_settle(m))
	assert_eq(sp.size(), 1)
	assert_almost_eq(float(sp[0].data["distance"]), 1.5, 0.05)


# --- roof plate, HE rule ---------------------------------------------------------------------------------------------------

func test_splash_is_an_he_hit_on_the_roof_plate_that_never_bounces() -> void:
	var m := _m()
	var sp := _splashes(_beside(m, 1, 1.0))[0].data
	assert_eq(sp["face"], "roof")
	assert_eq(sp["ammo"], "he")
	assert_eq(sp["result"], "pen", "50-60 mm HE through a thin roof")
	# a roof thick enough to stop it: a partial at the HE floor, never a ricochet or a chip
	var m2 := _m()
	m2.state.tanks[1].def.roof_mm = 4000.0
	var sp2 := _splashes(_beside(m2, 1, 1.0))[0].data
	assert_eq(sp2["result"], "partial")
	var ar := m2.rules.armour
	var r := _gun.pen_of("he") / 4000.0
	var mult := maxf(ar.curve_mult(r), ar.he_min_mult)
	assert_gt(mult, 0.0)
	assert_eq(int(sp2["damage"]), roundi(_gun.base_damage("he") * _gun.splash_damage_frac * (1.0 - float(sp2["distance"]) / R) * mult * _armour_face("roof")),
			"the HE floor: max(curve, he_min_mult)")


func test_splash_draws_nothing_from_the_match_rng() -> void:
	var m := _m()
	m.rules.armour.pen_spread_frac = 0.2   # knobs on: a direct hit would draw twice
	m.rules.armour.damage_spread_frac = 0.2
	var before := m.state.rng.state
	_drop(m, m.state.tanks[1].pos + Vector2(m.state.tanks[1].def.hull_width_m * 0.5 + 2.0, 0.0))
	var sp := _splashes(_settle(m))
	assert_eq(sp.size(), 1)
	assert_eq(m.state.rng.state, before, "no pen spread, no damage spread, no draw")
	assert_eq(int(sp[0].data["damage"]), _expected(float(sp[0].data["distance"])), "so the damage is the plain number")


func test_brace_no_longer_changes_a_splash_partial() -> void:
	# Brace is +25 ricochet points now (ADR 0050): a splash never draws a ricochet and the live data has no partial_damage_mult, so the damage is the same
	var dmg: Dictionary = {}
	for braced in [false, true]:
		var m := _m("churchill")
		m.state.tanks[1].def.roof_mm = 4000.0   # a partial
		if braced:
			m.state.tanks[1].crew.level = 3
			var c := TankCommand.make()
			c.ability = "Q"
			m.step({1: c})
			assert_true(Abilities.has_status(m.state.tanks[1], "brace"), "braced")
		dmg[braced] = int(_splashes(_beside(m, 1, 1.0))[0].data["damage"])
	assert_eq(int(dmg[true]), int(dmg[false]), "the same splash damage braced or not")


# --- who is spared ---------------------------------------------------------------------------------------------------------

func test_the_target_hit_directly_takes_no_splash_on_top() -> void:
	var m := _m()
	var t1 := m.state.tanks[1]
	var t2 := EconomyTestUtil.add_tank(m, 1, "m4_75", AT + Vector2(5.0, 0.0))   # 5 m off the first, inside the radius of the impact
	_drop(m, t1.pos, 0, null, 6.0)   # comes down on the roof of tank 1
	var ev := _settle(m)
	var hits := SimTestUtil.of_type(ev, &"shell_hit")
	assert_eq(hits.size(), 1)
	assert_eq(int(hits[0].data["target"]), 1)
	assert_eq(hits[0].data["face"], "roof")
	var sp := _splashes(ev)
	assert_eq(sp.size(), 1, "only the neighbour")
	assert_eq(int(sp[0].data["target"]), t2.id)
	assert_lt(t2.hp, t2.max_hp)
	assert_eq(t1.hp, t1.max_hp - int(hits[0].data["damage"]), "tank 1 took the direct hit only")


func test_no_friendly_splash_not_even_on_the_shooter() -> void:
	var m := _m()
	var ally := EconomyTestUtil.add_tank(m, 0, "m4_75", Vector2(4, -140))
	var shooter := m.state.tanks[0]
	_drop(m, Vector2(2, -140))   # on the ground between the shooter (0) and the ally (4)
	var ev := _settle(m)
	assert_true(_splashes(ev).is_empty())
	assert_eq(ally.hp, ally.max_hp)
	assert_eq(shooter.hp, shooter.max_hp)
	var enemy := m.state.tanks[1]
	assert_eq(enemy.hp, enemy.max_hp)


func test_a_spawn_protected_tank_takes_no_splash() -> void:
	var m := _m()
	var t := m.state.tanks[1]
	t.spawn_protect_until_tick = m.state.tick + 500
	t.spawn_protect_pos = t.pos
	var ev := _beside(m, 1, 1.0)
	assert_true(_splashes(ev).is_empty(), "protected: nothing sent")
	assert_eq(t.hp, t.max_hp)
	assert_eq(t.last_combat_tick, TankState.NO_COMBAT, "no combat timer either")
	assert_true(SpawnProtection.is_protected(t), "and the protection stays")


func test_a_splash_breaks_ambush_and_sets_the_combat_timers() -> void:
	var m := _m("jagdpanzer_iv")
	var t := m.state.tanks[1]
	t.crew.level = 3
	var c := TankCommand.make()
	c.ability = "Q"
	m.step({1: c})
	for i in 70:
		m.step({})
	assert_true(Abilities.is_ambushed(t), "in ambush")
	var ev := _beside(m, 1, 1.0)
	assert_eq(_splashes(ev).size(), 1)
	assert_false(Abilities.has_status(t, "ambush"), "damage breaks it")
	assert_eq(SimTestUtil.of_type(ev, &"status_ended")[0].data["reason"], "damaged")
	assert_eq(t.last_combat_tick, m.state.tick - 1)
	assert_eq(m.state.tanks[0].last_combat_tick, m.state.tick - 1, "the shooter is in combat too")


# --- kills: credit, wreck, bounty, assists, XP -----------------------------------------------------------------------------

func test_a_splash_kill_gets_credit_wreck_bounty_assist_and_xp() -> void:
	var m := _m("m4_75", true)
	var t := m.state.tanks[1]
	var helper := EconomyTestUtil.add_tank(m, 0, "m4_75", Vector2(-20, -140))   # tank 2, an ally that damaged the victim lately
	t.hp = 5
	t.econ.damagers[helper.id] = m.state.tick
	t.crew.damagers[helper.id] = m.state.tick
	var gold0 := m.state.tanks[0].econ.gold
	var helper_gold0 := helper.econ.gold
	var ev := _beside(m, 1, 2.0)
	var sp := _splashes(ev)
	assert_eq(sp.size(), 1)
	assert_eq(int(sp[0].data["hp"]), 0)
	assert_false(t.alive)
	assert_eq(t.killed_by, 0, "kill credit to the shooter")
	var dead := SimTestUtil.of_type(ev, &"tank_destroyed")
	assert_eq(dead.size(), 1)
	assert_eq(int(dead[0].data["tank"]), 1)
	assert_eq(int(dead[0].data["by"]), 0)
	assert_eq(m.state.wrecks.size(), 1, "the wreck")
	assert_gt(m.state.tanks[0].econ.gold, gold0, "bounty to the killer")
	assert_gt(helper.econ.gold, helper_gold0, "assist gold")
	var xp := SimTestUtil.of_type(ev, &"crew_xp")
	var by: Dictionary = {}
	for e in xp:
		by[[int(e.data["tank"]), str(e.data["reason"])]] = true
	assert_true(by.has([0, "damage"]), "damage XP")
	assert_true(by.has([0, "kill"]), "kill XP")
	assert_true(by.has([2, "assist"]), "assist XP")
	assert_eq(t.statuses.size(), 0)


func test_two_shells_killing_the_same_tank_in_one_tick_credit_the_first_and_both_get_assists() -> void:
	var m := _m("m4_75", true)
	var t := m.state.tanks[1]
	var other := EconomyTestUtil.add_tank(m, 0, "brummbaer", Vector2(20, -140))   # tank 2
	t.hp = 5
	var east := t.pos + Vector2(t.def.hull_width_m * 0.5 + 1.0, 0.0)
	var west := t.pos - Vector2(t.def.hull_width_m * 0.5 + 1.0, 0.0)
	_drop(m, east, 0)
	_drop(m, west, other.id).gun = _gun
	var ev := _settle(m)
	assert_eq(_splashes(ev).size(), 2, "both land: simultaneous resolution")
	assert_eq(SimTestUtil.of_type(ev, &"tank_destroyed").size(), 1, "dies once")
	assert_eq(t.killed_by, 0, "the first shell in id order")
	var assists := SimTestUtil.of_type(ev, &"crew_xp").filter(func(e: SimEvent) -> bool: return e.data["reason"] == "assist")
	assert_eq(assists.size(), 1)
	assert_eq(int(assists[0].data["tank"]), other.id, "the other shooter gets the assist")


# --- several victims, units, structures --------------------------------------------------------------------------------------

func test_several_victims_are_processed_in_id_order() -> void:
	var m := _m()
	var c := EconomyTestUtil.add_tank(m, 1, "m4_75", AT + Vector2(5.0, 0.0))    # tank 2
	var d := EconomyTestUtil.add_tank(m, 1, "m4_75", AT + Vector2(-5.0, 0.0))   # tank 3
	var u := _still_unit(m, AT + Vector2(0.0, -13.0))
	_drop(m, AT + Vector2(0.0, -7.0), 0, null, 6.0)   # 4 m from tank 1 (hull z 137..143), 5.3 from the others, 3 m from the vehicle
	var order: Array[String] = []
	for e in _splashes(_settle(m)):
		order.append("%s%d" % [str(e.data["target_kind"]).substr(0, 1), _victim(e)])
	assert_eq(order, ["t1", "t2", "t3", "u%d" % u.id], "tanks in id order, then the vehicle")
	assert_lt(c.hp, c.max_hp)
	assert_lt(d.hp, d.max_hp)
	assert_gt(m.state.tanks[1].hp, 0)


## The target id of a `shell_hit` / `splash_hit` (the tank id, or the unit id of a unit / structure).
func _victim(e: SimEvent) -> int:
	return int(e.data["target"]) if int(e.data["target"]) >= 0 else int(e.data["unit"])


## An enemy (team 1) wave vehicle that stands still and never fires.
func _still_unit(m: Match, at: Vector2) -> UnitState:
	var u := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, at)
	u.def.speed_mps = 0.0
	u.reload_left_s = 1.0e9
	return u


func test_a_wave_vehicle_takes_splash_on_its_roof() -> void:
	var m := _m()
	var u := _still_unit(m, AT + Vector2(30, 0))
	_drop(m, u.pos + SimMath.dir(u.heading) * (u.def.length_m * 0.5 + 1.5))   # 1.5 m beyond its front
	var sp := _splashes(_settle(m))
	assert_eq(sp.size(), 1)
	var e := sp[0].data
	assert_eq(e["target_kind"], "unit")
	assert_eq(int(e["unit"]), u.id)
	assert_eq(int(e["target"]), -1)
	assert_eq(e["face"], "roof")
	assert_gt(int(e["damage"]), 0)
	assert_eq(u.hp, u.max_hp - int(e["damage"]))
	assert_almost_eq(float(e["distance"]), 1.5, 0.1)


func test_a_destroyed_wave_vehicle_is_credited_to_the_shooter() -> void:
	var m := _m()
	var u := _still_unit(m, AT + Vector2(30, 0))
	u.hp = 1
	_drop(m, u.pos + SimMath.dir(u.heading) * (u.def.length_m * 0.5 + 1.0))
	var ev := _settle(m)
	var gone := SimTestUtil.of_type(ev, &"unit_destroyed")
	assert_eq(gone.size(), 1)
	assert_eq(int(gone[0].data["killer_tank"]), 0)
	assert_false(u.alive)


func test_a_structure_takes_splash_on_its_flat_plate() -> void:
	var m := _m()
	var b := m.state.structure_of_obstacle("bunker_hq_e_s")   # team 1, 6 x 6 m at (224, 22)
	assert_eq(b.team, 1)
	_drop(m, Vector2(224.0 - 3.0 - 2.0, 22.0))   # on the ground 2 m west of its walls
	var sp := _splashes(_settle(m))
	assert_eq(sp.size(), 1)
	var e := sp[0].data
	assert_eq(e["target_kind"], "structure")
	assert_eq(int(e["unit"]), b.id)
	assert_almost_eq(float(e["distance"]), 2.0, 0.1, "to the nearest point of its footprint")
	assert_eq(e["face"], "front")
	assert_gt(int(e["damage"]), 0)
	assert_eq(b.hp, b.max_hp - int(e["damage"]))


## A hand-made flat shell (no gravity) of the deployed gun from [param from], 1 m up, flying [param dir] at 120 m/s.
func _flat(m: Match, from: Vector2, dir: Vector2) -> ShellState:
	var s := ShellState.make(0, from, 1.0, dir, 120.0, 0.0, 0.0)
	s.gun = _gun
	s.ammo = "he"
	s.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(s)
	return s


func test_a_shell_on_a_structure_splashes_a_tank_beside_it_but_not_the_structure_again() -> void:
	var m := _m()
	var b := m.state.structure_of_obstacle("bunker_hq_e_s")   # team 1, 6 x 6 m at (224, 22): walls x 221..227
	var near := EconomyTestUtil.add_tank(m, 1, "m4_75", Vector2(219.5, 28.0))   # 3 m from where the shell lands
	_flat(m, Vector2(190, 22), Vector2(1, 0))
	var ev := _settle(m)
	var direct := SimTestUtil.of_type(ev, &"shell_hit")
	assert_eq(direct.size(), 1)
	assert_eq(int(direct[0].data["unit"]), b.id, "the bunker is hit directly")
	var sp := _splashes(ev)
	assert_eq(sp.size(), 1, "only the tank beside it")
	assert_eq(_victim(sp[0]), near.id)
	assert_eq(b.hp, b.max_hp - int(direct[0].data["damage"]), "no second blow on the bunker")


func test_a_shell_on_a_tank_splashes_a_structure_beside_it() -> void:
	var m := _m()
	var b := m.state.structure_of_obstacle("bunker_hq_e_s")
	var near := EconomyTestUtil.add_tank(m, 1, "m4_75", Vector2(218.0, 22.0))   # its west side is the first thing the shell meets
	_flat(m, Vector2(190, 22), Vector2(1, 0))
	var ev := _settle(m)
	var direct := SimTestUtil.of_type(ev, &"shell_hit")
	assert_eq(direct.size(), 1)
	assert_eq(int(direct[0].data["target"]), near.id)
	var sp := _splashes(ev)
	assert_eq(sp.size(), 1)
	assert_eq(_victim(sp[0]), b.id)
	assert_eq(sp[0].data["target_kind"], "structure")


func test_an_hq_behind_its_closed_gate_takes_no_splash() -> void:
	var m := _m()
	var hq := m.state.hq_of(1)
	assert_false(Depots.hq_damageable(m.state, 1), "the gate is closed at the start")
	_drop(m, hq.pos + Vector2(-8.0, 0.0))
	var ev := _settle(m)
	assert_true(_splashes(ev).is_empty())
	assert_eq(hq.hp, hq.max_hp)


# --- what ends a shell ---------------------------------------------------------------------------------------------------------

func test_a_shell_ending_at_its_range_cap_splashes_there() -> void:
	var m := _m()
	var t := m.state.tanks[1]
	SimTestUtil.place(m, 1, Vector2(50, 140), 0.0)
	# a flat, gravity-free shell 5 m up flying east from x = -50: it ends with reason `range` at x = 50, 100 m on, over tank 1's side (it clears its roof)
	var s := ShellState.make(0, Vector2(-50, 140), 5.0, Vector2(1, 0), 50.0, 0.0, 0.0)
	s.gun = _gun
	s.ammo = "he"
	s.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(s)
	assert_eq(_gun.max_range_m, 100.0)
	var ev: Array[SimEvent] = []
	for i in 120:
		ev.append_array(m.step({}))
		if m.state.shells.is_empty():
			break
	var ended := SimTestUtil.of_type(ev, &"shell_expired")
	assert_eq(ended.size(), 1)
	assert_eq(ended[0].data["reason"], "range", "the range end, not the ground")
	var sp := _splashes(ev)
	assert_eq(sp.size(), 1, "tank 1 stands under the burst")
	assert_eq(int(sp[0].data["target"]), 1)
	assert_lt(t.hp, t.max_hp)


func test_a_shell_leaving_the_map_splashes_nothing() -> void:
	var m := _m()
	var edge := m.state.map.bounds_max
	var t := EconomyTestUtil.add_tank(m, 1, "m4_75", Vector2(edge.x - 1.0, 0.0))
	var s := ShellState.make(0, Vector2(edge.x - 3.0, 0.0), 5.0, Vector2(1, 0), 90.0, 0.0, 0.0)
	s.gun = _gun
	s.ammo = "he"
	s.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(s)
	var ev := _settle(m)
	assert_eq(SimTestUtil.of_type(ev, &"shell_expired")[0].data["reason"], "bounds")
	assert_true(_splashes(ev).is_empty())
	assert_eq(t.hp, t.max_hp)


# --- who splashes ----------------------------------------------------------------------------------------------------------------

func test_a_mobile_howitzer_has_no_splash() -> void:
	for pair: Array in [["brummbaer", "stuh43_150"], ["m4_75", "m4_105"]]:
		var m := _m()
		var mobile := TankDef.compose(_db, str(pair[0]), {}, m.rules).gun
		assert_eq(mobile.splash_radius_m, 0.0, "%s mobile" % pair[0])
		var t := m.state.tanks[1]
		_drop(m, t.pos + Vector2(t.def.hull_width_m * 0.5 + 1.0, 0.0), 0, mobile)
		var ev := _settle(m)
		assert_true(_splashes(ev).is_empty(), "%s: no splash" % pair[0])
		assert_eq(t.hp, t.max_hp)


func test_only_an_he_kind_round_splashes_a_loaded_non_he_round_makes_its_direct_hit_only() -> void:
	# the deployed gun with listed rounds of other kinds added by hand (rounds are unlocked per tank, the blast belongs to the HE kind)
	for case: Array in [["he", "he", true], ["heat", "heat", false], ["ap_tungsten", "ap", false]]:
		var m := _m()
		var gun := _gun
		for r: Array in [["heat", "heat"], ["ap_tungsten", "ap"]]:
			var a := GunDef.AmmoDef.new()
			a.id = str(r[0])
			a.kind = str(r[1])
			a.pen = 100.0
			gun.ammo[a.id] = a
		var t1 := m.state.tanks[1]
		var t2 := EconomyTestUtil.add_tank(m, 1, "m4_75", AT + Vector2(5.0, 0.0))   # a neighbour inside the radius
		var s := _drop(m, t1.pos, 0, null, 6.0)   # comes down on the roof of tank 1
		s.ammo = str(case[0])
		assert_eq(gun.kind_of(s.ammo), str(case[1]))
		var ev := _settle(m)
		var hits := SimTestUtil.of_type(ev, &"shell_hit")
		assert_eq(hits.size(), 1, "%s: the direct hit" % case[0])
		assert_eq(hits[0].data["ammo"], case[0])
		assert_gt(int(hits[0].data["damage"]), 0)
		assert_eq(_splashes(ev).size(), 1 if bool(case[2]) else 0, "%s: splash only for an HE-kind round" % case[0])
		assert_eq(t2.hp < t2.max_hp, bool(case[2]), "%s: the neighbour is hurt only by an HE blast" % case[0])


func test_a_shell_without_a_gun_never_splashes() -> void:
	var m := _m()
	var t := m.state.tanks[1]
	var s := _drop(m, t.pos + Vector2(t.def.hull_width_m * 0.5 + 1.0, 0.0))
	s.gun = null
	assert_true(_splashes(_settle(m)).is_empty())


func test_a_wave_unit_shell_never_splashes() -> void:
	var m := _m()
	var foe := EconomyTestUtil.add_unit(m, "m3_halftrack", 0, AT + Vector2(-40, 0))   # a unit of team 0 firing at tank 1
	assert_eq(foe.def.gun.splash_radius_m, 0.0)


# --- determinism -------------------------------------------------------------------------------------------------------------------

func _deployed_run(seed: int) -> Match:
	var setup := MatchSetup.new()
	setup.map_id = "duel_arena"
	setup.start = "headon"
	setup.add_seat(0, "brummbaer")
	setup.add_seat(1, "m4_75")
	var m := Match.new(_db, setup, seed)
	SimTestUtil.place(m, 0, Vector2(0, 60), 0.0)
	SimTestUtil.place(m, 1, Vector2(2, -10), 0.0)
	var c := TankCommand.make()
	c.ability = "E"
	m.step({0: c})
	for i in 89:
		m.step({0: TankCommand.make()})
	for i in 2500:   # (83 s: several deployed reloads of the data, whatever they are)
		m.step({0: TankCommand.make(0.0, 0.0, Vector2(2, -10), true)})
	return m


func test_the_same_seed_gives_the_same_hash_and_event_log_with_deployed_fire() -> void:
	var a := _deployed_run(7)
	var b := _deployed_run(7)
	assert_eq(a.state_hash(), b.state_hash())
	assert_eq(a.event_log.size(), b.event_log.size())
	for i in a.event_log.size():
		assert_eq(a.event_log[i].to_dict(), b.event_log[i].to_dict(), "event %d" % i)
	assert_gt(SimTestUtil.of_type(a.event_log, &"shot_fired").size(), 3, "it really fired")
	assert_gt(_splashes(a.event_log).size() + SimTestUtil.of_type(a.event_log, &"shell_hit").size(), 0, "and hit")
	var c := _deployed_run(8)
	assert_ne(a.state_hash(), c.state_hash(), "another seed, another scatter")

extends GutTest
## Match pacing (ADR 0042; sim/units/match_rules.gd, waves.gd, depots.gd, abilities.gd `_heal`, data/rules/match.json): respawn time that grows
## with the match clock, super waves while a team holds an enemy-side depot on a lane, the HQ fountain, the validator and the bots using
## the fountain. Real data on lanes_01 (600 x 300 m, lane_main along z = 0, team 0 west; depot_w (-130, 0) is team 0's, depot_e (130, 0)
## team 1's; the HQs at (+-260, 0), the spawns at (+-245, 0)).

## The pacing block the tests run on: fixed here so they do not move with the shipped tuning of `data/rules/match.json`
## (which only `test_the_shipped_match_json_has_the_three_pacing_keys` reads).
const PACING: Dictionary = {
	"respawn_growth": {"after_s": 120, "per_min_s": 1.5, "max_add_s": 25},
	"super_waves": {"lane_reach_m": 40, "add": [{"slot": "halftrack", "count": 1}, {"slot": "at_halftrack", "count": 1}],
			"hp_mult": 1.5, "damage_mult": 1.5},
	"fountain": {"radius_m": 30, "heal_per_s": 0.08, "combat_delay_s": 3},
}

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.load_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


# --- helpers -------------------------------------------------------------------------------------------------------

## A 1v1 match with the structures quiet and the tanks parked at (0, -140) / (0, 140).
func _match(seed: int = 1) -> Match:
	var s := MatchSetup.new()
	s.map_id = "lanes_01"
	s.start = "hq"
	s.match_rules = true
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	var m := Match.new(_db, s, seed)
	assert_eq(m.errors, PackedStringArray(), "match setup")
	m.state.match_rules = MatchRules.from_dict(_rules_dict(), 30)   # the fixed pacing block, whatever the shipped numbers are
	for u in m.state.units:
		u.reload_left_s = 1.0e9
	SimTestUtil.place(m, 0, Vector2(0, -140), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
	return m


func _run(m: Match, ticks: int) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for i in ticks:
		out.append_array(m.step({}))
	return out


func _of(events: Array[SimEvent], type: StringName) -> Array[SimEvent]:
	return SimTestUtil.of_type(events, type)


## The live match rules as a dictionary copy with the three pacing keys replaced by [constant PACING] (to edit and build a
## [MatchRules] from).
func _rules_dict() -> Dictionary:
	var d: Dictionary = (_db.rules("match") as Dictionary).duplicate(true)
	for k: String in PACING:
		d[k] = (PACING[k] as Dictionary).duplicate(true)
	return d


## Kills tank [param idx] with a shell from behind at the current tick; returns the death tick.
func _kill(m: Match, idx: int) -> int:
	var t := m.state.tanks[idx]
	t.hp = 5
	var shell := ShellState.make(1 - idx, t.pos + Vector2(0, 30), 1.0, Vector2(0, -1), m.defs[1 - idx].gun.shell_speed_mps)
	shell.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(shell)
	for i in 10:
		for e in m.step({}):
			if e.type == &"tank_destroyed":
				return e.tick
	return -1


# --- respawn growth --------------------------------------------------------------------------------------------------

func test_respawn_growth_curve_before_mid_and_at_the_cap() -> void:
	var mr := MatchRules.from_dict(_rules_dict(), 30)
	assert_eq(mr.respawn_growth_after_s, 120.0)
	# tier 3 = 19 s base; growth 1.5 s per minute after 120 s, at most 25 s
	assert_eq(mr.respawn_ticks(3, 30, 0), 570, "tick 0: the plain 19 s")
	assert_eq(mr.respawn_ticks(3, 30, 120 * 30), 570, "exactly at after_s: still no growth")
	assert_eq(mr.respawn_ticks(3, 30, 119 * 30), 570, "before after_s")
	assert_eq(mr.respawn_ticks(3, 30, 180 * 30), roundi((19.0 + 1.5) * 30.0), "one minute after: +1.5 s")
	assert_eq(mr.respawn_ticks(0, 30, 900 * 30), roundi((8.0 + 19.5) * 30.0), "minute 15, tier 0: 8 + 19.5 s")
	assert_eq(mr.respawn_ticks(3, 30, 900 * 30), roundi((19.0 + 19.5) * 30.0), "minute 15, tier 3: ~38.5 s")
	# the cap: 25 s is reached at 120 + 25 / 1.5 * 60 = 1120 s; later it stays
	assert_almost_eq(mr.respawn_growth_s(1120 * 30, 30), 25.0, 0.001)
	assert_eq(mr.respawn_growth_s(5000 * 30, 30), 25.0, "capped")
	assert_eq(mr.respawn_ticks(3, 30, 5000 * 30), roundi((19.0 + 25.0) * 30.0))


func test_respawn_growth_missing_key_keeps_the_old_delay() -> void:
	var d := _rules_dict()
	d.erase("respawn_growth")
	var mr := MatchRules.from_dict(d, 30)
	assert_eq(mr.respawn_growth_s(900 * 30, 30), 0.0)
	assert_eq(mr.respawn_ticks(3, 30, 900 * 30), 570, "no growth key: respawn_s only")
	assert_eq(mr.respawn_ticks(3, 30), 570, "the tick argument is optional")


func test_a_late_death_schedules_the_grown_respawn() -> void:
	var m := _match()
	m.state.tick = 180 * 30   # three minutes in: +1.5 s
	var t := m.state.tanks[0]
	var death := _kill(m, 0)
	assert_gt(death, 0, "the tank died")
	assert_eq(t.def.tier, 2)
	assert_eq(t.respawn_tick - death, roundi((15.0 + 1.5) * 30.0), "15 s at tier 2 + 1.5 s of growth")


func test_an_early_death_has_the_plain_delay() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	var death := _kill(m, 0)
	assert_eq(t.respawn_tick - death, 450)


# --- super waves -----------------------------------------------------------------------------------------------------

## Waves of [param team] spawned in [param events] by lane: lane index -> the `wave_spawned` event data.
func _waves_of(events: Array[SimEvent], team: int) -> Dictionary:
	var out: Dictionary = {}
	for e in _of(events, &"wave_spawned"):
		if int(e.data["team"]) == team:
			out[int(e.data["lane"])] = e.data
	return out


func test_super_lane_follows_the_held_enemy_depot_and_the_lane_reach() -> void:
	var m := _match()
	var st := m.state
	assert_false(Waves.super_lane(st, 0, 0), "holding only its own depot: normal")
	st.depot("depot_e").owner = 0
	assert_true(Waves.super_lane(st, 0, 0), "team 0 holds depot_e on lane_main")
	assert_false(Waves.super_lane(st, 0, 1), "lane_field passes ~94 m from the depot: out of the 40 m reach")
	assert_false(Waves.super_lane(st, 1, 0), "team 1 holds nothing of team 0's")
	assert_false(Waves.super_lane(st, 0, 5), "no such lane")
	st.depot("depot_e").owner = 1
	assert_false(Waves.super_lane(st, 0, 0), "depot back: normal again")
	st.depot("depot_w").owner = 1
	assert_true(Waves.super_lane(st, 1, 0), "team 1 holds depot_w")
	m.state.match_rules.super_lane_reach_m = 0.0
	assert_false(Waves.super_lane(st, 1, 0), "reach 0 = off")


func test_super_wave_has_extra_units_hp_and_events_only_on_the_lane_with_the_depot() -> void:
	var m := _match()
	m.state.depot("depot_e").owner = 0
	var events := _run(m, 901)
	var w0 := _waves_of(events, 0)
	var w1 := _waves_of(events, 1)
	assert_true(w0[0]["super"], "team 0 lane_main wave is super")
	assert_false(w0[1]["super"], "lane_field wave is normal")
	assert_false(w1[0]["super"], "team 1 holds nothing")
	assert_eq((w0[0]["units"] as Array).size(), (w0[1]["units"] as Array).size() + 2, "+ halftrack + AT halftrack")
	assert_eq((w1[0]["units"] as Array).size(), (w0[1]["units"] as Array).size(), "the normal wave size")
	var hp_mult := m.state.match_rules.super_hp_mult
	var supers := 0
	var slots: Array[String] = []
	for id: int in w0[0]["units"]:
		var u := m.state.unit(id)
		assert_true(u.super_wave)
		assert_eq(u.max_hp, roundi(float(u.def.max_hp) * hp_mult))
		assert_eq(u.hp, u.max_hp)
		assert_eq(u.damage_mult, m.state.match_rules.super_damage_mult)
		slots.append(u.def.kind)
		supers += 1
	assert_eq(slots.slice(slots.size() - 2), ["halftrack", "at_halftrack"], "the extras come last")
	assert_eq(supers, 6, "the 4 units of a normal wave + the 2 extras")
	for lane in [1]:
		for id: int in w0[lane]["units"]:
			var u := m.state.unit(id)
			assert_false(u.super_wave)
			assert_eq(u.max_hp, u.def.max_hp)
			assert_eq(u.damage_mult, 1.0)
	for id: int in w1[0]["units"]:
		assert_false(m.state.unit(id).super_wave)


func test_a_depot_flip_while_a_wave_is_released_keeps_its_units_and_the_next_wave_is_normal() -> void:
	var m := _match()
	m.state.depot("depot_e").owner = 0
	var events := _run(m, 901)
	var first: Dictionary = _waves_of(events, 0)[0]
	var ids: Array = first["units"]
	m.state.depot("depot_e").owner = 1   # lost right after the wave spawned, before its units are released
	var released := _of(_run(m, 300), &"unit_spawned").filter(
			func(e: SimEvent) -> bool: return ids.has(int(e.data["unit"])))
	assert_gt(released.size(), 0, "units of the wave were released after the flip")
	for e in released:
		assert_true(e.data["super"], "unit_spawned says super")
		assert_true(m.state.unit(int(e.data["unit"])).super_wave, "still a super unit")
	events = _run(m, 600)   # tick 1801: the next wave
	var second := _waves_of(events, 0)
	assert_false(second[0]["super"], "the next wave after losing the depot is normal")
	assert_eq((second[0]["units"] as Array).size(), (second[1]["units"] as Array).size())
	for e in _of(events, &"unit_spawned"):
		if int(e.data["team"]) == 0 and int(e.data["wave"]) == 1:
			assert_false(e.data["super"])
	# the depot back and the wave after that is super again
	m.state.depot("depot_e").owner = 0
	var third := _waves_of(_run(m, 900), 0)
	assert_true(third[0]["super"])


func test_no_super_waves_without_the_key() -> void:
	var m := _match()
	var d := _rules_dict()
	d.erase("super_waves")
	m.state.match_rules = MatchRules.from_dict(d, 30)
	m.state.depot("depot_e").owner = 0
	assert_false(Waves.super_lane(m.state, 0, 0))
	var w := _waves_of(_run(m, 901), 0)
	assert_false(w[0]["super"])
	assert_eq((w[0]["units"] as Array).size(), (w[1]["units"] as Array).size())


func test_a_neutral_depot_does_not_make_a_super_wave() -> void:
	var m := _match()
	var d := m.state.depot("depot_e")
	d.map_team = -1   # not the enemy's
	d.owner = 0
	assert_false(Waves.super_lane(m.state, 0, 0))
	d.map_team = 1
	assert_true(Waves.super_lane(m.state, 0, 0))


## The tick a wave spawns, [Waves] runs before [Depots]: a depot that flips in that very tick counts as it stood at the end of the
## tick before.
func test_a_depot_gained_in_the_tick_a_wave_spawns_only_counts_for_the_next_wave() -> void:
	var m := _match()
	_run(m, 900)   # ticks 0..899; the first wave spawns in tick 900
	SimTestUtil.place(m, 0, Vector2(130, 0), 90.0)
	var d := m.state.depot("depot_e")
	d.progress = 1.0 - 0.5 * m.rules.dt / m.state.match_rules.capture_s   # flips during this tick
	var events := m.step({})
	assert_eq(_of(events, &"captured").size(), 1, "the depot flipped in the spawn tick")
	assert_eq(d.owner, 0)
	assert_eq(_of(events, &"wave_spawned").size(), 4, "both teams, both lanes spawned in the same tick")
	assert_false(_waves_of(events, 0)[0]["super"], "the wave of that tick was made before the flip")
	assert_true(Waves.super_lane(m.state, 0, 0), "from now on the lane is super")
	assert_true(_waves_of(_run(m, 900), 0)[0]["super"], "the next wave is")


func test_a_depot_lost_in_the_tick_a_wave_spawns_still_gives_a_super_wave() -> void:
	var m := _match()
	m.state.depot("depot_e").owner = 0
	_run(m, 900)
	SimTestUtil.place(m, 1, Vector2(130, 0), 270.0)   # team 1 takes depot_e back
	var d := m.state.depot("depot_e")
	d.progress = 1.0 - 0.5 * m.rules.dt / m.state.match_rules.capture_s
	var events := m.step({})
	assert_eq(_of(events, &"captured").size(), 1)
	assert_eq(d.owner, 1)
	assert_true(_waves_of(events, 0)[0]["super"], "made before the flip")
	assert_false(Waves.super_lane(m.state, 0, 0))


func test_lane_path_distance_edge_cases() -> void:
	var one := LanePath.new()
	one.points = PackedVector2Array([Vector2(10, 0)])
	assert_eq(one.distance_to(Vector2(10, 5)), 5.0, "a single point")
	var zero := LanePath.new()
	zero.points = PackedVector2Array([Vector2(0, 0), Vector2(0, 0), Vector2(10, 0)])
	assert_eq(zero.distance_to(Vector2(0, 3)), 3.0, "a zero-length segment is just its point")
	var p := LanePath.new()
	p.points = PackedVector2Array([Vector2(0, 0), Vector2(100, 0)])
	assert_eq(p.distance_to(Vector2(50, 40)), 40.0, "exactly 40 m beside the line")
	assert_eq(p.distance_to(Vector2(-30, 40)), 50.0, "before the first point: the distance to it")
	assert_eq(p.distance_to(Vector2(130, -40)), 50.0, "after the last point")
	assert_eq(p.distance_to(Vector2(50, 0)), 0.0, "on the line")
	# exactly at lane_reach_m counts (<=)
	var m := _match()
	var lane0: LanePath = m.state.lane_paths[0][0]
	var d := m.state.depot("depot_e")
	d.owner = 0
	d.pos = Vector2(130, m.state.match_rules.super_lane_reach_m)
	assert_eq(lane0.distance_to(d.pos), m.state.match_rules.super_lane_reach_m)
	assert_true(Waves.super_lane(m.state, 0, 0), "exactly lane_reach_m away: super")
	d.pos = Vector2(130, m.state.match_rules.super_lane_reach_m + 0.01)
	assert_false(Waves.super_lane(m.state, 0, 0), "a hair more: normal")


func test_a_super_unit_hits_harder_by_damage_mult() -> void:
	var dmg: Array[int] = []
	for mult in [1.0, 1.5]:
		var m := _match()
		SimTestUtil.place(m, 1, Vector2(-40, 0), 270.0)   # shows its rear to the AT half-track (see test_match_core)
		m.state.tanks[1].hp = m.state.tanks[1].max_hp
		var at := EconomyTestUtil.add_unit(m, "sdkfz251_22", 0, Vector2(-70, 0))
		at.heading = deg_to_rad(90.0)
		at.gun_yaw = at.heading
		at.damage_mult = mult
		at.super_wave = mult > 1.0
		var hit: SimEvent = null
		for i in 200:
			for e in m.step({}):
				if e.type == &"shell_hit" and hit == null and e.data["target"] == 1:
					hit = e
		assert_not_null(hit, "the AT half-track hit the tank (mult %s)" % str(mult))
		dmg.append(int(hit.data["damage"]))
	assert_gt(dmg[0], 0)
	assert_almost_eq(float(dmg[1]), float(dmg[0]) * 1.5, 1.0, "same shot, 1.5 x the damage")


func test_a_super_unit_hits_a_wave_unit_harder_too() -> void:
	var dmg: Array[int] = []
	for mult in [1.0, 1.5]:
		var m := _match()
		var target := EconomyTestUtil.add_unit(m, "gmc_cckw", 1, Vector2(-40, 0))   # an allied truck, standing still
		target.def.speed_mps = 0.0
		target.reload_left_s = 1.0e9
		var at := EconomyTestUtil.add_unit(m, "sdkfz251_22", 0, Vector2(-70, 0))
		at.heading = deg_to_rad(90.0)
		at.gun_yaw = at.heading
		at.damage_mult = mult
		var hit: SimEvent = null
		for i in 200:
			for e in m.step({}):
				if e.type == &"shell_hit" and hit == null and e.data["unit"] == target.id:
					hit = e
		assert_not_null(hit, "the AT half-track hit the truck (mult %s)" % str(mult))
		dmg.append(int(hit.data["damage"]))
	assert_gt(dmg[0], 0)
	assert_almost_eq(float(dmg[1]), float(dmg[0]) * 1.5, 1.0, "same shot, 1.5 x the damage on a wave unit")


# --- HQ fountain -----------------------------------------------------------------------------------------------------

func _hurt(m: Match, idx: int, pos: Vector2) -> TankState:
	SimTestUtil.place(m, idx, pos, 90.0)
	var t := m.state.tanks[idx]
	t.hp = 300
	return t


func test_fountain_heals_an_own_tank_inside_the_radius_only() -> void:
	var m := _match()
	var t := _hurt(m, 0, Vector2(-250, 5))
	var events := _run(m, 60)   # 2 s
	assert_almost_eq(float(t.hp), 300.0 + 0.08 * float(t.max_hp) * 2.0, 1.5, "heal_per_s x max hp x 2 s")
	var heals := _of(events, &"tank_healed")
	assert_gte(heals.size(), 1)
	assert_eq(heals[0].data["source"], "fountain")
	var outside := _hurt(m, 0, Vector2(-220, 0))   # 40 m from the HQ at (-260, 0)
	_run(m, 60)
	assert_eq(outside.hp, 300, "outside the radius: nothing")
	var edge := _hurt(m, 0, Vector2(-230, 0))   # exactly 30 m
	_run(m, 60)
	assert_gt(edge.hp, 300, "exactly on the radius counts")


func test_fountain_ignores_enemies_and_the_enemy_hq() -> void:
	var m := _match()
	var enemy := _hurt(m, 1, Vector2(-250, 5))   # team 1 inside team 0's fountain
	_run(m, 60)
	assert_eq(enemy.hp, 300, "an enemy tank gets nothing from the other team's fountain")
	var own := _hurt(m, 1, Vector2(250, 5))
	_run(m, 60)
	assert_gt(own.hp, 300, "its own HQ heals it")


func test_fountain_does_not_heal_structures() -> void:
	var m := _match()
	var hurt: Dictionary = {}
	for u in m.state.units:
		if u.is_structure() and u.team == 0:
			u.hp = u.max_hp - 50
			hurt[u.id] = u.hp
	assert_gt(hurt.size(), 1, "the HQ and bunkers of team 0")
	_run(m, 90)
	for id: int in hurt:
		assert_eq(m.state.unit(id).hp, hurt[id], "a structure does not heal")


func test_fountain_waits_for_the_combat_delay() -> void:
	var m := _match()
	var t := _hurt(m, 0, Vector2(-250, 5))
	t.last_combat_tick = m.state.tick   # just fought
	_run(m, 80)   # 3 s = 90 ticks
	assert_eq(t.hp, 300, "no heal while the combat timer runs")
	_run(m, 40)
	assert_gt(t.hp, 300, "healing once combat_delay_s has passed")
	# delay 0 = heals in combat too
	m.state.match_rules.fountain_combat_delay_ticks = 0
	var u := _hurt(m, 0, Vector2(-250, 5))
	u.last_combat_tick = m.state.tick
	_run(m, 30)
	assert_gt(u.hp, 300)


func test_fountain_waits_after_damage_taken_inside_the_radius() -> void:
	var m := _match()
	var t := _hurt(m, 0, Vector2(-250, 5))
	t.hp = t.max_hp
	var shell := ShellState.make(1, t.pos + Vector2(0, 30), 1.0, Vector2(0, -1), m.defs[1].gun.shell_speed_mps)
	shell.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(shell)
	var hit := -1
	for i in 10:
		for e in m.step({}):
			if e.type == &"shell_hit" and e.data["target"] == 0:
				hit = e.tick
	assert_gt(hit, 0, "the tank was hit inside the radius")
	var hp_after := t.hp
	assert_lt(hp_after, t.max_hp)
	assert_eq(t.last_combat_tick, hit)
	_run(m, 70)
	assert_eq(t.hp, hp_after, "inside the ring but in combat: no heal yet")
	_run(m, 60)
	assert_gt(t.hp, hp_after, "healing again once combat_delay_s has passed")


func test_fountain_is_off_with_the_own_hq_dead_or_without_the_key() -> void:
	var m := _match()
	var t := _hurt(m, 0, Vector2(-250, 5))
	m.state.hq_of(0).alive = false
	assert_eq(Depots.fountain_rate(m.state, t), 0.0, "own HQ dead: no fountain")
	assert_false(Depots.fountain_centre(m.state, 0).is_finite())
	assert_true(Depots.fountain_centre(m.state, 1).is_finite(), "the other team's fountain stands")
	m.state.hq_of(0).alive = true
	assert_eq(Depots.fountain_centre(m.state, 0), Vector2(-260, 0))
	assert_gt(Depots.fountain_rate(m.state, t), 0.0)
	var d := _rules_dict()
	d.erase("fountain")
	m.state.match_rules = MatchRules.from_dict(d, 30)
	assert_false(m.state.match_rules.fountain_on())
	assert_eq(Depots.fountain_rate(m.state, t), 0.0, "no key: off")
	_run(m, 60)
	assert_eq(t.hp, 300)


func test_the_strongest_heal_source_wins_next_to_the_fountain() -> void:
	var m := _match()
	m.state.match_rules.depot_heal_per_s = 0.03   # live data has depots off (ADR 0052): the strongest-source rule still holds when on
	# a tank in its own depot ring heals at the depot rate (0.03); outside the HQ the fountain is not in range
	var t := _hurt(m, 0, Vector2(-130, 0))
	var events := _run(m, 60)
	assert_eq(_of(events, &"tank_healed")[0].data["source"], "depot")
	assert_almost_eq(float(t.hp), 300.0 + 0.03 * float(t.max_hp) * 2.0, 1.5)


# --- shipped data, hashes, determinism ---------------------------------------------------------------------------------

func test_the_shipped_match_json_has_the_three_pacing_keys() -> void:
	var d: Dictionary = _db.rules("match")
	for k in ["respawn_growth", "super_waves", "fountain"]:
		assert_true(d.has(k), "data/rules/match.json has " + k)
		assert_true((d["estimated"] as Array).has(k), k + " is listed as estimated")
	var mr := MatchRules.from_dict(d, 30)
	assert_true(mr.super_on())
	assert_true(mr.fountain_on())
	assert_gt(mr.respawn_growth_s(900 * 30, 30), 0.0)


func _hash_of(u: UnitState) -> int:
	var ctx := HashCtx.new()
	u.hash_into(ctx)
	return ctx.digest()


func test_super_fields_change_the_unit_and_unit_shell_hashes() -> void:
	var m := _match()
	var u := EconomyTestUtil.add_unit(m, "sdkfz251_1", 0, Vector2(-100, 0))
	var base := _hash_of(u)
	u.super_wave = true
	var with_flag := _hash_of(u)
	assert_ne(with_flag, base, "super_wave is hashed")
	u.damage_mult = 1.5
	assert_ne(_hash_of(u), with_flag, "damage_mult is hashed")
	var sh := ShellState.make(-1, Vector2.ZERO, 1.0, Vector2.RIGHT, 100.0)
	sh.owner_unit = u.id
	sh.owner_team = 0
	var c0 := HashCtx.new()
	sh.hash_into(c0)
	sh.damage_mult = 1.5
	var c1 := HashCtx.new()
	sh.hash_into(c1)
	assert_ne(c0.digest(), c1.digest(), "a unit shell's damage_mult is hashed")


func _super_run(seed: int) -> Dictionary:
	var m := _match(seed)
	m.state.depot("depot_e").owner = 0   # team 0 holds the enemy depot: its lane_main waves are super
	var lines := PackedStringArray()
	var supers := 0
	for i in 2000:
		for e in m.step({}):
			lines.append(JSON.stringify(e.to_dict()))
			if e.type == &"wave_spawned" and e.data["super"]:
				supers += 1
	return {"log": "\n".join(lines), "hash": m.state_hash(), "supers": supers}


func test_super_waves_are_deterministic() -> void:
	var a := _super_run(7)
	var b := _super_run(7)
	assert_gt(int(a["supers"]), 0, "super waves ran")
	assert_eq(a["log"], b["log"], "same seed: same event log")
	assert_eq(a["hash"], b["hash"], "same seed: same state hash")
	var c := _super_run(8)
	assert_ne(c["hash"], a["hash"], "another seed differs")


# --- validator -------------------------------------------------------------------------------------------------------

func _has(errors: PackedStringArray, needle: String) -> bool:
	for e in errors:
		if e.contains(needle):
			return true
	return false


func test_the_validator_checks_the_pacing_keys() -> void:
	var bad_slot := EconomyTestUtil.edited_load(func(files: Dictionary) -> void:
		files["rules/match.json"]["super_waves"]["add"] = [{"slot": "tank", "count": 1}])
	assert_true(_has(bad_slot["errors"], "super_waves.add[0].slot"), str(bad_slot["errors"]))
	var bad_mult := EconomyTestUtil.edited_load(func(files: Dictionary) -> void:
		files["rules/match.json"]["super_waves"]["hp_mult"] = 0)
	assert_true(_has(bad_mult["errors"], "super_waves.hp_mult"), str(bad_mult["errors"]))
	var bad_growth := EconomyTestUtil.edited_load(func(files: Dictionary) -> void:
		files["rules/match.json"]["respawn_growth"].erase("max_add_s"))
	assert_true(_has(bad_growth["errors"], "respawn_growth.max_add_s"), str(bad_growth["errors"]))
	var bad_fountain := EconomyTestUtil.edited_load(func(files: Dictionary) -> void:
		files["rules/match.json"]["fountain"]["radius_m"] = -1)
	assert_true(_has(bad_fountain["errors"], "fountain.radius_m"), str(bad_fountain["errors"]))
	var absent := EconomyTestUtil.edited_load(func(files: Dictionary) -> void:
		for k in ["respawn_growth", "super_waves", "fountain"]:
			files["rules/match.json"].erase(k)
		for id: String in files["rules/match.json"].get("wave_profiles", {}):   # (a profile's super_waves needs the top-level block)
			files["rules/match.json"]["wave_profiles"][id].erase("super_waves"))
	assert_eq(absent["errors"], PackedStringArray(), "all three keys are optional")


# --- bots use the fountain ---------------------------------------------------------------------------------------------

func test_a_hurt_bot_recalls_to_the_hq_fountain_heals_there_and_has_no_lockout() -> void:
	var setup := MatchSeats.make_setup(_db, "lanes_01", 2, ["germany", "allies"])
	var m := Match.new(_db, setup, 1)
	assert_eq(m.errors, PackedStringArray(), "match setup")
	m.state.match_rules = MatchRules.from_dict(_rules_dict(), 30)
	for u in m.state.units:
		u.reload_left_s = 1.0e9
	var b := MatchBot.new(_db, m, 0, "normal")
	b._was_dead = false
	b._visit_on = false
	m.state.depot("depot_w").owner = 1   # no depot to heal at: the HQ
	var t := m.state.tanks[0]
	SimTestUtil.place(m, 0, Vector2(-150, 12), 270.0)
	t.hp = int(0.3 * float(t.max_hp))
	var recalled := false
	var healing := false
	for i in 1500:
		m.step({0: b.command_for_tick(m)})
		recalled = recalled or b.mode == MatchBot.RECALL
		healing = healing or (b.mode == MatchBot.HEAL and Depots.fountain_rate(m.state, t) > 0.0)
		if not b.recalling() and recalled:
			break
	assert_true(recalled, "it went back to the HQ")
	assert_true(healing, "and held inside the fountain")
	assert_false(b.recalling(), "the recall ended")
	assert_gte(float(t.hp) / float(t.max_hp), 0.85, "only after the heal fraction")
	assert_eq(b._recall_block_until, -1, "a fountain heal sets no recall lockout")


## Runs seat [param seat] of a 5v5 match (hurt to 30 % at (-150, 12), no depot to heal at) until its recall ends; returns
## `{recalled, healing, bot, tank, ticks}`.
func _hq_recall(seat: int, mutate: Callable = Callable()) -> Dictionary:
	var setup := MatchSeats.make_setup(_db, "lanes_01", 5, ["germany", "allies"])
	var m := Match.new(_db, setup, 1)
	m.state.match_rules = MatchRules.from_dict(_rules_dict(), 30)
	if mutate.is_valid():
		mutate.call(m)
	for u in m.state.units:
		u.reload_left_s = 1.0e9
	var b := MatchBot.new(_db, m, seat, "normal")
	b._was_dead = false
	b._visit_on = false
	m.state.depot("depot_w").owner = 1
	var t := m.state.tanks[seat]
	SimTestUtil.place(m, seat, Vector2(-150, 12), 270.0)
	t.hp = int(0.3 * float(t.max_hp))
	var recalled := false
	var healing := false
	var i := 0
	while i < 2500:
		m.step({seat: b.command_for_tick(m)})
		i += 1
		recalled = recalled or b.mode == MatchBot.RECALL
		healing = healing or b.mode == MatchBot.HEAL
		if recalled and not b.recalling():
			break
	return {"recalled": recalled, "healing": healing, "bot": b, "tank": t, "ticks": i, "match": m}


func test_a_bot_whose_spawn_spot_is_far_from_the_hq_still_heals_in_the_fountain() -> void:
	var r := _hq_recall(8)   # team 0's 5th tank: its spawn spot (-236, 5) is ~24.5 m from the HQ point, outside 0.7 x the radius
	var b: MatchBot = r["bot"]
	var t: TankState = r["tank"]
	assert_true(r["recalled"])
	assert_true(r["healing"], "it held and healed instead of waiting in RECALL mode")
	assert_lt(int(r["ticks"]), 2500, "the recall ended")
	assert_gte(float(t.hp) / float(t.max_hp), 0.85)
	assert_eq(b._recall_block_until, -1)


func test_with_the_spot_outside_the_fountain_the_old_hq_rule_applies() -> void:
	var r := _hq_recall(0, func(m: Match) -> void: m.state.match_rules.fountain_radius_m = 5.0)   # spot (-245, 0) is 15 m from the HQ
	var b: MatchBot = r["bot"]
	assert_true(r["recalled"])
	assert_lt(int(r["ticks"]), 2500, "the recall ended by hq_wait_s")
	assert_gt(b._recall_block_until, 0, "no heal source: the recall lockout is set")

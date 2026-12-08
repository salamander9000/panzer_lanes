extends GutTest
## Structure time scaling and `tank_damage_mult` (lanes_03 v2; design/specs/progression.md "lanes_03 v2 front line and structure scaling (2026-12-08)";
## sim/units/structures.gd, unit_def.gd, combat/shells.gd `_damage_unit`, shot_preview.gd, data validator). The data is the frozen snapshot's lanes_01 with
## test numbers on the `pillbox` (500 hp, armour 60, pen 52 at the time of the snapshot): `tank_damage_mult` 0.5 and `scaling` every 10 s
## (300 ticks), 3 steps, hp +100 %, damage +50 %, pen +50 % per step; the `at_bunker` and the HQ have none. Pillbox of team 0:
## `pillbox_depot_w` (-130, 35), of team 1: `pillbox_depot_e` (130, -35); the HQ AT bunkers stand at about (+-228, +-25).

const EVERY := 300   # step_s 10 x 30 Hz
const STEPS := 3

var _db: DataDB
var _plain: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void: _edit_pillbox(files, true))
	_plain = EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void: _edit_pillbox(files, false))


func after_all() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


static func _edit_pillbox(files: Dictionary, on: bool) -> void:
	if not on:
		return
	var p: Dictionary = files["units/pillbox.json"]
	p["tank_damage_mult"] = 0.5
	p["scaling"] = {"step_s": 10, "max_steps": STEPS, "hp_pct": 100, "damage_pct": 50, "pen_pct": 50}


## A 1v1 match (pz4h vs m4_75), structures quiet, no waves, no pen / damage spread, tanks parked far away.
func _match(db: DataDB = null) -> Match:
	var m := EconomyTestUtil.new_match(db if db != null else _db, [[0, "pz4h"], [1, "m4_75"]])
	m.state.match_rules.waves_on = false
	m.rules.armour.pen_spread_frac = 0.0
	m.rules.armour.damage_spread_frac = 0.0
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


func _p(m: Match, objective: String = "pillbox_depot_w") -> UnitState:
	return m.state.structure_of_obstacle(objective)


# --- the step ----------------------------------------------------------------------------------------------------------------

func test_the_step_comes_at_the_exact_tick_with_the_data_numbers() -> void:
	var m := _match()
	var p := _p(m)
	var base := p.def.max_hp
	assert_eq(p.def.scale_every_ticks, EVERY, "roundi(step_s x tick_hz)")
	var ev := _run(m, EVERY)   # ticks 0 .. 299
	assert_eq(_of(ev, &"structure_stepped").size(), 0)
	assert_eq(p.step, 0)
	assert_eq(p.max_hp, base)
	ev = _run(m, 1)   # tick 300
	var stepped := _of(ev, &"structure_stepped")
	assert_eq(stepped.size(), 2, "every structure with scaling: the two pillboxes, and only those")
	var mine: SimEvent = null
	for e in stepped:
		if e.data["unit"] == p.id:
			mine = e
	assert_not_null(mine)
	assert_eq(mine.tick, EVERY)
	assert_eq(mine.data["step"], 1)
	assert_eq(p.step, 1)
	assert_eq(p.max_hp, roundi(base * 2.0), "base x (1 + 100 % x step)")
	assert_eq(mine.data["max_hp"], p.max_hp)
	assert_eq(mine.data["hp"], p.hp)
	assert_almost_eq(float(mine.data["damage_mult"]), 1.5, 0.0001)
	assert_almost_eq(float(mine.data["pen_mult"]), 1.5, 0.0001)
	assert_almost_eq(p.damage_mult, 1.5, 0.0001)
	assert_almost_eq(p.pen_mult, 1.5, 0.0001)
	assert_eq(mine.data["objective"], "pillbox_depot_w")


func test_nothing_steps_at_tick_0_and_a_structure_without_scaling_never_does() -> void:
	var m := _match()
	var ev := _run(m, 1)
	assert_eq(_of(ev, &"structure_stepped").size(), 0, "tick 0 is no step")
	ev = _run(m, STEPS * EVERY + 100)
	assert_eq(_of(ev, &"structure_stepped").size(), 2 * STEPS, "the two pillboxes, STEPS steps each")
	for e in _of(ev, &"structure_stepped"):
		var u := m.state.unit(int(e.data["unit"]))
		assert_eq(u.def_id, "pillbox", "only the pillboxes scale")
	var hq := m.state.hq_of(0)
	assert_eq(hq.step, 0)
	assert_eq(hq.max_hp, hq.def.max_hp)
	var b := _p(m, "bunker_hq_w_n")
	assert_eq(b.step, 0, "an AT bunker without `scaling`")
	assert_almost_eq(b.damage_mult, 1.0, 0.0)
	assert_almost_eq(b.pen_mult, 1.0, 0.0)


func test_hp_keeps_its_fraction() -> void:
	var m := _match()
	var p := _p(m)
	p.hp = 125   # a quarter of 500
	_run(m, EVERY + 1)
	assert_eq(p.max_hp, 1000)
	assert_eq(p.hp, 250, "the same fraction of the new max")
	p.hp = 333   # a third of 1000: the next step is x 1.5
	_run(m, EVERY)
	assert_eq(p.max_hp, 1500)
	assert_eq(p.hp, 500, "333 x 1500 / 1000 = 499.5, rounded")
	var q := _p(m, "pillbox_depot_e")
	q.hp = 1
	assert_eq(q.hp, 1)
	Structures.step_up(q)
	assert_gte(q.hp, 1, "a living structure keeps at least 1 hp")


func test_the_steps_stop_at_max_steps() -> void:
	var m := _match()
	var p := _p(m)
	var ev := _run(m, 5 * EVERY + 10)
	assert_eq(p.step, STEPS)
	var mine := _of(ev, &"structure_stepped").filter(func(e: SimEvent) -> bool: return e.data["unit"] == p.id)
	assert_eq(mine.size(), STEPS)
	assert_eq(mine[STEPS - 1].tick, STEPS * EVERY)
	assert_eq(p.max_hp, roundi(p.def.max_hp * 4.0), "base x (1 + 1.0 x 3)")
	assert_almost_eq(p.damage_mult, 2.5, 0.0001)
	assert_almost_eq(p.pen_mult, 2.5, 0.0001)


func test_rubble_never_steps() -> void:
	var m := _match()
	var p := _p(m)
	Units.destroy(m.state, p, -1, -1, p.pos, [] as Array[SimEvent])
	var ev := _run(m, 2 * EVERY + 5)
	assert_eq(p.step, 0)
	assert_eq(p.hp, 0)
	assert_eq(p.max_hp, p.def.max_hp)
	assert_false(_of(ev, &"structure_stepped").any(func(e: SimEvent) -> bool: return e.data["unit"] == p.id))


func test_a_flipped_depot_pillbox_keeps_its_step() -> void:
	var m := _match()
	var p := _p(m)
	_run(m, EVERY + 1)   # step 1
	assert_eq(p.step, 1)
	SimTestUtil.place(m, 1, Vector2(-125, 5), 90.0)   # the enemy captures depot_w (capture_s 10 = 300 ticks)
	var ev := _run(m, 330)
	assert_eq(_of(ev, &"captured").size(), 1)
	assert_eq(p.team, 1, "the pillbox flipped")
	assert_eq(p.step, 2, "kept its step and went on stepping at tick 600")
	assert_eq(p.max_hp, roundi(p.def.max_hp * 3.0))


func test_the_step_is_only_in_match_mode() -> void:
	var s := MatchSetup.new()
	s.map_id = "lanes_01"
	s.start = "hq"
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	var m := Match.new(_db, s, 1)
	assert_false(m.state.match_mode)
	assert_eq(_of(_run(m, EVERY + 5), &"structure_stepped").size(), 0)


# --- what the step changes: the shells ---------------------------------------------------------------------------------------

## The pillbox of team 0 fires at tank 1 standing 30 m east of it, after [param steps] steps; returns `{shot, shell, hit}` (events and the shell).
func _duel(steps: int, db: DataDB = null) -> Dictionary:
	var m := _match(db)
	var p := _p(m)
	_run(m, EVERY * steps + 1)
	p.reload_left_s = 0.0
	SimTestUtil.place(m, 1, p.pos + Vector2(30, 0), 0.0)
	var shot: SimEvent = null
	var hit: SimEvent = null
	var shell: ShellState = null
	for i in 200:   # the gun turns up to 90 degrees at 45 deg/s first
		for e in m.step({}):
			if e.type == &"unit_shot" and e.data["unit"] == p.id and shot == null:
				shot = e
				for s in m.state.shells:
					if s.id == e.data["shell"]:
						shell = s
			elif e.type == &"shell_hit" and e.data["owner_unit"] == p.id and hit == null and e.data["target"] == 1:
				hit = e
		if hit != null:
			break
	return {"m": m, "p": p, "shot": shot, "shell": shell, "hit": hit}


func test_a_stepped_structure_shoots_harder_and_penetrates_more() -> void:
	var r0 := _duel(0)
	var r2 := _duel(2)
	assert_not_null(r0["shell"])
	assert_not_null(r2["shell"])
	assert_almost_eq((r0["shell"] as ShellState).damage_mult, 1.0, 0.0)
	assert_almost_eq((r0["shell"] as ShellState).pen_mult, 1.0, 0.0)
	assert_almost_eq((r2["shell"] as ShellState).damage_mult, 2.0, 0.0001, "1 + 50 % x 2")
	assert_almost_eq((r2["shell"] as ShellState).pen_mult, 2.0, 0.0001, "1 + 50 % x 2")
	assert_not_null(r0["hit"])
	assert_not_null(r2["hit"])
	var base_pen: float = (r0["p"] as UnitState).def.gun.pen_of("ap")
	assert_almost_eq(float(r0["hit"].data["pen"]), base_pen, 0.001)
	assert_almost_eq(float(r2["hit"].data["pen"]), base_pen * 2.0, 0.001, "the hit uses the shell's pen mult")
	assert_eq(r0["hit"].data["result"], "pen", "both are full penetrations: the damage ratio is the damage mult alone")
	assert_eq(r2["hit"].data["result"], "pen")
	assert_almost_eq(float(r2["hit"].data["damage"]) / float(r0["hit"].data["damage"]), 2.0, 0.05, "the damage mult")


func test_state_hash_covers_step_and_pen_mult_only_while_stepped() -> void:
	var def := UnitDef.new()
	var u := UnitState.new()
	u.def = def
	var h0 := _h(u)
	u.max_hp = 999   # not hashed while step is 0: a match before its first step hashes as before
	assert_eq(_h(u), h0)
	u.step = 1
	var h1 := _h(u)
	assert_ne(h1, h0, "the step is state")
	u.max_hp = 1000
	assert_ne(_h(u), h1, "max_hp is state once stepped")
	var h2 := _h(u)
	u.pen_mult = 1.5
	assert_ne(_h(u), h2, "pen_mult is state once stepped")
	var s := ShellState.new()
	s.owner_unit = 3
	var hs := _hs(s)
	s.pen_mult = 1.5
	assert_ne(_hs(s), hs, "a unit shell hashes its pen mult")
	var t := ShellState.new()
	var ht := _hs(t)
	t.pen_mult = 1.5
	assert_eq(_hs(t), ht, "a tank shell is hashed as before")


func _h(u: UnitState) -> int:
	var c := HashCtx.new()
	u.hash_into(c)
	return c.digest()


func _hs(s: ShellState) -> int:
	var c := HashCtx.new()
	s.hash_into(c)
	return c.digest()


func test_scaling_is_deterministic() -> void:
	var runs: Array[Dictionary] = []
	for i in 2:
		var m := _match()
		var lines := PackedStringArray()
		for t in 2 * EVERY + 60:
			if t == EVERY + 40:
				_p(m).reload_left_s = 0.0
				SimTestUtil.place(m, 1, _p(m).pos + Vector2(30, 0), 0.0)
			for e in m.step({}):
				lines.append(JSON.stringify(e.to_dict()))
		runs.append({"hash": m.state_hash(), "log": "\n".join(lines)})
	assert_eq(runs[0]["hash"], runs[1]["hash"])
	assert_true(runs[0]["log"] == runs[1]["log"])
	assert_true((runs[0]["log"] as String).contains("structure_stepped"))


# --- tank_damage_mult --------------------------------------------------------------------------------------------------------

func _expected_front(m: Match, base: float, mult: float) -> int:
	return roundi(base * mult * float(m.rules.armour.face_damage_mult["front"]))


## A tank 0 shell (the tank's own gun) fired by hand at the front of [param objective] from 25 m west / east; returns the `shell_hit` data.
func _tank_shell_hit(m: Match, objective: String, from: Vector2) -> Dictionary:
	var shell := ShellState.make(0, from, 1.0, Vector2(1, 0), m.defs[0].gun.shell_speed_mps)
	shell.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(shell)
	for e in _run(m, 6):
		if e.type == &"shell_hit" and int(e.data["unit"]) == _p(m, objective).id:
			return e.data
	return {}


func test_tank_damage_mult_scales_a_tank_shell_only() -> void:
	var m := _match()
	var base := m.defs[0].gun.base_damage("ap")
	var q := _p(m, "pillbox_depot_e")   # team 1, (130, -35), mult 0.5
	var d := _tank_shell_hit(m, "pillbox_depot_e", Vector2(105, -35))
	assert_false(d.is_empty())
	assert_eq(d["result"], "pen")
	assert_eq(int(d["damage"]), _expected_front(m, base, 0.5), "a tank shell does half")
	assert_eq(q.hp, q.max_hp - int(d["damage"]))
	# a structure without the key takes the full damage
	var b := _p(m, "bunker_hq_e_n")
	var d2 := _tank_shell_hit(m, "bunker_hq_e_n", Vector2(222, -27))
	assert_false(d2.is_empty())
	assert_eq(int(d2["damage"]), _expected_front(m, base, 1.0), "no tank_damage_mult: full damage")
	assert_eq(b.hp, b.max_hp - int(d2["damage"]))
	# the shell of a wave vehicle / unit (owner -1) is not scaled
	var shooter := EconomyTestUtil.add_unit(m, "sdkfz251_22", 0, Vector2(0, 0))
	shooter.reload_left_s = 1.0e9
	var gun: GunDef = shooter.def.gun
	var s := ShellState.make(-1, Vector2(105, -35), 1.0, Vector2(1, 0), 450.0)
	s.owner_unit = shooter.id
	s.owner_team = 0
	s.gun = gun
	s.ammo = "ap"
	s.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(s)
	var unit_hit: Dictionary = {}
	for e in _run(m, 6):
		if e.type == &"shell_hit" and int(e.data["unit"]) == q.id:
			unit_hit = e.data
	assert_false(unit_hit.is_empty())
	assert_eq(int(unit_hit["damage"]), roundi(gun.base_damage("ap") * float(m.rules.armour.face_damage_mult["front"])),
			"a unit's shell on the same structure: full damage")


func test_tank_damage_mult_applies_to_howitzer_splash() -> void:
	var dmg: Array[int] = []
	for db in [_plain, _db]:
		var m := EconomyTestUtil.new_match(db, [[0, "brummbaer"], [1, "m4_75"]])
		m.state.match_rules.waves_on = false
		SimTestUtil.place(m, 0, Vector2(0, -140), 0.0)
		SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
		var gun: GunDef = TankDef.compose(db, "brummbaer", {}, m.rules, 1.0, {}, null, true).gun
		assert_gt(gun.splash_radius_m, 0.0)
		var s := ShellState.make(0, Vector2(130.0 - 3.0 - 2.0, -35.0), 0.01, Vector2(0, -1), 0.001, 0.0, 20.0)   # 2 m west of pillbox_depot_e's walls
		s.gun = gun
		s.ammo = gun.default_ammo
		s.id = m.state.next_shell_id
		m.state.next_shell_id += 1
		m.state.shells.append(s)
		var got := -1
		for e in _run(m, 60):
			if e.type == &"splash_hit" and int(e.data["unit"]) == _p(m, "pillbox_depot_e").id:
				got = int(e.data["damage"])
		dmg.append(got)
	assert_gt(dmg[0], 0, "the splash reaches the pillbox")
	assert_gt(dmg[1], 0)
	assert_lt(dmg[1], dmg[0])
	assert_lte(absi(dmg[1] * 2 - dmg[0]), 1, "half the splash damage (rounding)")


func test_shot_preview_mirrors_tank_damage_mult_and_bots_ignore_it() -> void:
	var m := _match()
	var tank := m.state.tanks[0]
	var q := _p(m, "pillbox_depot_e")
	var b := _p(m, "bunker_hq_e_n")
	var pq := ShotPreview._unit_result(q, "structure", "front", 0.0, "structure", 30.0, tank, m.rules)
	assert_eq(int(pq["damage"]), _expected_front(m, tank.def.gun.base_damage("ap"), 0.5), "the readout predicts the halved damage")
	var pb := ShotPreview._unit_result(b, "structure", "front", 0.0, "structure", 30.0, tank, m.rules)
	assert_eq(int(pb["damage"]), _expected_front(m, tank.def.gun.base_damage("ap"), 1.0))
	var shell := _tank_shell_hit(m, "pillbox_depot_e", Vector2(105, -35))
	assert_eq(int(pq["damage"]), int(shell["damage"]), "prediction = the real hit")
	# a wave vehicle in the preview is not scaled (the key is for structures)
	var u := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(40, 0))
	var pu := ShotPreview._unit_result(u, "unit", "front", 0.0, "hull", 30.0, tank, m.rules)
	assert_eq(int(pu["damage"]), roundi(tank.def.gun.base_damage("ap") * float(m.rules.armour.face_damage_mult["front"])))
	# the bots' "does one hit hurt" test compares without the mult (else they would stop firing at a halved structure)
	var setup := MatchSeats.make_setup(_db, "lanes_01", 3, ["germany", "allies"], {1: "m4_75"})
	var mm := Match.new(_db, setup, 1, false)
	var bot := MatchBot.new(_db, mm, 1, "normal")
	var me := mm.state.tanks[1]
	var pill := mm.state.structure_of_obstacle("pillbox_depot_w")
	var full := roundi(me.def.gun.base_damage("ap") * 1.0)   # armour 60: a 75 mm pens, face mult 1.0 for the square front
	assert_eq(int(bot.unit_gun.structure_hit_damage(me, pill, 40.0, mm.rules)), full, "structure_hit_damage has no tank_damage_mult")
	assert_true(bot.unit_gun.hurts(me, pill, 40.0, mm.rules))


# --- validator ---------------------------------------------------------------------------------------------------------------

func _errors_of(file: String, edit: Callable) -> String:
	var r := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void: edit.call(files[file]))
	return " | ".join(r["errors"] as PackedStringArray)


func test_validator_accepts_the_new_unit_keys() -> void:
	var r := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		_edit_pillbox(files, true)
		files["units/hq.json"]["scaling"] = {"step_s": 60, "max_steps": 2, "hp_pct": 10})
	assert_eq(r["errors"], PackedStringArray(), "pcts are optional, an hq may scale its hp only")


func test_validator_refuses_bad_scaling_and_tank_damage_mult() -> void:
	var good := {"step_s": 300, "max_steps": 4, "hp_pct": 15, "damage_pct": 10, "pen_pct": 0}
	var cases: Dictionary = {
		"step_s 0": ["units/pillbox.json", "scaling", good.merged({"step_s": 0}, true), "step_s"],
		"max_steps 0": ["units/pillbox.json", "scaling", good.merged({"max_steps": 0}, true), "max_steps"],
		"max_steps 1.5": ["units/pillbox.json", "scaling", good.merged({"max_steps": 1.5}, true), "max_steps"],
		"a negative hp_pct": ["units/pillbox.json", "scaling", good.merged({"hp_pct": -1}, true), "hp_pct"],
		"a negative pen_pct": ["units/pillbox.json", "scaling", good.merged({"pen_pct": -5}, true), "pen_pct"],
		"scaling on a vehicle": ["units/m3_halftrack.json", "scaling", good, "scaling"],
		"damage_pct without a weapon": ["units/hq.json", "scaling", good.merged({"damage_pct": 10}, true), "damage_pct"],
		"tank_damage_mult 0": ["units/pillbox.json", "tank_damage_mult", 0.0, "tank_damage_mult"],
		"tank_damage_mult 1.5": ["units/pillbox.json", "tank_damage_mult", 1.5, "tank_damage_mult"],
		"tank_damage_mult on a vehicle": ["units/m3_halftrack.json", "tank_damage_mult", 0.5, "tank_damage_mult"],
	}
	for what: String in cases:
		var c: Array = cases[what]
		var errs := _errors_of(c[0], func(d: Dictionary) -> void: d[c[1]] = c[2])
		assert_true(errs.contains(str(c[3])), "%s: expected an error naming %s, got '%s'" % [what, c[3], errs])
	assert_eq(_errors_of("units/pillbox.json", func(d: Dictionary) -> void: d["tank_damage_mult"] = 1.0), "", "exactly 1 is allowed")

extends GutTest
## The heal point (ADR 0055; sim/units/match_world.gd, depots.gd, world/map_def.gd, abilities.gd `_heal`, ai/match_bot.gd, data validator): a
## team-owned `repair` objective is that team's fountain centre (its own `radius_m`, `fountain.*` rate and delay, own living HQ unit only);
## a neutral `repair` objective stays a yard. lanes_01 (HQs at (+-260, 0)) with a heal point of team 0 at (-285, 0) r 12 (25 m behind its HQ,
## the HQ ring no longer heals) and one neutral yard at (0, -100) r 10 (0.02 of max hp per second).

const PACING: Dictionary = {
	"respawn_growth": {"after_s": 120, "per_min_s": 1.5, "max_add_s": 25},
	"super_waves": {"lane_reach_m": 40, "add": [{"slot": "halftrack", "count": 1}, {"slot": "at_halftrack", "count": 1}],
			"hp_mult": 1.5, "damage_mult": 1.5},
	"fountain": {"radius_m": 30, "heal_per_s": 0.08, "combat_delay_s": 3},
}
const HEAL_W := Vector2(-285, 0)
const HEAL_R := 12.0

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.edited_db(func(files: Dictionary) -> void:
		var objs: Array = files["maps/lanes_01.json"]["objectives"]
		objs.append({"id": "heal_w", "kind": "repair", "team": 0, "pos": [HEAL_W.x, HEAL_W.y], "radius_m": HEAL_R, "label": "Heal point"})
		objs.append({"id": "yard_c", "kind": "repair", "team": null, "pos": [0, -100], "radius_m": 10, "label": "Yard", "heal_frac_s": 0.02}))


func after_all() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


# --- helpers ---------------------------------------------------------------------------------------------------------

func _rules_dict() -> Dictionary:
	var d: Dictionary = (_db.rules("match") as Dictionary).duplicate(true)
	for k: String in PACING:
		d[k] = (PACING[k] as Dictionary).duplicate(true)
	return d


## A 1v1 match on the edited lanes_01 (fixed pacing block), structures quiet, both tanks parked far from every ring.
func _match(db: DataDB = null, seed: int = 1) -> Match:
	var s := MatchSetup.new()
	s.map_id = "lanes_01"
	s.start = "hq"
	s.match_rules = true
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	var m := Match.new(db if db != null else _db, s, seed)
	assert_eq(m.errors, PackedStringArray(), "match setup")
	m.state.match_rules = MatchRules.from_dict(_rules_dict(), 30)
	for u in m.state.units:
		u.reload_left_s = 1.0e9
	SimTestUtil.place(m, 0, Vector2(0, -140), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
	return m


func _hurt(m: Match, idx: int, pos: Vector2) -> TankState:
	SimTestUtil.place(m, idx, pos, 90.0)
	var t := m.state.tanks[idx]
	t.hp = 300
	return t


func _run(m: Match, ticks: int) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for i in ticks:
		out.append_array(m.step({}))
	return out


# --- setup -----------------------------------------------------------------------------------------------------------

func test_the_fountain_centre_is_the_heal_point_else_the_hq() -> void:
	var m := _match()
	assert_eq(Depots.fountain_centre(m.state, 0), HEAL_W, "team 0 has a heal point")
	assert_true(Depots.fountain_is_heal_point(m.state, 0))
	assert_eq(Depots.fountain_radius(m.state, 0), HEAL_R, "its own radius, not fountain.radius_m")
	assert_eq(Depots.fountain_centre(m.state, 1), Vector2(260, 0), "team 1 has none: the HQ point as before")
	assert_false(Depots.fountain_is_heal_point(m.state, 1))
	assert_eq(Depots.fountain_radius(m.state, 1), 30.0, "fountain.radius_m")


func test_repair_objectives_are_the_neutral_yards_only() -> void:
	var m := _match()
	var yards := m.state.map.repair_objectives()
	assert_eq(yards.size(), 1)
	assert_eq(yards[0].id, "yard_c")
	assert_eq(m.state.map.objectives_of_kind(&"repair").size(), 2, "the file has both")


# --- the rule --------------------------------------------------------------------------------------------------------

func test_the_heal_point_heals_the_owner_at_the_fountain_rate() -> void:
	var m := _match()
	var t := _hurt(m, 0, HEAL_W + Vector2(5, 0))
	var events := _run(m, 60)   # 2 s
	assert_almost_eq(float(t.hp), 300.0 + 0.08 * float(t.max_hp) * 2.0, 1.5, "heal_per_s x max hp x 2 s")
	var heals := SimTestUtil.of_type(events, &"tank_healed")
	assert_gte(heals.size(), 1)
	assert_eq(heals[0].data["source"], "fountain")


func test_the_heal_point_radius_is_its_own_and_the_border_counts() -> void:
	var m := _match()
	var outside := _hurt(m, 0, HEAL_W + Vector2(20, 0))   # inside fountain.radius_m 30, outside the heal point's 12
	_run(m, 60)
	assert_eq(outside.hp, 300, "outside the heal point ring: nothing")
	var edge := _hurt(m, 0, HEAL_W + Vector2(HEAL_R, 0))
	_run(m, 60)
	assert_gt(edge.hp, 300, "exactly on the radius counts")


func test_the_hq_ring_no_longer_heals_when_the_team_has_a_heal_point() -> void:
	var m := _match()
	var t := _hurt(m, 0, Vector2(-260, 0))   # on the HQ point
	_run(m, 60)
	assert_eq(t.hp, 300, "no heal at the HQ of a team with a heal point")
	assert_eq(Depots.fountain_rate(m.state, t), 0.0)
	var other := _hurt(m, 1, Vector2(260, 0))   # team 1 has no heal point: its HQ ring heals as before
	_run(m, 60)
	assert_gt(other.hp, 300)


func test_the_heal_point_waits_for_the_combat_delay() -> void:
	var m := _match()
	var t := _hurt(m, 0, HEAL_W)
	t.last_combat_tick = m.state.tick
	_run(m, 60)   # 2 s of the 3 s delay
	assert_eq(t.hp, 300, "inside the combat delay: nothing")
	_run(m, 60)
	assert_gt(t.hp, 300, "healing again once combat_delay_s has passed")


func test_the_heal_point_heals_no_enemy() -> void:
	var m := _match()
	var enemy := _hurt(m, 1, HEAL_W)
	_run(m, 60)
	assert_eq(enemy.hp, 300, "an enemy tank gets nothing from the other team's heal point")


func test_the_heal_point_stops_with_the_own_hq() -> void:
	var m := _match()
	var t := _hurt(m, 0, HEAL_W)
	m.state.hq_of(0).alive = false
	assert_eq(Depots.fountain_rate(m.state, t), 0.0, "own HQ dead: no heal")
	assert_false(Depots.fountain_centre(m.state, 0).is_finite())
	_run(m, 60)
	assert_eq(t.hp, 300)


func test_a_neutral_yard_still_heals_any_team_at_its_own_rate() -> void:
	var m := _match()
	var a := _hurt(m, 0, Vector2(0, -100))
	var b := _hurt(m, 1, Vector2(2, -100))
	_run(m, 60)
	assert_almost_eq(float(a.hp), 300.0 + 0.02 * float(a.max_hp) * 2.0, 1.5, "yard rate x 2 s")
	assert_almost_eq(float(b.hp), 300.0 + 0.02 * float(b.max_hp) * 2.0, 1.5, "the other team too")
	assert_eq(SimTestUtil.of_type(_run(m, 30), &"tank_healed")[0].data["source"], "repair_yard")


func test_a_heal_point_alone_is_no_yard_and_heals_no_enemy() -> void:
	var db := EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void:
		var objs: Array = files["maps/lanes_01.json"]["objectives"]
		objs.append({"id": "heal_w", "kind": "repair", "team": 0, "pos": [-285, 0], "radius_m": 12, "label": "Heal point"}))
	var m := _match(db)
	assert_eq(m.state.map.repair_objectives().size(), 0, "no yard on this map")
	# a tank of the other team standing in the heal point gets nothing (no yard rate for a team-owned repair objective)
	var enemy := _hurt(m, 1, HEAL_W)
	_run(m, 60)
	assert_eq(enemy.hp, 300)


func test_a_map_without_a_heal_point_heals_at_the_hq_as_before() -> void:
	var m := EconomyTestUtil.new_match(EconomyTestUtil.load_db())
	m.state.match_rules.fountain_radius_m = 30.0
	m.state.match_rules.fountain_heal_per_s = 0.08
	m.state.match_rules.fountain_combat_delay_ticks = 90
	assert_false(Depots.fountain_is_heal_point(m.state, 0))
	assert_eq(Depots.fountain_centre(m.state, 0), Vector2(-260, 0))
	assert_eq(Depots.fountain_radius(m.state, 0), 30.0)
	var t := m.state.tanks[0]
	SimTestUtil.place(m, 0, Vector2(-250, 5), 90.0)
	t.hp = 300
	for i in 60:
		m.step({})
	assert_gt(t.hp, 300)


# --- determinism -----------------------------------------------------------------------------------------------------

func _bot_run(seed: int) -> Array:
	var m := _match(null, seed)
	var b := MatchBot.new(_db, m, 0, "normal")
	b._was_dead = false
	b._visit_on = false
	m.state.depot("depot_w").owner = 1
	SimTestUtil.place(m, 0, Vector2(-150, 12), 270.0)
	m.state.tanks[0].hp = int(0.3 * float(m.state.tanks[0].max_hp))
	var log := ""
	for i in 900:
		for e in m.step({0: b.command_for_tick(m)}):
			log += "%d %s %s\n" % [e.tick, str(e.type), str(e.data)]
	return [m.state_hash(), log]


func test_the_heal_point_run_is_deterministic() -> void:
	var a := _bot_run(7)
	var b := _bot_run(7)
	assert_eq(a[0], b[0], "same seed + commands: same hash")
	assert_eq(a[1], b[1], "and the same event log")


# --- bots ------------------------------------------------------------------------------------------------------------

func _recall_bot() -> Array:
	var m := _match()
	var b := MatchBot.new(_db, m, 0, "normal")
	b._was_dead = false
	b._visit_on = false
	m.state.depot("depot_w").owner = 1   # no depot to heal at
	var t := m.state.tanks[0]
	SimTestUtil.place(m, 0, Vector2(-150, 12), 270.0)
	t.hp = int(0.3 * float(t.max_hp))
	return [m, b, t]


func test_a_hurt_bot_recalls_to_the_heal_point_and_heals_there() -> void:
	var r := _recall_bot()
	var m: Match = r[0]
	var b: MatchBot = r[1]
	var t: TankState = r[2]
	var recalled := false
	var healing := false
	var inside_when_healing := true
	for i in 2500:
		m.step({0: b.command_for_tick(m)})
		recalled = recalled or b.mode == MatchBot.RECALL
		if b.mode == MatchBot.HEAL and Depots.fountain_rate(m.state, t) > 0.0:
			healing = true
		if b.mode == MatchBot.HEAL and t.pos.distance_to(HEAL_W) > HEAL_R:
			inside_when_healing = false
		if recalled and not b.recalling():
			break
	assert_true(recalled, "it drove back")
	assert_true(healing, "and held inside the heal point ring while it healed")
	assert_true(inside_when_healing, "HEAL mode only inside the ring")
	assert_false(b.recalling(), "the recall ended")
	assert_gte(float(t.hp) / float(t.max_hp), 0.85, "only after the heal fraction")
	assert_eq(b._recall_block_until, -1, "no recall lockout after a heal")


## B273: hit again and again in the ring, the bot gives the recall up after `heal_combat_s` of being blocked, does not recall for
## `heal_combat_block_s` and recalls again once that has passed. Returns `{first_blocked, gave_up, block_until, recalled_again, hp0, bot, tank}`
## (ticks, -1 = never). The tank is hit every tick until the give-up, then put out of the ring (hurt, no heal).
func _combat_run(m: Match, b: MatchBot, t: TankState) -> Dictionary:
	var mb: Dictionary = (_db.ai("match") as Dictionary)["brain"]
	var combat_ticks := roundi(float(mb["heal_combat_s"]) * 30.0)
	var block_ticks := roundi(float(mb["heal_combat_block_s"]) * 30.0)
	var out := {"first_blocked": -1, "gave_up": -1, "block_until": -1, "recalled_again": -1, "hp0": t.hp, "bot": b, "tank": t,
			"combat_ticks": combat_ticks, "block_ticks": block_ticks}
	for i in 60 + combat_ticks + block_ticks + 180:
		var tick := m.state.tick
		if int(out["gave_up"]) < 0:
			t.last_combat_tick = tick   # an enemy keeps hitting it
		m.step({0: b.command_for_tick(m)})
		if int(out["first_blocked"]) < 0 and b._heal_blocked_since >= 0:
			out["first_blocked"] = b._heal_blocked_since
		if int(out["gave_up"]) < 0 and b._recall_block_until >= 0:
			out["gave_up"] = tick
			out["block_until"] = b._recall_block_until
			out["hp_at_give_up"] = t.hp
			SimTestUtil.place(m, 0, Vector2(-150, 12), 270.0)   # the fight leads it out of the ring: no heal, still hurt
		elif int(out["gave_up"]) >= 0 and int(out["recalled_again"]) < 0 and b.recalling():
			out["recalled_again"] = tick
	return out


func _assert_b273(r: Dictionary) -> void:
	var b: MatchBot = r["bot"]
	assert_gte(int(r["first_blocked"]), 0, "it held in the ring and was blocked by combat")
	assert_gt(int(r["gave_up"]), 0, "it gave the recall up")
	assert_gte(int(r["gave_up"]) - int(r["first_blocked"]), int(r["combat_ticks"]), "not before heal_combat_s of blocked healing")
	assert_eq(int(r["block_until"]), int(r["gave_up"]) + int(r["block_ticks"]), "no recall for heal_combat_block_s after the give-up")
	assert_gte(int(r["recalled_again"]), int(r["block_until"]), "it recalls again only after the block")
	assert_gt(int(r["recalled_again"]), 0, "and it does recall again (still hurt)")
	assert_eq(int(r["hp_at_give_up"]), int(r["hp0"]), "it was never healed (always in combat until the give-up)")
	assert_true(b.recalling(), "and is still recalling at the end")


func test_a_bot_hit_in_the_heal_ring_gives_the_recall_up() -> void:
	var r := _recall_bot()
	var m: Match = r[0]
	SimTestUtil.place(m, 0, HEAL_W, 270.0)
	_assert_b273(_combat_run(m, r[1], r[2]))


## The same at the HQ ring of a map without a heal point (live lanes_01).
func test_a_bot_hit_in_the_hq_ring_gives_the_recall_up() -> void:
	var live := EconomyTestUtil.load_db()
	var m := _match(live)
	assert_false(Depots.fountain_is_heal_point(m.state, 0))
	var b := MatchBot.new(live, m, 0, "normal")
	b._was_dead = false
	b._visit_on = false
	m.state.depot("depot_w").owner = 1
	var t := m.state.tanks[0]
	t.hp = int(0.3 * float(t.max_hp))
	t.econ.gold = 0   # nothing to buy: no repair kit that would heal it
	SimTestUtil.place(m, 0, Vector2(-250, 5), 270.0)
	_assert_b273(_combat_run(m, b, t))


## A pending shop visit does not stop a heal point heal: heal first (heal point 54 m from the HQ, out of the 40 m shop radius), then
## the visit goes on as a trip to the HQ.
func test_a_bot_with_a_pending_shop_visit_heals_first_then_trips_to_the_hq() -> void:
	var far := EconomyTestUtil.edited_db(func(files: Dictionary) -> void:
		var objs: Array = files["maps/lanes_01.json"]["objectives"]
		objs.append({"id": "heal_w", "kind": "repair", "team": 0, "pos": [-290, 45], "radius_m": 12, "label": "Heal point"}))
	var m := _match(far)
	var b := MatchBot.new(far, m, 0, "normal")
	b._was_dead = false
	b._visit_on = true   # a shop visit is pending (spawn / planned purchase)
	m.state.depot("depot_w").owner = 1
	var t := m.state.tanks[0]
	t.hp = int(0.3 * float(t.max_hp))
	SimTestUtil.place(m, 0, Vector2(-290, 45), 270.0)
	assert_false(Shop.in_range(m.state, t), "the heal point is outside the shop radius")
	var healed_first := false
	var trip_hp := -1.0
	var visit_during_heal := true
	for i in 1500:
		m.step({0: b.command_for_tick(m)})
		if b.mode == MatchBot.HEAL:
			healed_first = true
			visit_during_heal = visit_during_heal and b._visit_on
		if b.mode == MatchBot.TRIP and trip_hp < 0.0:
			trip_hp = float(t.hp) / float(t.max_hp)
			break
	assert_true(healed_first, "it held and healed in the heal ring")
	assert_true(visit_during_heal, "the pending visit stayed pending while it healed")
	assert_gte(trip_hp, 0.85, "the trip to the HQ started only after the heal fraction")


func test_a_bot_not_in_combat_in_the_ring_does_not_give_up() -> void:
	var r := _recall_bot()
	var m: Match = r[0]
	var b: MatchBot = r[1]
	var t: TankState = r[2]
	SimTestUtil.place(m, 0, HEAL_W, 270.0)
	for i in 120:
		m.step({0: b.command_for_tick(m)})
	assert_true(b.recalling() or float(t.hp) / float(t.max_hp) >= 0.85)
	assert_eq(b._recall_block_until, -1)


# --- validator -------------------------------------------------------------------------------------------------------

func test_the_validator_rejects_a_heal_rate_on_a_team_owned_repair_objective() -> void:
	var r := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		var objs: Array = files["maps/lanes_01.json"]["objectives"]
		objs.append({"id": "heal_w", "kind": "repair", "team": 0, "pos": [-285, 0], "radius_m": 12, "label": "Heal point", "heal_frac_s": 0.02}))
	assert_true(_has(r["errors"], "heal_frac_s"), str(r["errors"]))


func test_the_validator_rejects_two_heal_points_for_one_team() -> void:
	var r := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		var objs: Array = files["maps/lanes_01.json"]["objectives"]
		objs.append({"id": "heal_a", "kind": "repair", "team": 0, "pos": [-285, 0], "radius_m": 12, "label": "Heal point"})
		objs.append({"id": "heal_b", "kind": "repair", "team": 0, "pos": [-285, 20], "radius_m": 12, "label": "Heal point"}))
	assert_true(_has(r["errors"], "already has a heal point"), str(r["errors"]))


func test_the_validator_accepts_one_heal_point_per_team() -> void:
	var r := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		var objs: Array = files["maps/lanes_01.json"]["objectives"]
		objs.append({"id": "heal_a", "kind": "repair", "team": 0, "pos": [-285, 0], "radius_m": 12, "label": "Heal point"})
		objs.append({"id": "heal_b", "kind": "repair", "team": 1, "pos": [285, 0], "radius_m": 12, "label": "Heal point"}))
	assert_eq(r["errors"], PackedStringArray(), "valid")


func _has(errors: PackedStringArray, needle: String) -> bool:
	for e in errors:
		if e.contains(needle):
			return true
	return false

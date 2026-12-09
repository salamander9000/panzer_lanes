extends GutTest
## The view half of the match core (game/): HUD text helpers, the start panel's Mode, the unit view pool, structure looks, the respawn of a
## tank view, and the events of units that used to index `tanks[-1]`. The rules are tested in tests/sim/test_match_core.gd.

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func _match(seats: int = 1, seed: int = 1) -> Match:
	var s := MatchSetup.new()
	s.map_id = "lanes_01"
	s.start = "hq"
	s.match_rules = true
	s.add_seat(0, "pz4g")
	if seats > 1:
		s.add_seat(1, "m4_75")
	var m := Match.new(_db, s, seed)
	assert_eq(m.errors, PackedStringArray())
	return m


func _run(m: Match, ticks: int) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for i in ticks:
		out.append_array(m.step({}))
	return out


func _fresh_duel() -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	return duel


## Starts a match (or a duel) through the start panel: the map and the Mode chosen there, then Start.
func _start_via_panel(duel: Node, map_id: String, mode: String, opponent: String = "none") -> void:
	var panel: StartPanel = duel._start_panel
	var maps: Array[Dictionary] = duel._maps
	for i in maps.size():
		if maps[i]["id"] == map_id:
			panel._map.select(i)
			panel._map.item_selected.emit(i)
	panel._mode.select(1 if mode == "match" else 0)
	panel._mode.item_selected.emit(panel._mode.selected)
	duel._on_start_requested("pz4g", "m4_75", "hq" if mode == "match" else "headon", opponent)


# --- pure helpers ---------------------------------------------------------------------------------------------------

func test_clock_and_countdown_text() -> void:
	assert_eq(MatchHud.clock_text(0, 30.0), "0:00")
	assert_eq(MatchHud.clock_text(29, 30.0), "0:00", "floored")
	assert_eq(MatchHud.clock_text(30 * 65, 30.0), "1:05")
	assert_eq(MatchHud.clock_text(30 * 600 + 15, 30.0), "10:00")
	assert_eq(MatchHud.clock_text(-5, 30.0), "0:00", "never negative")
	assert_eq(MatchHud.seconds_until(100, 40, 30.0), 2, "60 ticks = 2 s")
	assert_eq(MatchHud.seconds_until(101, 40, 30.0), 3, "rounded up: the countdown never shows 0 before it happens")
	assert_eq(MatchHud.seconds_until(40, 100, 30.0), 0, "past: 0")
	assert_eq(MatchHud.respawn_text("Respawn in %d s", 8), "Respawn in 8 s")
	assert_eq(MatchHud.depot_label("depot_w"), "W")
	assert_eq(MatchHud.depot_label("hill"), "HILL")


func test_next_wave_tick_follows_the_sim_wave_rule() -> void:
	var m := _match()
	var st := m.state
	var first := st.match_rules.first_wave_ticks
	assert_eq(MatchHud.next_wave_tick(st, 0), first, "before the first wave")
	_run(m, first + 1)   # the wave of tick `first` has spawned
	assert_eq(st.next_wave[0], 1)
	assert_eq(MatchHud.next_wave_tick(st, 0), first + st.match_rules.wave_interval_ticks)
	st.hq_of(0).alive = false
	assert_eq(MatchHud.next_wave_tick(st, 0), -1, "no HQ, no waves")
	var duel_state := Match.new(_db, MatchSetup.new(), 1)   # not a match: no countdown (errors are fine here)
	assert_eq(MatchHud.next_wave_tick(duel_state.state, 0), -1)


func test_map_supports_match_only_with_lanes_hqs_and_depots() -> void:
	assert_true(MapMath.supports_match(_db.map("lanes_01")))
	assert_true(MapMath.supports_match(_db.map("front_01")))
	assert_false(MapMath.supports_match(_db.map("duel_arena")), "no lanes, no HQ")
	assert_false(MapMath.supports_match({"lanes": [{}], "objectives": [{"kind": "hq", "team": 0}, {"kind": "depot", "team": 0}]}), "one HQ only")
	assert_false(MapMath.supports_match({"lanes": [{}], "objectives": [{"kind": "hq", "team": 0}, {"kind": "hq", "team": 1}]}), "no depot")


# --- start panel and duel setup ---------------------------------------------------------------------------------------

func test_start_panel_offers_match_only_for_a_map_that_runs_it() -> void:
	var panel: StartPanel = autofree(StartPanel.new())
	var maps := MapMath.map_choices(_db.view("duel"), "lanes_01", "hq")
	panel.setup(_db, PackedStringArray(["hq"]), "pz4g", "m4_75", "hq", "none", _db.view("hud")["menu"], null, {}, maps, "lanes_01", "match")
	add_child(panel)
	assert_true(panel.map_supports_match("lanes_01"))
	assert_false(panel.map_supports_match("duel_arena"))
	assert_eq(panel.selected_mode(), "match", "the default mode is selected on a map that runs it")
	var map_idx := -1
	for i in maps.size():
		if maps[i]["id"] == "duel_arena":
			map_idx = i
	assert_gt(map_idx, -1)
	var map_button: OptionButton = panel._map
	map_button.select(map_idx)
	map_button.item_selected.emit(map_idx)
	assert_eq(panel.selected_mode(), "duel", "a map without lanes falls back to Duel")
	assert_false((panel._mode as OptionButton).is_item_disabled(1), "Match stays offered: choosing it moves to a map that hosts it")
	assert_false(panel._start.disabled, "the Start option is free again")


func test_mode_match_builds_a_match_setup() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	duel._match_mode = true
	duel._map_id = "lanes_01"
	var setup: MatchSetup = duel._make_setup()
	assert_true(setup.match_rules, "match mode switches the sim's match rules on")
	assert_eq(setup.start, "hq", "a match starts at the HQs (duel.json match_start)")
	duel._match_mode = false
	assert_false((duel._make_setup() as MatchSetup).match_rules, "duel mode: untouched")


func test_cli_mode_match_starts_a_match_and_start_panel_choice_is_used() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	_start_via_panel(duel, "lanes_01", "match", "still")
	assert_true(duel._match_mode)
	assert_true(duel._match.state.match_mode, "the panel's Mode: Match started a match")
	assert_not_null(duel._units, "the unit views exist in a match")
	assert_true(duel._match_hud.visible)
	assert_true(duel._match.errors.is_empty())
	_start_via_panel(duel, "duel_arena", "duel", "still")
	assert_false(duel._match.state.match_mode, "Duel mode: no match rules")
	assert_null(duel._units)
	assert_false(duel._match_hud.visible)


# --- unit views -------------------------------------------------------------------------------------------------------

func test_unit_views_follow_the_units_and_hide_unseen_enemies() -> void:
	var m := _match(2)
	var sight := SightView.new(0, 0)
	var views: UnitViews = autofree(UnitViews.new())
	add_child(views)
	views.setup(m, _db.view("models"), _db.view("world")["tank"], 0, sight)
	sight.refresh(m.state)
	views.update(0.0, 0.0)
	assert_eq(views.count(), 0, "no wave yet")
	_run(m, m.state.match_rules.first_wave_ticks + 5 * 30)   # the wave spawned, the first vehicles are released
	sight.refresh(m.state)
	views.update(0.5, 0.0)
	var active: Array[UnitState] = []
	for u in m.state.units:
		if not u.is_structure() and u.released:
			active.append(u)
	assert_gt(active.size(), 2, "released wave vehicles")
	assert_eq(views.count(), active.size(), "one view per released vehicle")
	var friendly := 0
	for u in active:
		var v := views.view_of(u.id)
		assert_not_null(v)
		# a unit with a `models.json` entry draws its glb; the ADR 0063 stand-ins have none yet and draw a def-sized box
		assert_eq(v.has_model, (_db.view("models")["units"] as Dictionary).has(u.def_id), "%s: its glb exactly when models.json lists it" % u.def_id)
		assert_eq(v.hull_root.position, ViewUtil.v3(u.prev_pos.lerp(u.pos, 0.5)), "interpolated position")
		if u.team == 0:
			friendly += 1
			assert_true(v.visible, "an own vehicle is always drawn")
		else:
			assert_eq(v.visible, sight.seen_units.has(u.id), "an enemy only while seen")
	assert_gt(friendly, 0)
	# a dead unit shows its wreck; one that is gone loses its view
	var victim := active[0]
	victim.alive = false
	views.update(1.0, 0.0)
	assert_true(views.view_of(victim.id)._dead, "destroyed: wreck look")
	m.state.units.erase(victim)
	views.update(1.0, 0.0)
	assert_null(views.view_of(victim.id), "unit_removed: the view is freed")
	assert_eq(views.count(), active.size() - 1)


func test_unit_without_a_model_is_a_box_of_its_size() -> void:
	var m := _match()
	_run(m, m.state.match_rules.first_wave_ticks + 60)
	var u: UnitState = null
	for c in m.state.units:
		if not c.is_structure() and c.released:
			u = c
	assert_not_null(u)
	var models := (_db.view("models") as Dictionary).duplicate(true)
	(models["units"] as Dictionary).erase(u.def_id)
	var v: UnitView = autofree(UnitView.new())
	add_child(v)
	v.setup(u, models, _db.view("world")["tank"], true)
	assert_false(v.has_model)
	var box := v.hull_root.get_child(0) as MeshInstance3D
	assert_eq((box.mesh as BoxMesh).size, Vector3(u.def.width_m, u.def.height_m, u.def.length_m), "def size")
	v.update(u, 0.0)
	u.alive = false
	v.update(u, 0.0)
	assert_true(v._dead)


# --- structures --------------------------------------------------------------------------------------------------------

func test_structures_get_a_destroyed_look_and_a_team_colour() -> void:
	var map := MapDef.from_dict("lanes_01", _db.map("lanes_01"), SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	var wv: WorldView = autofree(WorldView.new())
	add_child(wv)
	wv.build(map, _db.view("world"))
	var mv := wv.map_view
	assert_not_null(mv.structure_node("bunker_hq_w_n"), "the placed glb is registered by obstacle id")
	assert_not_null(mv.structure_node("hq_w"), "the HQ prism is its own mesh")
	assert_null(mv.structure_node("nonsense"))
	var red := Color(1, 0, 0)
	var depot := mv.structure_node("bld_depot_w")
	assert_not_null(depot, "the depot prop is a structure node too")
	assert_true(mv.set_depot_team("depot_w", red), "B113: a depot that changes hands tints its prop's team marker")
	var dm := depot.find_child("TeamMarker", true, false) as MeshInstance3D
	assert_eq((dm.get_surface_override_material(0) as ShaderMaterial).get_shader_parameter("albedo_tint"), red)
	assert_false(mv.set_depot_team("nonsense", red))
	assert_false(mv.mark_destroyed("nonsense"))
	var bunker := mv.structure_node("bunker_hq_w_n")
	assert_true(bunker.find_child("Body", true, false).visible)
	assert_false(bunker.find_child("Wreck", true, false).visible)
	assert_true(mv.mark_destroyed("bunker_hq_w_n"))
	assert_false(bunker.find_child("Body", true, false).visible, "intact parts hidden")
	assert_true(bunker.find_child("Wreck", true, false).visible, "the wreck mesh shown")
	var hq := mv.structure_node("hq_w")
	assert_true(hq.find_child("Body", true, false).visible)
	assert_false(hq.find_child("Wreck", true, false).visible)
	assert_true(mv.mark_destroyed("hq_w"))
	assert_false(hq.find_child("Body", true, false).visible, "the HQ falls: its intact parts go")
	assert_false(hq.find_child("TeamMarker", true, false).visible)
	assert_true(hq.find_child("Wreck", true, false).visible, "and the collapsed wreck shows")
	assert_true(mv.set_structure_team("pillbox_depot_w", red))
	var marker := mv.structure_node("pillbox_depot_w").find_child("TeamMarker", true, false) as MeshInstance3D
	assert_eq((marker.get_surface_override_material(0) as BaseMaterial3D).albedo_color, red)
	assert_true(mv.objectives.set_depot("depot_w", red, Color.WHITE, 0.5), "a depot ring takes the owner's colour")
	assert_true(mv.objectives.set_depot("pillbox_depot_w", red, red, 0.0), "a bunker / pillbox ring follows its team too")
	assert_false(mv.objectives.set_depot("hq_w", red, Color.WHITE, 0.5), "only depots and bunkers")


# --- tank view respawn ---------------------------------------------------------------------------------------------------

func test_respawned_tank_view_leaves_its_wreck_standing() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	_start_via_panel(duel, "lanes_01", "match", "none")
	var st: MatchState = duel._match.state
	var t := st.tanks[0]
	var view: TankView = duel._views[0]
	var old_root := view.hull_root
	t.hp = 0
	t.alive = false   # killed by hand: what the sim does on a lethal hit
	t.respawn_tick = st.tick + 1
	view.update(t, 1.0)   # the frame that draws the wreck
	var death_pos := t.pos
	duel._match.step({})
	assert_false(t.alive, "not yet")
	var events: Array[SimEvent] = duel._match.step({})
	var respawned := false
	for e in events:
		respawned = respawned or e.type == &"respawn"
	assert_true(respawned, "the sim stood the tank up")
	assert_true(t.alive)
	duel._on_tank_respawn(0)
	assert_eq((duel._parked[0] as Array).size(), 1, "the wreck frame is kept")
	assert_eq((duel._parked[0] as Array)[0], old_root)
	assert_eq(old_root.get_parent(), duel._wrecks_root, "standing in the world, no longer part of the tank view")
	assert_ne(view.hull_root, old_root)
	assert_eq(view.hull_root.get_parent(), view, "a fresh hull frame for the live tank")
	assert_true(view.visible)
	assert_eq(duel._forward.get_parent(), view.hull_root, "the forward marker moved to the new frame")
	view.update(t, 1.0)
	assert_eq(old_root.position, ViewUtil.v3(death_pos), "the wreck stays at the place of death")
	duel._on_wreck_expired(0)
	await get_tree().process_frame
	assert_true((duel._parked[0] as Array).is_empty(), "the oldest wreck expires first")
	assert_false(is_instance_valid(old_root) and old_root.is_inside_tree(), "and is gone")
	assert_false(view.expired, "the live tank is not touched")


func test_detach_wreck_is_null_for_a_live_tank_or_an_expired_wreck() -> void:
	var m := _match()
	var tv: TankView = autofree(TankView.new())
	add_child(tv)
	var t := m.state.tanks[0]
	tv.setup(t.def, _db.view("world")["tank"], t.def.side, true, 75.0, _db.view("models"))
	assert_null(tv.detach_wreck(), "alive")
	t.alive = false
	tv.update(t, 1.0)
	tv.expired = true
	assert_null(tv.detach_wreck(), "wreck already gone")


# --- unit events in the HUD and effects (the -1 owner / target hazards) ---------------------------------------------------------

func test_unit_events_do_not_index_tanks_with_minus_one() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	_start_via_panel(duel, "lanes_01", "match", "still")
	var st: MatchState = duel._match.state
	duel._step_once()
	var u: UnitState = st.units[0]
	var at := SimEvent.vec(Vector2(1, 2))
	var hit_tank := SimEvent.new(st.tick, &"shell_hit", {"shell": 900, "owner": -1, "owner_unit": u.id, "target": 1, "part": "hull", "face": "front",
		"result": "chip", "damage": 0, "point": at, "hit_height": 1.0, "pen": 10.0, "effective_mm": 50.0, "impact_deg": 5.0,
		"theta_deg": 5.0, "distance": 30.0, "r": 0.5, "over": 0, "over_obstacle": "", "ammo": "ap", "hp": 100})
	var hit_unit := SimEvent.new(st.tick, &"shell_hit", {"shell": 901, "owner": 0, "target": -1, "unit": u.id, "part": "structure", "face": "front",
		"result": "pen", "damage": 50, "point": at, "hit_height": 1.0, "pen": 100.0, "effective_mm": 50.0, "impact_deg": 5.0,
		"theta_deg": 5.0, "distance": 30.0, "r": 0.5, "over": 0, "over_obstacle": "", "ammo": "ap", "hp": 650})
	var unit_hits_tank_far := SimEvent.new(st.tick, &"shell_expired", {"shell": 902, "owner": -1, "reason": "ground", "obstacle": "", "point": at,
		"hit_height": 0.0, "over": 0, "over_obstacle": ""})
	var killed := SimEvent.new(st.tick, &"tank_destroyed", {"tank": 1, "by": -1, "by_unit": u.id, "point": at})
	var evs: Array[SimEvent] = [hit_tank, hit_unit, unit_hits_tank_far, killed]
	duel._fx.on_step(evs)
	duel._hud.on_step(evs)
	assert_eq(duel._hud.end_state, Hud.End.NONE, "in match mode a death is no LOST / WON")
	var ended: Array[SimEvent] = [SimEvent.new(st.tick, &"match_ended", {"winner": 0, "reason": "hq_destroyed"})]
	duel._hud.on_step(ended)
	assert_eq(duel._hud.end_state, Hud.End.WON, "winner = the player's team")
	assert_eq(duel._hud.end_banner_text(), "YOU WIN")
	var lost: Array[SimEvent] = [SimEvent.new(st.tick, &"match_ended", {"winner": 1, "reason": "hq_destroyed"})]
	duel._hud.on_step(lost)
	assert_eq(duel._hud.end_banner_text(), "YOU LOSE")
	var draw: Array[SimEvent] = [SimEvent.new(st.tick, &"match_ended", {"winner": -1, "draw": true, "reason": "draw"})]
	duel._hud.on_step(draw)
	assert_eq(duel._hud.end_banner_text(), "DRAW")

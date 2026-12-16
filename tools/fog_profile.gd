extends SceneTree
## Profile of the fog's mask updates on a real bot match (task island-town-crushing, perf blocker): steps a 3v3 lanes_03 match with waves and the match bots, then runs the
## [FogView] for N frames (fog update every frame as the game does, sim at 30 Hz) and prints the cost per phase ([member FogView.phase_us]) and per frame.
##   godot --headless --path . --script res://tools/fog_profile.gd -- [--map=lanes_03] [--ff=2700] [--frames=300] [--seed=1] [--no-fog-tree]
## Not a rendering test: viewports are stubbed headless, so the Polygon2D / viewport costs are the node side only (the GPU side of the mask is a few draw calls).

func _initialize() -> void:
	var map_id := "lanes_03"
	var ff := 2700
	var frames := 300
	var seed_value := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			map_id = a.substr(6)
		elif a.begins_with("--ff="):
			ff = int(a.substr(5))
		elif a.begins_with("--frames="):
			frames = int(a.substr(9))
		elif a.begins_with("--seed="):
			seed_value = int(a.substr(7))
	var db := DataDB.new()
	db.load_dir("res://data")
	var setup := MatchSeats.make_setup(db, map_id, 3, ["germany", "allies"])
	var m := Match.new(db, setup, seed_value)
	var brains: Array[MatchBot] = []
	for seat in m.state.tanks.size():
		brains.append(MatchBot.new(db, m, seat, "normal"))
	var step := func() -> void:
		var cmds: Dictionary = {}
		for b in brains:
			cmds[b.seat_id] = b.command_for_tick(m)
		m.step(cmds)
	for i in ff:
		step.call()
	print("fog_profile: %s, tick %d, %d tanks, %d units, %d obstacles" % [map_id, m.state.tick, m.state.tanks.size(), m.state.units.size(), m.state.map.obstacles.size()])
	var fog := FogView.new()
	root.add_child(fog)
	fog.setup(m, 0, db.view("fog"), 1)
	fog.refresh(true)
	var first := fog.last_update_ms
	for k in fog.phase_us:
		fog.phase_us[k] = 0
	fog.updates = 0
	fog.shapes_cast = 0
	var t_total := 0
	var worst := 0
	for f in frames:
		if f % 2 == 0:
			step.call()
		var t0 := Time.get_ticks_usec()
		fog.update(1.0 / 60.0)
		var dt := Time.get_ticks_usec() - t0
		t_total += dt
		worst = maxi(worst, dt)
	print("first full refresh %.1f ms; %d frames: fog.update mean %.2f ms, worst %.1f ms; %d mask updates, %d shapes cast" % [first, frames, float(t_total) / 1000.0 / float(frames),
		float(worst) / 1000.0, fog.updates, fog.shapes_cast])
	var per_upd := maxf(float(fog.updates), 1.0)
	for k in fog.phase_us:
		print("  %-10s %8.2f ms per mask update, %6.2f ms per frame" % [k, float(fog.phase_us[k]) / 1000.0 / per_upd, float(fog.phase_us[k]) / 1000.0 / float(frames)])
	print("  lit blockers now: %d" % fog._lit.size())
	quit()

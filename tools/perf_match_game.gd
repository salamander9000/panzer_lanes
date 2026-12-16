extends Node
## Desktop half of tools/perf_match.sh (`--desktop`): runs the real duel scene (game/duel/duel.tscn) as a child in match mode, seat 0 driven by a
## match bot (`--perf-autoplay`), and measures every frame on the real GPU. The scene is the game: this node only sets [member Duel.perf_probe]
## (the duel calls `frame_begin / mark / frame_end` around the sim steps and the render; the same object is the `profiler` of the match and
## the bots, so `m.*`, `b.*`, `d.*` marks arrive here too), reads Godot's performance monitors and prints a table per sim minute.
##
## Options (user args after `--`, built by tools/perf_match.sh from its own options): `--minutes=N` (sim minutes, default 15) `--warmup=S`
## (seconds ignored at the start: shader / resource first-use stalls, default 3) `--max-wall=M` (stop after M real minutes, default 2 x N + 3)
## `--no-vsync` (V-Sync off and Engine.max_fps 0) `--endless` (skirmish: the kill target is put out of reach, so the match runs all `--minutes`) `--csv=PATH` `--screenshot` (PNG of the last frame next to the CSV) `--label=TEXT`.
## `--ab` (A/B switches while the match runs): every `--ab-s=10` seconds the state steps through 0 all on, 1 HUD off (the whole `_ui` layer hidden
## and its processing disabled), 2 fog off (`FogView` stops updating and its quad is hidden), 3 both off; the table at the end compares the
## means per state (what the HUD / the fog cost the frame as a whole, including the GPU and the canvas work no mark covers).
## `--draw-prof`: times every CanvasItem's `_draw` (the `draw` signal fires right before it, so a node is charged from its signal to the next node's;
## the last one up to frame_pre_draw) and prints the biggest per node at the end (mean ms per frame and per call).
## Mark name prefixes: `s.` the duel's step_once parts, `r.` the duel's `_render` parts, `m.` Match.step phases, `b.` / `d.` bot parts.
## A frame (`dt` = the real time from one process_frame to the next; Godot's own `delta` is smoothed / quantised to the refresh rate and not used) splits into: `duel` (the duel's `_process`: sim + render prep, marked), `nodes` (every other node's
## `_process` after it: HUD, minimap, ...; from the duel's end to RenderingServer.frame_pre_draw), `submit` (frame_pre_draw to frame_post_draw: the
## CPU side of drawing the 3D and canvas, includes waiting for the GPU when it is behind) and `wait` (the rest of the frame: V-Sync / present /
## the OS). `cpu` / `gpu` are the viewport's measured render times (RenderingServer), `draws` / `objects` / `prims` Godot's monitors. (Godot's
## TIME_PROCESS monitor is not used: it reads larger than the frame itself.)
## **Old builds without the duel's perf hooks** (before / after comparisons: a scratch export of an earlier commit with this tool copied in and
## `perf_probe` / `match_started` / `--perf-autoplay` added to its duel.gd): the tool notices that the duel has no `perf_probe` property and
## measures only the whole frame (dt, ticks per frame, draw submit, wait; no sim / render split, `duel` and `nodes` read 0).

const DUEL_SCENE := preload("res://game/duel/duel.tscn")
const COLS: Array[String] = ["dt", "ticks", "sim", "bots", "step", "onstep", "sight", "render", "duel", "nodes", "submit", "wait", "cpu", "gpu", "draws", "objects", "prims"]
const WORST_KEEP: int = 12
const SLOW_MS: float = 25.0

var _duel: Node = null
var _minutes: float = 15.0
var _warmup_s: float = 3.0
var _max_wall_s: float = 0.0
var _no_vsync: bool = false
var _endless: bool = false
var _hooked: bool = true                     # the duel calls frame_begin / frame_end (false: old build, see the header)
var _last_tick_seen: int = 0
var _csv_path: String = ""
var _screenshot: bool = false
var _label: String = ""
var _tick_goal: int = 0
var _wall_start_us: int = 0
var _elapsed_s: float = 0.0
var _last_us: int = 0
var _frame: Dictionary = {}                 # phase -> microseconds of this frame
var _frame_delta: float = 0.0
var _frame_tick: int = 0
var _frame_begin_us: int = 0
var _frame_start_us: int = 0                # the process_frame signal of this frame (before every _process)
var _prev_frame_start_us: int = 0
var _pre_draw_us: int = 0
var _pending: Dictionary = {}               # the row of the frame the duel has finished, completed at frame_post_draw
var _pending_end_us: int = 0
var _pending_steps: int = 0
var _worst: Array[Dictionary] = []          # the slowest frames: {dt, tick, steps, top marks}
var _bucket: int = 0                        # current sim minute (0-based)
var _bucket_cols: Array[Dictionary] = []    # per minute: col -> PackedFloat64Array (one value per frame)
var _bucket_phase: Array[Dictionary] = []   # per minute: phase -> total microseconds
var _bucket_frames: Array[int] = []
var _warm_worst_ms: float = 0.0
var _vp: RID
var _done: bool = false
var _stop_reason: String = ""
var _first_tick_seen: int = -1
var _load_start: String = ""
var _ab: bool = false
var _draw_prof: bool = false
var _draw_us: Dictionary = {}              # node label -> microseconds of its `draw` signal to the next one (the node's own `_draw` and what follows it)
var _draw_calls: Dictionary = {}
var _draw_last: String = ""
var _draw_last_us: int = 0
var _draw_frames: int = 0
var _ab_s: float = 10.0
var _ab_state: int = 0
var _ab_rows: Array[Dictionary] = [{}, {}, {}, {}]   # state -> col -> Array of floats
var _ready_us: int = 0                      # this node's _ready (just before the duel scene is built)
var _first_frame_seen: bool = false
var _brk_at: float = -1.0                   # --break-at=S: S s after the start, N standing trees near the player's tank break at once (--break-n=N), through the sim's debug break + the live view handler (animated)
var _brk_n: int = 30
var _brk_done: bool = false
var _brk_trace: Array = []                  # [seconds, frame ms]


func _break_probe() -> void:
	if _brk_at < 0.0 or _prev_frame_start_us == 0:
		return
	var t := float(_frame_start_us - _wall_start_us) / 1.0e6
	_brk_trace.append([t, float(_frame_start_us - _prev_frame_start_us) / 1000.0])
	if not _brk_done and t >= _brk_at:
		_brk_done = true
		_brk_trace_at = t
		var m: Match = _duel.get("_match")
		var tank := m.state.tanks[0]
		var cands: Array = []
		for ob in m.state.map.obstacles:
			if ob.breakable_kind == &"tree" and not ob.broken:
				cands.append([ob.poly.centroid.distance_to(tank.pos), ob])
		cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var evs: Array = []
		for i in mini(_brk_n, cands.size()):
			evs.append_array(Scenery.debug_break(m.state, cands[i][1], 45.0))
		var t0 := Time.get_ticks_usec()
		for e: SimEvent in evs:
			_duel.call("_on_scenery_broken", e.data, true)
		print("PERF break: %d trees broken at %.1f s (nearest to the player's tank at %s; farthest %.0f m), handlers took %.1f ms" % [evs.size(), t, str(tank.pos), float(cands[mini(_brk_n, cands.size()) - 1][0]), float(Time.get_ticks_usec() - t0) / 1000.0])
	if _brk_done and t >= _brk_at + 6.0 and _brk_at >= 0.0:
		_brk_at = -1.0
		var pre: Array = []
		var post: Array = []
		var first: Array = []
		for r in _brk_trace:
			var rt := float(r[0])
			if rt >= _brk_trace_start() and rt < _brk_trace_break():
				pre.append(float(r[1]))
			elif rt >= _brk_trace_break() and rt < _brk_trace_break() + 1.0:
				first.append(float(r[1]))
			elif rt >= _brk_trace_break() + 1.0:
				post.append(float(r[1]))
		print("PERF break frames: before %s | first second %s | next 5 s %s" % [_summ(pre), _summ(first), _summ(post)])


func _brk_trace_break() -> float:
	return float(_brk_trace_at)


var _brk_trace_at: float = 0.0


func _brk_trace_start() -> float:
	return maxf(0.0, _brk_trace_at - 6.0)


func _summ(v: Array) -> String:
	if v.is_empty():
		return "-"
	v.sort()
	var sum := 0.0
	for x in v:
		sum += float(x)
	return "n %d mean %.1f p99 %.1f max %.1f ms" % [v.size(), sum / v.size(), float(v[mini(v.size() - 1, int(v.size() * 0.99))]), float(v[v.size() - 1])]


func _ready() -> void:
	_ready_us = Time.get_ticks_usec()
	var a := _args()
	_minutes = float(a.get("minutes", 15.0))
	_warmup_s = float(a.get("warmup", 3.0))
	_max_wall_s = float(a.get("max-wall", _minutes * 2.0 + 3.0)) * 60.0
	_no_vsync = a.has("no-vsync")
	_endless = a.has("endless")
	_csv_path = String(a.get("csv", ""))
	_screenshot = a.has("screenshot")
	_label = String(a.get("label", ""))
	_ab = a.has("ab")
	_draw_prof = a.has("draw-prof")
	_ab_s = float(a.get("ab-s", 10.0))
	_brk_at = float(a.get("break-at", -1.0))
	_brk_n = int(a.get("break-n", 30))
	_tick_goal = int(_minutes * 60.0 * 30.0)   # the sim runs at 30 Hz (data/rules/sim.json tick_hz)
	_duel = DUEL_SCENE.instantiate()
	_hooked = _duel.has_method("_pm")   # the duel's marker (an old build patched for --perf-autoplay has no frame hooks)
	_duel.set("perf_probe", self)
	add_child(_duel)   # its _ready autostarts the match from the command line
	if _no_vsync:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0   # the duel sets it from duel.json in its _ready: after that, ours wins
	_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	get_tree().process_frame.connect(func() -> void:
		_prev_frame_start_us = _frame_start_us
		_frame_start_us = Time.get_ticks_usec()
		_break_probe())
	RenderingServer.frame_pre_draw.connect(func() -> void:
		_pre_draw_us = Time.get_ticks_usec()
		_draw_close())
	RenderingServer.frame_post_draw.connect(_on_post_draw)
	_wall_start_us = Time.get_ticks_usec()
	_load_start = _loadavg()
	print("PERF setup: window %s, GPU '%s', %s, vsync mode %d (0 off, 1 on, 2 adaptive, 3 mailbox), Engine.max_fps %d, display %s, refresh %.1f Hz, %s sim minutes, warm-up %.0f s" % [
			get_window().size, RenderingServer.get_video_adapter_name(), "%s / %s" % [RenderingServer.get_current_rendering_method(),
			RenderingServer.get_current_rendering_driver_name()], DisplayServer.window_get_vsync_mode(), Engine.max_fps,
			DisplayServer.get_name(), DisplayServer.screen_get_refresh_rate(), str(_minutes), _warmup_s])


## `PERF load:` (map load, look task B336): ms from this node's `_ready` (the duel scene is built and the map drawn inside it) to the first drawn
## frame, ms since the process started, where the terrain's splat came from (`baked` / `runtime`) and how long it took. (The video memory is printed at the end: the monitor reads 0 on the first frame.)
func _print_load(post_us: int) -> void:
	var tv: Node = _duel.find_child("TerrainView", true, false)
	var splat_txt := "no terrain view"
	if tv is TerrainView:
		splat_txt = "splat %s %.0f ms (%d x %d px)" % [(tv as TerrainView).splat_source, (tv as TerrainView).build_ms, (tv as TerrainView).splat.size.x,
			(tv as TerrainView).splat.size.y]
	print("PERF load: first frame %.0f ms after the duel was added (%.0f ms after process start); %s" % [
			float(post_us - _ready_us) / 1000.0, float(Time.get_ticks_msec()), splat_txt])


## "1.2 3.4 5.6" (1 / 5 / 15 min load average of the machine).
static func _loadavg() -> String:
	var f := FileAccess.open("/proc/loadavg", FileAccess.READ)
	if f == null:
		return "?"
	return " ".join(f.get_line().split(" ").slice(0, 3))


func _args() -> Dictionary:
	var out: Dictionary = {}
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--"):
			continue
		var kv := arg.substr(2).split("=", true, 1)
		out[kv[0]] = kv[1] if kv.size() > 1 else "1"
	return out


# --- the hooks the duel calls ----------------------------------------------------------------------------------------------

## The match is built (before `--ff`): `--endless` puts the skirmish kill target out of reach (a measurement option; no rule changes).
func match_started(m: Match) -> void:
	if _endless:
		m.state.kill_target = 1000000


## Start of the duel's `_process` of a frame: [param delta] the frame time, [param tick] the sim tick.
func frame_begin(delta: float, tick: int) -> void:
	_frame.clear()
	_frame_delta = delta
	_frame_tick = tick
	_last_us = Time.get_ticks_usec()
	_frame_begin_us = _last_us
	if _first_tick_seen < 0:
		_first_tick_seen = tick


## Credits the time since the previous mark to [param phase] (also called by the match and the bots as their `profiler`).
func mark(phase: StringName) -> void:
	var now := Time.get_ticks_usec()
	var dt := now - _last_us
	_last_us = now
	if _frame.has(phase):
		_frame[phase] += dt
	else:
		_frame[phase] = dt


## End of the duel's `_process` ([param steps] = sim ticks run in this frame): the row is completed at frame_post_draw ([method _on_post_draw]).
func frame_end(steps: int) -> void:
	_pending_end_us = Time.get_ticks_usec()
	_pending_steps = steps
	_pending = {"tick": _frame_tick, "dt_s": _frame_delta, "duel_us": _pending_end_us - _frame_begin_us, "frame_start": _frame_start_us, "true_dt_us": _frame_start_us - _prev_frame_start_us,
		"marks": _frame.duplicate()}


## RenderingServer.frame_post_draw: the frame the duel has just run is complete (draw submitted): file it under its sim minute.
func _on_post_draw() -> void:
	if _done:
		return
	var post_us := Time.get_ticks_usec()
	if not _first_frame_seen:
		_first_frame_seen = true
		_print_load(post_us)
	if not _hooked:   # old build: no duel hooks, the frame is what the process_frame / pre_draw / post_draw signals show
		var dm: Variant = _duel.get("_match")
		if dm == null:
			return
		var tick_now: int = (dm as Match).state.tick
		_pending_steps = tick_now - _last_tick_seen
		_last_tick_seen = tick_now
		_pending_end_us = _pre_draw_us
		_pending = {"tick": tick_now, "dt_s": 0.0, "duel_us": 0, "frame_start": _frame_start_us, "true_dt_us": _frame_start_us - _prev_frame_start_us, "marks": {}}
	if _done or _pending.is_empty():
		return
	var pend := _pending
	_pending = {}
	var delta_s: float = float(pend["true_dt_us"]) / 1.0e6   # the real frame time: Godot's `delta` is smoothed to refresh multiples (frame_delta_smoothing)
	var tick: int = pend["tick"]
	_elapsed_s = float(post_us - _wall_start_us) / 1.0e6
	if _elapsed_s < _warmup_s or int(pend["frame_start"]) - int(pend["true_dt_us"]) <= 0:
		_warm_worst_ms = maxf(_warm_worst_ms, minf(delta_s, 10.0) * 1000.0)
		return
	var minute := maxi(tick, 0) / 1800
	while _bucket_cols.size() <= minute:
		var fresh: Dictionary = {}
		for c in COLS:
			fresh[c] = []   # Array of floats: a reference (a Packed array in a Dictionary would be copied on every append)
		_bucket_cols.append(fresh)
		_bucket_phase.append({})
		_bucket_frames.append(0)
	var sim_us := 0.0
	var bots_us := 0.0
	var step_us := 0.0
	var onstep_us := 0.0
	var sight_us := 0.0
	var render_us := 0.0
	var marks: Dictionary = pend["marks"]
	var totals: Dictionary = _bucket_phase[minute]
	for k: StringName in marks:
		var us: int = marks[k]
		totals[k] = int(totals.get(k, 0)) + us
		var name := String(k)
		if name.begins_with("m."):
			step_us += us
			sim_us += us
		elif name.begins_with("b.") or name.begins_with("d.") or name == "s.cmds_tail":
			bots_us += us
			sim_us += us
		elif name == "s.sight_refresh":
			sight_us += us
			sim_us += us
		elif name.begins_with("s.") and name != "s.accum":
			onstep_us += us   # event loop, fx / audio / hud / unit views on_step
			sim_us += us
		elif name.begins_with("r."):
			render_us += us
	if _ab:
		_ab_step()
	if _draw_prof:
		_draw_frames += 1
		if _draw_frames % 30 == 1:
			_draw_scan(get_tree().root)
	var dt_ms := delta_s * 1000.0
	var duel_ms := float(pend["duel_us"]) / 1000.0
	var submit_ms := float(post_us - _pre_draw_us) / 1000.0
	var frame_busy_ms := float(post_us - int(pend["frame_start"])) / 1000.0
	var row: Dictionary = {
		"dt": dt_ms, "ticks": float(_pending_steps), "sim": sim_us / 1000.0, "bots": bots_us / 1000.0, "step": step_us / 1000.0,
		"onstep": onstep_us / 1000.0, "sight": sight_us / 1000.0, "render": render_us / 1000.0, "duel": duel_ms,
		"nodes": maxf(float(_pre_draw_us - _pending_end_us) / 1000.0, 0.0), "submit": submit_ms, "wait": maxf(dt_ms - frame_busy_ms, 0.0),
		"cpu": RenderingServer.viewport_get_measured_render_time_cpu(_vp), "gpu": RenderingServer.viewport_get_measured_render_time_gpu(_vp),
		"draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "objects": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"prims": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
	}
	var cols: Dictionary = _bucket_cols[minute]
	for c in COLS:
		(cols[c] as Array).append(float(row[c]))
	if _ab:
		var st: Dictionary = _ab_rows[_ab_state]
		for c in COLS:
			if not st.has(c):
				st[c] = []
			(st[c] as Array).append(float(row[c]))
	_bucket_frames[minute] += 1
	_note_worst(dt_ms, tick, _pending_steps, marks, row)
	var duel_match: Variant = _duel.get("_match")
	var over: bool = duel_match != null and (duel_match as Match).state.winner >= 0
	if tick >= _tick_goal:
		_stop_reason = "reached %s sim minutes" % str(_minutes)
	elif over:
		_stop_reason = "match ended (winner %d) at tick %d" % [(duel_match as Match).state.winner, tick]
	elif float(Time.get_ticks_usec() - _wall_start_us) / 1.0e6 > _max_wall_s:
		_stop_reason = "wall-clock limit (%.0f min), sim at tick %d" % [_max_wall_s / 60.0, tick]
	if _stop_reason != "":
		_done = true
		_finish()


## Connects the `draw` signal of every CanvasItem under [param n] not yet watched.
func _draw_scan(n: Node) -> void:
	if n is CanvasItem and not n.has_meta(&"perf_draw"):
		n.set_meta(&"perf_draw", true)
		var label := "%s (%s)" % [String(n.get_path()).trim_prefix("/root/").right(60), (n.get_script() as Script).resource_path.get_file() if n.get_script() != null else n.get_class()]
		(n as CanvasItem).draw.connect(_draw_open.bind(label))
	for c in n.get_children():
		_draw_scan(c)


func _draw_open(label: String) -> void:
	var now := Time.get_ticks_usec()
	_draw_close(now)
	_draw_last = label
	_draw_last_us = now


func _draw_close(now: int = -1) -> void:
	if _draw_last == "":
		return
	if now < 0:
		now = Time.get_ticks_usec()
	_draw_us[_draw_last] = int(_draw_us.get(_draw_last, 0)) + now - _draw_last_us
	_draw_calls[_draw_last] = int(_draw_calls.get(_draw_last, 0)) + 1
	_draw_last = ""


## `--ab`: sets the A/B state from the wall clock (see the header).
func _ab_step() -> void:
	var want := int(_elapsed_s / _ab_s) % 4
	if want == _ab_state:
		return
	_ab_state = want
	var ui: Variant = _duel.get("_ui")
	if ui != null:
		(ui as CanvasLayer).visible = want == 0 or want == 2
		(ui as CanvasLayer).process_mode = Node.PROCESS_MODE_INHERIT if want == 0 or want == 2 else Node.PROCESS_MODE_DISABLED
	var fog: Variant = _duel.get("_fog")
	if fog != null:
		var off := want >= 2
		fog.set("_active", not off)
		var quad: Variant = fog.get("_quad")
		if quad != null:
			(quad as Node3D).visible = not off


## Keeps the [constant WORST_KEEP] slowest frames with their three longest marks.
func _note_worst(dt_ms: float, tick: int, steps: int, marks: Dictionary, row: Dictionary) -> void:
	if _worst.size() >= WORST_KEEP and dt_ms <= float(_worst[_worst.size() - 1]["dt"]):
		return
	var names: Array = marks.keys()
	names.sort_custom(func(x: StringName, y: StringName) -> bool: return int(marks[x]) > int(marks[y]))
	var top := PackedStringArray()
	for k in mini(3, names.size()):
		top.append("%s %.1f" % [names[k], float(int(marks[names[k]])) / 1000.0])
	_worst.append({"dt": dt_ms, "tick": tick, "steps": steps, "duel": float(row["duel"]), "nodes": float(row["nodes"]), "submit": float(row["submit"]),
			"wait": float(row["wait"]), "top": ", ".join(top)})
	_worst.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["dt"]) > float(y["dt"]))
	if _worst.size() > WORST_KEEP:
		_worst.resize(WORST_KEEP)


# --- report ------------------------------------------------------------------------------------------------------------------

func _finish() -> void:
	var wall_s := float(Time.get_ticks_usec() - _wall_start_us) / 1.0e6
	var n_frames := 0
	for f in _bucket_frames:
		n_frames += f
	print("   load average at start %s, at end %s (other agents' tests share the 4 cores: noisy)" % [_load_start, _loadavg()])
	print("== perf_match --desktop %s: stop: %s; %.0f s wall, %d frames counted, worst frame in the first %.0f s: %.1f ms" % [_label, _stop_reason, wall_s, n_frames,
			_warmup_s, _warm_worst_ms])
	print("   video mem at the end %.0f MB (textures %.0f, buffers %.0f)" % [Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0])
	var fog_node: Variant = _duel.get("_fog")
	if fog_node != null and fog_node.get("phase_us") is Dictionary:   # the fog's own phase timing (FogView.phase_us): where its mask updates spend their time
		var upd := maxi(int(fog_node.get("updates")), 1)
		var parts: PackedStringArray = []
		for k: String in (fog_node.get("phase_us") as Dictionary):
			parts.append("%s %.2f" % [k, float((fog_node.get("phase_us") as Dictionary)[k]) / 1000.0 / float(upd)])
		print("   fog: %d mask updates, %d shapes cast, ms per update: %s" % [upd, int(fog_node.get("shapes_cast")), ", ".join(parts)])
	var duel_match: Variant = _duel.get("_match")
	if duel_match != null:
		var m := duel_match as Match
		print("   state hash %d (seed %d, %d tanks, tick %d)" % [m.state_hash(), m.seed_value, m.state.tanks.size(), m.state.tick])
	print("   fps = frames / time, low1 = 1 / p99 frame time; ticks = sim ticks per frame; ms columns = mean per frame (sim = bots + step + views + sight + events)")
	print("   min frames  fps  low1 p99ms maxms | ticks(max) | sim(max)  bots  step views sight | render  duel nodes submit wait | cpu   gpu | draws objs")
	for i in _bucket_cols.size():
		if _bucket_frames[i] < 2:
			continue
		var c: Dictionary = _bucket_cols[i]
		var dt := PackedFloat64Array(c["dt"] as Array)
		var sorted := dt.duplicate()
		sorted.sort()
		var total_ms := _sum(dt)
		var p99 := float(sorted[mini(int(float(sorted.size()) * 0.99), sorted.size() - 1)])
		print("   %3d %6d %5.1f %5.1f %5.1f %5.1f | %4.2f (%d) | %5.2f (%5.1f) %5.2f %5.2f %5.2f %5.2f | %5.2f %5.2f %5.2f %5.2f %5.2f | %5.2f %5.2f | %5.0f %5.0f" % [
				i + 1, _bucket_frames[i], 1000.0 * float(dt.size()) / total_ms, 1000.0 / p99, p99, float(sorted[sorted.size() - 1]),
				_mean(c["ticks"]), int(_max(c["ticks"])), _mean(c["sim"]), _max(c["sim"]), _mean(c["bots"]), _mean(c["step"]), _mean(c["onstep"]),
				_mean(c["sight"]), _mean(c["render"]), _mean(c["duel"]), _mean(c["nodes"]), _mean(c["submit"]), _mean(c["wait"]), _mean(c["cpu"]), _mean(c["gpu"]), _mean(c["draws"]), _mean(c["objects"])])
	if _ab:
		print("-- A/B switches (every %.0f s: 0 all on, 1 HUD off, 2 fog off, 3 both off); mean ms per frame in each state" % _ab_s)
		print("   state          frames    fps | duel  nodes submit  wait | render sim | cpu   gpu")
		for k in 4:
			var st: Dictionary = _ab_rows[k]
			if not st.has("dt"):
				continue
			var dts: Array = st["dt"]
			print("   %-14s %6d %6.1f | %5.2f %5.2f %5.2f %5.2f | %5.2f %5.2f | %5.2f %5.2f" % [["all on", "HUD off", "fog off", "HUD+fog off"][k], dts.size(),
					1000.0 * float(dts.size()) / _sum(dts), _mean(st["duel"]), _mean(st["nodes"]), _mean(st["submit"]), _mean(st["wait"]),
					_mean(st["render"]), _mean(st["sim"]), _mean(st["cpu"]), _mean(st["gpu"])])
	print("-- frames slower than %.0f ms per sim minute (60 fps needs 16.7; vsync on a 60 Hz display shows 16.7 / 33.3 / 50 ...): share, and what they were made of (mean ms)" % SLOW_MS)
	print("   min  share  count | ticks | sim(bots/step)   render | nodes submit  wait")
	for i in _bucket_cols.size():
		if _bucket_frames[i] < 2:
			continue
		var c: Dictionary = _bucket_cols[i]
		var idx: Array[int] = []
		for k in (c["dt"] as Array).size():
			if float((c["dt"] as Array)[k]) > SLOW_MS:
				idx.append(k)
		if idx.is_empty():
			print("   %3d  none" % (i + 1))
			continue
		var sums: Dictionary = {}
		for col in ["ticks", "sim", "bots", "step", "render", "nodes", "submit", "wait"]:
			var v := 0.0
			for k in idx:
				v += float((c[col] as Array)[k])
			sums[col] = v / float(idx.size())
		print("   %3d  %4.1f%%  %5d | %4.2f  | %5.1f (%4.1f/%4.1f) %6.1f | %5.1f %6.1f %5.1f" % [i + 1, 100.0 * float(idx.size()) / float(_bucket_frames[i]), idx.size(),
				sums["ticks"], sums["sim"], sums["bots"], sums["step"], sums["render"], sums["nodes"], sums["submit"], sums["wait"]])
	print("-- slowest frames (ms): dt = duel + nodes + submit + wait; the three longest marks inside the duel's _process")
	for w in _worst:
		print("   dt %6.1f  tick %5d steps %d | duel %5.1f nodes %5.1f submit %5.1f wait %5.1f | %s" % [w["dt"], w["tick"], w["steps"], w["duel"], w["nodes"],
				w["submit"], w["wait"], w["top"]])
	_print_phases()
	if _draw_prof:
		var names: Array = _draw_us.keys()
		names.sort_custom(func(x: String, y: String) -> bool: return int(_draw_us[x]) > int(_draw_us[y]))
		print("-- _draw per canvas item (draw signal to the next one): mean ms per frame over %d frames, calls, ms per call" % _draw_frames)
		for k in mini(30, names.size()):
			var us := float(int(_draw_us[names[k]]))
			var calls := int(_draw_calls[names[k]])
			print("   %7.3f ms/frame  %6d calls %7.3f ms/call  %s" % [us / 1000.0 / float(maxi(_draw_frames, 1)), calls, us / 1000.0 / float(maxi(calls, 1)), names[k]])
	if _csv_path == "":
		_csv_path = "res://out/perf/desktop_%dm%s.csv" % [int(_minutes), "_novsync" if _no_vsync else ""]
	_write_csv(_csv_path)
	if _screenshot:
		var img := get_viewport().get_texture().get_image()
		if img != null:
			img.save_png(_csv_path.get_basename() + ".png")
	get_tree().quit(0)


## Per-phase mean ms per frame in each sim minute that has frames (a column per minute: 1, then every 5th and the last), biggest first.
func _print_phases() -> void:
	var all: Dictionary = {}
	for b in _bucket_phase:
		for k: StringName in b:
			all[k] = int(all.get(k, 0)) + int(b[k])
	var names: Array = all.keys()
	names.sort_custom(func(x: StringName, y: StringName) -> bool: return int(all[x]) > int(all[y]))
	var shown: Array[int] = []
	for i in _bucket_cols.size():
		if _bucket_frames[i] >= 2 and (i == 0 or (i + 1) % 5 == 0 or i == _bucket_cols.size() - 1):
			shown.append(i)
	var head := PackedStringArray()
	for i in shown:
		head.append("min%-3d" % (i + 1))
	print("-- marks: mean ms per FRAME (not per tick) in the listed sim minutes; total over the run")
	print("   %-24s %9s | %s" % ["phase", "total ms", "  ".join(head)])
	for k: StringName in names:
		var cells := PackedStringArray()
		for i in shown:
			cells.append("%6.3f" % (float(int((_bucket_phase[i] as Dictionary).get(k, 0))) / 1000.0 / float(_bucket_frames[i])))
		print("   %-24s %9.0f | %s" % [k, float(all[k]) / 1000.0, "  ".join(cells)])


func _write_csv(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	if path.begins_with("res://out/") and not FileAccess.file_exists("res://out/.gdignore"):
		FileAccess.open("res://out/.gdignore", FileAccess.WRITE).close()   # Godot would import the CSVs of out/ as translations
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		printerr("cannot write %s" % path)
		return
	var names: Array = []
	var all: Dictionary = {}
	for b in _bucket_phase:
		for k: StringName in b:
			all[k] = true
	names = all.keys()
	names.sort()
	var head := PackedStringArray(["minute", "frames", "fps", "low1_fps", "p99_ms", "max_ms"])
	for c in COLS:
		head.append("mean_" + c)
		head.append("max_" + c)
	for k in names:
		head.append("ms_frame:" + String(k))
	f.store_line(",".join(head))
	for i in _bucket_cols.size():
		if _bucket_frames[i] < 2:
			continue
		var c: Dictionary = _bucket_cols[i]
		var dt := PackedFloat64Array(c["dt"] as Array)
		var sorted := dt.duplicate()
		sorted.sort()
		var p99 := float(sorted[mini(int(float(sorted.size()) * 0.99), sorted.size() - 1)])
		var cells := PackedStringArray([str(i + 1), str(_bucket_frames[i]), "%.2f" % (1000.0 * float(dt.size()) / _sum(dt)), "%.2f" % (1000.0 / p99),
				"%.2f" % p99, "%.2f" % float(sorted[sorted.size() - 1])])
		for col in COLS:
			cells.append("%.4f" % _mean(c[col]))
			cells.append("%.4f" % _max(c[col]))
		for k in names:
			cells.append("%.4f" % (float(int((_bucket_phase[i] as Dictionary).get(k, 0))) / 1000.0 / float(_bucket_frames[i])))
		f.store_line(",".join(cells))
	f.close()
	print("   csv: %s" % ProjectSettings.globalize_path(path))


static func _sum(a: Variant) -> float:
	var s := 0.0
	for v in a:
		s += v
	return s


static func _mean(a: Variant) -> float:
	return _sum(a) / float(maxi(int(a.size()), 1))


static func _max(a: Variant) -> float:
	var m := 0.0
	for v in a:
		m = maxf(m, v)
	return m

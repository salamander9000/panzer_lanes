class_name Hud
extends Control
## The duel HUD: the world-anchored things drawn in one pass (reticle with the predicted result and range, the reload ring around the
## reticle with the magazine as a number, hit markers at impact points (only damage you deal or take), edge arrows, the hit flash on the
## screen edge, the end banner) plus the regrouped HUD parts it owns and exposes (ADR 0044): the tank cluster ([TankCluster]: HP, Q / E,
## items, crew line, statuses), the one message slot ([MessageSlot], every toast goes there), the event feed ([EventFeed]: kills, with
## gold) and the Alt panel ([AltPanel]: hit log and crew skills); also the crew menu ([CrewMenu], C) and the blinded overlay
## ([BlindOverlay]); here: the BLINDED tag over a blinded enemy. The HP bars over the tanks and the Alt plates ([InfoPlatesLayer], ADR 0048;
## setting [method set_hp_bars]) and the threat cue ([ThreatCueLayer], around the own hull) are two more helper layers.
## Fair view (ADR 0016): bars, team markers and edge arrows only for enemies the team sees ([SightView]); team markers keep tanks
## readable when zoomed out; a hit on the own tank flashes the screen edge towards the shooter. An optional debug
## overlay shows what the bot is doing (F3). Reads sim state and events only. Sizes and colours: `data/view/hud.json`.

enum End { NONE, WON, LOST }

## [member _respawn_secs] while the own tank is spawn protected (B193): the slot's status line says "Spawn protected".
const PROTECTED_STATUS: int = -2

var end_state: End = End.NONE
## Match mode: the match ended without a winner (both HQs fell in the same tick); the banner says DRAW.
var match_draw: bool = false
## False while the start panel is up (nothing is drawn then).
var active: bool = false
## True while the start panel or the pause menu is open: the reticle and the end banner are not drawn (the system
## cursor is shown instead).
var menu_open: bool = false
## Bot debug overlay on / off (F3, off by default): a text line and a marker at the bot's aim point.
var bot_debug: bool = false
## The opponent's controller, set by the duel; null for a still target (the overlay then says "no bot").
var bot: BotController = null
## Match mode with bots: the [MatchBotController] of every bot seat by tank id (empty = none). The F3 overlay labels each bot tank with its
## role, lane and mode, and the name tags ([method name_tags]) are drawn over them.
var match_bots: Dictionary = {}
## True when the OS cursor is the dot image (`hud.json` `cursor.mode` = `custom_visible`): the HUD then skips its own dot.
var os_cursor_dot: bool = false
## True keeps the Alt plates on without the key (`--show-stats`, for screenshots).
var stats_forced: bool = false
## Screen position the HUD uses instead of the mouse for the cursor / reload ring (`Vector2.INF` = the real mouse): the duel
## sets it to the leashed aim cursor every frame ([AimLeash], ADR 0048) and to a fixed point for screenshots (`--aim-at`).
var cursor_override: Vector2 = Vector2.INF
## The "HP bars" setting (the pause menu, the saved user settings and `--hp-bars=` set it through [method set_hp_bars]): the fixed-size HP bar
## over every visible tank. Off, only the Alt plates show HP.
var hp_bars_on: bool = true
## The "Threat cue" setting (`hud.json` `threat_cue.default_on` at start, the pause menu and `--threat-cue=` set it).
var threat_cue_on: bool = true

var _cull: PreviewCull = null     # the obstacles near the shot preview's rays (a big map has hundreds)
## How many band quads the last aim-line draw filled (the band is drawn wherever the aim line is: ADR 0048 amendment 2026-12-03; 0 = no line).
var band_quads_drawn: int = 0
var _spread: Dictionary = {}       # the last SpreadPreview.sample of the frame ({} while there is no aim line)
var _spread_at_ms: int = 0         # ... and when (wall clock; view only)
var _spread_key: Array = []        # what _spread was sampled for: tick, aim point, turret, bloom
var _aim_rows: PackedStringArray = PackedStringArray()   # the readout rows at the reticle (pen, damage, bounce; "" = an empty slot); all "" = no target
var _aim_text_color: Color = Color.WHITE
var _off_bearing: bool = false     # B303: a ground-aimed gun (deployed) whose barrel does not point at the aim point yet: reticle and landing mark are grey
var _aim_key: Vector4i = Vector4i(-1, 0, 0, 0)   # what _aim_rows was built for (result index, percent, damage, bounce percent): rebuilt only on a change
var _aim_title: String = ""        # the structure the aim line ends on and its step ("Front pillbox II", ADR 0062): a small line above the rows; "" = none
var _aim_text_w: float = 0.0       # the width of the readout block (the worst-case row width while rows show, 0 = none): the range text sits right of it
var _rows_w: float = -1.0          # SpreadPreview.rows_width of the data (measured once, -1 = not yet)
var _range_m: int = -1             # the range shown at the reticle, rounded, and its text and width (rebuilt on a change)
var _range_text_size: int = 0         # the font size the cached range text width was measured at
var _range_text: String = ""
var _range_w: float = 0.0
var _respawn_secs: int = -1       # the respawn seconds the slot's status line shows (-1 = none, [constant PROTECTED_STATUS] = spawn protected)
var _shield_ring: PackedVector2Array = PackedVector2Array()   # B193: reused ring of a spawn protected tank
var _minimap_rect: Rect2 = Rect2()   # the minimap's box in canvas px (an edge arrow keeps off it)
var _drawn: Array[Rect2] = []      # the marker boxes placed this frame (a later marker stacks above an earlier one)
var _avoid: Array[Rect2] = []      # the boxes the hit markers keep off this frame
var _edge_labels: Dictionary = {}  # enemy id -> {m: int, text: String}: the edge arrow distance texts
var _clear_text: String = ""       # the second line "clear 80 %" while part of the cone is obstructed
var _cfg: Dictionary
var _tank_cfg: Dictionary
var _cursor_screen: Vector2 = Vector2.ZERO
var _reticle_screen: Vector2 = Vector2.ZERO
var _db: DataDB
var _match: Match
var _own_id: int = 0
var _cam: CameraRig
var _ctrl: PlayerController
var _views: Array[TankView] = []
var _sight: SightView = null
var _shell_dirs: Dictionary = {}   # shell id -> flight direction (sim plane), from shot_fired
var _hit_dirs: Array = []          # {dir: Vector2 (towards where the shell came from), ttl}
var _edge_flash: Dictionary = {}   # enemy tank id -> seconds of off-screen shot flash left
var _markers: Array = []
var _font: Font = ThemeDB.fallback_font
var _cluster: TankCluster = TankCluster.new()
var _slot: MessageSlot = MessageSlot.new()
var _feed: EventFeed = EventFeed.new()
var _alt: AltPanel = AltPanel.new()
## The crew menu (C, ADR 0048): the duel opens / closes it and asks [method CrewMenu.is_open] for the free mouse and the number keys.
var crew_menu: CrewMenu = CrewMenu.new()
var _blind: BlindOverlay = BlindOverlay.new()
var _pv_key: Array = []            # the inputs of the cached aim line answer (_draw_aim_line)
var _pv_seen: Array[int] = []
var _pv: Dictionary = {}
var _pv_pred: Dictionary = {}
var _team_view_cache: MatchState = null   # see _team_view
var _team_view_tick: int = -1
var _team_view_match: Match = null
var _team_view_team: int = -1
var _team_view_seen: Array[int] = []
var _plates: InfoPlatesLayer = InfoPlatesLayer.new()
var _threat: ThreatCueLayer = ThreatCueLayer.new()
var _aim_target: int = -1          # the intended target of the aim line of the last frame (-1 = none): the plates' aimed tank
var _aimed_kind: String = ""       # the enemy the aim line is on, as aimed_target_changed told it ("" = none)
var _aimed_id: int = -1
var _aimed_next_kind: String = ""  # ... the one this frame found (committed at the end of _draw)
var _aimed_next_id: int = -1
var _mag_key: int = -1             # the magazine text "7/10" and its width, rebuilt when the rounds left change
var _mag_text: String = ""
var _mag_w: float = 0.0

## An entry of the crew menu was clicked (0-based); the duel turns it into the pick command.
signal crew_card_clicked(index: int)
## An item slot of the tank cluster was clicked (0-based); the duel turns it into `queue_item`.
signal item_slot_clicked(slot: int)
## The enemy the aim line / reticle is on changed (ADR 0048, the red contour): [param kind] `tank`, `unit` (a wave vehicle) or `structure`
## (a bunker, pillbox or HQ; [param id] is then the structure's unit id, `state.unit(id).objective_id` its obstacle), `""` and -1 for none.
## Enemies only and only what the team sees: the same target the pen / damage prediction at the reticle uses.
signal aimed_target_changed(kind: String, id: int)


## [param tank_cfg] = `world.json` `tank` (hit heights); [param ability_keys] = `controls.json` `abilities.keys` (the key names on the
## ability tiles); [param item_keys] = `controls.json` `item_keys` (the keys on the item slots); [param crew_menu_key] / [param pick_keys] =
## `controls.json` `crew_menu_key` / `abilities.pick_keys` (the crew menu and the pending-picks marker).
func setup(db: DataDB, hud_cfg: Dictionary, tank_cfg: Dictionary, ability_keys: Dictionary = {"Q": "Q", "E": "E"},
		item_keys: Array = ["1", "2", "3", "4", "5", "6"], crew_menu_key: String = "C", pick_keys: Array = ["1", "2", "3"]) -> void:
	_db = db
	_cfg = hud_cfg
	_tank_cfg = tank_cfg
	threat_cue_on = bool((hud_cfg["threat_cue"] as Dictionary)["default_on"])
	HudSkin.shared().changed.connect(_on_skin_changed)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_blind.setup(hud_cfg)
	add_child(_blind)   # behind this control's own drawing (show_behind_parent)
	_cluster.setup(hud_cfg, ability_keys, item_keys)
	_cluster.db = db
	_cluster.slot_clicked.connect(func(i: int) -> void: item_slot_clicked.emit(i))
	add_child(_cluster)
	_cluster.crew_key = crew_menu_key
	crew_menu.setup(hud_cfg, pick_keys, crew_menu_key)
	crew_menu.pick_requested.connect(func(i: int) -> void: crew_card_clicked.emit(i))
	add_child(crew_menu)
	_feed.setup()
	add_child(_feed)
	_alt.setup(hud_cfg)
	add_child(_alt)
	_slot.setup()
	add_child(_slot)
	_plates.setup(hud_cfg, db)
	_plates.show_behind_parent = true
	_plates.own_rect_provider = _own_plate_clear_rect
	_plates.keepout_provider = reticle_keepout
	add_child(_plates)
	_threat.setup(hud_cfg)
	_threat.show_behind_parent = true
	add_child(_threat)


## A theme or width switch changes the shared fonts in place: the cached text widths (the readout block, the range text, the magazine count) are measured again.
func _on_skin_changed() -> void:
	_rows_w = -1.0
	_aim_key = Vector4i(-2, 0, 0, 0)   # no real key: the rows and their width are rebuilt on the next frame
	_range_text_size = 0
	_mag_key = -1


## Binds the HUD to a new match.
func bind(match: Match, own_id: int, cam: CameraRig, ctrl: PlayerController, views: Array[TankView],
		sight: SightView) -> void:
	_match = match
	_sight = sight
	_cull = PreviewCull.new(match.state.map)
	_reset_spread_cache()
	_shell_dirs.clear()
	_hit_dirs.clear()
	_edge_flash.clear()
	_own_id = own_id
	HudSkin.shared().set_side_of(match.state.tanks[own_id].def.side)   # the faction skin follows the side you play
	_cam = cam
	_ctrl = ctrl
	_views = views
	_markers.clear()
	_feed.clear()
	_slot.clear()
	end_state = End.NONE
	match_draw = false
	active = true
	_cluster.bind(match, own_id)
	_alt.bind(match, own_id)
	crew_menu.bind(match, own_id)
	_blind.bind(match, own_id)
	_plates.bind(match, own_id, cam, views, sight)
	_threat.bind(match, own_id, cam, views, sight, _cull)
	_aim_target = -1
	_aimed_kind = ""
	_aimed_id = -1
	_aimed_next_kind = ""
	_aimed_next_id = -1
	_mag_key = -1


## Hides the match parts (back to the start panel).
func unbind() -> void:
	active = false
	_aimed_next_kind = ""
	_aimed_next_id = -1
	_commit_aimed()
	_reset_spread_cache()
	_cluster.unbind()
	_alt.unbind()
	_feed.clear()
	crew_menu.unbind()
	_blind.unbind()
	_plates.unbind()
	_threat.unbind()
	match_bots = {}


## A destructible obstacle broke: the shot preview's culling reads the obstacle list again, and the cached spread sample (flown over the old map) goes.
func scenery_changed() -> void:
	if _cull != null:
		_cull.refresh()
	_reset_spread_cache()


## Forgets the cached spread sample (a new match or the start panel: it belongs to the old match's tanks and tick).
func _reset_spread_cache() -> void:
	_spread = {}
	_spread_key = []
	_spread_at_ms = 0
	_aim_rows = PackedStringArray()
	_aim_title = ""
	_aim_text_w = 0.0
	_rows_w = -1.0
	_aim_key = Vector4i(-1, 0, 0, 0)
	_clear_text = ""


## Queues [param text] in the one message slot ([MessageSlot]) of [param kind] (`info`, `warning`, `banner`).
func show_toast(text: String, kind: String = "info") -> void:
	_slot.push(text, kind)


## The tank cluster, the message slot, the event feed and the Alt panel (parts of the regrouped HUD this control owns).
func cluster() -> TankCluster:
	return _cluster


func message_slot() -> MessageSlot:
	return _slot


func event_feed() -> EventFeed:
	return _feed


func alt_panel() -> AltPanel:
	return _alt


## Puts the event feed and the Alt panel above the minimap's box ([param minimap_rect] in canvas px; [method Minimap.canvas_rect]).
func place_above_minimap(minimap_rect: Rect2) -> void:
	_minimap_rect = minimap_rect
	_feed.set_bottom_y(minimap_rect.position.y - float(HudFrame.layout()["feed"]["gap_px"]))
	_alt.set_bottom_y(_feed.bottom_y())


## The "Hit log (debug)" setting: [param on] shows the hit log section in the Alt panel (default off).
func set_hit_log(on: bool) -> void:
	_alt.hit_log_on = on
	_alt.invalidate()


## The "HP bars" setting: [param on] shows the fixed-size HP bar over every visible tank (the Esc menu and the saved settings call this).
func set_hp_bars(on: bool) -> void:
	hp_bars_on = on


## The enemy the aim line is on, `{kind: "tank" | "unit" | "structure" | "", id: int}` ([signal aimed_target_changed]); `{kind: "", id: -1}`
## for none. Updated while the HUD draws.
func aimed_target() -> Dictionary:
	return {"kind": _aimed_kind, "id": _aimed_id}


## Makes this frame's aimed enemy the current one and emits [signal aimed_target_changed] when it differs from the last.
func _commit_aimed() -> void:
	if _aimed_next_kind == _aimed_kind and _aimed_next_id == _aimed_id:
		return
	_aimed_kind = _aimed_next_kind
	_aimed_id = _aimed_next_id
	aimed_target_changed.emit(_aimed_kind, _aimed_id)


## Hit markers, kill feed, toasts and the ability flashes from this step's events.
func on_step(events: Array[SimEvent]) -> void:
	_cluster.on_step(events)
	for e in events:
		match e.type:
			&"crew_skill_picked":
				if int(e.data["tank"]) == _own_id:
					var skill: Dictionary = _match.state.crew_rules.skills.get(str(e.data["skill"]), {})
					show_toast("%s: rank %d" % [str(skill.get("name", e.data["skill"])), int(e.data["rank"])])
			&"shot_fired":
				_shell_dirs[int(e.data["shell"])] = Vector2(float(e.data["dir"][0]), float(e.data["dir"][1]))
				var shooter := int(e.data["tank"])
				if _match.state.tanks[shooter].team != _match.state.tanks[_own_id].team and _sight.was_seen(shooter):
					_edge_flash[shooter] = float((_cfg["edge_arrow"] as Dictionary)["flash_s"])
			&"unit_shot":
				_shell_dirs[int(e.data["shell"])] = Vector2(float(e.data["dir"][0]), float(e.data["dir"][1]))
			&"shell_expired":
				_shell_dirs.erase(int(e.data["shell"]))
			&"shell_hit", &"splash_hit":   # a deployed shell's blast: the own shots' damage shows like a hit ("SPLASH 24")
				_on_shell_hit(e.data)
			&"tank_destroyed":
				_on_tank_destroyed(e.data)
			&"bounty":
				_on_bounty(e.data)
			&"unit_destroyed":
				_on_unit_destroyed(e.data)
			&"match_ended":
				_on_match_ended(e.data)


## `match_ended {winner, reason, draw?}`: the banner. Both HQs falling in one tick is a draw (`draw` true, or no winner).
func _on_match_ended(d: Dictionary) -> void:
	match_draw = bool(d.get("draw", false)) or int(d.get("winner", -1)) < 0
	end_state = End.WON if not match_draw and int(d["winner"]) == _match.state.tanks[_own_id].team else End.LOST


## One `shell_hit` (ADR 0048: only damage you deal and damage you take show; a hit between other tanks or units changes nothing but their
## HP bars): the hit marker and log line, and the screen-edge flash towards the shooter for a hit on the own tank by an enemy (tank or wave
## unit, seen or not). A hit on a tank has `target` >= 0; a hit on a wave unit or structure has `target` -1 and `unit` (shown only for the
## own tank's shots). `owner` is -1 for a unit's shell (`owner_unit`): such an id never indexes the tank list.
func _on_shell_hit(d: Dictionary) -> void:
	var hm: Dictionary = _cfg["hit_marker"]
	var own := _match.state.tanks[_own_id]
	var p := Vector2(float(d["point"][0]), float(d["point"][1]))
	var shell_dir: Variant = _shell_dirs.get(int(d["shell"]))
	if not HitFeedback.is_splash(d):   # the blast comes with the shell's own hit event, which still needs the direction
		_shell_dirs.erase(int(d["shell"]))
	var owner_id := int(d["owner"])
	var owner_unit := int(d.get("owner_unit", -1))
	var target_id := int(d["target"])
	var generic := false
	var y := 0.0
	var target_name := ""
	var splash := HitFeedback.is_splash(d)
	if splash and owner_id != _own_id:
		return   # only the own blasts show (the shell's own `shell_hit` already told a hit on the own tank)
	if not HitFeedback.is_own_hit(owner_id, target_id, _own_id):
		return   # not a hit you dealt or took
	if target_id >= 0:
		var target: TankState = _match.state.tanks[target_id]
		var shooter_team := _shooter_team(owner_id, owner_unit)
		if target_id == _own_id and shell_dir != null and shooter_team != own.team:
			# hit by an enemy (never by an ally): flash the screen edge towards where the shell came from (its flight reversed)
			_hit_dirs.append({"dir": -(shell_dir as Vector2), "ttl": float((_cfg["hit_direction"] as Dictionary)["duration_s"])})
		if not _sight.hit_shown(_match.state, target, owner_id):
			return
		generic = _sight.hit_generic(_match.state, target, owner_id)
		var part: String = "hull" if generic else String(d["part"])   # a blind hit does not tell the part either
		y = TankView.hit_height(target.def, part, _tank_cfg) + float(hm["lift_m"])
		target_name = _log_name(target.id, generic)
		if splash:
			p = target.pos   # the blast is not at the target: the number floats over the tank it hurt
	else:
		var u := _match.state.unit(int(d.get("unit", -1)))
		y = float(d["hit_height"]) + float(hm["lift_m"])
		target_name = u.def.name if u != null else "?"
		if splash and u != null:
			p = u.pos
			y = u.def.height_m + float(hm["lift_m"])
	var result: String = d["result"]
	var at := ViewUtil.v3(p, y)
	# markers of hits close together stack upward instead of overprinting each other: one stack per place, at most `max_stack` rows high (the oldest
	# row is dropped for a new one; the hit log keeps every number); the drawing puts every row of a stack in the column of its oldest marker
	var slot := 0
	var near: Array[Dictionary] = []
	for other: Dictionary in _markers:
		if Vector2(other["world"].x, other["world"].z).distance_to(p) <= float(hm["stack_radius_m"]):
			near.append(other)
	var slots := HitFeedback.next_slot(near.map(func(m: Dictionary) -> int: return int(m["slot"])), int(hm["max_stack"]))
	slot = slots["slot"]
	if slots["drop"] >= 0:   # the stack is full: the oldest row goes, the others step down one row
		_markers.erase(near[slots["drop"]])
		for i in near.size():
			if i != slots["drop"]:
				near[i]["slot"] = int(near[i]["slot"]) - 1
	var mcolor := ViewUtil.color(hm["generic_color"]) if generic else (ViewUtil.color(hm["splash_color"]) if splash \
			else HudSkin.shared().color(_RESULT_COLOR[result]))   # the pen scale, never amber; a blast has its own colour
	var mtext: String = hm["generic_text"] if generic else HitFeedback.floating_text(d, hm)
	var number := not generic and not splash and result != "ricochet"   # a damage number: its colour says the result and the side (dealt / taken)
	var taken := target_id == _own_id and owner_id != _own_id
	var ncolor := HitFeedback.number_color(result, taken, hm, HudSkin.shared()) if number else mcolor
	_markers.append({
		"world": at, "text": mtext, "tw": _font.get_string_size(mtext, HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(hm["font_size"])).x,
		"color": ncolor, "text_color": ncolor if number else HudSkin.shared().color("text"), "tank": target_id,
		"ttl": float(hm["duration_s"]), "damage": 0 if generic else int(d["damage"]), "slot": slot,
	})

	_alt.add_hit(HitFeedback.log_line(d, _log_name_of_shooter(owner_id, owner_unit), target_name, hm, _cfg["hit_log"], generic), mcolor)


## The team of the shooter of a shell: tank [param owner_id], else wave unit [param owner_unit] (-1 when neither is known).
func _shooter_team(owner_id: int, owner_unit: int) -> int:
	if owner_id >= 0:
		return _match.state.tanks[owner_id].team
	var u := _match.state.unit(owner_unit)
	return u.team if u != null else -1


## The shooter's name in the hit log: "You" / the tank's name / "?" for an unseen enemy tank, the unit's name (or "?" unseen) for a unit.
func _log_name_of_shooter(owner_id: int, owner_unit: int) -> String:
	if owner_id >= 0:
		return _log_name(owner_id)
	var u := _match.state.unit(owner_unit)
	if u == null or (u.team != _match.state.tanks[_own_id].team and not _sight.unit_was_seen(u.id)):
		return str((_cfg["hit_log"] as Dictionary)["unseen_text"])
	return u.def.name


## The name colour of a side in the event feed (on the light slip of the map-table theme too): the own tank and its team `own_ink`, allies
## `ally_ink`, the enemy `enemy_ink`. [param tank_id] -1 for a wave unit or structure (a team colour only).
func _ink(team: int, tank_id: int = -1) -> Color:
	var skin := HudSkin.shared()
	if team != _match.state.tanks[_own_id].team:
		return skin.color("enemy_ink")
	return skin.color("own_ink" if tank_id == _own_id else "ally_ink")


## The short name of [param t] for the event feed (the info plate's name: "Churchill VII", not "Infantry Tank Mk IV Churchill VII (A22F)").
func _feed_name(t: TankState) -> String:
	return InfoPlates.short_name(t.tank_id, _name_of(t), _cfg["info_plates"])


func _on_tank_destroyed(d: Dictionary) -> void:
	var victim := _match.state.tanks[int(d["tank"])]
	var by := int(d["by"])   # -1 when a wave unit / structure killed it (`by_unit`)
	var killer_name := ""
	var killer_col := Color.WHITE
	if by >= 0:
		killer_name = _feed_name(_match.state.tanks[by])
		killer_col = _ink(_match.state.tanks[by].team, by)
	else:
		var ku := _match.state.unit(int(d.get("by_unit", -1)))
		killer_name = ku.def.name if ku != null else "?"
		killer_col = _ink(ku.team) if ku != null else HudSkin.shared().color("text_dim")
	_feed.model().add_kill(killer_name, killer_col, _feed_name(victim), _ink(victim.team, victim.id), HudSkin.shared().color("slip_text"), victim.id)
	if _match.state.match_mode:
		return   # a match goes on after a death (respawn) and ends with an HQ: `match_ended`
	if int(d["tank"]) == _own_id:
		end_state = End.LOST
	elif _match.state.tanks[_own_id].alive and _enemies_alive() == 0:
		end_state = End.WON


## A wave vehicle or structure destroyed: a feed line for the team's own tank's kills and for every structure.
func _on_unit_destroyed(d: Dictionary) -> void:
	var killer := int(d.get("killer_tank", -1))
	var structure := bool(d.get("structure", false))
	if killer != _own_id and not structure:
		return
	var u := _match.state.unit(int(d["unit"]))
	var what := u.def.name if u != null else String(d.get("def", "unit"))
	var by := _name_of(_match.state.tanks[killer]) if killer >= 0 else ("Wave" if int(d.get("killer_unit", -1)) >= 0 else "?")
	var skin := HudSkin.shared()
	var by_col := _ink(_match.state.tanks[killer].team, killer) if killer >= 0 else skin.color("text_dim")
	_feed.model().add_kill(by, by_col, what, _ink(u.team) if u != null else skin.color("text_dim"), skin.color("slip_text"))


## `bounty {killer, victim, amount}` (match economy): the feed line of that victim gets the gold, "+110 gold", when a tank killed it.
func _on_bounty(d: Dictionary) -> void:
	if int(d["killer"]) < 0:
		return
	_feed.model().append_to_victim(int(d["victim"]), str(HudFrame.layout()["feed"]["gold_format"]) % int(d["amount"]), HudSkin.shared().color("gold_ink"))


## The name of tank [param id] in the hit log: "You" for the own tank, "?" for an enemy the team does not see (a hit from an unseen
## shooter does not tell which tank it was) or when [param unseen], else its display name.
func _log_name(id: int, unseen: bool = false) -> String:
	var log_cfg: Dictionary = _cfg["hit_log"]
	if id == _own_id:
		return str(log_cfg["you_text"])
	var t := _match.state.tanks[id]
	if unseen or (t.team != _match.state.tanks[_own_id].team and not _sight.was_seen(id)):
		return str(log_cfg["unseen_text"])
	return _name_of(t)


func _enemies_alive() -> int:
	var n := 0
	for t in _match.state.tanks:
		if t.team != _match.state.tanks[_own_id].team and t.alive:
			n += 1
	return n


## The name shown for [param t] in the hit log, the kill feed and over the enemy bars: the tank's name ("Tiger I", "M4A1 (75)", as the
## stat cards title it), not its configuration or gun label.
func _name_of(t: TankState) -> String:
	return String(_db.tank(t.tank_id).get("name", t.tank_id))


## True while the Alt plates and the Alt panel are shown: the `show_stats` key is held (or `--show-stats`), a fight is on and no menu is open.
func stats_wanted() -> bool:
	return active and _match != null and not menu_open and (stats_forced or Input.is_action_pressed(&"show_stats"))


## True while the predicted-result readout (three rows "PEN 118 %" / "DMG 96" / "BOUNCE 12 %", "clear 80 %") is drawn at the reticle: `hud.json` `spread_preview.readout`
## `always` (the default), or `alt` and the Alt key held ([method stats_wanted]); never with `off` (ADR 0048 amendment 2026-12-03, corrected). The band itself is always drawn.
func readout_wanted() -> bool:
	return SpreadPreview.readout_shown(str((_cfg["spread_preview"] as Dictionary).get("readout", SpreadPreview.READOUT_DEFAULT)), stats_wanted())


func _process(delta: float) -> void:
	_blind.visible = active and _match != null
	crew_menu.visible = active and not menu_open and _match != null
	crew_menu.place_above(_cluster.crew_anchor(float((_cfg["crew_menu"] as Dictionary)["width_px"])))
	_slot.visible = active
	_update_respawn()
	_feed.visible = active and _match != null and not menu_open   # the Esc panel would cut its left part (the Alt panel is already off while a menu is open)
	var alt_on := stats_wanted()
	_alt.set_shown(alt_on)
	if _alt.visible:
		_alt.set_right_limit(_feed.left_x())
	var fighting := active and _match != null
	_plates.alt = alt_on
	_plates.bars_on = hp_bars_on
	_plates.visible = fighting and (hp_bars_on or alt_on)
	_plates.reticle = _reticle_screen if not menu_open else Vector2.INF
	_plates.aim_target = _aim_target
	_threat.visible = fighting and threat_cue_on and not menu_open
	_age_in_place(_markers, delta)
	_age_in_place(_hit_dirs, delta)
	for id: int in _edge_flash.keys():
		_edge_flash[id] = float(_edge_flash[id]) - delta
		if float(_edge_flash[id]) <= 0.0:
			_edge_flash.erase(id)
	queue_redraw()   # the reticle, the aim line, the markers and the arrows follow the camera: every frame while a match runs


## The respawn countdown of the dead own tank in a match, as the message slot's standing status line; the text is rebuilt only when the
## whole seconds change.
func _update_respawn() -> void:
	var secs := -1
	if active and _match != null and _match.state.match_mode:
		var own := _match.state.tanks[_own_id]
		if not own.alive and own.respawn_tick >= 0:
			secs = MatchHud.seconds_until(own.respawn_tick, _match.state.tick, float(_match.rules.tick_hz))
		elif own.alive and SpawnProtection.is_protected(own):
			secs = PROTECTED_STATUS   # B193: "Spawn protected" until it fires, leaves the zone or the time is up
	if secs != _respawn_secs:
		_respawn_secs = secs
		if secs == PROTECTED_STATUS:
			_slot.set_status(str((_cfg["match"] as Dictionary)["spawn_protected"]["text"]))
		else:
			_slot.set_status("" if secs < 0 else MatchHud.respawn_text(str((_cfg["match"] as Dictionary)["respawn"]["text"]), secs))


## Counts the `ttl` of every entry of [param list] down by [param delta] and drops the expired ones, in place (no allocation).
static func _age_in_place(list: Array, delta: float) -> void:
	var i := list.size() - 1
	while i >= 0:
		list[i]["ttl"] = float(list[i]["ttl"]) - delta
		if float(list[i]["ttl"]) <= 0.0:
			list.remove_at(i)
		i -= 1


func _draw() -> void:
	if not active or _match == null:
		return
	var own := _match.state.tanks[_own_id]
	_locate_cursor(own)
	_draw_tank_markers()
	_draw_spawn_shields(own)
	if bot_debug:   # the bot's seat and role over its tank (the F3 overlay); the HP bars and Alt plates carry no name tags
		_draw_name_tags()
	_draw_blinded_tags()
	_draw_braced_tags()
	_draw_edge_arrows()
	_draw_hit_directions()
	_draw_hit_markers()
	_aim_target = -1
	_aimed_next_kind = ""
	_aimed_next_id = -1
	_off_bearing = own.alive and not gun_bears(own)
	if own.alive and not menu_open:
		_draw_aim_line(own)
		_draw_reticle(own)
	_commit_aimed()
	if bot_debug:
		_draw_bot_debug()
	_draw_banner()


# --- pieces ---------------------------------------------------------------------------------------------------

## The name of the round the next shell of [param own] is: a prepared shot's round (HVAP -> `apcr`) or the round loaded in the gun
## (`default_ammo` of the composed gun: B059, right from the start; the loadout's round after the HQ's choice), by its data name ("Tungsten-core
## shot", B283), else the kind in capitals ([method TankStats.round_label]). Reads the sim only.
func ammo_label(own: TankState) -> String:
	return TankStats.round_label(own.def.gun, own.mods.prep_ammo)


## False while the gun of [param own] is ground-aimed (deployed) and its barrel does not point at the player's aim point yet ([method Turret.bears_on]
## within `hud.json` `artillery.bear_tol_deg`): the shell flies along the barrel, so a casemate still pivoting its hull would miss (B303). True for every
## other gun (a normal gun's shot goes where the turret points and the band shows it). View only: the answer is the sim's.
func gun_bears(own: TankState) -> bool:
	if _ctrl == null or not own.def.gun.is_ground_aimed():
		return true
	return Turret.bears_on(own, _ctrl.aim_point, deg_to_rad(float((_cfg["artillery"] as Dictionary)["bear_tol_deg"])))


## [param c] in the off-bearing grey (`artillery.off_bearing_color`; its alpha scales the colour's own) while [member _off_bearing], else unchanged.
func _bearing_tint(c: Color) -> Color:
	if not _off_bearing:
		return c
	var g := ViewUtil.color((_cfg["artillery"] as Dictionary)["off_bearing_color"])
	return Color(g.r, g.g, g.b, c.a * g.a)


# --- aim line and spread circle (ADR 0020) ---------------------------------------------------------------------

## What a shot fired now would do, [method ShotPreview.preview] for the own tank and the player's aim point, as far as the
## team sees the world: only the enemies in [member SightView.seen] exist for it (an unseen tank neither stops the line
## nor changes the aimed height; ADR 0016). `{}` while there is no match or the tank is dead. The one place the HUD asks.
func aim_preview() -> Dictionary:
	if _match == null or _sight == null or _ctrl == null:
		return {}
	var own := _match.state.tanks[_own_id]
	if not own.alive:
		return {}
	return ShotPreview.preview(_preview_view(own, 0.0), own, _ctrl.aim_point, _match.rules)


## The team's [ShotPreview.view_state] with only the obstacles near rays of [param own] up to [param cone_rad] off its turret (the
## result of a preview on it equals the full map's, [PreviewCull]).
func _preview_view(own: TankState, cone_rad: float) -> MatchState:
	return _cull.view_for(_team_view(own), own.muzzle(), own.turret_yaw, cone_rad, own.def.gun.max_range_m, _ctrl.aim_point,
			_match.rules.aim_snap_m + 1.0)


## The team's [ShotPreview.view_state] for this sim tick: what it holds (which enemies and units the team sees) only changes with a tick, but the
## HUD asks for it two or three times a frame and it runs a unit sight query each time, so it is made once per tick (and per [member SightView.seen] answer).
func _team_view(own: TankState) -> MatchState:
	if _team_view_cache == null or _team_view_tick != _match.state.tick or _team_view_match != _match or _team_view_team != own.team \
			or not is_same(_team_view_seen, _sight.seen):
		_team_view_cache = _sight.preview_view(_match.state)   # the same as ShotPreview.view_state, from the sight answers of this tick
		_team_view_tick = _match.state.tick
		_team_view_match = _match
		_team_view_team = own.team
		_team_view_seen = _sight.seen   # SightView.refresh makes a new array: a refresh in the same tick (tests) is seen too
	return _team_view_cache


## Screen points of the world points [param pts] (index range [param from] .. [param to] inclusive), shifted by
## [param shift]; points behind the camera are left out.
func _screen_run(pts: Array[Vector3], from: int, to: int, shift: Vector3) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(from, mini(to, pts.size() - 1) + 1):
		var s := _cam.screen_of(pts[i] + shift)
		if s != Vector2.INF:
			out.append(s)
	return out


## The predicted path from the muzzle (`hud.json` `aim_line`, `spread_preview`): coloured by the predicted armour result on the
## tank, wave vehicle or structure it ends on ([method SpreadPreview.result_color] of [method ShotPreview.predict_any]; white when it hits
## no visible enemy; ADR 0048), normal up to the aim point and fainter beyond it, ending in a landing ring (where the shell comes down or hits) or,
## when a house stops it short of the aim point (a wreck or an ally does not, ADR 0043), a red X. A partly obstructed cone (some of the sampled
## rays are blocked) adds a ring mark where the nearest blocked ray ends and a dashed segment of the obstruction colour on
## the line. The band (the cone's width in the result colour) is always drawn under the line; the number is the reticle's
## ([method readout_wanted]: always by default). The spread circle of the gun's present dispersion goes at the aim point. View only: the path, the block rule, the
## armour result and the dispersion cones are all the sim's ([ShotPreview], [Armour], [Gun], [Ballistics]).
func _draw_aim_line(own: TankState) -> void:
	# Everything the tank state feeds in (pos, turret_yaw, ...) changes only on a sim tick, so the tick covers it. Rules toggled while paused (the
	# sandbox switches) therefore show on the next tick.
	var pv_key: Array = [_match, _match.state.tick, own.id, own.def, _ctrl.aim_point]
	if pv_key != _pv_key or not is_same(_pv_seen, _sight.seen):   # the sim and the aim point are the same as last frame: so is the answer
		_pv_key = pv_key
		_pv_seen = _sight.seen
		var view := _preview_view(own, 0.0)
		_pv = ShotPreview.preview(view, own, _ctrl.aim_point, _match.rules)
		_pv_pred = ShotPreview.predict_any(view, own, _pv, _match.rules, _match.state)
	var pv := _pv
	var c: Dictionary = _cfg["aim_line"]
	var sc: Dictionary = _cfg["spread_preview"]
	_aim_target = int(pv["target"])
	_spread = _spread_sample(own, pv)
	var pred := _pv_pred
	if bool(pred.get("hit", false)):   # the enemy the line ends on: a tank, a wave vehicle or a structure the team sees (ADR 0048 contour)
		_aimed_next_kind = str(pred["kind"])
		_aimed_next_id = int(pred["unit"]) if _aimed_next_kind != "tank" else int(pred["target"])
	var col := SpreadPreview.result_color(pred, _match.rules.armour.curve_r_min(), sc["result_colors"])
	var texts: Dictionary = sc["texts"]
	_update_aim_rows(pred, texts, sc)
	_aim_title = _structure_title_of(pred)
	_aim_text_color = col
	var partial: bool = String(_spread["status"]) == "partial"
	_clear_text = str(texts["clear"]) % SpreadPreview.percent(float(_spread["clear_share"])) if partial else ""
	var path: Array[Vector3] = pv["path"]
	var blocked := line_blocked(pv, pred)
	# the sim plane position is the last tick's: follow the tank's interpolated position so the line does not step at 30 Hz
	var g := _views[_own_id].hull_root.global_position
	var shift := Vector3(g.x - own.pos.x, 0.0, g.z - own.pos.y)
	var faint := col
	faint.a *= float(c["beyond_alpha"])
	var width := float(c["width_px"])
	var split: int = int(pv["aim_index"])
	if split < 0:
		split = path.size() - 1
	var fill := col
	fill.a = float(sc["band_alpha"])
	_draw_spread_band(own, path, split, shift, fill)
	var near := _screen_run(path, 0, split, shift)
	if near.size() >= 2:
		draw_polyline(near, col, width, true)
	if not blocked:
		var far := _screen_run(path, split, path.size() - 1, shift)
		if far.size() >= 2:
			draw_polyline(far, faint, width, true)
	var end := _cam.screen_of(path[path.size() - 1] + shift)
	if end != Vector2.INF:
		if blocked:
			var bc := ViewUtil.color(c["blocked_color"])
			var m := float(c["blocked_mark_px"])
			var lw := float(c["blocked_line_px"])
			draw_line(end + Vector2(-m, -m), end + Vector2(m, m), bc, lw)
			draw_line(end + Vector2(-m, m), end + Vector2(m, -m), bc, lw)
		else:
			var land_col := _bearing_tint(col)
			draw_arc(end, float(c["landing_radius_px"]), 0.0, TAU, 24, land_col, float(c["landing_line_px"]), true)
			draw_circle(end, float(c["landing_line_px"]), land_col)
	if partial:
		_draw_obstruction(own, path, shift)
	if own.def.gun.is_ground_aimed():
		_draw_artillery(own, pv, shift)
	else:
		_draw_spread(own, pv)


## The overlay of a ground-aimed gun (a deployed howitzer; `hud.json` `artillery`): the dashed minimum-range ring round the muzzle, the landing
## scatter (the gun's `landing_radius_m` at the aimed distance, in the spread circle's colours) and the splash radius where the shell comes down
## (the end of the aim line). The shooter's own view only: nothing here is drawn for anyone else. The radii are the [GunDef]'s.
func _draw_artillery(own: TankState, pv: Dictionary, shift: Vector3) -> void:
	var a: Dictionary = _cfg["artillery"]
	var gun := own.def.gun
	var ring: Dictionary = a["min_ring"]
	if gun.min_range_m > 0.0:
		_draw_ground_ring(own.muzzle() + Vector2(shift.x, shift.z), gun.min_range_m, int(ring["segments"]), ViewUtil.color(ring["color"]),
				float(ring["width_px"]), Color(0, 0, 0, 0), true)
	var land := ArtyView.landing_of(pv["path"], _ctrl.aim_point) + Vector2(shift.x, shift.z)
	var sp: Dictionary = _cfg["spread_circle"]
	var scatter := gun.landing_radius_m(float(pv["aim_distance_m"]))
	if scatter > 0.0:
		_draw_ground_ring(land, scatter, int(sp["segments"]), _bearing_tint(ViewUtil.color(sp["color"])), float(sp["width_px"]),
				_bearing_tint(ViewUtil.color(sp["fill_color"])), false)
	if gun.splash_radius_m > 0.0:
		var sr: Dictionary = a["splash"]
		_draw_ground_ring(land, gun.splash_radius_m, int(sr["segments"]), _bearing_tint(ViewUtil.color(sr["color"])), float(sr["width_px"]),
				_bearing_tint(ViewUtil.color(sr["fill_color"])), false)


## A circle of [param radius] m on the ground round [param centre] (sim plane): outline [param col], filled with [param fill] when that is not
## transparent, every other segment only when [param dashed]. A ring partly behind the camera is skipped.
func _draw_ground_ring(centre: Vector2, radius: float, segments: int, col: Color, width: float, fill: Color, dashed: bool) -> void:
	var pts := PackedVector2Array()
	for p in ArtyView.ground_ring(centre, radius, segments):
		var s := _cam.screen_of(ViewUtil.v3(p, 0.0))
		if s == Vector2.INF:
			return
		pts.append(s)
	if fill.a > 0.0:
		draw_colored_polygon(pts, fill)
	if dashed:
		for i in range(0, pts.size(), 2):
			draw_line(pts[i], pts[(i + 1) % pts.size()], col, width, true)
		return
	pts.append(pts[0])
	draw_polyline(pts, col, width, true)


## True when a house stops the aim line short of the aim point (the red X): [param pv]'s `path_blocked`, except that an enemy structure the line ends on
## (a bunker, pillbox or HQ: [param pred] `kind` `structure`) is the target, not a blocker, even when the aim point is its centre behind the face.
static func line_blocked(pv: Dictionary, pred: Dictionary) -> bool:
	return bool(pv["path_blocked"]) and not (bool(pred.get("hit", false)) and str(pred.get("kind", "")) == "structure")


const _RESULTS: Array[String] = ["pen", "partial", "chip", "ricochet"]
## The skin colour of a shell result: the pen scale (green pen, yellow partial, grey chip, pale blue ricochet).
const _RESULT_COLOR: Dictionary = {"pen": "pen", "partial": "partial_high", "chip": "chip", "ricochet": "ricochet"}


## The title of the structure [param pred] hits ("Front pillbox II": its name and its step numeral, [method MatchHud.structure_title]), "" for anything else.
func _structure_title_of(pred: Dictionary) -> String:
	if not bool(pred.get("hit", false)) or str(pred.get("kind", "")) != "structure":
		return ""
	var u := _match.state.unit(int(pred["unit"]))
	return "" if u == null else MatchHud.structure_title(u.def.name, u.step)


## Rebuilds the readout rows ([member _aim_rows]) and the block width ([member _aim_text_w]) when the result, the percent, the damage or the bounce
## chance of [param pred] changed. The width is the worst-case row width ([method SpreadPreview.rows_width], measured once) while any row shows, so
## the range text right of the block keeps its x whatever the rows say; 0 while there is nothing to show.
func _update_aim_rows(pred: Dictionary, texts: Dictionary, sc: Dictionary) -> void:
	var key := _aim_key_of(pred)
	if key == _aim_key:
		return
	_aim_key = key
	_aim_rows = SpreadPreview.result_rows(pred, texts)
	var any := false
	for row in _aim_rows:
		any = any or row != ""
	if any and _rows_w < 0.0:
		_rows_w = SpreadPreview.rows_width(texts, sc["row_max"], _font, int(sc["text_size"]))
	_aim_text_w = _rows_w if any else 0.0


## What the number text of [param pred] depends on: (result index or -1 without a hit, percent, damage, bounce percent).
func _aim_key_of(pred: Dictionary) -> Vector4i:
	if not bool(pred.get("hit", false)):
		return Vector4i(-1, 0, 0, 0)
	return Vector4i(_RESULTS.find(str(pred["result"])), roundi(float(pred["r"]) * 100.0), int(pred["damage"]), SpreadPreview.bounce_percent(pred))


## The mark of a partly obstructed cone: a dashed segment of the obstruction colour (over a dark rim) on the line around where
## the nearest blocked ray ends, and a ring with a dark outline and a centre dot at that ray's end point (the shell's 3D end
## point, on the obstacle face at the height it hits), so it reads as "here".
func _draw_obstruction(own: TankState, path: Array[Vector3], shift: Vector3) -> void:
	var at: Vector3 = _spread["first_partial_point"]
	if at == Vector3.INF:
		return
	var sc: Dictionary = _cfg["spread_preview"]
	var col := ViewUtil.color(sc["obstruction_color"])
	var rim := ViewUtil.color(_cfg["text_outline_color"])
	var muzzle := own.muzzle()
	var d := Vector2(at.x - muzzle.x, at.z - muzzle.y).length()
	var dw := float(sc["dash_line_px"])
	for seg: Array in SpreadPreview.dash_segments(path, muzzle, d, float(sc["dash_half_m"]), float(sc["dash_m"]),
			float(sc["dash_gap_m"])):
		var a := _cam.screen_of((seg[0] as Vector3) + shift)
		var b := _cam.screen_of((seg[1] as Vector3) + shift)
		if a != Vector2.INF and b != Vector2.INF:
			draw_line(a, b, rim, dw + 2.0)
			draw_line(a, b, col, dw)
	var s := _cam.screen_of(at + shift)
	if s == Vector2.INF:
		return
	var m := float(sc["warn_mark_px"])
	var lw := float(sc["warn_line_px"])
	draw_arc(s, m, 0.0, TAU, 24, rim, lw + 2.0, true)
	draw_arc(s, m, 0.0, TAU, 24, col, lw, true)
	draw_circle(s, lw + 0.5, rim)
	draw_circle(s, lw - 0.5, col)


## The [SpreadPreview] sample for this frame. Cached while the tick, the aim point, the tank, its turret and bloom stay the same
## (the fan is up to `yaw_rays x vertical_rays` flights).
func _spread_sample(own: TankState, pv: Dictionary) -> Dictionary:
	var key: Array = [_match.state.tick, _ctrl.aim_point, own.pos, own.turret_yaw, own.bloom_rad]
	if not _spread.is_empty():
		var age := Time.get_ticks_msec() - _spread_at_ms   # a moving aim point: resample at most every resample_ms
		if key == _spread_key or age < int((_cfg["spread_preview"] as Dictionary)["resample_ms"]):
			return _spread
	_spread_key = key
	_spread_at_ms = Time.get_ticks_msec()
	return SpreadPreview.sample(_preview_view(own, Gun.cone_rad(own)), own, pv, _match.rules, _cfg["spread_preview"])


## The band: quads along the path up to [param split], as wide as the yaw cone at each point ([method SpreadPreview.band]),
## filled with [param fill] (the predicted result's colour at the band's opacity).
func _draw_spread_band(own: TankState, path: Array[Vector3], split: int, shift: Vector3, fill: Color) -> void:
	var sc: Dictionary = _cfg["spread_preview"]
	var b := SpreadPreview.band(path, Vector2(path[0].x, path[0].z), own.turret_yaw, Gun.cone_rad(own),
			float(sc["band_min_half_m"]), 0, split)
	var left: Array[Vector3] = b["left"]
	var right: Array[Vector3] = b["right"]
	band_quads_drawn = 0
	for i in range(left.size() - 1):
		var q := PackedVector2Array([_cam.screen_of(left[i] + shift), _cam.screen_of(left[i + 1] + shift),
			_cam.screen_of(right[i + 1] + shift), _cam.screen_of(right[i] + shift)])
		if q.has(Vector2.INF):
			continue
		var area := (q[0].cross(q[1]) + q[1].cross(q[2]) + q[2].cross(q[3]) + q[3].cross(q[0])) * 0.5
		if absf(area) < 0.01:   # a zero-length segment (the path's first points can coincide): Godot cannot triangulate it
			continue
		draw_colored_polygon(q, fill)
		band_quads_drawn += 1


## The current dispersion at the aim point: an ellipse on the ground, half-width `distance x tan(yaw cone)` across the line
## of fire, half-length `distance x tan(elevation cone)` along it (the height error at the target drawn as depth). The
## cones are [method Gun.cone_rad] / [method Gun.vertical_cone_rad] (bloom from moving and turning).
func _draw_spread(own: TankState, pv: Dictionary) -> void:
	var c: Dictionary = _cfg["spread_circle"]
	var gun := own.def.gun
	var muzzle := own.muzzle()
	var to_aim := _ctrl.aim_point - muzzle
	if to_aim.length() < 0.01:
		return
	var dir := to_aim.normalized()
	var d := minf(float(pv["aim_distance_m"]), gun.max_range_m)
	var centre := muzzle + dir * d
	var min_axis := float(c["min_semi_axis_m"])
	var half_w := maxf(d * tan(Gun.cone_rad(own)), min_axis)
	var half_l := maxf(d * tan(Gun.vertical_cone_rad(own, _match.rules)), min_axis)
	var side := Vector2(-dir.y, dir.x)
	var pts := PackedVector2Array()
	var n := int(c["segments"])
	for i in n:
		var a := TAU * float(i) / float(n)
		var p := centre + side * (half_w * cos(a)) + dir * (half_l * sin(a))
		var s := _cam.screen_of(ViewUtil.v3(p, 0.0))
		if s == Vector2.INF:
			return
		pts.append(s)
	draw_colored_polygon(pts, ViewUtil.color(c["fill_color"]))
	pts.append(pts[0])
	draw_polyline(pts, ViewUtil.color(c["color"]), float(c["width_px"]), true)


## Where the cursor (reload ring) and the reticle (clamped to the gun's range) are on screen this frame.
func _locate_cursor(own: TankState) -> void:
	var third_person := _cam.mode == CameraRig.Mode.THIRD_PERSON
	var mouse := cursor_override if cursor_override != Vector2.INF else get_viewport().get_mouse_position()
	_cursor_screen = size * 0.5 if third_person else mouse
	_reticle_screen = _cursor_screen
	if not third_person:
		# the circle of the range is centred where the tank is DRAWN (interpolated between ticks, like the camera): with the tick's position the clamped
		# reticle and the reload ring stepped at 30 Hz while the tank drove and the aim point lay beyond the range (the leash edge)
		var shift := _tank_ground(own.id) - own.pos
		var pivot := own.pivot() + shift
		var clamped := pivot + (_ctrl.aim_point - pivot).limit_length(own.def.gun.max_range_m)
		if own.def.gun.is_ground_aimed():   # a deployed howitzer: the aim point is kept between its minimum and maximum range (from the muzzle, as the sim does)
			clamped = ArtyView.clamp_aim(own.muzzle() + shift, _ctrl.aim_point, own.def.gun.min_range_m, own.def.gun.max_range_m, SimMath.dir(own.turret_yaw))
		var s := _cam.screen_of(ViewUtil.v3(clamped, 0.0))
		if s != Vector2.INF:
			_reticle_screen = s


func _draw_reticle(own: TankState) -> void:
	var r: Dictionary = _cfg["reticle"]
	var gun := own.def.gun
	var skin := HudSkin.shared()
	var third_person := _cam.mode == CameraRig.Mode.THIRD_PERSON
	var mouse := _cursor_screen
	var reticle_at := _reticle_screen
	var in_range := true
	var dist := 0.0
	var ground_aimed := gun.is_ground_aimed()
	if not third_person:
		dist = (own.muzzle() if ground_aimed else own.pivot()).distance_to(_ctrl.aim_point)
		in_range = ArtyView.in_reach(dist, gun.min_range_m, gun.max_range_m)   # display only: the range comes from the GunDef
	var col := _bearing_tint(ViewUtil.color(r["in_range_color"] if in_range else r["out_range_color"]))
	var ring := float(r["ring_radius_px"])
	var lw := float(r["line_px"])
	draw_arc(reticle_at, ring, 0.0, TAU, 40, col, lw, true)
	var gap := float(r["gap_px"])
	var cl := float(r["cross_len_px"])
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(reticle_at + d * gap, reticle_at + d * (gap + cl), col, lw)
	if not third_person and not os_cursor_dot and reticle_at.distance_to(mouse) > 3.0:
		draw_circle(mouse, float(r["cursor_dot_px"]), col)
	# one line to the right of the reticle: the predicted result (the only coloured text here) and the range in neutral text
	var sc: Dictionary = _cfg["spread_preview"]
	var x := reticle_at.x + float(r["text_dx_px"])
	var y := reticle_at.y + float(r["text_dy_px"])
	var readout := readout_wanted()
	var rows_shown := readout and _aim_text_w > 0.0
	if rows_shown:   # three short rows (pen, damage, bounce) from the first line down; an empty row keeps its slot
		var row_dy := float(sc["row_dy_px"])
		for i in _aim_rows.size():
			if _aim_rows[i] != "":
				_text(Vector2(x, y + row_dy * float(i)), _aim_rows[i], int(sc["text_size"]), _aim_text_color)
		if _aim_title != "":   # what the shot is on: the structure's name and its step, above the rows
			_text(Vector2(x, y - row_dy), _aim_title, int(sc["title_size"]), ViewUtil.color(sc["title_color"]))
		x += _aim_text_w + float(r["text_gap_px"])
	if not third_person:
		var m := roundi(clampf(dist, gun.min_range_m, gun.max_range_m) if ground_aimed else dist)   # a ground-aimed shell flies the clamped distance (the colour still shows the clamp)
		var rt_size := int(r.get("range_text_size_deployed", r["range_text_size"]) if ground_aimed else r["range_text_size"])   # the deployed camera is far out: bigger text
		if m != _range_m or rt_size != _range_text_size:
			_range_m = m
			_range_text = "%d m" % m
			_range_text_size = rt_size
			_range_w = _font.get_string_size(_range_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, rt_size).x
		_text(Vector2(x, y), _range_text, rt_size, skin.color("text"))
		if ground_aimed:   # the shell takes seconds to arrive: the flight time of the shot as it would fly now
			var flight := ArtyView.flight_text(float(_pv.get("time_of_flight_s", 0.0)), str((_cfg["artillery"] as Dictionary)["flight_format"]))
			if flight != "":
				_text(Vector2(x + _range_w + float(r["text_gap_px"]), y), flight, rt_size, skin.color("text_dim"))
	if readout and _clear_text != "":   # the small line under the rows (under the range line while there is no readout)
		var below := float(SpreadPreview.ROWS - 1) * float(sc["row_dy_px"]) + 4.0 if rows_shown else 0.0
		_text(Vector2(reticle_at.x + float(r["text_dx_px"]), y + below + float(sc["clear_text_size"]) + 4.0), _clear_text, int(sc["clear_text_size"]),
				ViewUtil.color(sc["clear_color"]))
	_draw_reload(own, reticle_at, skin)


## The reload ring around the reticle (thin, `hud.json` `reload_ring`, on a dark underlay so it cannot be mistaken for the spread ellipse):
## clearly green (the skin's pen green) as a full ring while the gun is ready, an amber sweep over a faint track while it loads. A magazine
## gun (ADR 0033) shows its rounds as a small number beside the ring, "7/10" (rounds left / clip), in the ring's colour; the ring is the
## magazine reload only (full while rounds are left). No pips.
func _draw_reload(own: TankState, at: Vector2, skin: HudSkin) -> void:
	var gun := own.def.gun
	var rr: Dictionary = _cfg["reload_ring"]
	var frac := 1.0 - clampf(own.reload_left_s / gun.reload_s, 0.0, 1.0)
	if gun.is_magazine():
		frac = frac if own.mag_reloading() else 1.0
	var rad := float(rr["radius_px"])
	var width := float(rr["width_px"])
	var ready := frac >= 1.0
	var col := skin.color("pen") if ready else ViewUtil.color(rr["loading_color"])
	draw_arc(at, rad, 0.0, TAU, 64, ViewUtil.color(rr["bg_color"]), width + 2.0, true)
	if ready:
		draw_arc(at, rad, 0.0, TAU, 64, col, width, true)
	else:
		draw_arc(at, rad, 0.0, TAU, 64, faded_color(col, float(rr["track_alpha"])), width, true)
		draw_arc(at, rad, -PI * 0.5, -PI * 0.5 + TAU * frac, 64, col, width, true)
	if gun.is_magazine():
		var key := own.mag_left * 1000 + gun.mag_rounds
		if key != _mag_key:   # the text is rebuilt only when the rounds left change
			_mag_key = key
			_mag_text = "%d/%d" % [own.mag_left, gun.mag_rounds]
			_mag_w = _font.get_string_size(_mag_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(rr["mag_text_size"])).x
		_text(Vector2(at.x - rad - float(rr["mag_dx_px"]) - _mag_w, at.y + float(rr["mag_dy_px"])), _mag_text, int(rr["mag_text_size"]), col)
	else:
		_mag_w = 0.0


static func faded_color(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)


## Ids of the enemy tanks that are drawn: the living enemies the team sees and that are on screen (ADR 0016, B066: the ones off screen are
## edge arrows only). They get the HP bar / Alt plate, the BLINDED tag and the F3 labels.
func enemy_bar_ids() -> Array[int]:
	var out: Array[int] = []
	if _match == null or _sight == null:
		return out
	for id in _sight.seen:
		var t := _match.state.tanks[id]
		if t.alive and _on_screen(t):
			out.append(id)
	return out


## True when any part of tank [param t]'s hull is inside the viewport (B073): the corners of the hull box on the ground and at the
## top of the turret, projected, give a screen box that touches the viewport. A tank half over the edge is on screen (drawn, no
## edge arrow); only a tank wholly outside gets the arrow, so a hull slice and an arrow never show together.
func _on_screen(t: TankState) -> bool:
	if _cam == null:
		return true
	return hull_screen_rect(t).intersects(Rect2(Vector2.ZERO, _view_size()))


## The own tank's screen box (empty `Rect2()` when it is dead or behind the camera): what an Alt plate must not cover.
func _own_screen_rect() -> Rect2:
	if _match == null or _cam == null or not _match.state.tanks[_own_id].alive:
		return Rect2()
	return hull_screen_rect(_match.state.tanks[_own_id])


## What an Alt plate keeps off round the own tank (B196): its hull box, grown to the threat cue's ring (the chevrons sit on a ring round the
## hull, `hud.json` `threat_cue`) while the cue is on. Empty while the own tank is dead.
func _own_plate_clear_rect() -> Rect2:
	var r := _own_screen_rect()
	if not r.has_area() or not threat_cue_on:
		return r
	var tc: Dictionary = _cfg["threat_cue"]
	var radius := clampf(r.size.length() * 0.5 + float(tc["ring_margin_px"]), float(tc["ring_min_px"]), float(tc["ring_max_px"])) + float(tc["size_px"])
	var c := r.get_center()
	return Rect2(c - Vector2(radius, radius), Vector2(radius, radius) * 2.0)


## The screen box of the hull of [param t] at its drawn position (empty `Rect2()` when it is behind the camera).
func hull_screen_rect(t: TankState) -> Rect2:
	var g := _tank_ground(t.id)
	var shift := g - t.pos
	var top := t.def.hull_height_m + t.def.turret_height_m
	var lo := Vector2.INF
	var hi := -Vector2.INF
	var any := false
	for c in t.hull_obb().corners():
		for y: float in [0.0, top]:
			var s := _cam.screen_of(ViewUtil.v3(c + shift, y))
			if s == Vector2.INF:
				continue
			any = true
			lo = lo.min(s)
			hi = hi.max(s)
	return Rect2(lo, hi - lo) if any else Rect2()


## Name tags `[{id, screen, text, color}]` over the bot tanks of a match ([member match_bots], `hud.json` `name_tag`): the player's allies
## that are alive and on screen, and the enemies the player sees (above their HP bar and name). Empty without bots. The own tank has none.
func name_tags() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _match == null or _cam == null or _sight == null or match_bots.is_empty() or not _cfg.has("name_tag"):
		return out
	var c: Dictionary = _cfg["name_tag"]
	if not bool(c["enabled"]):
		return out
	var own := _match.state.tanks[_own_id]
	var shown_enemies := enemy_bar_ids()
	for id: int in match_bots:
		var t := _match.state.tanks[id]
		if not t.alive or id == _own_id:
			continue
		var enemy := t.team != own.team
		var s := Vector2.INF
		if enemy:
			if not shown_enemies.has(id):
				continue
			s = _cam.screen_of(_tank_top(t, float((_cfg["hp_bar"] as Dictionary)["above_m"])))
			if s != Vector2.INF:
				s.y -= float(c["enemy_lift_px"])
		else:
			if not _on_screen(t):
				continue
			s = _cam.screen_of(_tank_top(t, float(c["above_m"])))
		if s == Vector2.INF:
			continue
		out.append({"id": id, "screen": s, "text": MatchTeams.tag_text(c, id, (match_bots[id] as MatchBotController).bot.role),
			"color": ViewUtil.color(c["enemy_color"] if enemy else c["ally_color"])})
	return out


func _draw_name_tags() -> void:
	if not _cfg.has("name_tag"):
		return
	var c: Dictionary = _cfg["name_tag"]
	var width := float(c["width_px"])
	for tag in name_tags():
		var at: Vector2 = tag["screen"]
		_text(Vector2(at.x - width * 0.5, at.y), str(tag["text"]), int(c["font_size"]), tag["color"], HORIZONTAL_ALIGNMENT_CENTER, width)


# --- tank anchors -------------------------------------------------------------------------------------------------

func _tank_top(t: TankState, above_m: float) -> Vector3:
	var base := _views[t.id].hull_root.global_position
	return base + Vector3(0.0, t.def.hull_height_m + t.def.turret_height_m + above_m, 0.0)


# --- blinded enemies ----------------------------------------------------------------------------------------------

## "BLINDED" tags `[{id, screen, left_s}]` over the drawn enemies that are blinded (the player blinded them); `screen` = the tag anchor
## (centred baseline) `blinded_tag.offset_px` above the tank's HP-bar line. Only enemies that are drawn (seen, on screen).
func blinded_tags() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _match == null or _cam == null or _sight == null or not _cfg.has("blinded_tag"):
		return out
	var tag: Dictionary = _cfg["blinded_tag"]
	var bar: Dictionary = _cfg["hp_bar"]
	for id in enemy_bar_ids():
		var t := _match.state.tanks[id]
		var info := AbilityInfo.blind_info(_match.state, t)
		if not info["on"]:
			continue
		var s := _cam.screen_of(_tank_top(t, float(bar["above_m"])))
		if s != Vector2.INF:
			# above the HP bar (above the Alt plate while it shows)
			var lift := float((_cfg["info_plates"] as Dictionary)["blinded_lift_px"]) if stats_wanted() else float(bar["gap_px"]) + float(bar["height_px"])
			out.append({"id": id, "screen": s + Vector2(0.0, -float(tag["offset_px"]) - lift), "left_s": info["left_s"]})
	return out


func _draw_blinded_tags() -> void:
	var tag: Dictionary = _cfg["blinded_tag"]
	for b in blinded_tags():
		var text := str(tag["text"])
		if bool(tag["show_time"]):
			text += " %.1f" % float(b["left_s"])
		_text(b["screen"], text, int(tag["font_size"]), ViewUtil.color(tag["color"]), HORIZONTAL_ALIGNMENT_CENTER, 200.0, -1,
			Color(0, 0, 0, -1), -100.0)


## "BRACED" tags `[{id, screen, left_s}]` over the drawn enemies that are braced (B297: Brace gives them a ricochet chance for a few seconds; the Alt plate only
## shows it as a higher BNC). Same rule as the blinded tags: only enemies that are drawn (seen, on screen); `screen` is the tag anchor (centred baseline) above the
## HP bar (above the Alt plate while it shows, one line higher while the tank is blinded too). The state is the tank's own ([method AbilityInfo.brace_info]).
func braced_tags() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _match == null or _cam == null or _sight == null or not _cfg.has("braced_tag"):
		return out
	var tag: Dictionary = _cfg["braced_tag"]
	var bar: Dictionary = _cfg["hp_bar"]
	for id in enemy_bar_ids():
		var t := _match.state.tanks[id]
		var info := AbilityInfo.brace_info(_match.state, t)
		if not info["on"]:
			continue
		var s := _cam.screen_of(_tank_top(t, float(bar["above_m"])))
		if s != Vector2.INF:
			var lift := float((_cfg["info_plates"] as Dictionary)["blinded_lift_px"]) if stats_wanted() else float(bar["gap_px"]) + float(bar["height_px"])
			if AbilityInfo.blind_info(_match.state, t)["on"]:
				lift += float((_cfg["blinded_tag"] as Dictionary)["font_size"]) + float(tag["stack_gap_px"])
			out.append({"id": id, "screen": s + Vector2(0.0, -float(tag["offset_px"]) - lift), "left_s": info["left_s"]})
	return out


func _draw_braced_tags() -> void:
	if not _cfg.has("braced_tag"):
		return
	var tag: Dictionary = _cfg["braced_tag"]
	for b in braced_tags():
		var text := str(tag["text"])
		if bool(tag["show_time"]) and float(b["left_s"]) >= 0.0:
			text += " %.1f" % float(b["left_s"])
		_text(b["screen"], text, int(tag["font_size"]), ViewUtil.color(tag["color"]), HORIZONTAL_ALIGNMENT_CENTER, 200.0, -1,
			Color(0, 0, 0, -1), -100.0)


# --- fair view: markers, edge arrows, hit directions ----------------------------------------------------------

func _view_size() -> Vector2:
	return size if size.x > 1.0 and size.y > 1.0 else get_viewport_rect().size


func _tank_ground(id: int) -> Vector2:
	var p := _views[id].hull_root.global_position
	return Vector2(p.x, p.z)


## Team-coloured markers for tanks whose hull is shorter than `tank_marker.min_px` on screen (zoomed out): allied
## tanks and the enemies the team sees (not the own tank). `[{id, screen, color, alpha}]`; alpha fades in over `fade_px` below the minimum.
func tank_markers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _match == null or _cam == null:
		return out
	var c: Dictionary = _cfg["tank_marker"]
	var own := _match.state.tanks[_own_id]
	for t in _match.state.tanks:
		if not t.alive or t.id == _own_id:   # the own tank has no marker (ADR 0048)
			continue
		var enemy := t.team != own.team
		if enemy and not (_sight.seen.has(t.id) and _on_screen(t)):
			continue
		var ground := _tank_ground(t.id)
		var hull_px := _cam.px_per_m(ground) * t.def.hull_length_m
		var alpha := clampf((float(c["min_px"]) - hull_px) / float(c["fade_px"]), 0.0, 1.0)
		if alpha <= 0.0:
			continue
		var s := _cam.screen_of(ViewUtil.v3(ground, 0.0))
		if s == Vector2.INF:
			continue
		var col := ViewUtil.color(c["enemy_color" if enemy else "ally_color"])
		col.a *= alpha
		out.append({"id": t.id, "screen": s, "color": col, "alpha": alpha})
	return out


func _draw_tank_markers() -> void:
	var c: Dictionary = _cfg["tank_marker"]
	var sz := float(c["size_px"])
	var oc := ViewUtil.color(c["outline_color"])
	for m in tank_markers():
		var rect := Rect2((m["screen"] as Vector2) - Vector2(sz, sz) * 0.5, Vector2(sz, sz))
		var o := oc
		o.a *= float(m["alpha"])
		draw_rect(rect.grow(float(c["outline_px"])), o)
		draw_rect(rect, m["color"])


## The HUD panels an edge arrow keeps clear of (canvas px): the own-tank plates (dock, tab, Q / E, item rail), the minimap and the top strip's plates (the two HQ
## plates, the clock plate and the depot row). Empty rects (a part not laid out yet) are left out.
func hud_keepouts() -> Array[Rect2]:
	var out: Array[Rect2] = _cluster.keepout_rects()
	if _minimap_rect.has_area():
		out.append(_minimap_rect)
	if _alt.bonus_rect().has_area():   # the compact item-bonus block while Alt is held
		out.append(_alt.bonus_rect())
	if _match != null:
		var layout := HudFrame.layout()
		var frame := HudFrame.rect_for(_view_size(), HudSkin.shared().width, HudFrame.aspect_of(layout))
		var hq := _match.state.match_mode and not (_match.state.match_rules != null and _match.state.match_rules.skirmish)
		var lay := TopStrip.compute_layout(layout["strip"], frame, float(layout["frame"]["margin_px"]), hq)
		out.append_array(TopStrip.keepouts(layout["strip"], lay, hq, _match.state.depots.size()))
	return out


## Edge arrows for enemies the team sees whose screen position is outside the viewport (ADR 0016, B066: every enemy in sight
## that is on screen is drawn instead): `[{id, pos, dir, dist, flash}]` (`pos` on the inset screen edge, `dir` the unit screen
## direction from the screen centre to the enemy, `dist` metres from the own tank, `flash` true while a shot of that enemy
## is flashing).
func edge_arrows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _match == null or _cam == null:
		return out
	var vp := _view_size()
	var margin := float((_cfg["edge_arrow"] as Dictionary)["margin_px"])
	var own := _match.state.tanks[_own_id]
	var centre := vp * 0.5
	var half := centre - Vector2(margin, margin)
	var keepouts := hud_keepouts()
	var clear := float((_cfg["edge_arrow"] as Dictionary)["size_px"]) * 0.6 + float((_cfg["edge_arrow"] as Dictionary)["keepout_pad_px"])
	for id in _sight.seen:
		var t := _match.state.tanks[id]
		if not t.alive:
			continue
		var s := _cam.screen_of(ViewUtil.v3(_tank_ground(id), 0.0))
		if s != Vector2.INF and _on_screen(t):
			continue
		var v := s - centre
		if s == Vector2.INF:   # behind the third-person camera: the arrow points the way it is on the camera's axes
			v = Vector2.from_angle(_cam.screen_angle(ViewUtil.v3(_tank_ground(_own_id), 0.0), ViewUtil.v3(_tank_ground(id), 0.0)))
		out.append({"id": id, "pos": EdgeArrowPlace.place(centre, v, half, keepouts, clear, float((_cfg["edge_arrow"] as Dictionary)["place_step_px"])), "dir": v.normalized(),
			"dist": own.pos.distance_to(t.pos), "flash": _edge_flash.has(id)})
	return out


func _draw_edge_arrows() -> void:
	var c: Dictionary = _cfg["edge_arrow"]
	var oc := ViewUtil.color(c["outline_color"])
	for a in edge_arrows():
		var flash: bool = a["flash"]
		var sz := float(c["size_px"]) * (float(c["flash_scale"]) if flash else 1.0)
		var col := ViewUtil.color(c["flash_color"] if flash else c["color"])
		var dir: Vector2 = a["dir"]
		var pos: Vector2 = a["pos"]
		var side := Vector2(-dir.y, dir.x)
		var tip := pos + dir * sz * 0.6
		var pts := PackedVector2Array([tip, pos - dir * sz * 0.4 + side * sz * 0.5, pos - dir * sz * 0.4 - side * sz * 0.5])
		draw_colored_polygon(pts, col)
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), oc, 3.0, true)
		if bool(c["show_distance"]):
			var label := _edge_label(int(a["id"]), roundi(float(a["dist"])))
			var fs := int(c["font_size"])
			var half_w := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x * 0.5
			# the label sits inside the screen next to the arrow: below it on a top edge, beside it on a side edge
			var centre := pos - dir * (sz * 0.5) - Vector2(dir.x * (half_w + 8.0), dir.y * (float(fs) + 6.0))
			_text(centre + Vector2(-100.0, float(fs) * 0.35), label, fs, col, HORIZONTAL_ALIGNMENT_CENTER, 200.0)


## The "N m" text of the edge arrow of enemy [param id]: rebuilt only when the rounded distance changed.
func _edge_label(id: int, metres: int) -> String:
	var e: Dictionary = _edge_labels.get(id, {})
	if e.is_empty() or int(e["m"]) != metres:
		e = {"m": metres, "text": "%d m" % metres}
		_edge_labels[id] = e
	return e["text"]


## Hit flashes `[{angle, alpha, centre, pos, normal}]` of the hits the own tank took from an enemy shooter (ADR 0048): `angle` the screen angle (rad)
## from the own tank towards where the shell came from, `alpha` fading linearly with the remaining time (`hit_direction.duration_s`), `centre`
## the own tank on screen, `pos` where that direction meets the inset screen edge (`hit_direction.margin_px`, kept `length_px` / 2 off the
## corners) and `normal` the outward unit vector of that edge ([method HitFeedback.edge_flash]).
func hit_indicators() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _match == null or _cam == null or _hit_dirs.is_empty():
		return out
	var own_ground := _tank_ground(_own_id)
	var centre := _cam.screen_of(ViewUtil.v3(own_ground, 0.0))
	if centre == Vector2.INF:
		return out
	var c: Dictionary = _cfg["hit_direction"]
	var total := float(c["duration_s"])
	var vp := _view_size()
	var margin := float(c["margin_px"])
	var rect := Rect2(Vector2(margin, margin), vp - Vector2(margin, margin) * 2.0)
	for h in _hit_dirs:
		var toward := _cam.screen_of(ViewUtil.v3(own_ground + (h["dir"] as Vector2) * 10.0, 0.0))
		var angle: float
		if toward == Vector2.INF:   # a shell from behind the third-person camera
			angle = _cam.screen_angle(ViewUtil.v3(own_ground, 0.0), ViewUtil.v3(own_ground + (h["dir"] as Vector2) * 10.0, 0.0))
		elif toward.distance_to(centre) < 1.0e-3:
			continue
		else:
			angle = (toward - centre).angle()
		var edge := HitFeedback.edge_flash(centre, Vector2.from_angle(angle), rect, float(c["length_px"]) * 0.5)
		out.append({"angle": angle, "alpha": clampf(float(h["ttl"]) / total, 0.0, 1.0), "centre": centre, "pos": edge["pos"],
			"normal": edge["normal"]})
	return out


## The "you got hit" flash on the screen edge towards the shooter, `hud.json` `hit_direction`; alpha falls with the time left. One smooth ramp: a glow
## made of two triangles with a colour per corner (a pyramid of alpha: strongest on the screen edge at the middle of the flash, zero at `depth_px` inwards
## and at `length_px` along the edge), which starts at the screen edge and so runs under the bar; over it a bar of `length_px` x `thickness_px` that
## fades out towards its two ends (two quads, colour per corner). No seam, no nested shapes.
func _draw_hit_directions() -> void:
	var c: Dictionary = _cfg["hit_direction"]
	var half := float(c["length_px"]) * 0.5
	var thick := float(c["thickness_px"])
	var depth := float(c["depth_px"])
	var margin := float(c["margin_px"])
	var base := ViewUtil.color(c["color"])
	for h in hit_indicators():
		var col := base
		col.a *= float(h["alpha"])
		var clear := Color(col.r, col.g, col.b, 0.0)
		var pos: Vector2 = h["pos"]
		var n: Vector2 = h["normal"]
		var tangent := Vector2(-n.y, n.x)
		var edge := pos + n * margin   # the screen edge itself (pos is inset by margin_px)
		if depth > 0.0:
			var glow := Color(col.r, col.g, col.b, col.a * 0.75)
			var a := edge - tangent * half
			var b := edge + tangent * half
			var tip := edge - n * depth
			draw_primitive(PackedVector2Array([a, edge, tip]), PackedColorArray([clear, glow, clear]), PackedVector2Array())
			draw_primitive(PackedVector2Array([edge, b, tip]), PackedColorArray([glow, clear, clear]), PackedVector2Array())
		# the bar: solid in the middle, fading to nothing at both ends
		var o := n * thick * 0.5
		var mid_l := pos - tangent * half * 0.5
		var mid_r := pos + tangent * half * 0.5
		var end_l := pos - tangent * half
		var end_r := pos + tangent * half
		draw_primitive(PackedVector2Array([end_l - o, mid_l - o, mid_l + o, end_l + o]), PackedColorArray([clear, col, col, clear]), PackedVector2Array())
		draw_primitive(PackedVector2Array([mid_l - o, mid_r - o, mid_r + o, mid_l + o]), PackedColorArray([col, col, col, col]), PackedVector2Array())
		draw_primitive(PackedVector2Array([mid_r - o, end_r - o, end_r + o, mid_r + o]), PackedColorArray([col, clear, clear, col]), PackedVector2Array())


## The box round the reticle: its cross and ring, the magazine number to the left of it and the prediction and range text to the right.
## The HP bars, the Alt plates and the floating hit markers keep out of it (an empty rect while there is no reticle).
func reticle_keepout() -> Rect2:
	if _match == null or _cam == null or menu_open or not _match.state.tanks[_own_id].alive:
		return Rect2()
	var r: Dictionary = _cfg["reticle"]
	var rr: float = float((_cfg["reload_ring"] as Dictionary)["radius_px"]) + 8.0
	var left := rr + (_mag_w + float((_cfg["reload_ring"] as Dictionary)["mag_dx_px"]) if _mag_w > 0.0 else 0.0)
	var right := 6.0 + float(r["text_dx_px"]) + (_aim_text_w if readout_wanted() else 0.0) + _range_w + float(r["text_gap_px"])
	var sc: Dictionary = _cfg["spread_preview"]
	var rows_h := float(r["text_dy_px"]) + float(SpreadPreview.ROWS - 1) * float(sc["row_dy_px"]) + float(sc["text_size"]) * 0.4 if readout_wanted() and _aim_text_w > 0.0 else 0.0
	if readout_wanted() and _clear_text != "":
		rows_h += float(sc["clear_text_size"]) + 4.0
	return Rect2(_reticle_screen - Vector2(left, rr), Vector2(left + right, maxf(rr * 2.0, rr + rows_h)))


## Fills [param ring] (resized to [param n] + 1, closed) with the screen points of a ground circle round [param g]; false while a point is
## behind the camera.
func _fill_ring(ring: PackedVector2Array, g: Vector2, r: float, n: int) -> bool:
	if ring.size() != n + 1:
		ring.resize(n + 1)
	for i in n + 1:
		var a := TAU * float(i) / float(n)
		var s := _cam.screen_of(ViewUtil.v3(g + Vector2(cos(a), sin(a)) * r, 0.0))
		if s == Vector2.INF:
			return false
		ring[i] = s
	return true


## B193: a shield ring on the ground round every spawn protected tank that is drawn (own, allied, or an enemy the team sees), wider than the
## own-tank ring (`hud.json` `spawn_shield`). Reads the sim's `spawn_protect_until_tick` only.
func _draw_spawn_shields(own: TankState) -> void:
	if not _match.state.match_mode or not _match.state.match_rules.spawn_protection_on():
		return
	var c: Dictionary = _cfg["spawn_shield"]
	var col := ViewUtil.color(c["color"])
	for t in _match.state.tanks:
		if not t.alive or not SpawnProtection.is_protected(t):
			continue
		if t.team != own.team and not (_sight.seen.has(t.id) and _on_screen(t)):
			continue
		if not _fill_ring(_shield_ring, _tank_ground(t.id), t.def.bound_radius_m + float(c["pad_m"]), int(c["segments"])):
			continue
		draw_polyline(_shield_ring, Color(0, 0, 0, 0.4), float(c["width_px"]) + 2.0, true)
		draw_polyline(_shield_ring, col, float(c["width_px"]), true)


## Hit markers at the impact: condensed caps (the result word and numbers) on a small dark plate, with a tick in the pen-scale colour (never
## amber), short and fast; only for shots you fire or take (ADR 0048). They keep `clear_px` off the HP bars and Alt plates.
func _draw_hit_markers() -> void:
	if _markers.is_empty():
		return
	var hm: Dictionary = _cfg["hit_marker"]
	var total := float(hm["duration_s"])
	var text_col := HudSkin.shared().color("text")
	var fs := int(hm["font_size"])
	var tick_w := float(hm["tick_px"])
	var tick_gap := float(hm["tick_gap_px"])
	var pad := float(hm["plate_pad_px"])
	var plate := Color(0.04, 0.045, 0.04, float(hm["plate_alpha"]))
	_collect_avoid()
	var keep := reticle_keepout()
	if keep.has_area():
		_avoid.append(keep)
	var rows := _place_hit_markers()
	if _cap_marker_columns(rows, int(hm["max_stack"])):   # a column over the cap: its oldest rows are gone, lay the rest out again
		rows = _place_hit_markers()
	_drawn.clear()
	for r in rows:
		var m: Dictionary = r["m"]
		var box: Rect2 = r["box"]
		_drawn.append(box)
		var k := 1.0 - float(m["ttl"]) / total
		var a := 1.0 - k * k
		var pos := Vector2(box.position.x, box.position.y + float(fs))
		draw_rect(Rect2(box.position - Vector2(pad, pad * 0.5), box.size + Vector2(pad * 2.0, pad)), faded_color(plate, a))
		var tick_col: Color = m["color"]
		tick_col.a = a
		draw_rect(Rect2(pos.x, pos.y - float(fs) * 0.82, tick_w, float(fs) * 0.9), tick_col)
		_text(Vector2(pos.x + tick_w + tick_gap, pos.y), String(m["text"]), fs, faded_color(m.get("text_color", text_col) as Color, a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 2,
				Color(0, 0, 0, 0.8 * a))


## Lays out the hit markers of this frame, oldest first: `[{m: marker, box: Rect2}]`. A marker is at its impact point rising with its age and
## `stack_step_px` per row; every row of a stack (markers within the stack radius) starts at the x of the stack's oldest marker (whole pixels), the first
## marker of a stack keeps clear of plates and bars; no plate (box plus its pad) overlaps an earlier one (it moves above it) and none leaves the top of the screen.
func _place_hit_markers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var hm: Dictionary = _cfg["hit_marker"]
	var fs := int(hm["font_size"])
	var tick_w := float(hm["tick_px"])
	var tick_gap := float(hm["tick_gap_px"])
	var pad := float(hm["plate_pad_px"])
	var clear := float(hm["clear_px"])
	var total := float(hm["duration_s"])
	var placed: Array[Dictionary] = []
	for m in _markers:
		var s := _cam.screen_of(m["world"])
		if s == Vector2.INF:
			continue
		var k := 1.0 - float(m["ttl"]) / total
		var at := s + Vector2(0.0, -float(hm["rise_px"]) * k - float(hm["stack_step_px"]) * float(m["slot"]))
		var tw: float = float(m["tw"]) + tick_w + tick_gap
		var box := Rect2(at.x - tw * 0.5, at.y - float(fs), tw, float(fs) * 1.25)
		var base: Variant = _stack_base(m, placed)
		if base != null:
			box.position.x = float(base["col_x"])   # every row of a stack starts at the same x (no ragged edge)
		else:
			box = InfoPlates.clear_of(box, _avoid, _view_size().x, clear)
			box.position.x = roundf(box.position.x)
		m["col_x"] = box.position.x
		placed.append(m)
		for _pass in 6:   # plates that land on each other stack upward instead (the plate is the box plus its pad)
			var moved := false
			for o in out:
				if _plate_rect(box, pad).intersects(_plate_rect(o["box"], pad)):
					box.position.y = (o["box"] as Rect2).position.y - box.size.y - pad * 2.0 - 2.0
					moved = true
			if not moved:
				break
		box.position.y = maxf(box.position.y, pad * 0.5)   # never above the top of the screen
		out.append({"m": m, "box": box})
	return out


## The plate drawn behind a marker box: the box grown by [param pad] sideways and half of it up and down.
static func _plate_rect(box: Rect2, pad: float) -> Rect2:
	return Rect2(box.position - Vector2(pad, pad * 0.5), box.size + Vector2(pad * 2.0, pad))


## Enforces `hit_marker.max_stack` on **screen columns**: rows whose plates touch form one column (neighbouring places, a fading row under a new one, a
## zoomed-out camera all end up in one), and a column holds at most [param max_stack] rows; the oldest rows over that are removed from [member _markers].
## [param rows] = [method _place_hit_markers]. True when something was removed.
func _cap_marker_columns(rows: Array[Dictionary], max_stack: int) -> bool:
	var pad := float((_cfg["hit_marker"] as Dictionary)["plate_pad_px"])
	var n := rows.size()
	var comp: Array[int] = []
	comp.resize(n)
	for i in n:
		comp[i] = i
	var reach := pad * 0.5 + 2.0   # two rows are one column when their plates are at most the layout's row gap (pad + 2 px) apart
	for i in n:   # union of the rows whose (slightly grown) plates touch
		var ri := _plate_rect(rows[i]["box"], pad).grow(reach)
		for j in range(i + 1, n):
			if ri.intersects(_plate_rect(rows[j]["box"], pad).grow(reach)):
				var a := comp[i]
				var b := comp[j]
				if a != b:
					for q in n:
						if comp[q] == b:
							comp[q] = a
	var drop: Array[Dictionary] = []
	var seen: Dictionary = {}
	for i in n:
		var c := comp[i]
		if seen.has(c):
			continue
		seen[c] = true
		var members: Array[int] = []
		for q in n:
			if comp[q] == c:
				members.append(q)
		for q in members.size() - max_stack:   # the rows are oldest first: the first ones go
			drop.append(rows[members[q]]["m"])
	for m in drop:
		_markers.erase(m)
	return not drop.is_empty()


## The older marker of [param placed] (this frame's, oldest first) that [param m] stacks on: the first one within `hit_marker.stack_radius_m` of it, or null
## when [param m] starts a stack. Its `col_x` is the column of the whole stack.
func _stack_base(m: Dictionary, placed: Array[Dictionary]) -> Variant:
	var r := float((_cfg["hit_marker"] as Dictionary)["stack_radius_m"])
	var pm := Vector2((m["world"] as Vector3).x, (m["world"] as Vector3).z)
	for o in placed:
		if Vector2((o["world"] as Vector3).x, (o["world"] as Vector3).z).distance_to(pm) <= r:
			return o
	return null


## The screen boxes a hit marker keeps clear of this frame ([member _avoid]): the HP bars and Alt plates of the tanks, and the HP bars over
## damaged wave units. Only built while a marker is up.
func _collect_avoid() -> void:
	_avoid.clear()
	if _plates.visible:
		_avoid.append_array(_plates.plate_rects())
	var ub: Dictionary = (_cfg["match"] as Dictionary).get("unit_bar", {})
	if _match.state.match_mode and not ub.is_empty():
		for u in _match.state.units:
			if not u.is_active() or u.hp >= u.max_hp or not _sight.unit_shown(u):
				continue
			var sp := _cam.screen_of(ViewUtil.v3(u.pos, u.def.height_m + float(ub["above_m"])))
			if sp == Vector2.INF:
				continue
			var w := float(ub["structure_width_px" if u.is_structure() else "width_px"])
			var h := float(ub["structure_height_px" if u.is_structure() else "height_px"])
			_avoid.append(Rect2(sp.x - w * 0.5, sp.y, w, h))


func _draw_bot_debug() -> void:
	var c: Dictionary = _cfg["bot_debug"]
	var color := ViewUtil.color(c["color"])
	var pos := Vector2(float(c["left_px"]), float(c["top_px"]) + float(c["font_size"]))
	if not match_bots.is_empty():
		_draw_match_bot_debug(c, pos, color)
		return
	if bot == null:
		_text(pos, "bot: none (still target)", int(c["font_size"]), color)
		return
	var b := bot.bot
	var target := "-" if b.target_id < 0 else str(b.target_id)
	_text(pos, "bot %s | %s | fire block: %s | target: %s" % [bot.level, b.last_behaviour, b.fire_block, target],
		int(c["font_size"]), color)
	if not b.errors.is_empty():
		_text(pos + Vector2(0.0, float(c["font_size"]) + 4.0), "bot errors: " + ", ".join(b.errors), int(c["font_size"]),
			ViewUtil.color(c["error_color"]))
	var s := _cam.screen_of(ViewUtil.v3(b.aim_point, 0.0))
	if s == Vector2.INF:
		return
	var r := float(c["marker_radius_px"])
	var lw := float(c["marker_line_px"])
	var mc := ViewUtil.color(c["marker_color"])
	draw_arc(s, r, 0.0, TAU, 24, mc, lw, true)
	draw_line(s + Vector2(-r, -r), s + Vector2(r, r), mc, lw)
	draw_line(s + Vector2(-r, r), s + Vector2(r, -r), mc, lw)
	_text(s + Vector2(r + 4.0, -r), "bot aim", int(c["marker_font_size"]), mc)


## F3 in a match with bots: a header line (level, seats, how many have data errors) and a label over every bot tank the player may see: an ally
## that is alive and on screen, an enemy only while the player's team sees it ([method debug_labels]): seat, role, lane and what its match
## brain does now (`hud.json` `bot_debug` `match_text` / `tag_text`).
func _draw_match_bot_debug(c: Dictionary, pos: Vector2, color: Color) -> void:
	var errors := 0
	var level := ""
	for id: int in match_bots:
		var mb := (match_bots[id] as MatchBotController)
		level = mb.level
		if not mb.bot.errors.is_empty():
			errors += 1
	_text(pos, str(c["match_text"]) % [level, match_bots.size(), errors], int(c["font_size"]),
		ViewUtil.color(c["error_color"]) if errors > 0 else color)
	var width := float(c["tag_width_px"])
	for label in debug_labels():
		var at: Vector2 = label["screen"]
		_text(at + Vector2(-width * 0.5, float(c["tag_font_size"]) * float(c["tag_drop_mult"])), str(label["text"]), int(c["tag_font_size"]),
			color, HORIZONTAL_ALIGNMENT_CENTER, width)


## The F3 labels `[{id, screen, text}]` of the bot tanks: the living allies on screen, and an enemy bot only while the player's team sees it
## (the same rule as the name tags and the enemy HP bars: the overlay must not show fogged positions or modes). `screen` is under the tank.
func debug_labels() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _match == null or _cam == null or match_bots.is_empty() or not _cfg.has("bot_debug"):
		return out
	var c: Dictionary = _cfg["bot_debug"]
	var own_team := _match.state.tanks[_own_id].team
	var shown_enemies := enemy_bar_ids()
	var skirmish := _match.state.match_rules != null and _match.state.match_rules.skirmish
	for id: int in match_bots:
		var t := _match.state.tanks[id]
		if not t.alive or not _on_screen(t):
			continue
		if t.team != own_team and not shown_enemies.has(id):
			continue
		var mb := (match_bots[id] as MatchBotController)
		var s := _cam.screen_of(ViewUtil.v3(_tank_ground(id), 0.0))   # under the tank: the name tag stays readable above it
		if s != Vector2.INF:
			var role: String = mb.bot.role if mb.bot.role != "" else "-"
			if skirmish:   # a skirmish bot has no lane (it is "L-1" in the lane tag)
				out.append({"id": id, "screen": s, "text": str(c["tag_text_skirmish"]) % [id, role, String(mb.bot.mode)]})
			else:
				out.append({"id": id, "screen": s, "text": str(c["tag_text"]) % [id, role, mb.bot.lane, String(mb.bot.mode)]})
	return out


func _draw_banner() -> void:
	if end_state != End.NONE and not menu_open:
		var b: Dictionary = _cfg["end_banner"]
		var won := end_state == End.WON
		var y := size.y * float(b["y_frac"])
		_text(Vector2(0.0, y), end_banner_text(), int(b["font_size"]),
			Color.WHITE if match_draw else ViewUtil.color(b["win_color"] if won else b["lose_color"]), HORIZONTAL_ALIGNMENT_CENTER, size.x)
		_text(Vector2(0.0, y + float(b["sub_font_size"]) * 1.6), "R = restart    Esc = menu", int(b["sub_font_size"]),
			Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, size.x)


## The end banner's headline: "YOU WIN" / "YOU LOSE"; "TARGET DESTROYED" only against a still target (no bot: target
## practice, B023). Empty while the fight is on.
func end_banner_text() -> String:
	if _match != null and _match.state.match_mode and end_state != End.NONE:
		var m: Dictionary = _cfg["match"]
		if match_draw:
			return str(m["draw_text"])
		return str(m["win_text"] if end_state == End.WON else m["lose_text"])
	match end_state:
		End.WON:
			return "TARGET DESTROYED" if bot == null else "YOU WIN"
		End.LOST:
			return "YOU LOSE"
	return ""


## Text with a dark outline for readability over any ground. [param outline] / [param outline_color] default to the
## HUD-wide `text_outline_px` / `text_outline_color`; [param dx] shifts the text sideways (used to centre in a wide box).
func _text(pos: Vector2, text: String, font_size: int, color: Color,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, outline: int = -1,
		outline_color: Color = Color(0, 0, 0, -1), dx: float = 0.0) -> void:
	HudText.draw(self, _font, _cfg, pos, text, font_size, color, align, width, outline, outline_color, dx)

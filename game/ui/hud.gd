class_name Hud
extends Control
## The duel HUD: the world-anchored things drawn in one pass (reticle with the predicted result and range, the reload arc around the
## reticle with magazine pips, enemy HP bars and name tags when the plates are off, hit markers at impact points, edge arrows, hit
## directions, the end banner) plus the regrouped HUD parts it owns and exposes (ADR 0044): the tank cluster ([TankCluster]: HP, Q / E,
## items, crew line, statuses), the one message slot ([MessageSlot], every toast goes there), the event feed ([EventFeed]: kills, with
## gold) and the Alt panel ([AltPanel]: hit log and crew skills); also the crew menu ([CrewMenu], C) and the blinded overlay
## ([BlindOverlay]); here: the BLINDED tag over a blinded enemy. The info plates ([InfoPlatesLayer]) and the threat cue ([ThreatCueLayer], around
## the own hull) are two more helper layers (ADR 0043; settings [member plates_mode], [member threat_cue_on]).
## Fair view (ADR 0016): enemy bars, team markers and edge arrows only for enemies the team sees ([SightView]); team
## markers keep tanks readable when zoomed out; a hit from an unseen shooter shows a direction arc. An optional debug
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
## True keeps the ALT stats cards on without the key (`--show-stats`, for screenshots).
var stats_forced: bool = false
## How the shot is shown along the aim line: a [SpreadPreview] mode, `line` or `band` (`hud.json` `spread_preview.mode` at start; the
## pause menu and `--spread-preview` set it; kept across matches in the session).
var spread_mode: String = "line"
## Screen position the HUD uses instead of the mouse for the cursor / reload ring (`Vector2.INF` = the real mouse): the duel
## sets it to the leashed aim cursor every frame ([AimLeash], ADR 0048) and to a fixed point for screenshots (`--aim-at`).
var cursor_override: Vector2 = Vector2.INF
## The "Info plates" setting ([InfoPlates.MODES]: `full`, `compact`, `off`; `hud.json` `info_plates.default_mode` at start, the pause menu and
## `--info-plates=` set it). On, the plates replace the enemy HP bars and the bot name tags over the tanks.
var plates_mode: String = "full"
## The "Threat cue" setting (`hud.json` `threat_cue.default_on` at start, the pause menu and `--threat-cue=` set it).
var threat_cue_on: bool = true

var _cull: PreviewCull = null     # the obstacles near the shot preview's rays (a big map has hundreds)
var _spread: Dictionary = {}       # the last SpreadPreview.sample of the frame ({} while there is no aim line)
var _spread_at_ms: int = 0         # ... and when (wall clock; view only)
var _spread_key: Array = []        # what _spread was sampled for: tick, aim point, turret, bloom
var _aim_text: String = ""         # the number of the predicted result at the reticle (mode line), "" = none
var _aim_text_color: Color = Color.WHITE
var _aim_key: Vector3i = Vector3i(-1, 0, 0)   # what _aim_text was built for (result index, percent, damage): rebuilt only on a change
var _aim_text_w: float = 0.0
var _range_m: int = -1             # the range shown at the reticle, rounded, and its text and width (rebuilt on a change)
var _range_text: String = ""
var _range_w: float = 0.0
var _respawn_secs: int = -1       # the respawn seconds the slot's status line shows (-1 = none, [constant PROTECTED_STATUS] = spawn protected)
var _own_ring: PackedVector2Array = PackedVector2Array()
var _shield_ring: PackedVector2Array = PackedVector2Array()   # B193: reused ring of a spawn protected tank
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
var _cards: StatCardsLayer = StatCardsLayer.new()
var _plates: InfoPlatesLayer = InfoPlatesLayer.new()
var _threat: ThreatCueLayer = ThreatCueLayer.new()
var _aim_target: int = -1          # the intended target of the aim line of the last frame (-1 = none): the plates' aimed tank

## An entry of the crew menu was clicked (0-based); the duel turns it into the pick command.
signal crew_card_clicked(index: int)
## An item slot of the tank cluster was clicked (0-based); the duel turns it into `queue_item`.
signal item_slot_clicked(slot: int)


## [param tank_cfg] = `world.json` `tank` (hit heights); [param ability_keys] = `controls.json` `abilities.keys` (the key names on the
## ability tiles); [param item_keys] = `controls.json` `item_keys` (the keys on the item slots); [param crew_menu_key] / [param pick_keys] =
## `controls.json` `crew_menu_key` / `abilities.pick_keys` (the crew menu and the pending-picks marker).
func setup(db: DataDB, hud_cfg: Dictionary, tank_cfg: Dictionary, ability_keys: Dictionary = {"Q": "Q", "E": "E"},
		item_keys: Array = ["1", "2", "3", "4", "5", "6"], crew_menu_key: String = "C", pick_keys: Array = ["1", "2", "3"]) -> void:
	_db = db
	_cfg = hud_cfg
	_tank_cfg = tank_cfg
	spread_mode = String((hud_cfg["spread_preview"] as Dictionary)["mode"])
	plates_mode = String((hud_cfg["info_plates"] as Dictionary)["default_mode"])
	threat_cue_on = bool((hud_cfg["threat_cue"] as Dictionary)["default_on"])
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_blind.setup(hud_cfg)
	add_child(_blind)   # behind this control's own drawing (show_behind_parent)
	_cluster.setup(hud_cfg, ability_keys, item_keys)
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
	_cards.setup(hud_cfg, db)
	# the cards are children, so they draw after (over) the HUD's own _draw: the aim line, the bars and the hit markers never cross a card
	add_child(_cards)
	_plates.setup(hud_cfg, db)
	_plates.show_behind_parent = true
	_plates.own_rect_provider = _own_screen_rect
	add_child(_plates)
	_threat.setup(hud_cfg)
	_threat.show_behind_parent = true
	add_child(_threat)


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
	_cards.bind(match, own_id, cam, views, sight, ctrl)
	_plates.bind(match, own_id, cam, views, sight)
	_threat.bind(match, own_id, cam, views, sight, _cull)
	_aim_target = -1


## Hides the match parts (back to the start panel).
func unbind() -> void:
	active = false
	_reset_spread_cache()
	_cluster.unbind()
	_alt.unbind()
	_feed.clear()
	crew_menu.unbind()
	_blind.unbind()
	_cards.unbind()
	_plates.unbind()
	_threat.unbind()
	match_bots = {}


## Forgets the cached spread sample (a new match or the start panel: it belongs to the old match's tanks and tick).
func _reset_spread_cache() -> void:
	_spread = {}
	_spread_key = []
	_spread_at_ms = 0
	_aim_text = ""
	_aim_key = Vector3i(-1, 0, 0)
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
	_feed.set_bottom_y(minimap_rect.position.y - float(HudFrame.layout()["feed"]["gap_px"]))
	_alt.set_bottom_y(_feed.bottom_y())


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
			&"shell_hit":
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


## One `shell_hit`: the hit marker and log line, and the direction arc for a hit on the own tank by a shooter we do not see. A hit on a
## tank has `target` >= 0; a hit on a wave unit or structure has `target` -1 and `unit` (shown only for the team's own tanks' shots).
## `owner` is -1 for a unit's shell (`owner_unit`): such an id never indexes the tank list.
func _on_shell_hit(d: Dictionary) -> void:
	var hm: Dictionary = _cfg["hit_marker"]
	var own := _match.state.tanks[_own_id]
	var p := Vector2(float(d["point"][0]), float(d["point"][1]))
	var shell_dir: Variant = _shell_dirs.get(int(d["shell"]))
	_shell_dirs.erase(int(d["shell"]))
	var owner_id := int(d["owner"])
	var owner_unit := int(d.get("owner_unit", -1))
	var target_id := int(d["target"])
	var generic := false
	var y := 0.0
	var target_name := ""
	if target_id >= 0:
		var target: TankState = _match.state.tanks[target_id]
		var shooter_team := _shooter_team(owner_id, owner_unit)
		if target_id == _own_id and shell_dir != null and shooter_team != own.team and not _shooter_seen(owner_id, owner_unit):
			# hit by an enemy shooter we do not see (never by an ally): show where the shell came from (its flight reversed)
			_hit_dirs.append({"dir": -(shell_dir as Vector2), "ttl": float((_cfg["hit_direction"] as Dictionary)["duration_s"])})
		if not _sight.hit_shown(_match.state, target, owner_id):
			return
		generic = _sight.hit_generic(_match.state, target, owner_id)
		var part: String = "hull" if generic else String(d["part"])   # a blind hit does not tell the part either
		y = TankView.hit_height(target.def, part, _tank_cfg) + float(hm["lift_m"])
		target_name = _log_name(target.id, generic)
	else:
		if owner_id < 0 or _match.state.tanks[owner_id].team != own.team:
			return   # a hit on a wave unit shows only for the team's own tanks' shots
		var u := _match.state.unit(int(d.get("unit", -1)))
		y = float(d["hit_height"]) + float(hm["lift_m"])
		target_name = u.def.name if u != null else "?"
	var result: String = d["result"]
	var at := ViewUtil.v3(p, y)
	# markers of hits close together stack upward instead of overprinting each other
	var slot := 0
	for other: Dictionary in _markers:
		if Vector2(other["world"].x, other["world"].z).distance_to(p) <= float(hm["stack_radius_m"]):
			slot += 1
	var mcolor := ViewUtil.color(hm["generic_color"]) if generic else HudSkin.shared().color(_RESULT_COLOR[result])   # the pen scale, never amber
	var mtext: String = hm["generic_text"] if generic else HitFeedback.marker_text(d, hm)
	_markers.append({
		"world": at, "text": mtext, "tw": _font.get_string_size(mtext, HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(hm["font_size"])).x,
		"color": mcolor, "tank": target_id,
		"ttl": float(hm["duration_s"]), "damage": 0 if generic else int(d["damage"]), "slot": slot,
	})
	_alt.add_hit(HitFeedback.log_line(d, _log_name_of_shooter(owner_id, owner_unit), target_name, hm, _cfg["hit_log"], generic), mcolor)


## The team of the shooter of a shell: tank [param owner_id], else wave unit [param owner_unit] (-1 when neither is known).
func _shooter_team(owner_id: int, owner_unit: int) -> int:
	if owner_id >= 0:
		return _match.state.tanks[owner_id].team
	var u := _match.state.unit(owner_unit)
	return u.team if u != null else -1


## True when the shooter (tank or unit) is not the enemy's, or the enemy was in sight (so a hit from it shows no direction arc).
func _shooter_seen(owner_id: int, owner_unit: int) -> bool:
	if owner_id >= 0:
		return _sight.was_seen(owner_id)
	return _sight.unit_was_seen(owner_unit)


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


## True while the ALT stats cards are drawn: the `show_stats` key is held (or `--show-stats`), a fight is on and no menu is open.
func stats_wanted() -> bool:
	return active and _match != null and not menu_open and (stats_forced or Input.is_action_pressed(&"show_stats"))


func _process(delta: float) -> void:
	_blind.visible = active and _match != null
	crew_menu.visible = active and not menu_open and _match != null
	crew_menu.place_above(_cluster.panel_rect())
	_slot.visible = active
	_update_respawn()
	_feed.visible = active and _match != null
	_alt.set_shown(stats_wanted())
	if _alt.visible:
		_alt.set_right_limit(_feed.left_x())
	_cards.visible = stats_wanted()
	if _cards.visible:
		_cards.set_enemy_ids(enemy_bar_ids())
	var fighting := active and _match != null
	_plates.visible = fighting and plates_mode != "off" and not _cards.visible
	_plates.mode = plates_mode
	_plates.reticle = _reticle_screen if not menu_open else Vector2.INF
	_plates.cursor = _cursor_screen if not menu_open else Vector2.INF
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
	if own.alive:
		_draw_own_ring(own)
	_draw_spawn_shields(own)
	_cards.aim_a = Vector2.INF
	_cards.keepout = Rect2()
	if plates_mode == "off" and not _cards.visible:   # the info plates carry the HP and the name (and the bot's role is on the F3 overlay)
		_draw_enemy_bars(own)
		_draw_name_tags()
	_draw_blinded_tags()
	_draw_edge_arrows()
	_draw_hit_directions()
	_draw_hit_markers()
	_aim_target = -1
	if own.alive and not menu_open:
		_draw_aim_line(own)
		_draw_reticle(own)
	if bot_debug:
		_draw_bot_debug()
	_draw_banner()


# --- pieces ---------------------------------------------------------------------------------------------------

## The ammo kind the next shell of [param own] is: a prepared shot's ammo (HVAP -> `apcr`) or the gun's own `default_ammo` (B059: right
## from the start, `heat` for the L/24; the sim has no ammo choice). Reads the sim only.
func ammo_label(own: TankState) -> String:
	return own.mods.prep_ammo if own.mods.prep_ammo != "" else own.def.gun.default_ammo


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
## tank it ends on ([method SpreadPreview.result_color] of [method ShotPreview.predict_hit]; white when it hits no visible
## enemy), normal up to the aim point and fainter beyond it, ending in a landing ring (where the shell comes down or hits) or,
## when a house stops it short of the aim point (a wreck or an ally does not, ADR 0043), a red X. A partly obstructed cone (some of the sampled
## rays are blocked) adds a ring mark where the nearest blocked ray ends and a dashed segment of the obstruction colour on
## the line. Mode `band` adds the band under the line and puts the number at its far end; mode `line` leaves the number to the
## reticle. The spread circle of the gun's present dispersion goes at the aim point. View only: the path, the block rule, the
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
		_pv_pred = ShotPreview.predict_hit(view, own, _pv, _match.rules)
	var pv := _pv
	var c: Dictionary = _cfg["aim_line"]
	var sc: Dictionary = _cfg["spread_preview"]
	_aim_target = int(pv["target"])
	_spread = _spread_sample(own, pv)
	var pred := _pv_pred
	var col := SpreadPreview.result_color(pred, _match.rules.armour.curve_r_min(), sc["result_colors"])
	var texts: Dictionary = sc["texts"]
	var key := _aim_key_of(pred)
	if key != _aim_key:   # the text is rebuilt only when the result, the percent or the damage changed
		_aim_key = key
		_aim_text = SpreadPreview.result_text(pred, texts)
		_aim_text_w = _font.get_string_size(_aim_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(sc["text_size"])).x
	_aim_text_color = col
	var partial: bool = String(_spread["status"]) == "partial"
	_clear_text = str(texts["clear"]) % SpreadPreview.percent(float(_spread["clear_share"])) if partial else ""
	var path: Array[Vector3] = pv["path"]
	var blocked: bool = pv["path_blocked"]
	# the sim plane position is the last tick's: follow the tank's interpolated position so the line does not step at 30 Hz
	var g := _views[_own_id].hull_root.global_position
	var shift := Vector3(g.x - own.pos.x, 0.0, g.z - own.pos.y)
	var faint := col
	faint.a *= float(c["beyond_alpha"])
	var width := float(c["width_px"])
	var split: int = int(pv["aim_index"])
	if split < 0:
		split = path.size() - 1
	if spread_mode == "band":
		var fill := col
		fill.a = float(sc["band_alpha"])
		_draw_spread_band(own, path, split, shift, fill)
	var near := _screen_run(path, 0, split, shift)
	if near.size() >= 2:
		draw_polyline(near, col, width, true)
		_cards.aim_a = near[0]   # the ALT cards keep off this line
		_cards.aim_b = near[near.size() - 1]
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
			draw_arc(end, float(c["landing_radius_px"]), 0.0, TAU, 24, col, float(c["landing_line_px"]), true)
			draw_circle(end, float(c["landing_line_px"]), col)
	if partial:
		_draw_obstruction(own, path, shift)
	if spread_mode == "band":
		var at := _cam.screen_of(path[split] + shift)
		if at != Vector2.INF:
			var w := float(sc["text_w_px"])
			if _aim_text != "":
				_text(at + Vector2(-w * 0.5, float(sc["band_text_dy_px"])), _aim_text, int(sc["band_text_size"]), col,
					HORIZONTAL_ALIGNMENT_CENTER, w)
			if _clear_text != "":
				_text(at + Vector2(-w * 0.5, float(sc["band_text_dy_px"]) - float(sc["band_text_size"]) - 2.0),
					_clear_text, int(sc["clear_text_size"]), ViewUtil.color(sc["obstruction_color"]),
					HORIZONTAL_ALIGNMENT_CENTER, w)
	_draw_spread(own, pv)


const _RESULTS: Array[String] = ["pen", "partial", "chip", "ricochet"]
## The skin colour of a shell result: the pen scale (green pen, yellow partial, grey chip, pale blue ricochet).
const _RESULT_COLOR: Dictionary = {"pen": "pen", "partial": "partial_high", "chip": "chip", "ricochet": "ricochet"}


## What the number text of [param pred] depends on: (result index or -1 without a hit, percent, damage).
func _aim_key_of(pred: Dictionary) -> Vector3i:
	if not bool(pred.get("hit", false)):
		return Vector3i(-1, 0, 0)
	return Vector3i(_RESULTS.find(str(pred["result"])), roundi(float(pred["r"]) * 100.0), int(pred["damage"]))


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


## Mode `band`: quads along the path up to [param split], as wide as the yaw cone at each point ([method SpreadPreview.band]),
## filled with [param fill] (the predicted result's colour at the band's opacity).
func _draw_spread_band(own: TankState, path: Array[Vector3], split: int, shift: Vector3, fill: Color) -> void:
	var sc: Dictionary = _cfg["spread_preview"]
	var b := SpreadPreview.band(path, Vector2(path[0].x, path[0].z), own.turret_yaw, Gun.cone_rad(own),
			float(sc["band_min_half_m"]), 0, split)
	var left: Array[Vector3] = b["left"]
	var right: Array[Vector3] = b["right"]
	for i in range(left.size() - 1):
		var q := PackedVector2Array([_cam.screen_of(left[i] + shift), _cam.screen_of(left[i + 1] + shift),
			_cam.screen_of(right[i + 1] + shift), _cam.screen_of(right[i] + shift)])
		if q.has(Vector2.INF):
			continue
		draw_colored_polygon(q, fill)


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
		var pivot := own.pivot()
		var clamped := pivot + (_ctrl.aim_point - pivot).limit_length(own.def.gun.max_range_m)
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
	if not third_person:
		dist = own.pivot().distance_to(_ctrl.aim_point)
		in_range = dist <= gun.max_range_m   # display only: the range comes from the GunDef
	var col := ViewUtil.color(r["in_range_color"] if in_range else r["out_range_color"])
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
	if spread_mode == "line" and _aim_text != "":
		_text(Vector2(x, y), _aim_text, int(sc["text_size"]), _aim_text_color)
		x += _aim_text_w + float(r["text_gap_px"])
	if not third_person:
		var m := roundi(dist)
		if m != _range_m:
			_range_m = m
			_range_text = "%d m" % m
			_range_w = _font.get_string_size(_range_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(r["range_text_size"])).x
		_text(Vector2(x, y), _range_text, int(r["range_text_size"]), skin.color("text"))
	_cards.keepout = reticle_keepout()
	if spread_mode == "line" and _clear_text != "":
		_text(Vector2(reticle_at.x + float(r["text_dx_px"]), y + float(sc["clear_text_size"]) + 4.0), _clear_text, int(sc["clear_text_size"]),
				skin.color("text_dim"))
	_draw_reload(own, reticle_at, skin)


## The reload as a clear arc around the reticle (about twice the old size, 4 px wide on a dark underlay, so it cannot be mistaken for the
## spread ellipse): a white sweep while loading, a faint full ring when ready; a magazine gun (ADR 0033) has one pip per round under it
## (a dark-rimmed white disc per round left, a hollow ring per round fired); the arc is the magazine reload only (full while rounds are left).
func _draw_reload(own: TankState, at: Vector2, skin: HudSkin) -> void:
	var gun := own.def.gun
	var rr: Dictionary = _cfg["reload_ring"]
	var frac := 1.0 - clampf(own.reload_left_s / gun.reload_s, 0.0, 1.0)
	if gun.is_magazine():
		frac = frac if own.mag_reloading() else 1.0
	var rad := float(rr["radius_px"])
	var width := float(rr["width_px"])
	var text := skin.color("text")
	var dark := ViewUtil.color(rr["bg_color"])
	draw_arc(at, rad, 0.0, TAU, 64, dark, width + 3.0, true)
	if frac >= 1.0:
		draw_arc(at, rad, 0.0, TAU, 64, faded_color(text, float(rr["ready_alpha"])), width, true)
	else:
		draw_arc(at, rad, 0.0, TAU, 64, faded_color(text, 0.2), width, true)
		draw_arc(at, rad, -PI * 0.5, -PI * 0.5 + TAU * frac, 64, text, width, true)
	if gun.is_magazine():
		var n := gun.mag_rounds
		var pr := float(rr["pip_px"])
		var step := pr * 2.0 + float(rr["pip_gap_px"])
		var x0 := at.x - step * float(n - 1) * 0.5
		var py := at.y + rad + width * 0.5 + float(rr["pips_dy_px"])
		for i in n:
			var c := Vector2(x0 + step * float(i), py)
			draw_circle(c, pr + 1.5, dark)
			if i < own.mag_left:
				draw_circle(c, pr, text)
			else:   # a fired round: a hollow ring
				draw_circle(c, pr - 0.5, Color(0, 0, 0, 0.55))
				draw_arc(c, pr - 0.5, 0.0, TAU, 12, faded_color(text, 0.75), 1.5, true)


static func faded_color(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)


## Ids of the enemy tanks that get a name and HP bar: the living enemies the team sees and that are on screen (ADR 0016,
## B066: the ones off screen are edge arrows only).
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


## The own tank's screen box (empty `Rect2()` when it is dead or behind the camera): what an info plate must not cover.
func _own_screen_rect() -> Rect2:
	if _match == null or _cam == null or not _match.state.tanks[_own_id].alive:
		return Rect2()
	return hull_screen_rect(_match.state.tanks[_own_id])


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


func _draw_enemy_bars(own: TankState) -> void:
	var c: Dictionary = _cfg["enemy_bar"]
	for id in enemy_bar_ids():
		var t := _match.state.tanks[id]
		var s := _cam.screen_of(_tank_top(t, float(c["above_m"])))
		if s == Vector2.INF:
			continue
		var w := float(c["width_px"])
		var h := float(c["height_px"])
		# fade out when the cursor or reticle is on top of it (close range: the bar sits right over the reticle)
		var near := minf(s.distance_to(_cursor_screen), s.distance_to(_reticle_screen)) if not menu_open and own.alive else INF
		var fade := clampf(inverse_lerp(float(c["fade_near_px"]), float(c["fade_far_px"]), near), float(c["fade_min_alpha"]), 1.0)
		var modulate_a := Color(1, 1, 1, fade)
		draw_rect(Rect2(s.x - w * 0.5 - 1, s.y - 1, w + 2, h + 2), ViewUtil.color(c["bg"]) * modulate_a)
		draw_rect(Rect2(s.x - w * 0.5, s.y, w * clampf(float(t.hp) / float(t.max_hp), 0.0, 1.0), h), ViewUtil.color(c["fill"]) * modulate_a)
		_text(Vector2(s.x - w, s.y - 4), _name_of(t), int(c["name_size"]), Color(1, 1, 1, fade), HORIZONTAL_ALIGNMENT_CENTER, w * 2.0)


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
			s = _cam.screen_of(_tank_top(t, float((_cfg["enemy_bar"] as Dictionary)["above_m"])))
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
	var bar: Dictionary = _cfg["enemy_bar"]
	for id in enemy_bar_ids():
		var t := _match.state.tanks[id]
		var info := AbilityInfo.blind_info(_match.state, t)
		if not info["on"]:
			continue
		var s := _cam.screen_of(_tank_top(t, float(bar["above_m"])))
		if s != Vector2.INF:
			var lift := float((_cfg["info_plates"] as Dictionary)["blinded_lift_px"]) if plates_mode != "off" else 0.0   # above the plate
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


# --- fair view: markers, edge arrows, hit directions ----------------------------------------------------------

func _view_size() -> Vector2:
	return size if size.x > 1.0 and size.y > 1.0 else get_viewport_rect().size


func _tank_ground(id: int) -> Vector2:
	var p := _views[id].hull_root.global_position
	return Vector2(p.x, p.z)


## Team-coloured markers for tanks whose hull is shorter than `tank_marker.min_px` on screen (zoomed out): own and allied
## tanks, and the enemies the team sees. `[{id, screen, color, alpha}]`; alpha fades in over `fade_px` below the minimum.
func tank_markers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _match == null or _cam == null:
		return out
	var c: Dictionary = _cfg["tank_marker"]
	var own := _match.state.tanks[_own_id]
	for t in _match.state.tanks:
		if not t.alive:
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
		var col_key := "enemy_color" if enemy else ("own_color" if t.id == _own_id else "ally_color")
		var col := ViewUtil.color(c[col_key])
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
		var k := minf(half.x / maxf(absf(v.x), 1.0e-6), half.y / maxf(absf(v.y), 1.0e-6))
		out.append({"id": id, "pos": centre + v * k, "dir": v.normalized(),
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


## Hit-direction arcs `[{angle, alpha, centre}]`: screen angle (rad) around the own tank towards where an unseen
## shooter's shell came from, alpha fading with the remaining time.
func hit_indicators() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _match == null or _cam == null or _hit_dirs.is_empty():
		return out
	var own_ground := _tank_ground(_own_id)
	var centre := _cam.screen_of(ViewUtil.v3(own_ground, 0.0))
	if centre == Vector2.INF:
		return out
	var total := float((_cfg["hit_direction"] as Dictionary)["duration_s"])
	for h in _hit_dirs:
		var toward := _cam.screen_of(ViewUtil.v3(own_ground + (h["dir"] as Vector2) * 10.0, 0.0))
		var angle: float
		if toward == Vector2.INF:   # a shell from behind the third-person camera
			angle = _cam.screen_angle(ViewUtil.v3(own_ground, 0.0), ViewUtil.v3(own_ground + (h["dir"] as Vector2) * 10.0, 0.0))
		elif toward.distance_to(centre) < 1.0e-3:
			continue
		else:
			angle = (toward - centre).angle()
		out.append({"angle": angle, "alpha": clampf(float(h["ttl"]) / total, 0.0, 1.0), "centre": centre})
	return out


func _draw_hit_directions() -> void:
	var c: Dictionary = _cfg["hit_direction"]
	var r := float(c["radius_px"])
	var half := deg_to_rad(float(c["arc_deg"]))
	for h in hit_indicators():
		var col := ViewUtil.color(c["color"])
		col.a *= float(h["alpha"])
		var centre: Vector2 = h["centre"]
		var ang: float = h["angle"]
		draw_arc(centre, r, ang - half, ang + half, 20, col, float(c["width_px"]), true)
		var dir := Vector2.from_angle(ang)
		var side := Vector2(-dir.y, dir.x)
		var base := centre + dir * (r + float(c["width_px"]) * 0.5)
		var a := float(c["arrow_px"])
		draw_colored_polygon(PackedVector2Array([base + dir * a, base + side * a * 0.6, base - side * a * 0.6]), col)


## A ring on the ground round the own hull in the own-team colour (skin `own`): the same in every theme, so the own tank reads among allies
## and half-tracks (`hud.json` `own_marker`). The point array is reused, nothing is allocated per frame.
func _draw_own_ring(own: TankState) -> void:
	if not _fill_own_ring(own):
		return
	var c: Dictionary = _cfg["own_marker"]
	var col := HudSkin.shared().color("own")
	col.a = float(c["alpha"])
	draw_polyline(_own_ring, Color(0, 0, 0, 0.45), float(c["width_px"]) + 2.0, true)
	draw_polyline(_own_ring, col, float(c["width_px"]), true)


## The box round the reticle: its cross and ring, and the prediction and range text to the right of it. The ALT cards and the floating hit
## markers keep out of it (an empty rect while there is no reticle).
func reticle_keepout() -> Rect2:
	if _match == null or _cam == null or menu_open or not _match.state.tanks[_own_id].alive:
		return Rect2()
	var r: Dictionary = _cfg["reticle"]
	var rr: float = float((_cfg["reload_ring"] as Dictionary)["radius_px"]) + 8.0
	return Rect2(_reticle_screen - Vector2(rr, rr), Vector2(rr + 6.0 + float(r["text_dx_px"]) + _aim_text_w + _range_w + float(r["text_gap_px"]), rr * 2.0))


## Fills [member _own_ring] with the screen points of the own-tank ring; false while a point is behind the camera.
func _fill_own_ring(own: TankState) -> bool:
	var c: Dictionary = _cfg["own_marker"]
	return _fill_ring(_own_ring, _tank_ground(_own_id), own.def.bound_radius_m + float(c["pad_m"]), int(c["segments"]))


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
## amber), short and fast. They keep `clear_px` off the enemy HP bars and info plates, and a target whose ALT card is open has none.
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
	var clear := float(hm["clear_px"])
	var plate := Color(0.04, 0.045, 0.04, float(hm["plate_alpha"]))
	_collect_avoid()
	var keep := reticle_keepout()
	if keep.has_area():
		_avoid.append(keep)
	_drawn.clear()
	for m in _markers:
		if _cards.visible and int(m["tank"]) >= 0:
			continue
		var s := _cam.screen_of(m["world"])
		if s == Vector2.INF:
			continue
		var k := 1.0 - float(m["ttl"]) / total
		var a := 1.0 - k * k
		var at := s + Vector2(0.0, -float(hm["rise_px"]) * k - float(hm["stack_step_px"]) * float(m["slot"]))
		var tw: float = float(m["tw"]) + tick_w + tick_gap
		var box := Rect2(at.x - tw * 0.5, at.y - float(fs), tw, float(fs) * 1.25)
		box = InfoPlates.clear_of(box, _avoid, _view_size().x, clear)
		for _pass in 4:   # markers that land on each other stack upward instead
			var moved := false
			for other in _drawn:
				if box.intersects(other):
					box.position.y = other.position.y - box.size.y - pad * 2.0 - 2.0
					moved = true
			if not moved:
				break
		_drawn.append(box)
		var pos := Vector2(box.position.x, box.position.y + float(fs))
		draw_rect(Rect2(box.position - Vector2(pad, pad * 0.5), box.size + Vector2(pad * 2.0, pad)), faded_color(plate, a))
		var tick_col: Color = m["color"]
		tick_col.a = a
		draw_rect(Rect2(pos.x, pos.y - float(fs) * 0.82, tick_w, float(fs) * 0.9), tick_col)
		_text(Vector2(pos.x + tick_w + tick_gap, pos.y), String(m["text"]), fs, faded_color(text_col, a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 2,
				Color(0, 0, 0, 0.8 * a))


## The screen boxes a hit marker keeps clear of this frame ([member _avoid]): the info plates, and the HP bars over damaged wave units and
## (plates off) over enemy tanks. Only built while a marker is up.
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
	if plates_mode == "off":
		var eb: Dictionary = _cfg["enemy_bar"]
		for id in enemy_bar_ids():
			var sp := _cam.screen_of(_tank_top(_match.state.tanks[id], float(eb["above_m"])))
			if sp != Vector2.INF:
				_avoid.append(Rect2(sp.x - float(eb["width_px"]) * 0.5, sp.y - 14.0, float(eb["width_px"]), float(eb["height_px"]) + 14.0))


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

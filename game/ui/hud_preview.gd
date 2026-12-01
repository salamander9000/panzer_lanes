extends Node
## Dev tool (ADR 0044, step 2a): the duel scene with the NEW HUD parts added to its UI layer, so the regrouped layout can be looked at
## (`tools/shot.sh res://game/ui/hud_preview.tscn 40 out.png -- --autostart --mode=match --teams=5v5 --map=lanes_01 --seed=1 [--alt]`;
## `PL_HUD_THEME=map_table|faction_german|faction_allied`, `PL_HUD_WIDTH=edges`). It wires the parts the way step 2b does in
## `duel.gd` / `hud.gd`; the old HUD, the old item bar are hidden. `PL_PREVIEW_SIZE=2580x1080` renders the duel in a SubViewport of that size
## (a wide canvas the Xvfb screen cannot show); `PL_PREVIEW_OUT=/tmp/x.png` then saves it after 45 frames and quits. Not part of the game.

var _duel: Node = null
var _cluster: TankCluster = null
var _slot: MessageSlot = null
var _feed: EventFeed = null
var _alt: AltPanel = null
var _sv: SubViewport = null
var _frames: int = 0


func _ready() -> void:
	if OS.get_environment("PL_HUD_WIDTH") != "":
		HudSkin.shared().set_width(OS.get_environment("PL_HUD_WIDTH"))
	_duel = (load("res://game/duel/duel.tscn") as PackedScene).instantiate()
	var size_env := OS.get_environment("PL_PREVIEW_SIZE")
	if size_env != "":
		var parts := size_env.split("x")
		_sv = SubViewport.new()
		_sv.size = Vector2i(int(parts[0]), int(parts[1]))
		_sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(_sv)
		_sv.add_child(_duel)
	else:
		add_child(_duel)
	await get_tree().process_frame
	await get_tree().process_frame
	if _duel.get("_match") == null:
		return
	var cfg: Dictionary = _duel._cfg
	var ui: CanvasLayer = _duel._ui
	var m: Match = _duel._match
	var pid: int = _duel._player_id
	_duel._hud.visible = false
	_duel._hud.set_process(false)
	_duel._items.visible = false
	_duel._items.set_process(false)
	_cluster = TankCluster.new()
	_cluster.setup(cfg["hud"], cfg["controls"]["abilities"]["keys"], cfg["controls"]["item_keys"])
	ui.add_child(_cluster)
	_cluster.bind(m, pid)
	_slot = MessageSlot.new()
	_slot.setup()
	ui.add_child(_slot)
	_feed = EventFeed.new()
	_feed.setup()
	ui.add_child(_feed)
	_alt = AltPanel.new()
	_alt.setup(cfg["hud"])
	ui.add_child(_alt)
	_alt.bind(m, pid)
	_feed.set_bottom_y(_duel._minimap.canvas_rect().position.y - 10.0)
	_alt.set_bottom_y(_feed.bottom_y())
	_duel._match_hud.set_score(2, 1) if "--score" in OS.get_cmdline_user_args() else null
	var skin := HudSkin.shared()
	_slot.push("Shop: go back to your HQ", "info")
	_feed.model().add_kill("Stuart", skin.color("own_ink"), "Pz II F", skin.color("enemy_ink"), skin.color("slip_text"), 1)
	_feed.model().append_to_victim(1, "  +100 gold", skin.color("gold_ink"))
	_feed.model().add_kill("M8 Greyhound", skin.color("ally_ink"), "Pz II F", skin.color("enemy_ink"), skin.color("slip_text"))
	_feed.model().add_kill("Pz III L", skin.color("enemy_ink"), "Stuart", skin.color("own_ink"), skin.color("slip_text"))
	_alt.add_hit("You -> Pz IV G  hull front  PARTIAL 62 % · 54", skin.color("partial_high"))
	_alt.add_hit("M4 -> You  turret side  PEN 120", skin.color("enemy"))
	if "--alt" in OS.get_cmdline_user_args():
		_alt.set_shown(true)


func _process(_delta: float) -> void:
	_frames += 1
	var out := OS.get_environment("PL_PREVIEW_OUT")
	if out != "" and _sv != null and _frames == 45:
		_sv.get_texture().get_image().save_png(out)
		get_tree().quit()

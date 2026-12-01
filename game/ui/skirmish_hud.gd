class_name SkirmishHud
extends Control
## The skirmish's score line (ADR 0043, `hud.json` `skirmish`): "Kills 4 : 2" at the top centre, the own team's kills first. Reads
## [member MatchState.kills] only; shown in a skirmish match only. The respawn line is the [MatchHud]'s, the end banner the [Hud]'s.

var _cfg: Dictionary = {}
var _hud_cfg: Dictionary = {}
var _match: Match = null
var _own_id: int = 0
var _font: Font = ThemeDB.fallback_font


## [param hud_cfg] = `hud.json`.
func setup(hud_cfg: Dictionary) -> void:
	_hud_cfg = hud_cfg
	_cfg = hud_cfg["skirmish"]
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


## Binds to a new match; shown only in a skirmish.
func bind(p_match: Match, own_id: int) -> void:
	_match = p_match
	_own_id = own_id
	visible = p_match.state.match_rules != null and p_match.state.match_rules.skirmish
	queue_redraw()


## Back to the start panel.
func unbind() -> void:
	_match = null
	visible = false


## "Kills 4 : 2" for [param own_kills] / [param enemy_kills] with the format [param fmt].
static func score_text(fmt: String, own_kills: int, enemy_kills: int) -> String:
	return fmt % [own_kills, enemy_kills]


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if _match == null or not visible:
		return
	var state := _match.state
	var own_team := state.tanks[_own_id].team
	var text := score_text(str(_cfg["text"]), state.kills[own_team], state.kills[1 - own_team])
	var fs := int(_cfg["font_size"])
	HudText.centered(self, _font, _hud_cfg, size.x * 0.5, float(_cfg["top_px"]) + float(fs), text, fs, ViewUtil.color(_cfg["color"]))

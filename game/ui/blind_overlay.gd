class_name BlindOverlay
extends Control
## The own tank is blinded (a Vision Port Shot hit its front): the screen dims, a dark periscope vignette closes in from the edges,
## cracks run from a few impact points, and "BLINDED" with the seconds left sits at the top. Drawn behind the HUD (`show_behind_parent`)
## so the HUD stays readable. The cracks are procedural from a fixed seed (`hud.json` `blind_overlay`); the sim decides when it is
## blinded and for how long ([Abilities.is_blinded], [member StatusState.end_tick]); what the player still sees is the sim's
## personal view ([Vision.visible_enemies_for]).

var _cfg: Dictionary = {}
var _drew_on: bool = false   # the overlay was drawn last frame
var _hud_cfg: Dictionary = {}
var _match: Match = null
var _own_id: int = 0
var _font: Font = ThemeDB.fallback_font
var _cracks: Array = []        # polylines (PackedVector2Array) in 0..1 screen fractions
var _cracks_for: Vector2 = Vector2.ZERO


func setup(hud_cfg: Dictionary) -> void:
	_hud_cfg = hud_cfg
	_cfg = hud_cfg["blind_overlay"]
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	show_behind_parent = true
	visible = false


func bind(match: Match, own_id: int) -> void:
	_match = match
	_own_id = own_id
	visible = true


func unbind() -> void:
	_match = null
	visible = false


func _process(_delta: float) -> void:
	if _match == null:
		return
	var on := is_showing()
	if on or _drew_on:   # not blinded: nothing to draw (one redraw after the blindness ends clears it)
		queue_redraw()
	_drew_on = on


## True while the overlay is drawn (the own tank is alive and blinded); for tests.
func is_showing() -> bool:
	return _match != null and bool(AbilityInfo.blind_info(_match.state, _match.state.tanks[_own_id])["on"])


## The crack polylines in screen fractions `[PackedVector2Array]`: [param rays] jittered rays from each of the origins, each
## [param segments] segments long with a possible side branch. Deterministic for a seed (a view-side RNG).
static func make_cracks(cfg: Dictionary, aspect: float) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cfg["crack_seed"])
	var out: Array = []
	var rays := int(cfg["crack_rays"])
	var segs := int(cfg["crack_segments"])
	var length := float(cfg["crack_length_frac"])
	var jitter := float(cfg["crack_jitter"])
	for origin: Array in cfg["crack_origins"]:
		var o := Vector2(float(origin[0]), float(origin[1]))
		for i in rays:
			var ang := TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / float(rays)
			var pts := PackedVector2Array([o])
			var p := o
			for s in segs:
				ang += rng.randf_range(-jitter, jitter)
				var step := length / float(segs) * rng.randf_range(0.6, 1.3)
				p += Vector2(cos(ang) / aspect, sin(ang)) * step
				pts.append(p)
				if rng.randf() < float(cfg["crack_branch_chance"]) and s > 0:
					var b := ang + rng.randf_range(0.5, 1.0) * (1.0 if rng.randf() < 0.5 else -1.0)
					var bp := p + Vector2(cos(b) / aspect, sin(b)) * step * 1.4
					out.append(PackedVector2Array([p, bp]))
			out.append(pts)
	return out


func _draw() -> void:
	if _match == null:
		return
	var own := _match.state.tanks[_own_id]
	var info := AbilityInfo.blind_info(_match.state, own)
	if not info["on"]:
		return
	var fade_s := float(_cfg["fade_in_s"])
	var k := 1.0 if fade_s <= 0.0 else clampf(float(info["elapsed_s"]) / fade_s, 0.0, 1.0)
	var vp := size
	draw_rect(Rect2(Vector2.ZERO, vp), _scaled("dim_color", k))
	_draw_vignette(vp, k)
	if _cracks.is_empty() or _cracks_for != vp:
		_cracks = make_cracks(_cfg, vp.x / maxf(vp.y, 1.0))
		_cracks_for = vp
	var w := float(_cfg["crack_width_px"])
	for line: PackedVector2Array in _cracks:
		var px := PackedVector2Array()
		for p in line:
			px.append(p * vp)
		draw_polyline(px, _scaled("crack_dark_color", k), w + 2.0, true)
		draw_polyline(px, _scaled("crack_color", k), w, true)
	var lfs := int(_cfg["label_font_size"])
	var y := vp.y * float(_cfg["label_y_frac"])
	HudText.centered(self, _font, _hud_cfg, vp.x * 0.5, y, str(_cfg["label"]), lfs, ViewUtil.color(_cfg["label_color"]))
	var tfs := int(_cfg["time_font_size"])
	HudText.centered(self, _font, _hud_cfg, vp.x * 0.5, y + float(tfs) + 8.0, str(_cfg["time_format"]) % float(info["left_s"]), tfs,
			Color.WHITE)
	var hfs := int(_cfg["hint_font_size"])
	HudText.centered(self, _font, _hud_cfg, vp.x * 0.5, y + float(tfs) + float(hfs) + 18.0, str(_cfg["hint"]), hfs,
			Color(1, 1, 1, 0.8))


func _scaled(key: String, k: float) -> Color:
	var c := ViewUtil.color(_cfg[key])
	c.a *= k
	return c


## A ring of quads from an inner ellipse (transparent) out to beyond the screen corners (the vignette colour).
func _draw_vignette(vp: Vector2, k: float) -> void:
	var n := int(_cfg["vignette_segments"])
	var inner := float(_cfg["vignette_inner"])
	var outer := float(_cfg["vignette_outer"])
	var c := vp * 0.5
	var col := _scaled("vignette_color", k)
	var clear := col
	clear.a = 0.0
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		draw_polygon(PackedVector2Array([c + d0 * c * inner, c + d0 * c * outer, c + d1 * c * outer, c + d1 * c * inner]),
				PackedColorArray([clear, col, col, clear]))

class_name HudPart
extends Control
## Base of the new HUD parts (ADR 0044, `hud_layout.json`): a full-rect, click-through control that draws its panels with the
## skin's styles ([HudSkin]) inside the HUD frame ([HudFrame]). Performance rules every part follows:
## - Static panels live on a child layer ([method _draw_static]) that is redrawn only on a resize or a skin / width change.
## - The dynamic layer ([method _draw], this control) is redrawn only when [method _signature] (a hash of what is shown, read
##   at `refresh_hz`) changed, plus every frame while [method _animating] is true (a cooldown drain, a fade).
## - Data is read from the sim in [method _poll] (at `refresh_hz`), never in `_draw`; `_draw` only paints caches.
## - The frame is recomputed on a resize or a skin change only.
## Subclasses override the virtuals; [method tick] is `_process` and can be called by tests.

## Dynamic redraws requested so far (a test hook: unchanged data must not raise it).
var redraws: int = 0
## Static layer redraws so far (test hook).
var static_redraws: int = 0
## The whole `hud_layout.json`.
var layout_data: Dictionary = {}
var skin: HudSkin = null
## The HUD frame inside this control (see [HudFrame]); the corner panels sit in it.
var frame: Rect2 = Rect2()
## Seconds since the last [method _poll].
var since_poll: float = 0.0
## Screen pixels per canvas unit (4/3 at 2560x1440 and 3440x1440, 1 at 1920x1080): panels, plates and strokes are snapped to whole
## screen pixels with it ([UiPixels]); refreshed on every relayout.
var px_scale: float = 1.0

var _static: Control = Control.new()
var _fade_boxes: Dictionary = {}   # key -> StyleBoxTexture copy with its own tint (a panel drawn at a fading alpha)
var _acc: float = 0.0
var _interval: float = 0.1
var _sig: int = 0
var _sig_valid: bool = false


## Call once before the part is added to the tree. [param layout] defaults to `hud_layout.json`, [param p_skin] to the shared skin.
func setup_part(layout: Dictionary = {}, p_skin: HudSkin = null) -> void:
	layout_data = layout if not layout.is_empty() else HudFrame.layout()
	skin = p_skin if p_skin != null else HudSkin.shared()
	_interval = 1.0 / maxf(float(layout_data["refresh_hz"]), 1.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_static.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_static.set_anchors_preset(Control.PRESET_FULL_RECT)
	_static.show_behind_parent = true   # the panels sit under this control's own drawing
	_static.draw.connect(_on_static_draw)
	add_child(_static)
	skin.changed.connect(_on_skin_changed)
	resized.connect(_relayout_all)
	visibility_changed.connect(func() -> void: set_process(is_visible_in_tree()))
	_relayout_all()


func _exit_tree() -> void:
	if skin != null and skin.changed.is_connected(_on_skin_changed):
		skin.changed.disconnect(_on_skin_changed)


func _enter_tree() -> void:
	if skin != null and not skin.changed.is_connected(_on_skin_changed):
		skin.changed.connect(_on_skin_changed)
	if skin != null and not is_equal_approx(UiPixels.scale_of(self), px_scale):   # now in a viewport with its own scale
		_relayout_all.call_deferred()


func _process(delta: float) -> void:
	tick(delta)


## One frame of work: [method _advance] (cheap timers), then at `refresh_hz` [method _poll] and a redraw when the signature changed,
## and a redraw while [method _animating].
func tick(delta: float) -> void:
	_advance(delta)
	since_poll += delta
	_acc += delta
	var redrew := false
	if _acc >= _interval:
		_acc = fmod(_acc, _interval)
		_poll()
		since_poll = 0.0
		var s := _signature()
		if not _sig_valid or s != _sig:
			_sig = s
			_sig_valid = true
			_redraw()
			redrew = true
	if not redrew and _animating():
		_redraw()


## Forces both layers to redraw (a skin / frame / data reset).
func invalidate() -> void:
	_sig_valid = false
	_static.queue_redraw()
	_redraw()


## Recomputes the frame and the layout, then [method invalidate]. On a resize and on a skin change only.
func _relayout_all() -> void:
	if skin == null:
		return
	px_scale = UiPixels.scale_of(self)
	frame = HudFrame.rect_for(size, skin.width, HudFrame.aspect_of(layout_data))
	_relayout()
	invalidate()


func _redraw() -> void:
	redraws += 1
	queue_redraw()


func _on_skin_changed() -> void:
	_fade_boxes.clear()
	_relayout_all()


func _on_static_draw() -> void:
	static_redraws += 1
	_draw_static(_static)


# --- virtuals -----------------------------------------------------------------------------------------------------------

## Recompute positions from [member frame] / [member size] (not called per frame).
func _relayout() -> void:
	pass


## Cheap per-frame state (timers, ttl); no allocation, no redraw request.
func _advance(_delta: float) -> void:
	pass


## Reads the sim into caches, at `refresh_hz`.
func _poll() -> void:
	pass


## A hash of everything the dynamic layer shows (after [method _poll]); a change requests one redraw.
func _signature() -> int:
	return 0


## True while something moves every frame (a cooldown drain, a fade); the part then redraws each frame.
func _animating() -> bool:
	return false


## Draws the static panels on [param c] (the static layer).
func _draw_static(_c: CanvasItem) -> void:
	pass


# --- helpers ---------------------------------------------------------------------------------------------------------------

## Draws the skin's panel [param panel_name] filling [param rect] on [param c], the edges on whole screen pixels, with the theme's code-drawn
## decoration ([PanelDecor]: the German dash row, the Allied brackets) for the panels that carry it.
func box(c: CanvasItem, panel_name: String, rect: Rect2) -> void:
	var r := UiPixels.snap_rect(rect, px_scale)
	c.draw_style_box(skin.panel(panel_name), r)
	PanelDecor.draw(c, skin, panel_name, r, px_scale)


## Draws panel [param panel_name] at opacity [param a] (a private copy of the style per [param slot], created once, tinted per
## call; dropped on a skin change).
func box_a(c: CanvasItem, panel_name: String, rect: Rect2, a: float, slot: int = 0) -> void:
	var key := panel_name.hash() + slot
	var src := skin.panel(panel_name)
	var sb: StyleBoxTexture = _fade_boxes.get(key)
	if sb == null:
		sb = src.duplicate() as StyleBoxTexture
		_fade_boxes[key] = sb
	sb.modulate_color = Color(src.modulate_color.r, src.modulate_color.g, src.modulate_color.b, src.modulate_color.a * a)
	c.draw_style_box(sb, UiPixels.snap_rect(rect, px_scale))


## Text without a halo (on a panel). [param role] = a font role of the skin.
func put(c: CanvasItem, role: String, pos: Vector2, text: String, font_size: int, color: Color,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	c.draw_string(skin.font(role), pos, text, align, width, font_size, color)


## Text with a thin dark outline (on a bar or over the world); [param outline] px.
func put_halo(c: CanvasItem, role: String, pos: Vector2, text: String, font_size: int, color: Color,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, outline: int = 3) -> void:
	var f := skin.font(role)
	if color.a <= 0.0:
		return
	c.draw_string_outline(f, pos, text, align, width, font_size, outline, HudText.halo_faded(skin.halo_color, color))
	c.draw_string(f, pos, text, align, width, font_size, color)


## A key plate on [param rect] (an odd square, whole pixels): the theme's `decor.badge`: "square" = a black block with a 1 px keyline (German),
## "round" = an antialiased disc with a dark rim (Allied), "texture" = the skin's `key_badge` nine-patch (map table). Returns the plate's rect.
func key_plate(c: CanvasItem, rect: Rect2) -> Rect2:
	var kind := str(skin.decor("badge"))
	var r := UiPixels.odd_square(rect, px_scale)
	var line := UiPixels.stroke(1.0, px_scale)
	match kind:
		"square":
			c.draw_rect(r, skin.color("ink"))
			frame_rect(c, r.grow(-UiPixels.stroke(2.0, px_scale)), line, skin.color("line"))
		"round":
			var ctr := r.get_center()
			c.draw_circle(ctr, r.size.x * 0.5, skin.color("ink"), true, -1.0, true)
			c.draw_circle(ctr, r.size.x * 0.5 - line, skin.color("line"), true, -1.0, true)
		_:
			c.draw_style_box(skin.panel("key_badge"), r)
	return r


## A hollow rectangle: four filled bars of [param thick] canvas units inside [param r] (a stroke that stays on whole pixels).
func frame_rect(c: CanvasItem, r: Rect2, thick: float, color: Color) -> void:
	c.draw_rect(Rect2(r.position, Vector2(r.size.x, thick)), color)
	c.draw_rect(Rect2(Vector2(r.position.x, r.end.y - thick), Vector2(r.size.x, thick)), color)
	c.draw_rect(Rect2(Vector2(r.position.x, r.position.y + thick), Vector2(thick, r.size.y - 2.0 * thick)), color)
	c.draw_rect(Rect2(Vector2(r.end.x - thick, r.position.y + thick), Vector2(thick, r.size.y - 2.0 * thick)), color)


## [param text] centred in [param rect] both ways by its CAP height (capitals and digits: the same margin above and below, whatever the font's
## ascent and descent), on whole pixels. [param outline] > 0 adds the skin's halo of that width.
func put_centred(c: CanvasItem, role: String, rect: Rect2, text: String, font_size: int, color: Color, outline: int = 0) -> void:
	var f := skin.font(role)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	var pos := Vector2(UiPixels.centred_x(rect.get_center().x, w, px_scale),
			UiPixels.cap_baseline(rect.get_center().y, skin.cap_ratio(role), float(font_size), px_scale))
	if outline > 0:
		c.draw_string_outline(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, outline, skin.halo_color)
	c.draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)


## The baseline that puts the cap height of [param role] at [param font_size] on [param centre_y] (see [method UiPixels.cap_baseline]).
func baseline_for(role: String, centre_y: float, font_size: int) -> float:
	return UiPixels.cap_baseline(centre_y, skin.cap_ratio(role), float(font_size), px_scale)


## Width of [param text] in the role font (for centring and panel sizes; call it when the text changes, not every frame).
func text_w(role: String, text: String, font_size: int) -> float:
	return skin.font(role).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x


## `color` with alpha multiplied by [param a].
static func faded(color: Color, a: float) -> Color:
	return Color(color.r, color.g, color.b, color.a * a)

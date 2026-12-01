class_name HudText
extends RefCounted
## Text with a dark outline for readability over any ground, shared by the HUD and its helper controls.


## Draws [param text] on [param canvas] (inside its `_draw`). The outline is the skin's halo ([member HudSkin.halo_px] /
## [member HudSkin.halo_color], `hud_themes.json`; the `cfg` parameter is kept for the signature, `hud.json` `text_outline_*` are
## superseded); [param outline] / [param outline_color] override it (-1 / alpha < 0 = the skin's);
## [param dx] shifts the text sideways (used to centre in a wide box).
static func draw(canvas: CanvasItem, font: Font, _cfg: Dictionary, pos: Vector2, text: String, font_size: int, color: Color,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, outline: int = -1,
		outline_color: Color = Color(0, 0, 0, -1), dx: float = 0.0) -> void:
	var skin := HudSkin.shared()
	var o := skin.halo_px if outline < 0 else outline
	var oc := skin.halo_color if outline_color.a < 0.0 else outline_color
	oc.a *= minf(color.a * 1.5, 1.0)
	var p := pos + Vector2(dx, 0.0)
	canvas.draw_string_outline(font, p, text, align, width, font_size, o, oc)
	canvas.draw_string(font, p, text, align, width, font_size, color)


## Draws [param text] centred horizontally on [param centre_x] with its baseline at [param y].
static func centered(canvas: CanvasItem, font: Font, cfg: Dictionary, centre_x: float, y: float, text: String, font_size: int,
		color: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	draw(canvas, font, cfg, Vector2(centre_x - w * 0.5, y), text, font_size, color)

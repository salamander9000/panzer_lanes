class_name PanelDecor
extends RefCounted
## The decoration the faction panels carry on top of their nine-patch texture, drawn from code in whole screen pixels (the textures would
## stretch it to fractions at 1440: dashes with a stub at the end and an uneven pitch, soft bracket ends): the German stencil dash row under
## the top edge and the Allied corner brackets (`hud_themes.json` `decor.dashes` / `decor.brackets`, named panels only). All sizes are the data's
## numbers at the 1080 base, rounded to whole pixels at scale [param s] (screen pixels per canvas unit).

## The dash row of a panel [param width_px] pixels wide: `[Vector2i(x, w)]` in pixels from the panel's left edge. Whole dashes of `on_px`
## with `off_px` gaps and `inset_px` margins; the count is floored and the remainder is shared by the two ends (an odd remainder widens the
## middle dash, or the middle gap of an even count, by one pixel), so both ends have the same margin and the pitch never varies.
static func dash_layout(width_px: int, inset_px: int, on_px: int, off_px: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var avail := width_px - 2 * inset_px
	var pitch := on_px + off_px
	if avail < on_px or pitch <= 0:
		return out
	var count := (avail + off_px) / pitch
	var rem := avail - (count * on_px + (count - 1) * off_px)
	var side := rem / 2
	var extra := rem - 2 * side   # 0 or 1
	var x := inset_px + side
	for i in count:
		var w := on_px
		if extra == 1 and count % 2 == 1 and i == count / 2:
			w += 1
		out.append(Vector2i(x, w))
		x += w + off_px
		if extra == 1 and count % 2 == 0 and i == count / 2 - 1:
			x += 1
	return out


## The four corner brackets of a [param w_px] x [param h_px] panel: `[Rect2i]` (two bars per corner) in pixels from its top-left.
static func bracket_rects(w_px: int, h_px: int, inset_px: int, arm_px: int, thick_px: int) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	for corner in 4:
		var right := corner % 2 == 1
		var bottom := corner >= 2
		var x0 := (w_px - inset_px - arm_px) if right else inset_px
		var y0 := (h_px - inset_px - thick_px) if bottom else inset_px
		out.append(Rect2i(x0, y0, arm_px, thick_px))   # the horizontal arm
		var vx := (w_px - inset_px - thick_px) if right else inset_px
		var vy := (h_px - inset_px - arm_px) if bottom else inset_px
		out.append(Rect2i(vx, vy, thick_px, arm_px))   # the vertical arm (the corner pixels belong to both arms)
	return out


## Draws the decoration of panel [param panel_name] of [param skin] over [param rect] (canvas units, edges already on whole pixels) on [param c];
## [param s] = screen pixels per canvas unit. Nothing for a panel the theme names no decoration for.
static func draw(c: CanvasItem, skin: HudSkin, panel_name: String, rect: Rect2, s: float) -> void:
	var tint := skin.panel(panel_name).modulate_color
	var d := skin.decor_block("dashes")
	if not d.is_empty() and (d["panels"] as Array).has(panel_name):
		var col := ViewUtil.color(d["color"]) * tint
		var w_px := roundi(rect.size.x * s)
		var y_px := roundf(rect.position.y * s) + float(roundi(float(d["y_px"]) * s))
		var h := float(maxi(roundi(float(d["h_px"]) * s), 1))
		for seg in dash_layout(w_px, roundi(float(d["inset_px"]) * s), roundi(float(d["on_px"]) * s), roundi(float(d["off_px"]) * s)):
			c.draw_rect(Rect2((roundf(rect.position.x * s) + float(seg.x)) / s, y_px / s, float(seg.y) / s, h / s), col)
	var b := skin.decor_block("brackets")
	if not b.is_empty() and (b["panels"] as Array).has(panel_name):
		var col := ViewUtil.color(b["color"]) * tint
		var ox := roundf(rect.position.x * s)
		var oy := roundf(rect.position.y * s)
		for r in bracket_rects(roundi(rect.size.x * s), roundi(rect.size.y * s), roundi(float(b["inset_px"]) * s),
				roundi(float(b["arm_px"]) * s), maxi(roundi(float(b["thick_px"]) * s), 1)):
			c.draw_rect(Rect2((ox + float(r.position.x)) / s, (oy + float(r.position.y)) / s, float(r.size.x) / s, float(r.size.y) / s), col)

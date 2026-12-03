class_name UiPixels
extends RefCounted
## Whole-pixel helpers of the HUD ("UI pixel rules"). The canvas is laid out at 1920x1080 and stretched, so at 2560x1440 (and 3440x1440) one
## canvas unit is 4/3 screen pixels: sizes and strokes that were whole pixels at 1080 become fractions and plates, glyphs and strokes blur or
## land half a pixel off. Everything that should look crisp is therefore snapped in SCREEN pixels: its edges on whole pixels, strokes whole
## pixels wide, centred glyphs on odd sizes. [param s] below = screen pixels per canvas unit ([method scale_of]); every function is pure.

## Smaller scales than this are taken as "no real window": the helpers then work in canvas units (scale 1).
const MIN_SCALE: float = 0.5

## Screen pixels per canvas unit of [param node]'s viewport (1 without a viewport or in a headless test).
static func scale_of(node: CanvasItem) -> float:
	if node == null or not node.is_inside_tree():
		return 1.0
	var vp := node.get_viewport()
	if vp == null:
		return 1.0
	var sc := vp.get_final_transform().get_scale().x
	return sc if sc >= MIN_SCALE else 1.0   # a window below half the base size (a headless test window) is not a layout to snap to


## [param v] (canvas units) moved to the nearest whole screen pixel.
static func snap(v: float, s: float) -> float:
	return roundf(v * s) / s


## [param r] with both edges on whole screen pixels (so its size is a whole number of pixels too).
static func snap_rect(r: Rect2, s: float) -> Rect2:
	var a := Vector2(snap(r.position.x, s), snap(r.position.y, s))
	var b := Vector2(snap(r.end.x, s), snap(r.end.y, s))
	return Rect2(a, b - a)


## The odd whole number of pixels nearest to [param px] (at least 1): a centred glyph on a plate of this size has a middle pixel.
static func odd(px: float) -> int:
	var n := roundi(px)
	if n % 2 != 0:
		return maxi(n, 1)
	return maxi(n + 1 if px >= float(n) else n - 1, 1)


## [param units] (canvas) as an odd whole number of screen pixels, back in canvas units.
static func odd_units(units: float, s: float) -> float:
	return float(odd(units * s)) / s


## [param units] (canvas) as a whole number of screen pixels (at least 1), back in canvas units: a stroke or a bar width.
static func stroke(units: float, s: float) -> float:
	return float(maxi(roundi(units * s), 1)) / s


## The baseline (canvas units) that puts the cap height of a font of [param cap_ratio] x [param size] centred on [param centre_y]: the cap height is rounded to whole
## pixels and the top of the capitals sits on a whole pixel, so a digit or capital has the same margin above and below.
static func cap_baseline(centre_y: float, cap_ratio: float, size: float, s: float) -> float:
	var cap_px := roundf(cap_ratio * size * s)
	var top_px := roundf(centre_y * s - cap_px * 0.5)
	return (top_px + cap_px) / s


## The left x (canvas units) that centres a text of advance [param width] on [param centre_x], on a whole pixel.
static func centred_x(centre_x: float, width: float, s: float) -> float:
	return snap(centre_x - width * 0.5, s)


## A square of an odd whole number of screen pixels (the larger side of [param r] rounded to the nearest odd) centred on [param r], on whole
## pixels: a plate whose middle pixel is its centre, so a centred glyph or star is exactly symmetric.
static func odd_square(r: Rect2, s: float) -> Rect2:
	var n := odd(maxf(r.size.x, r.size.y) * s)
	var left := roundf(r.get_center().x * s - float(n) * 0.5)
	var top := roundf(r.get_center().y * s - float(n) * 0.5)
	return Rect2(left / s, top / s, float(n) / s, float(n) / s)

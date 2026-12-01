class_name HudFrame
extends RefCounted
## The HUD frame (ADR 0044): the rectangle the corner panels sit in. `frame` = a centred 16:9 band as wide as the screen's
## height allows (3440x1440 -> a canvas of about 2580x1080 -> a 1920x1080 frame), `edges` = the whole canvas. The mode is
## [member HudSkin.width] (setting `hud/width`). Pure maths on canvas sizes (the canvas is 1920x1080 at base, stretch
## `canvas_items`, aspect `expand`): the parts recompute it only when they are resized or the skin changes.
## Also the one loader of `data/view/hud_layout.json` ([method layout]).

const MODE_FRAME: String = "frame"
const MODE_EDGES: String = "edges"
const LAYOUT_PATH: String = "res://data/view/hud_layout.json"

static var _layout: Dictionary = {}


## The frame rectangle inside a canvas of [param canvas] px: `edges` = the whole canvas; otherwise a band centred horizontally,
## [param aspect] x the canvas height wide (never wider than the canvas), the full height.
static func rect_for(canvas: Vector2, mode: String, aspect: float = 16.0 / 9.0) -> Rect2:
	if mode == MODE_EDGES:
		return Rect2(Vector2.ZERO, canvas)
	var w := minf(canvas.x, canvas.y * aspect)
	return Rect2(Vector2((canvas.x - w) * 0.5, 0.0), Vector2(w, canvas.y))


## The usable area of [param frame]: [param margin] px in from every edge (corner panels start here).
static func inner(frame: Rect2, margin: float) -> Rect2:
	return frame.grow(-margin)


## `frame.aspect` of the layout data as one number (16:9 -> 1.777...).
static func aspect_of(layout_data: Dictionary) -> float:
	var a: Array = (layout_data["frame"] as Dictionary)["aspect"]
	return float(a[0]) / float(a[1])


## The HUD layout data (`hud_layout.json`), read once.
static func layout() -> Dictionary:
	if _layout.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_PATH))
		if parsed is Dictionary:
			_layout = parsed
		else:
			push_error("HudFrame: cannot read " + LAYOUT_PATH)
	return _layout

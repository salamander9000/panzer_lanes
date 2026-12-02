class_name CursorMode
extends RefCounted
## How the OS mouse cursor looks and behaves in the duel (`data/view/hud.json` `cursor`).
##
## `custom_visible` (default): in the fight the OS cursor stays visible and unconfined, replaced by a small dot image
## (the HUD reticle and reload ring are drawn around it). Steam Remote Play switches to relative mouse mode when a game
## hides the cursor; under Xwayland that left the turret without usable pointer motion (B017). hotf never hides the
## cursor and its mouse works over the same stream.
## `confined_hidden`: the old behaviour (cursor hidden and confined, the HUD draws the dot); kept as a data switch.
## The third-person test camera (F2) always captures the mouse (relative motion yaws the view).
##
## **Aim leash (ADR 0048, [AimLeash]):** with the leash on and its method `virtual` (`controls.json` `aim_leash`), the follow camera in the
## fight captures the mouse too: the OS cursor is hidden, [AimLeash] keeps the cursor as a virtual position moved by the relative motion
## and clamped to the leash circle, and the HUD draws the dot. [method uses_virtual_cursor] says when; the mouse mode and the custom image
## follow it (`custom_visible` / `confined_hidden` apply only without the virtual cursor, e.g. leash off or method `warp`, where the
## visible cursor is warped back by the duel). In menus the cursor is always the visible system arrow.

const CUSTOM_VISIBLE := "custom_visible"
const CONFINED_HIDDEN := "confined_hidden"
const MODES: Array[String] = [CUSTOM_VISIBLE, CONFINED_HIDDEN]
## `controls.json` `aim_leash.method` values.
const LEASH_VIRTUAL := "virtual"
const LEASH_WARP := "warp"


## The mode name from [param cfg] (`hud.json` `cursor`), falling back to `custom_visible` for an unknown value.
static func mode_of(cfg: Dictionary) -> String:
	var m := str(cfg.get("mode", CUSTOM_VISIBLE))
	if m not in MODES:
		push_warning("hud.json cursor.mode '%s' unknown, using %s" % [m, CUSTOM_VISIBLE])
		return CUSTOM_VISIBLE
	return m


## True when the aim cursor is virtual ([AimLeash]): the leash is [param leash_on], its [param method] is `virtual`, in the fight
## ([param playing]) with the follow camera.
static func uses_virtual_cursor(leash_on: bool, method: String, playing: bool, third_person: bool) -> bool:
	return leash_on and method == LEASH_VIRTUAL and playing and not third_person


## The [enum Input.MouseMode] for [param mode] while [param playing] (in the fight, no menu) with the third-person
## camera on or off; [param virtual_cursor] (see [method uses_virtual_cursor]) captures the mouse in the follow camera.
static func mouse_mode_for(mode: String, playing: bool, third_person: bool, virtual_cursor: bool = false) -> Input.MouseMode:
	if not playing:
		return Input.MOUSE_MODE_VISIBLE
	if third_person or virtual_cursor:
		return Input.MOUSE_MODE_CAPTURED
	if mode == CONFINED_HIDDEN:
		return Input.MOUSE_MODE_CONFINED_HIDDEN
	return Input.MOUSE_MODE_VISIBLE


## True when the OS cursor is the dot image (so the HUD doesn't draw its own dot).
static func uses_custom_image(mode: String, playing: bool, third_person: bool, virtual_cursor: bool = false) -> bool:
	return playing and not third_person and not virtual_cursor and mode == CUSTOM_VISIBLE


## The cursor dot: a filled circle of `dot_px` radius in `color` with an `outline_px` ring in `outline_color`,
## centred in a square image (hotspot = [method hotspot_of]).
static func make_image(cfg: Dictionary) -> Image:
	var r := float(cfg["dot_px"])
	var o := float(cfg["outline_px"])
	var side := int(ceil((r + o) * 2.0)) + 2
	var img := Image.create(side, side, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := ViewUtil.color(cfg["color"])
	var oc := ViewUtil.color(cfg["outline_color"])
	var centre := Vector2(side, side) * 0.5
	for y in side:
		for x in side:
			var d := (Vector2(x, y) + Vector2(0.5, 0.5)).distance_to(centre)
			if d <= r:
				img.set_pixel(x, y, c)
			elif d <= r + o:
				img.set_pixel(x, y, oc)
	return img


## Hotspot (pixel under the pointer) of an image from [method make_image].
static func hotspot_of(img: Image) -> Vector2:
	return Vector2(img.get_width(), img.get_height()) * 0.5


## Applies the mode: mouse mode plus the custom dot image (or the system arrow) for the current state.
static func apply(cfg: Dictionary, playing: bool, third_person: bool, dot: Image, virtual_cursor: bool = false) -> void:
	var mode := mode_of(cfg)
	if uses_custom_image(mode, playing, third_person, virtual_cursor):
		Input.set_custom_mouse_cursor(dot, Input.CURSOR_ARROW, hotspot_of(dot))
	else:
		Input.set_custom_mouse_cursor(null)
	Input.mouse_mode = mouse_mode_for(mode, playing, third_person, virtual_cursor)

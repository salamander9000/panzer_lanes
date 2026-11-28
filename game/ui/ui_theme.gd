class_name UiTheme
extends RefCounted
## Theme of the start panel and the pause menu: framed, filled buttons and option buttons so they read on any
## background. Colours and sizes: `data/view/hud.json` `menu`.


## [param menu_cfg] = `hud.json` `menu`.
static func build(menu_cfg: Dictionary) -> Theme:
	var theme := Theme.new()
	var states := {
		"normal": menu_cfg["button_bg"], "hover": menu_cfg["button_hover"], "pressed": menu_cfg["button_pressed"],
		"focus": menu_cfg["button_hover"], "disabled": menu_cfg["button_pressed"],
	}
	for type_name in ["Button", "OptionButton", "CheckButton"]:
		for state: String in states:
			theme.set_stylebox(state, type_name, box(menu_cfg, ViewUtil.color(states[state]), state == "focus"))
		theme.set_color("font_color", type_name, ViewUtil.color(menu_cfg["font_color"]))
		theme.set_color("font_hover_color", type_name, ViewUtil.color(menu_cfg["font_color"]))
		theme.set_color("font_pressed_color", type_name, ViewUtil.color(menu_cfg["font_color"]))
		theme.set_color("font_focus_color", type_name, ViewUtil.color(menu_cfg["font_color"]))
		theme.set_color("font_disabled_color", type_name, ViewUtil.color(menu_cfg["disabled_font_color"]))
	return theme


## Flat box with the menu's border and corner radius; [param bright] draws a lighter border (focus).
static func box(menu_cfg: Dictionary, fill: Color, bright: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	var border := ViewUtil.color(menu_cfg["button_border"])
	sb.border_color = border.lightened(0.35) if bright else border
	sb.set_border_width_all(int(menu_cfg["border_px"]))
	sb.set_corner_radius_all(int(menu_cfg["corner_px"]))
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	return sb

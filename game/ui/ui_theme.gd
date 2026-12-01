class_name UiTheme
extends RefCounted
## Theme of the start panel, the pause menu and the shop: the shared HUD skin ([HudSkin], ADR 0044): textured framed
## panels, buttons and option buttons with the theme's fonts and colours. Everything returned here shares the skin's objects,
## so a theme switch restyles live menus. `menu_cfg` = `hud.json` `menu` is kept for the signature and the flat card boxes.


## A [Theme] for a menu (skin fonts, textured buttons, colours that follow a switch).
static func build(_menu_cfg: Dictionary) -> Theme:
	return HudSkin.shared().make_theme()


## The skin's menu / dialog backdrop (a shared nine-patch; do not edit it).
static func panel_box(_menu_cfg: Dictionary) -> StyleBox:
	return HudSkin.shared().panel("menu_bg")


## Flat box with the menu's border and corner radius, for cards whose fill carries a meaning (the shop's states): the border
## colour is the skin's line colour at the time of the call; [param bright] draws a lighter border (focus).
static func box(menu_cfg: Dictionary, fill: Color, bright: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	var border := HudSkin.shared().color("line")
	sb.border_color = border.lightened(0.35) if bright else border
	sb.set_border_width_all(int(menu_cfg["border_px"]))
	sb.set_corner_radius_all(int(menu_cfg["corner_px"]))
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	return sb

class_name HudSkin
extends RefCounted
## The HUD skin (ADR 0044): fonts, colours, nine-patch panels and icon style of the active theme, from
## `data/view/hud_themes.json`. One shared instance ([method shared]) lives for the whole run.
##
## Live switching without touching the HUD files: every font role is ONE [FontVariation] and every panel name ONE
## [StyleBoxTexture], created once and MUTATED IN PLACE when the theme changes (new base font, texture, margins, tint). So
## `var _font: Font = ThemeDB.fallback_font` in the HUD classes (the fallback font is the shared `numbers` variation, see
## [method install]) and every [Theme] from [method make_theme] follow a switch by themselves; [signal changed] tells code
## that cached other things (colours) to re-read. Nothing here runs per frame and nothing allocates after setup.
##
## Theme choice (`map_table` | `faction`) and the side you play (`german` | `allied`) pick the theme id: `faction` resolves
## through `faction_by_side` (Germany -> `faction_german`, Allies -> `faction_allied`).

## The active theme (fonts, colours, panels, halo) or the width changed; re-read what you cached.
signal changed

const DATA_PATH: String = "res://data/view/hud_themes.json"
const ROLES: Array[String] = ["body", "numbers", "label", "accent", "marker"]
## OpenType tag "wght" (weight axis of a variable font).
const _WGHT_TAG: int = 0x77676874

static var _shared: HudSkin = null

## Choice id of the setting ("map_table" | "faction").
var choice: String = ""
## Side you play: "german" | "allied" (decides what `faction` resolves to).
var side: String = ""
## HUD width id ("edges" = the real screen corners, the default | "frame" = a centred 16:9 band); the layout step reads it.
var width: String = ""
## Resolved theme id of the active skin ("map_table" | "faction_german" | "faction_allied").
var theme_id: String = ""
## Dark outline behind text over the world (px) and its colour.
var halo_px: int = 4
var halo_color: Color = Color(0, 0, 0, 0.85)

var _data: Dictionary = {}
var _fonts: Dictionary = {}       # role -> FontVariation (one instance each, mutated on a switch)
var _caps: Dictionary = {}        # role -> cap height / font size of the active theme
var _boxes: Dictionary = {}       # panel name -> StyleBoxTexture (same)
var _colors: Dictionary = {}      # colour name -> Color of the active theme
var _minimap: Dictionary = {}     # minimap colour name -> Color of the active theme
var _focus_box: StyleBoxFlat = StyleBoxFlat.new()   # focus ring of buttons (border only)
var _res_cache: Dictionary = {}   # path -> loaded Font / Texture2D
var _flat: Texture2D = null       # 1 x 1 white texture behind flat-colour panels
var _forced: bool = false         # force_theme() pinned the side (a tool / screenshot): a match does not change it
var _themes: Array = []           # WeakRef of every Theme from make_theme (their colours follow a switch)


## The one shared skin; created on first use from `hud_themes.json` and the saved [UserSettings], and installed as the
## fallback font ([method install]). An autoload ([code]game/ui/hud_skin_boot.gd[/code]) touches it before any UI exists.
static func shared() -> HudSkin:
	if _shared == null:
		var skin := HudSkin.new()
		skin.load_data(read_data())
		var us := UserSettings.load_from(skin.choice, skin.width)
		skin.set_choice(us.theme)
		skin.set_width(us.width)
		skin.force_theme(OS.get_environment("PL_HUD_THEME"))   # screenshots / tools: map_table | faction_german | faction_allied
		skin.install()
		_shared = skin
	return _shared


## `hud_themes.json` parsed (empty and an error when unreadable).
static func read_data() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not (parsed is Dictionary):
		push_error("HudSkin: cannot read " + DATA_PATH)
		return {}
	return parsed


## Loads [param data] (the `hud_themes.json` dictionary), selects its default choice, the default side and width and applies it.
func load_data(data: Dictionary) -> void:
	_data = data
	choice = str(data.get("default", ""))
	side = str(data.get("default_side", "allied"))
	width = str(data.get("width_default", "edges"))
	_flat = ImageTexture.create_from_image(_white_image())
	for role in ROLES:
		_fonts[role] = FontVariation.new()
	_apply()


## Makes the shared `fallback_font_role` font the engine fallback font, so every `ThemeDB.fallback_font` user follows the skin.
func install() -> void:
	var role := str(_data.get("fallback_font_role", "numbers"))
	ThemeDB.fallback_font = _fonts[role] as Font


## `[{id, label}]` of the settings choices (Map table / Faction).
func choices() -> Array:
	return (_data.get("options", []) as Array).duplicate()


## `[{id, label}]` of the HUD width choices.
func width_choices() -> Array:
	return (_data.get("width_options", []) as Array).duplicate()


## Selects the setting [param id]; false (and nothing changes) for an unknown id.
func set_choice(id: String) -> bool:
	if not _has_id("options", id):
		return false
	if id != choice:
		choice = id
		_apply()
	return true


## Sets the side you play ("german" | "allied"); the `faction` choice then resolves to that side's skin. False for an unknown side.
func set_side(new_side: String) -> bool:
	if not (_data.get("faction_by_side", {}) as Dictionary).has(new_side):
		return false
	if _forced:
		return true
	if new_side != side:
		side = new_side
		if choice == "faction":
			_apply()
	return true


## [method set_side] from a tank's `side` data value ("germany" -> german, "allies" -> allied).
func set_side_of(tank_side: String) -> bool:
	return set_side("german" if tank_side == "germany" else "allied")


## Selects the HUD width id; false for an unknown id.
func set_width(id: String) -> bool:
	if not _has_id("width_options", id):
		return false
	if id != width:
		width = id
		changed.emit()
	return true


## Forces a resolved theme id for tools and screenshots (not saved): `map_table`, or `faction_german` / `faction_allied`
## (choice faction plus that side). Empty or unknown ids do nothing.
func force_theme(id: String) -> void:
	_forced = false
	if id == "map_table":
		set_choice("map_table")
	else:
		for s: String in _data.get("faction_by_side", {}):
			if _data["faction_by_side"][s] == id:
				set_side(s)
				set_choice("faction")
				_forced = true


## The theme id [member choice] and [member side] resolve to.
func resolve() -> String:
	if choice == "faction":
		return str((_data.get("faction_by_side", {}) as Dictionary).get(side, ""))
	return choice


## The shared font of [param role] (body | numbers | label | accent | marker); the same object for the whole run.
func font(role: String) -> FontVariation:
	return _fonts[role] as FontVariation


## A colour of the active theme (`own`, `gold`, `pen`, `warning`, `text`, `halo` ...; one meaning each).
func color(name: String) -> Color:
	return _colors[name] as Color


## The shared nine-patch style of panel [param name] (`menu_bg`, `panel`, `slip`, `button` ...); the same object for the whole run.
func panel(name: String) -> StyleBoxTexture:
	return _boxes[name] as StyleBoxTexture


## A minimap colour of the active theme (`minimap` in `hud_themes.json`: ground, water, ...); alpha -1 when the theme has none.
func minimap_color(name: String) -> Color:
	return _minimap.get(name, Color(0, 0, 0, -1))


## Border-only focus ring for buttons (shared; its colour follows the theme).
func focus_box() -> StyleBoxFlat:
	return _focus_box


## `{panel: StyleBoxTexture, font: FontVariation, size: int, color: Color}` of the number fields (HP, gold, ...).
func number_field() -> Dictionary:
	var nf: Dictionary = _theme()["number_field"]
	return {"panel": panel(str(nf["panel"])), "font": font(str(nf["font"])), "size": int(nf["size"]), "color": ViewUtil.color(nf["color"])}


## `{look: "ink" | "stencil", fill: Color, stroke: Color, stroke_px: int}` of the icons.
func icon_style() -> Dictionary:
	var st: Dictionary = _theme()["icon_style"]
	return {"look": str(st["look"]), "fill": ViewUtil.color(st["fill"]), "stroke": ViewUtil.color(st["stroke"]),
			"stroke_px": int(st["stroke_px"])}


## A decoration switch of the active theme (`decor` in `hud_themes.json`): `knobs` / `dial_scale` (bool), `emblem` (String).
func decor(name: String) -> Variant:
	return _theme()["decor"][name]


## The decoration block [param name] of the active theme (`dashes`, `brackets`), or an empty dictionary when the theme has none.
func decor_block(name: String) -> Dictionary:
	return (_theme()["decor"] as Dictionary).get(name, {})


## Cap height of font [param role] as a fraction of the font size (`hud_themes.json` `fonts.<role>.cap`, measured from the font file):
## what text is centred by, so capitals and digits sit in the middle of a plate whatever the font's ascent / descent.
func cap_ratio(role: String) -> float:
	return float(_caps.get(role, 0.7))


## Label of the active theme ("Map table / radio", ...).
func theme_label() -> String:
	return str(_theme()["label"])


## A new [Theme] for a menu: skin fonts, textured buttons / option buttons / check buttons, popups and labels. It shares the skin's
## font and style objects (so they change in place) and its colours are updated on every switch. Callers may set their own
## `default_font_size` on it.
func make_theme() -> Theme:
	var th := Theme.new()
	th.default_font = font("body")
	for type_name in ["Button", "OptionButton", "CheckButton", "MenuButton"]:
		th.set_stylebox("normal", type_name, panel("button"))
		th.set_stylebox("hover", type_name, panel("button_hover"))
		th.set_stylebox("pressed", type_name, panel("button_pressed"))
		th.set_stylebox("hover_pressed", type_name, panel("button_hover"))
		th.set_stylebox("disabled", type_name, panel("button_disabled"))
		th.set_stylebox("focus", type_name, _focus_box)
	th.set_stylebox("panel", "PanelContainer", panel("menu_bg"))
	th.set_stylebox("panel", "PopupMenu", panel("panel_dark"))
	th.set_stylebox("hover", "PopupMenu", panel("button_hover"))
	_themes = _themes.filter(func(r: WeakRef) -> bool: return r.get_ref() != null)
	_themes.append(weakref(th))
	_fill_theme_colors(th)
	return th


func _has_id(key: String, id: String) -> bool:
	for o: Dictionary in _data.get(key, []):
		if str(o["id"]) == id:
			return true
	return false


func _theme() -> Dictionary:
	return (_data["themes"] as Dictionary)[theme_id]


# --- applying a theme: mutate the shared resources in place ------------------------------------------------------------

func _apply() -> void:
	var id := resolve()
	if id == "" or not (_data.get("themes", {}) as Dictionary).has(id):
		push_error("HudSkin: no theme '%s' (choice %s, side %s)" % [id, choice, side])
		return
	theme_id = id
	var t := _theme()
	var fonts: Dictionary = t["fonts"]
	for role in ROLES:
		_apply_font(_fonts[role] as FontVariation, fonts[role])
		_caps[role] = float((fonts[role] as Dictionary).get("cap", 0.7))
	_colors.clear()
	for name: String in t["colors"]:
		_colors[name] = ViewUtil.color(t["colors"][name])
	_minimap.clear()
	for name: String in t["minimap"]:
		_minimap[name] = ViewUtil.color(t["minimap"][name])
	halo_px = int(t["halo_px"])
	halo_color = _colors["halo"]
	for name: String in t["panels"]:
		if not _boxes.has(name):
			_boxes[name] = StyleBoxTexture.new()
		_apply_panel(_boxes[name] as StyleBoxTexture, t["panels"][name])
	_focus_box.draw_center = false
	_focus_box.set_border_width_all(2)
	_focus_box.border_color = _colors["line"]
	for ref: WeakRef in _themes:
		var th := ref.get_ref() as Theme
		if th != null:
			_fill_theme_colors(th)
	changed.emit()


func _apply_font(fv: FontVariation, spec: Dictionary) -> void:
	var base := _load_res(str(spec["file"])) as Font
	if base != null:
		fv.base_font = base
	fv.variation_opentype = {_WGHT_TAG: float(spec["weight"])} if spec.has("weight") else {}
	fv.spacing_glyph = int(float(spec.get("spacing_px", 0.0)))
	var trim := int(float(spec.get("line_trim_px", 0.0)))   # Oswald's lines are 47 % taller than the typewriter's: menus would grow
	fv.spacing_top = -trim
	fv.spacing_bottom = -trim


func _apply_panel(sb: StyleBoxTexture, spec: Dictionary) -> void:
	var tint := ViewUtil.color(spec["modulate"])
	if spec.has("texture"):
		sb.texture = _load_res(str(spec["texture"])) as Texture2D
	else:
		sb.texture = _flat
		tint *= ViewUtil.color(spec["color"])
	sb.modulate_color = tint
	var m: Array = spec["margins"]
	sb.texture_margin_left = float(m[0])
	sb.texture_margin_top = float(m[1])
	sb.texture_margin_right = float(m[2])
	sb.texture_margin_bottom = float(m[3])
	var c: Array = spec["content_margins"]
	sb.content_margin_left = float(c[0])
	sb.content_margin_top = float(c[1])
	sb.content_margin_right = float(c[2])
	sb.content_margin_bottom = float(c[3])
	var axis: Array = spec.get("axis", ["stretch", "stretch"])
	sb.axis_stretch_horizontal = _axis_mode(str(axis[0]))
	sb.axis_stretch_vertical = _axis_mode(str(axis[1]))
	sb.draw_center = true


func _axis_mode(name: String) -> StyleBoxTexture.AxisStretchMode:
	match name:
		"tile":
			return StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		"tile_fit":
			return StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	return StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH


func _fill_theme_colors(th: Theme) -> void:
	var text := color("text")
	for type_name in ["Button", "OptionButton", "CheckButton", "MenuButton"]:
		th.set_color("font_color", type_name, text)
		th.set_color("font_hover_color", type_name, text)
		th.set_color("font_pressed_color", type_name, text)
		th.set_color("font_hover_pressed_color", type_name, text)
		th.set_color("font_focus_color", type_name, text)
		th.set_color("font_disabled_color", type_name, color("text_faint"))
	th.set_color("font_color", "Label", text)
	th.set_color("font_color", "PopupMenu", text)
	th.set_color("font_hover_color", "PopupMenu", text)
	th.set_color("font_disabled_color", "PopupMenu", color("text_faint"))


func _load_res(path: String) -> Resource:
	if not _res_cache.has(path):
		var r := load(path)
		if r == null:
			push_error("HudSkin: cannot load " + path)
		_res_cache[path] = r
	return _res_cache[path] as Resource


func _white_image() -> Image:
	var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	return img

class_name UserSettings
extends RefCounted
## The few settings that persist between runs, in a [ConfigFile] (`user://settings.cfg`). Today only the HUD skin
## ([HudSkin]): `hud/theme` ("map_table" | "faction") and `hud/width` ("frame" | "edges"). Nothing else of the Esc menu is
## stored (controls, camera, opponent, sandbox values reset every run). Values are not validated here; [HudSkin] ignores
## ids it does not know.

const PATH: String = "user://settings.cfg"

## HUD theme choice id (an option of `hud_themes.json`).
var theme: String = ""
## HUD width id (`frame` = centred 16:9 frame, `edges` = screen edges).
var width: String = ""


## Reads [param path]; a missing or unreadable file gives the given defaults.
static func load_from(default_theme: String, default_width: String, path: String = PATH) -> UserSettings:
	var s := UserSettings.new()
	s.theme = default_theme
	s.width = default_width
	var cf := ConfigFile.new()
	if cf.load(path) == OK:
		s.theme = str(cf.get_value("hud", "theme", default_theme))
		s.width = str(cf.get_value("hud", "width", default_width))
	return s


## Writes the settings to [param path] (keeps other keys of an existing file); returns the [enum Error].
func save_to(path: String = PATH) -> int:
	var cf := ConfigFile.new()
	cf.load(path)   # a missing file is fine: start empty
	cf.set_value("hud", "theme", theme)
	cf.set_value("hud", "width", width)
	return cf.save(path)


## A bool of another settings section (not part of the HUD skin choice), e.g. `controls` / `aim_leash`; [param default] when absent.
static func read_bool(section: String, key: String, default: bool, path: String = PATH) -> bool:
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return default
	return bool(cf.get_value(section, key, default))


## Stores one bool, keeping every other key of the file; returns the [enum Error].
static func write_bool(section: String, key: String, value: bool, path: String = PATH) -> int:
	var cf := ConfigFile.new()
	cf.load(path)   # a missing file is fine: start empty
	cf.set_value(section, key, value)
	return cf.save(path)

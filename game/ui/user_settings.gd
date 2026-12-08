class_name UserSettings
extends RefCounted
## The few settings that persist between runs, in a [ConfigFile] (`user://settings.cfg`): the HUD skin ([HudSkin]) `hud/theme`
## ("map_table" | "faction"; Faction is the default, ADR 0048) and `hud/width` ("edges" is the default, David 2026-12-08 | "frame"), and the view switches of
## the Esc menu's Settings page (ADR 0048): `view/threat_cue` (the arrowheads round the own hull), `view/armour_outline` (the coloured hull outline)
## `view/hp_bars` (the HP bars over the tanks) and `view/hit_log` (the hit log of the Alt panel, debug); threat cue, outline and hit log default to off, the HP bars to on. The aim leash switch lives in `controls/aim_leash` ([method read_bool] / [method write_bool]). The sound set lives in `audio/profile` ([method read_string] / [method write_string]; default "original"), the crew voice set in `audio/crew_voice` (default `crew_voice.json` `default_set`); the volume sliders of the Settings page in `audio/<id>_db` ([method read_float] / [method write_float]; dB per bus, see [AudioMix]). Nothing else of the Esc menu is
## stored (controls scheme, camera, opponent, sandbox values reset every run). Values are not validated here; [HudSkin] ignores ids it does
## not know. A command-line flag (`--threat-cue=`) overrides the saved value for that run only: the duel never saves it.

const PATH: String = "user://settings.cfg"
## Defaults of the three view switches (a missing file or key gives these).
const DEFAULT_THREAT_CUE: bool = false
const DEFAULT_ARMOUR_OUTLINE: bool = false
const DEFAULT_HP_BARS: bool = true
## The hit log (debug) of the Alt panel: off unless switched on (David 2026-12-06; it takes a lot of screen near the middle).
const DEFAULT_HIT_LOG: bool = false

## HUD theme choice id (an option of `hud_themes.json`).
var theme: String = ""
## HUD width id (`edges` = screen edges, the default; `frame` = centred 16:9 frame).
var width: String = ""
## Threat arrowheads round the own tank (default off).
var threat_cue: bool = DEFAULT_THREAT_CUE
## The coloured armour outline on the own hull (default off).
var armour_outline: bool = DEFAULT_ARMOUR_OUTLINE
## The HP bars over the tanks (default on).
var hp_bars: bool = DEFAULT_HP_BARS
## The hit log in the Alt panel (debug, default off).
var hit_log: bool = DEFAULT_HIT_LOG


## Reads [param path]; a missing or unreadable file gives the given defaults (and the view switches' defaults).
static func load_from(default_theme: String, default_width: String, path: String = PATH) -> UserSettings:
	var s := UserSettings.new()
	s.theme = default_theme
	s.width = default_width
	var cf := ConfigFile.new()
	if cf.load(path) == OK:
		s.theme = str(cf.get_value("hud", "theme", default_theme))
		s.width = str(cf.get_value("hud", "width", default_width))
		s.threat_cue = bool(cf.get_value("view", "threat_cue", DEFAULT_THREAT_CUE))
		s.armour_outline = bool(cf.get_value("view", "armour_outline", DEFAULT_ARMOUR_OUTLINE))
		s.hp_bars = bool(cf.get_value("view", "hp_bars", DEFAULT_HP_BARS))
		s.hit_log = bool(cf.get_value("view", "hit_log", DEFAULT_HIT_LOG))
	return s


## Writes the settings to [param path] (keeps other keys of an existing file); returns the [enum Error].
func save_to(path: String = PATH) -> int:
	var cf := ConfigFile.new()
	cf.load(path)   # a missing file is fine: start empty
	cf.set_value("hud", "theme", theme)
	cf.set_value("hud", "width", width)
	cf.set_value("view", "threat_cue", threat_cue)
	cf.set_value("view", "armour_outline", armour_outline)
	cf.set_value("view", "hp_bars", hp_bars)
	cf.set_value("view", "hit_log", hit_log)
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


## A string of another settings section, e.g. `audio` / `profile` (the sound set); [param default] when absent.
static func read_string(section: String, key: String, default: String, path: String = PATH) -> String:
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return default
	return str(cf.get_value(section, key, default))


## Stores one string, keeping every other key of the file; returns the [enum Error].
static func write_string(section: String, key: String, value: String, path: String = PATH) -> int:
	var cf := ConfigFile.new()
	cf.load(path)   # a missing file is fine: start empty
	cf.set_value(section, key, value)
	return cf.save(path)


## A float of another settings section, e.g. `audio` / `guns_db` (a bus level in dB); [param default] when absent or not a number.
static func read_float(section: String, key: String, default: float, path: String = PATH) -> float:
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return default
	var v: Variant = cf.get_value(section, key, default)
	return float(v) if (v is float or v is int) else default


## Stores one float, keeping every other key of the file; returns the [enum Error].
static func write_float(section: String, key: String, value: float, path: String = PATH) -> int:
	var cf := ConfigFile.new()
	cf.load(path)   # a missing file is fine: start empty
	cf.set_value(section, key, value)
	return cf.save(path)


## Loads the saved settings (the skin's current choice and width as the defaults), sets one view switch and saves: for the Esc menu,
## which changes one thing at a time and must not lose the others.
static func save_view(key: String, on: bool, default_theme: String = "faction", default_width: String = "edges", path: String = PATH) -> int:
	var s := load_from(default_theme, default_width, path)
	match key:
		"threat_cue":
			s.threat_cue = on
		"armour_outline":
			s.armour_outline = on
		"hp_bars":
			s.hp_bars = on
		"hit_log":
			s.hit_log = on
	return s.save_to(path)

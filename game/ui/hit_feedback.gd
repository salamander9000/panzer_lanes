class_name HitFeedback
extends RefCounted
## Texts of the hit feedback (hit markers at the impact and the hit log), pure functions over a `shell_hit` event's data and
## `hud.json` `hit_marker` / `hit_log`. Nothing here decides a result: `result`, `r`, `damage` ... all come from the sim's event.
##
## **The percentage** is `r * 100` of the event, i.e. the sim's `r = pen / effective armour` of the plate hit
## ([method Armour.resolve]): the shell's penetration (spread included) as a share of the armour it had to get through at this
## angle (`effective_mm`). A partial penetration is a `r` between the last point of the `damage_curve` (0.7) and 1 (an HE hit below it is a partial too), so "PARTIAL 62 %" means the shell had 62 % of the
## penetration needed (100 % = a clean pen).

## Placeholders of the marker / log templates: `{name}` the result word (`hit_marker.texts`), `{damage}` damage dealt, `{pct}`
## `r` in percent, `{pen}` penetration in mm, `{eff}` effective armour in mm.


## The marker text of a hit: the result word and, with `hit_marker.show_numbers`, the number line of the result's template in
## `hit_marker.templates` (e.g. "PEN 120", "PARTIAL 62 % · 54", "CHIP · 6", "RICOCHET"). [param data] = the `shell_hit` event data;
## [param cfg] = `hud.json` `hit_marker`.
static func marker_text(data: Dictionary, cfg: Dictionary) -> String:
	var result := str(data["result"])
	var word := str((cfg["texts"] as Dictionary)[result])
	if not bool(cfg["show_numbers"]):
		return word
	return fill(str((cfg["templates"] as Dictionary)[result]), data, word)


## The same for the hit log: "<from> -> <to>  <part> <face>  <marker text>". [param log_cfg] = `hud.json` `hit_log`;
## [param from_name] / [param to_name] are the display names (`log_cfg.you_text` for the own tank). A generic hit (an own hit on an
## enemy the team does not see) tells nothing but `hit_marker.generic_text`: no part, face or numbers.
static func log_line(data: Dictionary, from_name: String, to_name: String, marker_cfg: Dictionary, log_cfg: Dictionary,
		generic: bool = false) -> String:
	var line := str(log_cfg["generic_line"]) if generic else str(log_cfg["line"])
	var out := line.replace("{from}", from_name).replace("{to}", to_name)
	if generic:
		return out.replace("{result}", str(marker_cfg["generic_text"]))
	return out.replace("{part}", str(data["part"])).replace("{face}", str(data["face"])) \
		.replace("{result}", marker_text(data, marker_cfg))


## Replaces the placeholders of [param template] from the event [param data] (see the class comment); [param word] is `{name}`.
static func fill(template: String, data: Dictionary, word: String) -> String:
	var pct := roundi(float(data["r"]) * 100.0)
	if str(data["result"]) == "partial":
		pct = mini(pct, 99)   # a partial is below r = 1: never read "100 %"
	return template.replace("{name}", word) \
		.replace("{damage}", str(int(data["damage"]))) \
		.replace("{pct}", str(pct)) \
		.replace("{pen}", str(roundi(float(data["pen"])))) \
		.replace("{eff}", str(roundi(float(data["effective_mm"]))))

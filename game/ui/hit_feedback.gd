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


## True when a `shell_hit` is one the player takes part in (ADR 0048): the own tank fired the shell ([param owner_id], -1 for a wave unit's
## shell) or is the target ([param target_id], -1 for a wave unit or structure). Only these show a floating text and a hit-log line; a hit
## between other tanks or units shows nothing but their HP bars dropping.
static func is_own_hit(owner_id: int, target_id: int, own_id: int) -> bool:
	return owner_id == own_id or target_id == own_id


## True for the data of a `splash_hit` (artillery mode: the blast of a deployed shell, no pen / armour numbers of its own; only a splash event
## has a `target_kind`).
static func is_splash(data: Dictionary) -> bool:
	return data.has("target_kind")


## The marker text of a hit: the result word and, with `hit_marker.show_numbers`, the number line of the result's template in
## `hit_marker.templates` (e.g. "PEN 120", "PARTIAL 62 % · 54", "CHIP · 6", "RICOCHET"). [param data] = the `shell_hit` (or `splash_hit`) event data;
## [param cfg] = `hud.json` `hit_marker`. With [param by_cause] a ricochet the sim drew by chance (`cause` "chance", ADR 0050) says `texts.bounce`
## ("BOUNCE") instead of "RICOCHET" (only the hit log asks for it: the marker, the effects and the sounds treat both as the same ricochet).
static func marker_text(data: Dictionary, cfg: Dictionary, by_cause: bool = false) -> String:
	if is_splash(data):   # "SPLASH 24": the damage of the blast, whatever the roof plate did with it
		return str(cfg["splash_text"]).replace("{damage}", str(int(data["damage"])))
	var result := str(data["result"])
	var texts: Dictionary = cfg["texts"]
	var word := str(texts[result])
	if by_cause and result == "ricochet" and str(data.get("cause", "")) == "chance" and texts.has("bounce"):
		word = str(texts["bounce"])
	if not bool(cfg["show_numbers"]):
		return word
	return fill(str((cfg["templates"] as Dictionary)[result]), data, word)


## The text of the FLOATING marker of a hit (David 2026-12-06: "hits are too chaotic"): the damage number only (`hit_marker.number_text`, "{damage}") for a
## pen, a partial and a chip hit, the colour saying which; a ricochet keeps its word, and a splash its "SPLASH 24" ([method marker_text]). The hit log still
## prints the full [method marker_text].
static func floating_text(data: Dictionary, cfg: Dictionary) -> String:
	if is_splash(data) or str(data["result"]) == "ricochet":
		return marker_text(data, cfg)
	return str(cfg["number_text"]).replace("{damage}", str(int(data["damage"])))


## The colour of a floating damage number: a hit you DEAL is green for a pen, yellow for a partial and grey for a chip (the skin's pen scale); a hit you TAKE is red
## for a pen (`hit_marker.taken_pen_color`), yellow for a partial and grey for a chip. [param result] is `pen` / `partial` / `chip` / `ricochet` (a ricochet
## keeps the pen scale's pale blue). [param skin] gives the theme's colours.
static func number_color(result: String, taken: bool, cfg: Dictionary, skin: HudSkin) -> Color:
	match result:
		"pen":
			return ViewUtil.color(cfg["taken_pen_color"]) if taken else skin.color("pen")
		"partial":
			return skin.color("partial_high")
		"chip":
			return skin.color("chip")
	return skin.color("ricochet")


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
		.replace("{result}", marker_text(data, marker_cfg, true))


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


## Where the screen direction [param dir] (a unit vector) from [param origin] meets the edge of [param rect] (the inset screen): `{pos,
## normal}`, `normal` the outward unit vector of the edge it meets (`(+-1, 0)` or `(0, +-1)`). [param origin] outside the rect is taken as its
## nearest point inside. The position along the edge is kept [param half_len] inside the rect's corners (when the edge is long enough), so
## a bar of that half length stays on screen. Used by the hit flash (`hud.json` `hit_direction`).
static func edge_flash(origin: Vector2, dir: Vector2, rect: Rect2, half_len: float) -> Dictionary:
	var o := Vector2(clampf(origin.x, rect.position.x, rect.end.x), clampf(origin.y, rect.position.y, rect.end.y))
	var tx := INF
	var ty := INF
	if absf(dir.x) > 1.0e-6:
		tx = ((rect.end.x if dir.x > 0.0 else rect.position.x) - o.x) / dir.x
	if absf(dir.y) > 1.0e-6:
		ty = ((rect.end.y if dir.y > 0.0 else rect.position.y) - o.y) / dir.y
	if tx == INF and ty == INF:
		return {"pos": o, "normal": Vector2.DOWN}
	var pos := o + dir * minf(tx, ty)
	if tx < ty:
		var lo := rect.position.y + minf(half_len, rect.size.y * 0.5)
		var hi := rect.end.y - minf(half_len, rect.size.y * 0.5)
		return {"pos": Vector2(pos.x, clampf(pos.y, lo, hi)), "normal": Vector2(signf(dir.x), 0.0)}
	var lo2 := rect.position.x + minf(half_len, rect.size.x * 0.5)
	var hi2 := rect.end.x - minf(half_len, rect.size.x * 0.5)
	return {"pos": Vector2(clampf(pos.x, lo2, hi2), pos.y), "normal": Vector2(0.0, signf(dir.y))}


## The row a new hit marker takes in the stack of its place (ADR 0048 polish): [param slots] the rows of the markers already there (0 = lowest),
## [param max_stack] the most rows a stack may have. Returns `{slot, drop}`: the next free row on top; when the stack is full (`max_stack` markers)
## `drop` is the index (into [param slots]) of the marker to remove, the oldest = the first, and the new marker takes the top row `max_stack - 1`
## (the others step down one row); `drop` is -1 otherwise.
static func next_slot(slots: Array, max_stack: int) -> Dictionary:
	if slots.size() >= max_stack:
		return {"slot": max_stack - 1, "drop": 0}
	var top := -1
	for s in slots:
		top = maxi(top, int(s))
	return {"slot": mini(top + 1, max_stack - 1), "drop": -1}

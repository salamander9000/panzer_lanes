class_name InfoPlates
extends RefCounted
## The tank HP bar and the Alt plate (ADR 0048), pure data and layout, no drawing ([InfoPlatesLayer] draws them).
## - **HP bar** over every visible tank but your own: one fixed size for all, a divider every `hp_bar.divider_step_hp` HP and a stronger one
##   every `strong_divider_step_hp` ([method dividers], [method bar_points]); no name, no numbers.
## - **Alt plate** (the `show_stats` key held) on the same tanks: the bar and the HP number, the armour F / S / R, PEN and DMG, the tank's
##   name and its top speed. Every number is the sim's own through [TankStats]: the armour is [method Armour.expected] with your gun
##   (an enemy's face also gets the verdict of your gun), the pen is flat ([method GunDef.pen_of], ADR 0045), the damage
##   [method GunDef.base_damage]. Which tanks get one is the sight rule: allies always, an enemy only while the team sees it (the layer
##   filters by [SightView]); this file only turns one tank into numbers and places the boxes.
## Style and numbers: `hud.json` `hp_bar` and `info_plates`.


# --- the HP bar -----------------------------------------------------------------------------------------------------

## The dividers of a bar for a tank with [param max_hp]: `[Vector2(fraction of the bar width, 1.0 if strong else 0.0)]`, one per
## `divider_step_hp` HP below [param max_hp] (a tank with exactly 600 HP has 5, at 100 .. 500); every `strong_divider_step_hp`-th is
## strong. There is none at the end of the bar. [param cfg] = `hud.json` `hp_bar`.
static func dividers(max_hp: int, cfg: Dictionary) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var step := int(cfg["divider_step_hp"])
	var strong := int(cfg["strong_divider_step_hp"])
	if max_hp <= 0 or step <= 0:
		return out
	var hp := step
	while hp < max_hp:
		out.append(Vector2(float(hp) / float(max_hp), 1.0 if strong > 0 and hp % strong == 0 else 0.0))
		hp += step
	return out


## The divider lines of a bar for [param max_hp] in **whole device pixels** (origin = the bar's top-left corner, [param w_px] x [param h_px] its size,
## both integers): `{thin: PackedVector2Array, strong: PackedVector2Array, thin_x: PackedFloat32Array}`. Points come in pairs (top, bottom of a
## line, for `draw_multiline`), a line is [param thin_px] / [param strong_px] pixels wide and centred on a pixel edge of its own, so it covers whole
## pixels; the boundary of segment k sits at `round(w_px x k x step / max_hp)`, so the segments are as equal as whole pixels allow (they differ by at
## most one pixel). `thin_x` is the centre x of each thin line (the layer colours a divider by whether it lies in the filled part). [param cfg] =
## `hud.json` `hp_bar`. The layer caches one answer per (max HP, size).
static func bar_points(max_hp: int, w_px: int, h_px: int, thin_px: int, strong_px: int, cfg: Dictionary) -> Dictionary:
	var thin := PackedVector2Array()
	var strong := PackedVector2Array()
	var thin_x := PackedFloat32Array()
	for d in dividers(max_hp, cfg):
		var edge := clampi(roundi(d.x * float(w_px)), 1, maxi(w_px - 1, 1))   # the pixel boundary between two segments
		var wide := strong_px if d.y > 0.5 else thin_px
		var cx := float(edge - wide / 2) + float(wide) * 0.5   # the line covers [edge - wide / 2, edge - wide / 2 + wide)
		if d.y > 0.5:
			strong.append(Vector2(cx, 0.0))
			strong.append(Vector2(cx, float(h_px)))
		else:
			thin.append(Vector2(cx, 0.0))
			thin.append(Vector2(cx, float(h_px)))
			thin_x.append(cx)
	return {"thin": thin, "strong": strong, "thin_x": thin_x}


## The filled share of the bar: [param hp] of [param max_hp], clamped to 0 .. 1 (0 for a tank without max HP).
static func fill_fraction(hp: int, max_hp: int) -> float:
	return clampf(float(hp) / float(max_hp), 0.0, 1.0) if max_hp > 0 else 0.0


## [param bar] (the bar's screen box) moved clear of [param keep] (the box round the reticle ring and its text): straight above it
## ([param gap] px between), or below it when that would leave [param bounds] at the top. [param bar] itself when it does not touch
## [param keep] (or [param keep] is empty). The bar is never faded or hidden, it only moves out of the way.
static func clear_of_keepout(bar: Rect2, keep: Rect2, gap: float, bounds: Rect2) -> Rect2:
	if not keep.has_area() or not bar.intersects(keep):
		return bar
	var up := Rect2(bar.position.x, keep.position.y - gap - bar.size.y, bar.size.x, bar.size.y)
	if up.position.y >= bounds.position.y:
		return up
	return Rect2(bar.position.x, keep.end.y + gap, bar.size.x, bar.size.y)


# --- the Alt plate --------------------------------------------------------------------------------------------------

## The plate's name: `short_names[tank_id]`, else [param full_name] cut to `name_max_chars` characters (with an ellipsis).
static func short_name(tank_id: String, full_name: String, cfg: Dictionary) -> String:
	var names: Dictionary = cfg["short_names"]
	if names.has(tank_id):
		return str(names[tank_id])
	var n := int(cfg["name_max_chars"])
	return full_name if full_name.length() <= n else full_name.substr(0, maxi(n - 1, 1)) + "…"


## The Alt plate of [param t] for the player [param own_id], or `{}` when it gets none (the own tank, a dead tank). Does not check the sight
## rule (the caller passes allies and the enemies [SightView] has). Returns `{id, enemy, name, hp, max_hp, hp_text, armour: [{label,
## text, verdict}], pen, dmg, pen_text, dmg_text, speed_text, key}`:
## - `armour` the three faces, `text` the effective armour square-on in mm; `verdict` (`pen` / `partial` / `none`, [TankStats]) only for an
##   enemy, for your current gun (penetration is flat, so the distance does not matter); `""` for an ally;
## - `pen` / `dmg` the tank's own gun's flat pen and its damage per shot (per round for a magazine gun), `pen_text` / `dmg_text` the same
##   as "PEN 118" / "DMG 96" (`hud.json` `info_plates` `pen_label` / `dmg_label`), `speed_text` "42 km/h";
## - `bounce` the ricochet chance on its front in whole percent, 0 when there is none ([member TankStats.of] `bounce`: an ally's own chance, an enemy's
##   chance against **your** gun, ADR 0050), `bounce_text` the value as `bounce_format` ("12 %", "" at 0: the plate shows no bounce group then);
## - `key` changes whenever anything the plate shows changes (the layer re-measures a plate only then).
static func content(match: Match, own_id: int, t: TankState, db: DataDB, hud_cfg: Dictionary) -> Dictionary:
	if t.id == own_id or not t.alive:
		return {}
	var cfg: Dictionary = hud_cfg["info_plates"]
	var own := match.state.tanks[own_id]
	var stats := TankStats.of(own, t, match.rules.armour)
	var labels: Dictionary = cfg["face_labels"]
	var armour: Array[Dictionary] = []
	for a: Dictionary in stats["armour"]:
		armour.append({"label": str(labels[a["face"]]), "text": str(int(a["mm"])), "verdict": str(a["verdict"])})
	var name := short_name(t.tank_id, str(db.tank(t.tank_id).get("name", t.tank_id)), cfg)
	var pen_text := "%s %d" % [str(cfg["pen_label"]), int(stats["pen"])]
	var dmg_text := "%s %d" % [str(cfg["dmg_label"]), int(stats["damage"])]
	var speed_text := str(cfg["speed_format"]) % int(stats["speed_kmh"])
	var bounce := roundi(float(stats["bounce"]) * 100.0)
	var bounce_text := str(cfg["bounce_format"]) % bounce if bounce > 0 else ""
	var key := "%s|%d|%d|%s|%s|%s|%s|%s" % [name, t.hp, t.max_hp, pen_text, dmg_text, speed_text, t.team != own.team, bounce_text]
	for a in armour:
		key += "|%s%s" % [a["text"], a["verdict"]]
	return {"id": t.id, "enemy": t.team != own.team, "name": name, "hp": t.hp, "max_hp": t.max_hp, "hp_text": str(t.hp),
		"armour": armour, "pen": int(stats["pen"]), "dmg": int(stats["damage"]), "pen_text": pen_text, "dmg_text": dmg_text,
		"speed_text": speed_text, "bounce": bounce, "bounce_text": bounce_text, "key": key}


# --- which tank is aimed ----------------------------------------------------------------------------------------------

## The tank the player is aiming at: [param hint] (the intended target of the aim line, -1 = none) when it is one of [param ids], else the
## one of [param ids] whose screen point in [param screens] (same order) is nearest to [param reticle] within [param radius_px], else -1.
## [param reticle] `Vector2.INF` (no reticle: a menu is open) gives -1.
static func aimed_id(hint: int, ids: Array[int], screens: Array[Vector2], reticle: Vector2, radius_px: float) -> int:
	if reticle == Vector2.INF:
		return -1
	if hint >= 0 and ids.has(hint):
		return hint
	var best := -1
	var best_d := radius_px
	for i in ids.size():
		var d := screens[i].distance_to(reticle)
		if d <= best_d:
			best_d = d
			best = ids[i]
	return best


# --- layout ----------------------------------------------------------------------------------------------------------

## Places the plates so they stay readable. [param entries]: one per plate `{id, top: Vector2 (bottom-centre of the plate when it sits above
## its tank), below: Vector2 (top-centre when it sits below), full_size, compact_size: Vector2, want_full: bool, aimed: bool, dist:
## float (screen distance of its tank to the reticle)}`; [param bounds] the screen; [param own_rect] the own tank's screen box (empty
## = none); [param cfg] = `hud.json` `info_plates` (`own_clear_pad_px`, `stack_gap_px`); [param avoid] a box no plate may cover (the
## reticle ring and its text, B196; empty = none). Returns `[{id, rect, full, flipped}]` in priority
## order: the aimed plate first (always full), then the plates nearest the reticle. Each plate that would cover the own tank flips below
## its tank; one that lands on [param avoid] moves above it (below when the screen top is in the way); one that overlaps an already placed
## plate collapses to compact first (if it was full), then moves up (a flipped one down) until it is clear. Draw the result back to front
## (reverse order) so the aimed plate is on top.
static func layout(entries: Array[Dictionary], bounds: Rect2, own_rect: Rect2, cfg: Dictionary, avoid: Rect2 = Rect2()) -> Array[Dictionary]:
	var order: Array[int] = []
	for i in entries.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		var ea: Dictionary = entries[a]
		var eb: Dictionary = entries[b]
		if bool(ea["aimed"]) != bool(eb["aimed"]):
			return bool(ea["aimed"])
		if float(ea["dist"]) != float(eb["dist"]):
			return float(ea["dist"]) < float(eb["dist"])
		return int(ea["id"]) < int(eb["id"]))
	var gap := float(cfg["stack_gap_px"])
	var keep_clear := own_rect.grow(float(cfg["own_clear_pad_px"])) if own_rect.has_area() else Rect2()
	var placed: Array[Rect2] = []
	var out: Array[Dictionary] = []
	for i in order:
		var e: Dictionary = entries[i]
		var aimed := bool(e["aimed"])
		var full := aimed or bool(e["want_full"])
		var spot := _spot(e, full, bounds, keep_clear, avoid, gap)
		var rect: Rect2 = spot[0]
		var flipped: bool = spot[1]
		if not aimed and _blocker(rect, placed, gap) >= 0:
			if full:
				full = false   # the plate farther from the reticle collapses first
				spot = _spot(e, false, bounds, keep_clear, avoid, gap)
				rect = spot[0]
				flipped = spot[1]
			var guard := 0
			var b := _blocker(rect, placed, gap)
			while b >= 0 and guard < 64:
				guard += 1
				if flipped:
					rect.position.y = placed[b].end.y + gap
				else:
					rect.position.y = maxf(placed[b].position.y - gap - rect.size.y, bounds.position.y)
				var nb := _blocker(rect, placed, gap)
				if nb == b:
					break   # stuck at the screen edge: stay overlapped rather than leave the screen
				b = nb
		placed.append(rect)
		out.append({"id": e["id"], "rect": rect, "full": full, "flipped": flipped})
	return out


## `[rect, flipped]`: the plate above its tank, or below it when that would cover [param keep_clear] (the own tank), inside [param bounds],
## and out of [param avoid] (the reticle box).
static func _spot(e: Dictionary, full: bool, bounds: Rect2, keep_clear: Rect2, avoid: Rect2, gap: float) -> Array:
	var size: Vector2 = e["full_size"] if full else e["compact_size"]
	var rect := _fit(Rect2((e["top"] as Vector2) - Vector2(size.x * 0.5, size.y), size), bounds)
	var flipped := false
	if keep_clear.has_area() and rect.intersects(keep_clear):
		rect = _fit(Rect2((e["below"] as Vector2) - Vector2(size.x * 0.5, 0.0), size), bounds)
		flipped = true
	if avoid.has_area() and rect.intersects(avoid):
		rect = _fit(clear_of_keepout(rect, avoid, gap, bounds), bounds)
	return [rect, flipped]


## [param r] moved inside [param bounds] (it keeps its size).
static func _fit(r: Rect2, bounds: Rect2) -> Rect2:
	r.position.x = clampf(r.position.x, bounds.position.x, maxf(bounds.end.x - r.size.x, bounds.position.x))
	r.position.y = clampf(r.position.y, bounds.position.y, maxf(bounds.end.y - r.size.y, bounds.position.y))
	return r


## Index of the first of [param placed] that [param r] overlaps (with [param gap] between), -1 if none.
static func _blocker(r: Rect2, placed: Array[Rect2], gap: float) -> int:
	var g := r.grow(gap * 0.5)
	for i in placed.size():
		if g.intersects(placed[i].grow(gap * 0.5)):
			return i
	return -1


## [param box] (a floating hit text) moved sideways off every rect of [param plates] it overlaps: to the right of the plate, or to its left when
## the right side would leave [param view_w]; [param gap] pixels from the plate. The text stays at its height, so it rises beside the plate
## instead of printing over it.
static func clear_of(box: Rect2, plates: Array[Rect2], view_w: float, gap: float) -> Rect2:
	for _pass in 3:   # moving off one plate can land on the next one
		var moved := false
		for r in plates:
			if box.intersects(r.grow(gap * 0.5)):
				if r.end.x + gap + box.size.x <= view_w:
					box.position.x = r.end.x + gap
				else:
					box.position.x = r.position.x - gap - box.size.x
				moved = true
		if not moved:
			break
	return box

class_name InfoPlates
extends RefCounted
## The always-on tank info plates (ADR 0043), pure data and layout, no drawing ([InfoPlatesLayer] draws them). A plate is a small
## box over a tank: name, HP as grey segments, the armour F / S / R in mm, and the gun's pen and damage. Which tanks get one is
## the sight rule of [StatCards]: allies always, an enemy only while the team sees it (the layer filters by [SightView]); this file
## only turns one tank into numbers and places the boxes. Every number is the sim's own: the armour numbers and verdicts are
## [method Armour.expected] with your gun (the same call as the ALT cards, [method StatCards.card_for]), the pen is
## [method GunDef.pen_at], the damage [method GunDef.base_damage]. Style and numbers: `hud.json` `info_plates`.

## The values of the "Info plates" setting.
const MODES: Array[String] = ["full", "compact", "off"]


## True when [param text] is a plates mode (`full`, `compact`, `off`), any case.
static func is_mode(text: String) -> bool:
	return MODES.has(text.to_lower())


# --- content -------------------------------------------------------------------------------------------------------

## HP one segment of the HP bar stands for: `hp_per_segment`, `big_hp_per_segment` for a tank whose max HP is above `big_hp_threshold`.
static func hp_per_segment(max_hp: int, cfg: Dictionary) -> int:
	return int(cfg["big_hp_per_segment"]) if max_hp > int(cfg["big_hp_threshold"]) else int(cfg["hp_per_segment"])


## `Vector2i(total, filled)` segments of a tank with [param hp] of [param max_hp]: one segment per [method hp_per_segment] HP, rounded up
## (a 780 HP tank has 8); the last filled segment counts any HP left in it (1 HP = one segment filled, 0 HP = none).
static func segments(hp: int, max_hp: int, cfg: Dictionary) -> Vector2i:
	var per := hp_per_segment(max_hp, cfg)
	var total := int(ceil(float(max_hp) / float(per)))
	var filled := clampi(int(ceil(float(maxi(hp, 0)) / float(per))), 0, total)
	return Vector2i(total, filled)


## The plate's name: `short_names[tank_id]`, else [param full_name] cut to `name_max_chars` characters (with an ellipsis).
static func short_name(tank_id: String, full_name: String, cfg: Dictionary) -> String:
	var names: Dictionary = cfg["short_names"]
	if names.has(tank_id):
		return str(names[tank_id])
	var n := int(cfg["name_max_chars"])
	return full_name if full_name.length() <= n else full_name.substr(0, maxi(n - 1, 1)) + "…"


## The distance the armour verdicts are judged at: [param distance_m] rounded to a multiple of [param band_m], so a colour only changes when
## the enemy crosses a band edge. [param prev_m] = the answer of the last call for this tank (negative = none): it is kept while
## the distance stays within half a band plus [param hyst_m] of it, so an enemy hovering at an edge does not flicker.
static func band_distance(distance_m: float, band_m: float, prev_m: float, hyst_m: float) -> float:
	if prev_m >= 0.0 and absf(distance_m - prev_m) <= band_m * 0.5 + hyst_m:
		return prev_m
	return roundf(distance_m / band_m) * band_m


## The plate of [param t] for the player [param own_id], or `{}` when it gets none (the own tank, a dead tank). Does not check the sight rule
## (the caller passes allies and the enemies [SightView] has). Returns `{id, enemy, name, hp, max_hp, seg_total, seg_filled, hp_text,
## armour: [{label, text, verdict}], gun_text, band_m, key}`:
## - `armour` the three faces, `text` the effective armour square-on in mm; `verdict` (`pen` / `partial` / `none`, [StatCards]) only
##   for an enemy, for your current gun (own tank's own prepared shot included) at [param prev_band_m] re-quantised
##   ([method band_distance]); `""` for an ally;
## - `gun_text` "pen / damage": the tank's own gun's pen at `ref_pen_range_m` and its damage per shot (per round for a magazine gun);
## - `band_m` the distance the verdicts were judged at (-1 for an ally), to be passed back as [param prev_band_m];
## - `key` changes whenever anything a plate shows changes (the layer re-measures a plate only then).
static func content(match: Match, own_id: int, t: TankState, db: DataDB, hud_cfg: Dictionary, prev_band_m: float = -1.0) -> Dictionary:
	if t.id == own_id or not t.alive:
		return {}
	var cfg: Dictionary = hud_cfg["info_plates"]
	var own := match.state.tanks[own_id]
	var enemy := t.team != own.team
	var band := -1.0
	if enemy:
		band = band_distance(own.pos.distance_to(t.pos), float(cfg["distance_band_m"]), prev_band_m, float(cfg["band_hysteresis_m"]))
	var labels: Dictionary = (hud_cfg["stat_cards"] as Dictionary)["face_labels"]
	var armour: Array[Dictionary] = []
	for face in StatCards.FACES:
		# the plate square-on (h = 0), the same call as the ALT cards; the distance only matters for the verdict
		var e := Armour.expected(own.def.gun, maxf(band, 0.0), t.def, face, 0.0, match.rules.armour, own.mods.prep_ammo)
		var verdict := ""
		if enemy:
			verdict = StatCards.VERDICT_PEN if e["result"] == "pen" else (StatCards.VERDICT_PARTIAL if e["result"] == "partial" else StatCards.VERDICT_NONE)
		armour.append({"label": str(labels[face]), "text": str(roundi(float(e["effective_mm"]))), "verdict": verdict})
	var gun := t.def.gun
	var pen := roundi(gun.pen_at(float(cfg["ref_pen_range_m"]), gun.default_ammo))
	var dmg := roundi(gun.base_damage(gun.default_ammo))
	var seg := segments(t.hp, t.max_hp, cfg)
	var name := short_name(t.tank_id, str(db.tank(t.tank_id).get("name", t.tank_id)), cfg)
	var gun_text := "%d / %d" % [pen, dmg]
	var key := "%s|%d|%d|%s|%s" % [name, t.hp, t.max_hp, gun_text, enemy]
	for a in armour:
		key += "|%s%s" % [a["text"], a["verdict"]]
	return {"id": t.id, "enemy": enemy, "name": name, "hp": t.hp, "max_hp": t.max_hp, "seg_total": seg.x, "seg_filled": seg.y,
		"hp_text": str(t.hp), "armour": armour, "gun_text": gun_text, "band_m": band, "key": key}


# --- which size, which tank is aimed ----------------------------------------------------------------------------------

## True when a plate is drawn compact (HP only) for the setting [param mode]: always in mode `compact`; in mode `full` in the follow camera
## from `far_zoom` on (the camera's wheel zoom position, 1 = far), in third person for a tank farther than `third_person_compact_m`.
static func wants_compact(mode: String, zoom: float, third_person: bool, distance_m: float, cfg: Dictionary) -> bool:
	if mode == "compact":
		return true
	if third_person:
		return distance_m > float(cfg["third_person_compact_m"])
	return zoom >= float(cfg["far_zoom"])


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
## = none); [param cfg] = `hud.json` `info_plates` (`own_clear_pad_px`, `stack_gap_px`). Returns `[{id, rect, full, flipped}]` in priority
## order: the aimed plate first (always full, never moved but for the flip), then the plates nearest the reticle. Each plate that would
## cover the own tank flips below its tank; one that overlaps an already placed plate collapses to compact first (if it was full), then
## moves up (a flipped one down) until it is clear. Draw the result back to front (reverse order) so the aimed plate is on top.
static func layout(entries: Array[Dictionary], bounds: Rect2, own_rect: Rect2, cfg: Dictionary) -> Array[Dictionary]:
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
		var spot := _spot(e, full, bounds, keep_clear)
		var rect: Rect2 = spot[0]
		var flipped: bool = spot[1]
		if not aimed and _blocker(rect, placed, gap) >= 0:
			if full:
				full = false   # the plate farther from the reticle collapses first
				spot = _spot(e, false, bounds, keep_clear)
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


## `[rect, flipped]`: the plate above its tank, or below it when that would cover [param keep_clear] (the own tank), inside [param bounds].
static func _spot(e: Dictionary, full: bool, bounds: Rect2, keep_clear: Rect2) -> Array:
	var size: Vector2 = e["full_size"] if full else e["compact_size"]
	var rect := _fit(Rect2((e["top"] as Vector2) - Vector2(size.x * 0.5, size.y), size), bounds)
	if keep_clear.has_area() and rect.intersects(keep_clear):
		return [_fit(Rect2((e["below"] as Vector2) - Vector2(size.x * 0.5, 0.0), size), bounds), true]
	return [rect, false]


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

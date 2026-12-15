class_name Minimap
extends Control
## Corner minimap (north up) of the match's map (match mode adds: depots, wave units, super lanes and super units, HQ fountain circles): bounds, water, cliffs, woods (dots), buildings, lanes and the objectives as icons
## in team colour (static layer, drawn once per match), then the own tank (arrow), allies and enemies only while the player's team
## sees them ([SightView.seen]) every frame. View only: it reads the [MapDef], the tank states and the sight cache. Size, corner and
## colours: `data/view/minimap.json`; the key that shows / hides it: `controls.json` `minimap_key` (handled by the duel).
## HUD skin (ADR 0044): it sits in the skin's `map_frame` panel (map paper in a wooden frame / a dark plate) at the bottom right of
## the HUD frame ([HudFrame]) on the tank cluster's baseline; ground / water / lane ... colours of the active theme override
## `minimap.json` (`hud_themes.json` `minimap`). The dynamic layer is redrawn at `refresh_hz` and only when the sim tick moved.

## Icon shape proportions (fractions of `objective_px`): shapes, not user-facing sizes, so they stay here.
const _DIAMOND := 1.2     # supply: half-diagonal
const _CROSS_ARM := 0.35  # repair: half thickness of the plus arms
const _TRI_TOP := 1.2     # observation: apex height above the centre
const _TRI_BASE := 0.8    # observation: base depth below the centre
const _SPAWN_R := 0.5     # spawn: radius of the hollow circle

var _cfg: Dictionary = {}
var _map: MapDef = null
var _match: Match = null
var _own_id: int = 0
var _sight: SightView = null
var _map_px: Vector2 = Vector2.ZERO   # the map's box inside the padding
var _pad: float = 0.0
var _static: Control = Control.new()    # the drawn-once layer
var _dynamic: Control = Control.new()   # the tanks, redrawn when the sim tick moved (a later child draws above the static one)
var _skin: HudSkin = null
var _layout: Dictionary = {}
var _acc: float = 0.0
var _drawn_tick: int = -1
var _canvas: Vector2 = Vector2(1920.0, 1080.0)
## The box was (re)placed: setup, a skin / width change or a resize. The duel puts the HUD's event feed above [param rect] ([method Hud.place_above_minimap]).
signal placed(rect: Rect2)
## Dynamic layer redraws so far (a test hook: an unchanged tick must not raise it).
var dynamic_redraws: int = 0
## Times the static layer was asked to be drawn again because the obstacles changed ([method refresh_static]; a test hook).
var static_refreshes: int = 0
## Tree dots removed by breaks so far (a test hook: a tree break never redraws the static layer).
var trees_removed: int = 0

var _tree_img: Image = null              # the woods layer: one dot per standing tree, transparent elsewhere (a thousand trees are one texture, not a thousand rects)
var _tree_tex: ImageTexture = null
var _tree_count: PackedInt32Array = PackedInt32Array()   # per pixel: standing trees covering it (two dots may overlap)
var _tree_dirty: bool = false


## Sets the minimap up for [param map] ([param cfg] = `minimap.json`); shown until [method toggle].
func setup(cfg: Dictionary, map: MapDef) -> void:
	_cfg = cfg
	_map = map
	_skin = HudSkin.shared()
	_layout = HudFrame.layout()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_px = MapMath.minimap_size(map.bounds_max - map.bounds_min, float(cfg["max_px"]))
	_static.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dynamic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _static.get_parent() == null:
		add_child(_static)
		add_child(_dynamic)
		_static.draw.connect(_draw_static)
		_dynamic.draw.connect(_draw_dynamic)
		_skin.changed.connect(_apply_skin)
	_apply_skin()
	_build_trees()


## The woods layer: every `look: tree` obstacle of the map as a `wood_px` square in the wood colour, in a texture of the map box's size.
func _build_trees() -> void:
	var w := maxi(int(ceil(_map_px.x)), 1)
	var h := maxi(int(ceil(_map_px.y)), 1)
	_tree_img = Image.create(w, h, false, Image.FORMAT_RGBA8)
	_tree_count = PackedInt32Array()
	_tree_count.resize(w * h)
	for ob in _map.obstacles:
		if ob.look == "tree" and not ob.broken:   # a flattened crush tree stays in the list, flagged
			_tree_dot(ob.poly.centroid, 1)
	_tree_tex = ImageTexture.create_from_image(_tree_img)
	_tree_dirty = false


## Adds [param delta] (+1 / -1) to the pixels of the dot of a tree at [param p] and recolours the pixels whose count crossed zero.
func _tree_dot(p: Vector2, delta: int) -> void:
	var wood := _col("wood")
	var sz := maxi(int(round(float(_cfg["wood_px"]))), 1)
	var at := to_px(p) - Vector2(_pad, _pad) - Vector2(sz, sz) * 0.5
	var x0 := int(round(at.x))
	var y0 := int(round(at.y))
	var w := _tree_img.get_width()
	var h := _tree_img.get_height()
	for y in range(maxi(y0, 0), mini(y0 + sz, h)):
		for x in range(maxi(x0, 0), mini(x0 + sz, w)):
			var i := y * w + x
			var before := _tree_count[i]
			_tree_count[i] = maxi(before + delta, 0)
			if before == 0 and _tree_count[i] > 0:
				_tree_img.set_pixel(x, y, wood)
			elif before > 0 and _tree_count[i] == 0:
				_tree_img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))


## A destructible obstacle of [param kind] (`tree`, `wall`, `house`, `fence`) at [param pos] broke ([method MapDef.break_obstacle] already took it off the list): a tree takes its
## dot off the woods layer (one texture upload per frame however many break), a wall or house draws the static layer again, a fence is not on the minimap.
## Cost follows the break, never the number of trees.
func scenery_broken(kind: StringName, pos: Vector2) -> void:
	if _map == null:
		return
	match kind:
		&"tree":
			if _tree_img != null:
				_tree_dot(pos, -1)
				_tree_dirty = true
				trees_removed += 1
		&"fence":
			pass
		_:
			refresh_static()


## The obstacles of the map changed (a destructible one broke, [method MapDef.break_obstacle]): the static layer is drawn again from the live list
## (the tree / wall / house is gone, the remnants of a house show as buildings).
func refresh_static() -> void:
	if _map != null:
		static_refreshes += 1
		_static.queue_redraw()


## The box in canvas px (where the duel puts the event feed above).
func canvas_rect() -> Rect2:
	return Rect2(position, size)


## Padding, size and place from the skin's map frame and the HUD frame; the static layer is redrawn. Runs at setup, on a skin / width
## change and on a viewport resize, never per frame.
func _apply_skin() -> void:
	if _map == null:
		return
	var frame_style := _skin.panel("map_frame")
	_pad = maxf(float(_cfg["pad_px"]), frame_style.content_margin_left)
	var px := UiPixels.scale_of(self)
	_pad = UiPixels.snap(_pad, px)
	var box := _map_px + Vector2(_pad, _pad) * 2.0
	box = Vector2(ceilf(box.x * px) / px, ceilf(box.y * px) / px)   # a whole number of screen pixels each way
	custom_minimum_size = box
	size = box
	_static.size = box
	_dynamic.size = box
	_place_in_frame(box)
	placed.emit(Rect2(position, size))
	_static.queue_redraw()
	_drawn_tick = -1
	_dynamic.queue_redraw()
	if _tree_img != null:
		_build_trees()   # the dot colour may follow the theme


## Bottom right of the HUD frame: `margin_px` from the right edge, `baseline_px` above the bottom (the cluster's).
func _place_in_frame(box: Vector2) -> void:
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2.ZERO
	_canvas = vp if vp.x > 1.0 else Vector2(1920.0, 1080.0)
	var frame := HudFrame.rect_for(_canvas, _skin.width, HudFrame.aspect_of(_layout))
	var m := float(_layout["frame"]["margin_px"])
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	var px := UiPixels.scale_of(self)
	position = Vector2(UiPixels.snap(frame.end.x - m - box.x, px), UiPixels.snap(frame.end.y - float((_layout["cluster"] as Dictionary)["baseline_px"]) - box.y, px))


func _enter_tree() -> void:
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_apply_skin):
		get_viewport().size_changed.connect(_apply_skin)


func _exit_tree() -> void:
	if _skin != null and _skin.changed.is_connected(_apply_skin):
		_skin.changed.disconnect(_apply_skin)
	if get_viewport() != null and get_viewport().size_changed.is_connected(_apply_skin):
		get_viewport().size_changed.disconnect(_apply_skin)


## Binds the running match: [param own_id] = the player's tank, [param sight] = what the team sees.
func bind(m: Match, own_id: int, sight: SightView) -> void:
	_match = m
	_own_id = own_id
	_sight = sight
	_dynamic.queue_redraw()


## Forgets the match (the start panel is up): nothing dynamic is drawn.
func unbind() -> void:
	_match = null
	_sight = null
	_dynamic.queue_redraw()


## Shows / hides the minimap.
func toggle() -> void:
	visible = not visible


func _process(delta: float) -> void:
	if visible:
		tick(delta)


## At `refresh_hz`: redraws the dynamic layer when the sim tick moved since the last redraw (a paused or finished match draws nothing new).
func tick(delta: float) -> void:
	if _tree_dirty:
		_tree_dirty = false
		_tree_tex.update(_tree_img)
	_acc += delta
	if _acc < 1.0 / maxf(float(_layout["refresh_hz"]), 1.0):
		return
	_acc = 0.0
	var t := _match.state.tick if _match != null else -2
	if t != _drawn_tick:
		_drawn_tick = t
		dynamic_redraws += 1
		_dynamic.queue_redraw()


## A minimap colour: the active theme's override when it has one, else `minimap.json`.
func _col(key: String) -> Color:
	var themed := _skin.minimap_color(key)
	return themed if themed.a >= 0.0 else ViewUtil.color(_cfg[key])


## World (x, z) -> pixel inside this control.
func to_px(p: Vector2) -> Vector2:
	return MapMath.world_to_minimap(p, _map.bounds_min, _map.bounds_max, _map_px) + Vector2(_pad, _pad)


func _team_color(team: int) -> Color:
	return ViewUtil.color(_cfg["team_colors"][str(team) if team >= 0 else "neutral"])


func _poly_px(poly: ConvexPoly) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in poly.points:
		out.append(to_px(p))
	return out


func _draw_static() -> void:
	var c := _static
	var px := UiPixels.scale_of(self)
	c.draw_style_box(_skin.panel("map_frame"), UiPixels.snap_rect(Rect2(Vector2.ZERO, size), px))
	PanelDecor.draw(c, _skin, "map_frame", UiPixels.snap_rect(Rect2(Vector2.ZERO, size), px), px)
	c.draw_rect(Rect2(Vector2(_pad, _pad), _map_px), _col("ground"))
	for ob in _map.water:
		c.draw_colored_polygon(_poly_px(ob.poly), _col("water"))
	if _tree_tex != null:
		c.draw_texture(_tree_tex, Vector2(_pad, _pad))
	for ob in _map.obstacles:
		if ob.broken or ob.look == "tree":
			continue   # a flattened crush tree; the woods layer (a texture) has the standing ones
		elif ob.look == "forest":   # a part of a forest block: its polygon in the wood colour (the parts of a block share edges)
			c.draw_colored_polygon(_poly_px(ob.poly), _col("wood"))
		elif ob.terrain == &"cliff":
			c.draw_colored_polygon(_poly_px(ob.poly), _col("cliff"))
		elif ob.high:
			c.draw_colored_polygon(_poly_px(ob.poly), _col("building"))
		elif ob.look == "wall":
			c.draw_colored_polygon(_poly_px(ob.poly), _col("wall"))
	for lane in _map.lanes:
		var line := PackedVector2Array()
		for p in lane.points:
			line.append(to_px(p))
		c.draw_polyline(line, _col("lane"), float(_cfg["lane_px"]), true)
	var span := _map.bounds_max - _map.bounds_min
	var px_per_m := _map_px.x / maxf(span.x, 0.0001)
	for o in _map.objectives:
		_draw_objective(c, o, px_per_m)
	c.draw_rect(Rect2(Vector2(_pad, _pad), _map_px), _col("border"), false, float(_cfg["border_px"]))


func _draw_objective(c: Control, o: ObjectiveDef, px_per_m: float) -> void:
	var col := _team_color(o.team)
	var at := to_px(o.pos)
	var r := float(_cfg["objective_px"])
	if o.kind != &"spawn" and o.kind != &"bunker":
		var ring := Color(col.r, col.g, col.b, float(_cfg["objective_ring_alpha"]))
		c.draw_arc(at, maxf(o.radius_m * px_per_m, r), 0.0, TAU, int(_cfg["ring_segments"]), ring, float(_cfg["ring_px"]), true)
	match o.kind:
		&"hq":
			c.draw_rect(Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), col)
		&"depot":
			c.draw_circle(at, r, col)
		&"supply":
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r * _DIAMOND), at + Vector2(r * _DIAMOND, 0),
				at + Vector2(0, r * _DIAMOND), at + Vector2(-r * _DIAMOND, 0)]), col)
		&"repair":
			c.draw_rect(Rect2(at + Vector2(-r, -r * _CROSS_ARM), Vector2(r * 2.0, r * _CROSS_ARM * 2.0)), col)
			c.draw_rect(Rect2(at + Vector2(-r * _CROSS_ARM, -r), Vector2(r * _CROSS_ARM * 2.0, r * 2.0)), col)
		&"observation":
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r * _TRI_TOP), at + Vector2(r, r * _TRI_BASE),
				at + Vector2(-r, r * _TRI_BASE)]), col)
		&"bunker":
			var b := float(_cfg["bunker_px"])
			c.draw_rect(Rect2(at - Vector2(b, b) * 0.5, Vector2(b, b)), col)
		_:   # spawn: a small hollow circle
			c.draw_arc(at, r * _SPAWN_R, 0.0, TAU, int(_cfg["spawn_segments"]), col, float(_cfg["ring_px"]), true)


func _draw_dynamic() -> void:
	if _match == null or _map == null:
		return
	var tank_px := float(_cfg["tank_px"])
	for t in _match.state.tanks:
		if not t.alive or t.id == _own_id:
			continue
		var friendly := t.team == _match.state.tanks[_own_id].team
		if not friendly and not _sight.seen.has(t.id):
			continue
		_dynamic.draw_circle(to_px(t.pos), tank_px, ViewUtil.color(_cfg["ally_color"] if friendly else _cfg["enemy_color"]))
		if not friendly and Vision.is_revealed(_match.state, t):   # a deployed gun that fired: seen whatever the range, marked with a ring
			_dynamic.draw_arc(to_px(t.pos), float(_cfg["reveal_ring_px"]), 0.0, TAU, int(_cfg["ring_segments"]),
					ViewUtil.color(_cfg["reveal_ring_color"]), float(_cfg["reveal_ring_line_px"]), true)
	if _match.state.match_mode:
		_draw_match()
	var own := _match.state.tanks[_own_id]
	if own.alive:
		var at := to_px(own.pos)
		var fwd := SimMath.dir(own.heading)
		var right := Vector2(-fwd.y, fwd.x)
		var a := float(_cfg["arrow_px"])
		_dynamic.draw_colored_polygon(PackedVector2Array([at + fwd * a, at - fwd * a * 0.7 + right * a * 0.6, at - fwd * a * 0.3,
			at - fwd * a * 0.7 - right * a * 0.6]), ViewUtil.color(_cfg["own_color"]))


## Match mode: depots in the colour of their owner with the capture arc of the capturing team, destroyed bunkers and HQs greyed out, the
## wave vehicles (the team's own, enemies only while the team sees them).
func _draw_match() -> void:
	var state := _match.state
	var own_team := state.tanks[_own_id].team
	var r := float(_cfg["objective_px"])
	_draw_super_lanes(state)
	var px_per_m := _map_px.x / maxf(_map.bounds_max.x - _map.bounds_min.x, 0.0001)
	for team in 2:   # the fountain circle (ADR 0042) at the HQ or the heal point (ADR 0055)
		var centre := Depots.fountain_centre(state, team)
		if centre != Vector2.INF:
			var fc := _team_color(team)
			_dynamic.draw_arc(to_px(centre), Depots.fountain_radius(state, team) * px_per_m, 0.0, TAU, int(_cfg["ring_segments"]) * 2,
				Color(fc.r, fc.g, fc.b, float(_cfg["fountain_alpha"])), float(_cfg["fountain_px"]), true)
	var gates: Dictionary = {}   # unit id of a front pillbox -> true (ADR 0062: it gates a depot)
	for d in state.depots:
		var at := to_px(d.pos)
		_dynamic.draw_circle(at, r, _team_color(d.owner))
		if d.progress > 0.0:
			_dynamic.draw_arc(at, r + float(_cfg["depot_arc_px"]), -PI * 0.5, -PI * 0.5 + TAU * d.progress, 24, _team_color(1 - d.owner),
				float(_cfg["depot_arc_px"]), true)
		for g in d.gate_units:
			gates[g] = true
			var gu := state.unit(g)
			if d.locked and gu != null and gu.alive:   # a thin line from the gate to the depot it holds shut
				var lc := _team_color(d.owner)
				_dynamic.draw_line(to_px(gu.pos), at, Color(lc.r, lc.g, lc.b, float(_cfg["gate_line_alpha"])), float(_cfg["gate_line_px"]), true)
		if d.locked:
			_draw_padlock(at + Vector2(0.0, -r - float(_cfg["lock_px"]) * 1.4))
	var unit_px := float(_cfg["unit_px"])
	for u in state.units:
		if u.is_structure():
			if not u.alive or u.def.kind != UnitDef.KIND_HQ:   # a bunker follows its team (a depot's bunker changes hands)
				var at := to_px(u.pos)
				var b := float(_cfg["bunker_px"]) if u.def.kind != UnitDef.KIND_HQ else r
				var col := _team_color(u.team) if u.alive else ViewUtil.color(_cfg["destroyed_color"])
				if gates.has(u.id) and u.alive:   # a front pillbox: bigger, with a light outline
					b = float(_cfg["gate_px"])
					_dynamic.draw_rect(Rect2(at - Vector2(b, b) * 0.5, Vector2(b, b)).grow(float(_cfg["gate_outline_px"])), ViewUtil.color(_cfg["gate_outline"]))
				_dynamic.draw_rect(Rect2(at - Vector2(b, b) * 0.5, Vector2(b, b)), col)
			continue
		if not u.is_active() or not _sight.unit_shown(u):
			continue
		var col := ViewUtil.color(_cfg["ally_color"] if u.team == own_team else _cfg["enemy_color"])
		if u.super_wave:   # a super wave unit: a bigger dot with a gold outline
			var s := float(_cfg["super_unit_px"])
			var rect := Rect2(to_px(u.pos) - Vector2(s, s) * 0.5, Vector2(s, s))
			_dynamic.draw_rect(rect.grow(float(_cfg["super_unit_outline_px"])), ViewUtil.color(_cfg["super_unit_outline"]))
			_dynamic.draw_rect(rect, col)
			continue
		_dynamic.draw_rect(Rect2(to_px(u.pos) - Vector2(unit_px, unit_px) * 0.5, Vector2(unit_px, unit_px)), col)


## A small padlock (a light body and a shackle arc over it, dark outline) centred on [param at]: the depot is locked (its front pillboxes stand).
func _draw_padlock(at: Vector2) -> void:
	var k := float(_cfg["lock_px"])
	var body := Rect2(at + Vector2(-k, -k * 0.2), Vector2(k * 2.0, k * 1.4))
	var col := ViewUtil.color(_cfg["lock_color"])
	var dark := ViewUtil.color(_cfg["lock_outline"])
	_dynamic.draw_arc(at + Vector2(0.0, -k * 0.2), k * 0.6, PI, TAU, 10, dark, 3.0, true)
	_dynamic.draw_rect(body.grow(1.0), dark)
	_dynamic.draw_arc(at + Vector2(0.0, -k * 0.2), k * 0.6, PI, TAU, 10, col, 1.5, true)
	_dynamic.draw_rect(body, col)


## Lanes whose next wave of a team would be a super wave ([method Waves.super_lane]): the lane line over-drawn in that team's colour,
## pulsing with the sim clock, and a small "SUPER" tag in the same colour at the lane's middle (the second team's tag one line lower).
func _draw_super_lanes(state: MatchState) -> void:
	var alpha: Array = _cfg["super_lane_alpha"]
	var pulse := 0.5 + 0.5 * sin(TAU * float(state.tick) / (float(_match.rules.tick_hz) * float(_cfg["super_pulse_s"])))
	var a := lerpf(float(alpha[0]), float(alpha[1]), pulse)
	var font := ThemeDB.fallback_font
	var fs := int(_cfg["super_text_px"])
	for i in _map.lanes.size():
		var lane := _map.lanes[i]
		var line := PackedVector2Array()
		for p in lane.points:
			line.append(to_px(p))
		var tags := 0
		for team in 2:
			if not Waves.super_lane(state, team, i):
				continue
			var col := _team_color(team)
			_dynamic.draw_polyline(line, Color(col.r, col.g, col.b, a), float(_cfg["super_lane_px"]), true)
			var mid := to_px(MapMath.along(lane.points, MapMath.polyline_length(lane.points) * 0.5)["pos"])
			var text_at := mid + Vector2(-font.get_string_size(str(_cfg["super_text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5,
				-float(_cfg["super_lane_px"]) - 1.0 + float(fs + 1) * float(tags))
			_dynamic.draw_string(font, text_at, str(_cfg["super_text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col.r, col.g, col.b, 1.0))
			tags += 1

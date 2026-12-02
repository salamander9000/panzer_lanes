class_name UnitViews
extends Node3D
## The [UnitView]s of a match (match mode): one per wave vehicle the sim has, created when the unit shows up in `MatchState.units` as an
## active vehicle (after its `unit_spawned`) and removed when the unit is gone (`unit_removed`, or a new match). Structures are not
## here: the [MapView] draws them. Fair view: an enemy vehicle is drawn only while the team sees it ([SightView.seen_units]); a destroyed
## one keeps the visibility it had when it died. Reads the sim state only.

var _match: Match = null
var _sight: SightView = null
var _models_cfg: Dictionary = {}
var _tank_cfg: Dictionary = {}
var _player_team: int = 0
var _views: Dictionary = {}   # unit id -> UnitView


## [param models_cfg] = `models.json`, [param tank_cfg] = `world.json` `tank`.
func setup(p_match: Match, models_cfg: Dictionary, tank_cfg: Dictionary, player_team: int, sight: SightView) -> void:
	_match = p_match
	_models_cfg = models_cfg
	_tank_cfg = tank_cfg
	_player_team = player_team
	_sight = sight


## Number of views alive.
func count() -> int:
	return _views.size()


## The view of unit [param id], null when there is none.
func view_of(id: int) -> UnitView:
	return _views.get(id)


## The weapon kick of the units that fired in this step's [param events] (`unit_shot`).
func on_step(events: Array[SimEvent]) -> void:
	_sync()
	for e in events:
		if e.type == &"unit_shot":
			var v: UnitView = _views.get(int(e.data["unit"]))
			if v != null:
				v.fire()


## Creates the missing views, frees the views of units that are gone (a vehicle that is not released yet has none).
func _sync() -> void:
	var live: Dictionary = {}
	for u in _match.state.units:
		if u.is_structure() or not u.released:
			continue
		live[u.id] = true
		if not _views.has(u.id):
			var v := UnitView.new()
			add_child(v)
			v.setup(u, _models_cfg, _tank_cfg, u.team == _player_team)
			v.apply_visibility(_sight == null or _sight.unit_shown(u))
			_views[u.id] = v
	for id: int in _views.keys():
		if not live.has(id):
			(_views[id] as UnitView).queue_free()
			_views.erase(id)


## Appends the world position (ground point) of every living vehicle that is drawn now (the fair-view fade keeps the props off them,
## [FairView]) to [param out].
func collect_positions(out: PackedVector3Array) -> void:
	for u in _match.state.units:
		var v: UnitView = _views.get(u.id)
		if v != null and u.alive and v.visible:
			out.append(v.hull_root.position)


## Per frame: places every view from the interpolated state and applies the sight rules.
func update(alpha: float, delta: float) -> void:
	_sync()
	for u in _match.state.units:
		var v: UnitView = _views.get(u.id)
		if v == null:
			continue
		v.update(u, alpha, delta)
		if u.alive:
			v.apply_visibility(_sight == null or _sight.unit_shown(u))

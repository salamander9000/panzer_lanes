class_name BotTrack
extends RefCounted
## What one bot knows about one enemy tank: only what it has seen. Every tick the bot records a [BotTrack.Sighting]
## (visible or not); the knowledge is built from the sighting made `reaction_ticks` ago, so a fresh sighting takes
## that long to reach the brain. Position, heading, turret yaw and hp fraction come from sightings only; the
## velocity is estimated from consecutive sightings. Hidden state is never read here.

## One tick's look at the enemy. Position fields are only meaningful when `visible`.
class Sighting extends RefCounted:
	var tick: int = 0
	var visible: bool = false
	var pos: Vector2 = Vector2.ZERO
	var heading: float = 0.0
	var turret_yaw: float = 0.0
	var hp_frac: float = 1.0

static var _blind_sighting: Sighting = null


## The sighting of a tick without the enemy in sight: one instance shared by all tracks (callers must not change it; a track only reads its
## `visible` flag), so a blind tick allocates nothing.
static func blind() -> Sighting:
	if _blind_sighting == null:
		_blind_sighting = Sighting.new()
	return _blind_sighting


var enemy_id: int = 0
## False once the enemy tank is destroyed (a wreck is public).
var alive: bool = true
## The enemy's tank type is public knowledge (a player knows what it is fighting).
var def: TankDef = null
## Scratch tank at the believed state, for the armour queries.
var ghost: TankState = null
## Latest sighting that reached the brain (null = never seen).
var last_seen: Sighting = null
## The sighting that reached the brain this tick shows the enemy.
var visible_delayed: bool = false
## The enemy is in line of sight right now (what a player sees on screen).
var visible_now: bool = false
## Estimated velocity (m/s) from consecutive sightings, zero after a gap.
var vel: Vector2 = Vector2.ZERO

var _hist: Array[Sighting] = []
var _reaction: int = 0
var _ema: float = 0.5
var _dt: float = 1.0
var _vel_valid: bool = false


func _init(enemy: TankState, reaction_ticks: int, velocity_ema: float, dt: float) -> void:
	enemy_id = enemy.id
	def = enemy.def
	ghost = TankState.spawn(enemy.id, enemy.team, enemy.def, Vector2.ZERO, 0.0)
	_reaction = reaction_ticks
	_ema = velocity_ema
	_dt = dt


## Stores this tick's sighting and, once `reaction_ticks` ticks of history exist, processes the one from that long ago.
func record(s: Sighting) -> void:
	visible_now = s.visible
	_hist.append(s)
	if _hist.size() <= _reaction:
		return
	while _hist.size() > _reaction + 1:
		_hist.pop_front()
	var d := _hist[0]
	visible_delayed = d.visible
	if not d.visible:
		return
	if last_seen != null and d.tick == last_seen.tick + 1:
		var v := (d.pos - last_seen.pos) / _dt
		vel = vel.lerp(v, _ema) if _vel_valid else v
		_vel_valid = true
	else:
		vel = Vector2.ZERO
		_vel_valid = false
	last_seen = d


## Believed position at [param tick]: the last sighting carried forward with the velocity estimate; once the enemy
## is out of sight the carry-forward stops after [param extrapolate_max_s].
func est_pos(tick: int, extrapolate_max_s: float) -> Vector2:
	var age := float(tick - last_seen.tick) * _dt
	if not visible_delayed:
		age = minf(age, extrapolate_max_s)
	return last_seen.pos + vel * age


## Moves the ghost tank to the believed state at [param tick] (needs `last_seen`).
func update_ghost(tick: int, extrapolate_max_s: float) -> void:
	ghost.pos = est_pos(tick, extrapolate_max_s)
	ghost.heading = last_seen.heading
	ghost.turret_yaw = last_seen.turret_yaw

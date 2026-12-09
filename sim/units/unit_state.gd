class_name UnitState
extends RefCounted
## One wave vehicle or structure (bunker, pillbox, HQ) of a match in match mode. Units live in [member MatchState.units]
## in ascending id order (their own id space, events say `unit`, tanks `tank`). Only the sim writes it; the view reads
## `pos`, `heading`, `prev_*` (interpolation), `gun_yaw`, `hp`, `max_hp`, `alive`, `released`, `team`, `def`.

const NO_TARGET: String = ""

var id: int = 0
var team: int = 0
var def: UnitDef = null
## Data id of the def (`sdkfz222`, `at_bunker`, ...).
var def_id: String = ""
var pos: Vector2 = Vector2.ZERO
## Radians, 0 = north, clockwise positive.
var heading: float = 0.0
var prev_pos: Vector2 = Vector2.ZERO
var prev_heading: float = 0.0
var speed: float = 0.0
## World yaw of the weapon (radians); within the weapon's arc of the hull heading.
var gun_yaw: float = 0.0
var hp: int = 1
var max_hp: int = 1
var alive: bool = true
## False while a spawned unit still waits for its release tick (not on the map: no hit box, no sight, not drawn).
var released: bool = true
var release_tick: int = 0
## Lane index in [member MapDef.lanes] (-1 for a structure) and the wave number (0-based, -1 for a structure).
var lane: int = -1
var wave: int = -1
## Lane column (fan-out slot, see [member MatchRules.fan_slots]); 0 for a structure.
var slot: int = 0
## True for a vehicle of a super wave (ADR 0042, [method Waves.super_lane]): decided when its wave spawned, kept for its life. Its
## `max_hp` / `hp` are already scaled; `damage_mult` scales what its weapon deals.
var super_wave: bool = false
## Factor on the damage this unit's weapon deals (`super_waves.damage_mult` for a super wave vehicle, else 1.0); copied to its shells.
var damage_mult: float = 1.0
## Structures with `scaling` ([method Structures.step]): how many steps it has taken (0..`def.scale_max_steps`), and the factor on the penetration of its shells
## (`1 + pen_pct / 100 * step`, copied to them like `damage_mult`). `step` and `pen_mult` are hashed only while `step` > 0, so a match that never reaches
## the first step hashes as before. A flipped depot pillbox keeps its step; rubble never steps.
var step: int = 0
var pen_mult: float = 1.0
## Distance walked along the lane path (from the team's spawn end).
var path_s: float = 0.0
## True while a tank pushed this vehicle off its path position (ADR 0043, [method Collision._units_yield]): it stays where it was put and
## [WaveBrain] walks it back at its speed, without advancing `path_s`. Derived from `pos` and `path_s` (hashed only while true, so the
## state hash of a match where no tank ever pushed a unit is unchanged).
var displaced: bool = false
## Sideways offset (m, right of the walking direction) from its lane column while it steers round a tank (ADR 0048, [WaveBrain]); 0 = on its
## column. Eased back to 0 once the way is free. Hashed only while not 0.
var lateral_m: float = 0.0
## Consecutive ticks a tank blocked its step (ADR 0048); at `pass_through_ticks` it passes through the blocking tank(s). Hashed only while > 0.
var held_ticks: int = 0
## Ids (ascending) of the tanks this vehicle passes through: no collision, push or blocking between them until their footprints are `pass_clear_m`
## apart ([method WaveBrain]). Hashed only while not empty.
var pass_tanks: PackedInt32Array = PackedInt32Array()
var reload_left_s: float = 0.0
## Rounds left in the clip of a magazine gun (`def.gun.mag_rounds` > 0, ADR 0063, [UnitFire]); 0 and meaningless for a one-shot gun (not hashed then).
var mag_left: int = 0
## Seconds of standing still still needed before the weapon may fire (counts down while stopped, reset when moving).
var deploy_left_s: float = 0.0
## Current target: `""` none, `"tank"`, `"unit"`; and its id.
var target_kind: String = ""
var target_id: int = -1
## The tank / unit that destroyed this one (-1 = none).
var killed_by_tank: int = -1
var killed_by_unit: int = -1
var death_tick: int = -1
## Structures: the objective id, which is also the id of the map obstacle that stands for it. "" for a wave unit.
var objective_id: String = ""
## Structures: the footprint polygon of that obstacle (not state, not hashed).
var own_poly: ConvexPoly = null


## A wave vehicle of [param p_team] about to leave [param p_pos] heading [param p_heading] at [param p_release_tick].
static func make_vehicle(p_id: int, p_team: int, p_def: UnitDef, p_pos: Vector2, p_heading: float, p_lane: int,
		p_wave: int, p_release_tick: int, p_slot: int = 0) -> UnitState:
	var u := UnitState.new()
	u.id = p_id
	u.team = p_team
	u.def = p_def
	u.def_id = p_def.id
	u.pos = p_pos
	u.prev_pos = p_pos
	u.heading = p_heading
	u.prev_heading = p_heading
	u.gun_yaw = p_heading
	u.hp = p_def.max_hp
	u.max_hp = p_def.max_hp
	u.released = false
	u.release_tick = p_release_tick
	u.deploy_left_s = p_def.deploy_s
	u.mag_left = p_def.gun.mag_rounds if p_def.gun != null else 0
	u.lane = p_lane
	u.wave = p_wave
	u.slot = p_slot
	return u


## A structure for objective [param objective_id], standing on the obstacle polygon [param poly].
static func make_structure(p_id: int, p_team: int, p_def: UnitDef, p_pos: Vector2, objective_id_: String,
		poly: ConvexPoly) -> UnitState:
	var u := UnitState.new()
	u.id = p_id
	u.team = p_team
	u.def = p_def
	u.def_id = p_def.id
	u.pos = p_pos
	u.prev_pos = p_pos
	u.hp = p_def.max_hp
	u.max_hp = p_def.max_hp
	u.objective_id = objective_id_
	u.own_poly = poly
	return u


## On the map and in play: released and alive.
func is_active() -> bool:
	return alive and released


## True for a bunker or the HQ.
func is_structure() -> bool:
	return def.is_structure()


## The hull box of a vehicle (a structure uses [member own_poly]).
func hull_obb() -> Obb:
	return Obb.make(pos, heading, def.length_m, def.width_m)


## The footprint polygon: the obstacle of a structure, the hull box of a vehicle.
func footprint() -> ConvexPoly:
	return own_poly if own_poly != null else hull_obb().to_poly()


## Muzzle point in the world (centre + `muzzle_offset_m` along the gun yaw).
func muzzle() -> Vector2:
	return pos + SimMath.dir(gun_yaw) * def.muzzle_offset_m


func hash_into(ctx: HashCtx) -> void:
	ctx.put_int(id)
	ctx.put_int(team)
	ctx.put_string(def_id)
	ctx.put_vec2(pos)
	ctx.put_float(heading)
	ctx.put_vec2(prev_pos)
	ctx.put_float(prev_heading)
	ctx.put_float(speed)
	ctx.put_float(gun_yaw)
	ctx.put_int(hp)
	ctx.put_bool(alive)
	ctx.put_bool(released)
	ctx.put_int(release_tick)
	ctx.put_int(lane)
	ctx.put_int(wave)
	ctx.put_int(slot)
	ctx.put_bool(super_wave)
	ctx.put_float(damage_mult)
	ctx.put_float(path_s)
	if step > 0:
		ctx.put_string("step")
		ctx.put_int(step)
		ctx.put_int(max_hp)
		ctx.put_float(pen_mult)
	if displaced:
		ctx.put_bool(true)
	if lateral_m != 0.0:
		ctx.put_string("lateral")
		ctx.put_float(lateral_m)
	if held_ticks > 0:
		ctx.put_string("held")
		ctx.put_int(held_ticks)
	if not pass_tanks.is_empty():
		ctx.put_string("pass")
		for tid in pass_tanks:
			ctx.put_int(tid)
	ctx.put_float(reload_left_s)
	if def.gun != null and def.gun.mag_rounds > 0:   # only magazine guns: the hash of a one-shot unit is what it was
		ctx.put_int(mag_left)
	ctx.put_float(deploy_left_s)
	ctx.put_string(target_kind)
	ctx.put_int(target_id)
	ctx.put_int(killed_by_tank)
	ctx.put_int(killed_by_unit)
	ctx.put_int(death_tick)
	ctx.put_string(objective_id)

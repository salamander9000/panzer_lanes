class_name ShellState
extends RefCounted
## One shell in flight (ADR 0020). Its flight is the closed form of [Ballistics]: `origin` + `dir * hspeed * t` on the
## ground plane and `origin_h + vz * t - g * t^2 / 2` in height, with `t = ticks * dt`. `pos` / `height` is where it is
## now, `prev_pos` / `prev_height` the start of the last tick's segment (a shell fired this tick has them at the muzzle).

var id: int = 0
## Tank id of the shooter (a shell never hits its owner).
var owner: int = 0
var pos: Vector2 = Vector2.ZERO
var prev_pos: Vector2 = Vector2.ZERO
## Height (m above the ground) now and at the start of the last tick's segment.
var height: float = 0.0
var prev_height: float = 0.0
## Unit horizontal direction.
var dir: Vector2 = Vector2.ZERO
## Where the flight started: the muzzle (x, z) and its height.
var origin: Vector2 = Vector2.ZERO
var origin_h: float = 0.0
## Horizontal distance flown so far, metres (capped by the gun's `max_range_m`).
var travelled: float = 0.0
## Horizontal speed (m/s) and vertical launch speed (m/s, up positive); gravity (m/s^2) the shell falls with.
var speed: float = 0.0
var vz: float = 0.0
var gravity: float = 0.0
## Whole ticks flown (the flight time is `ticks * dt`).
var ticks: int = 0
## Ammo kind (`ap`, `heat`, ... the gun's `default_ammo`).
var ammo: String = "ap"
## Height (m) the path has at the aimed distance, with the elevation error: where this shot would hit a flat wall at the
## aim point. Informational (events, tests); the part hit comes from the 3D flight.
var hit_height: float = 0.0
## Fire-time aim (ADR 0015): the intended target's id (-1 = none near the aim point), the aimed height before the
## elevation error. Informational (events, tests).
var aim_target: int = -1
var aim_height: float = 0.0
## Ids of tanks the flight has passed over (their footprint was crossed above their boxes); a tank is listed once.
var over_ids: Array[int] = []
## The launch elevation (degrees above the horizontal, error included) and the solution flags of [Ballistics.launch]
## (the aimed point is reachable within the gun limits / the elevation was limited). Informational (events).
var launch_elevation_deg: float = 0.0
var reachable: bool = true
var clamped: bool = false
## True once the flight crossed an obstacle's footprint above it (ADR 0020 batch metric).
var over_obstacle: bool = false
## Ability id of the prepared shot this shell was fired with (`vision_port_shot`, `hvap`, ...), `""` = a plain shell.
var prep: String = ""
## Ability id of a **smoke shell** (`smoke_shell`, a utility round; see `Abilities`), `""` = a normal shell. It does no
## damage: where it lands (ground, obstacle, a tank) it forms the ability's smoke cloud instead ([method Shells.step_all]).
var smoke: String = ""
## Match mode: id of the wave unit / structure that fired this shell (then `owner` is -1: no tank), -1 = a tank's shell.
var owner_unit: int = -1
## Team of a unit shooter (only meaningful when `owner_unit >= 0`): its shell spares units and tanks of that team.
var owner_team: int = -1
## The gun the shell was fired with (not state: the shooter's def gun at the shot, so the flight, damage and splash do not look the shooter up and a
## shell in flight keeps its numbers after the shooter packs up or changes gun). A unit's or a tank's shell has it set; a shell made by hand
## ([method make]) has null and reads the shooter's current gun.
var gun: GunDef = null
## Id of a map obstacle this shell flies through unhurt: the structure it was fired from ("" = none).
var ignore_obstacle: String = ""
## Unit shooters only: the damage multiplier of the shooter at the shot (a super wave vehicle, ADR 0042); 1.0 otherwise.
var damage_mult: float = 1.0
## Unit shooters only: the shooter's factor on damage to structures ([member UnitDef.structure_damage_mult], ADR 0063); 1.0 otherwise.
var structure_damage_mult: float = 1.0
## Unit shooters only: the penetration multiplier of the shooter at the shot (a scaled structure, [member UnitState.pen_mult]); 1.0 otherwise.
var pen_mult: float = 1.0


## A shell made by hand (tests, tools): horizontal speed [param p_speed], launch speed [param p_vz] up, gravity
## [param p_gravity] (0 = a flat shell).
static func make(p_owner: int, p_pos: Vector2, p_height: float, p_dir: Vector2, p_speed: float, p_vz: float = 0.0,
		p_gravity: float = 0.0) -> ShellState:
	var s := ShellState.new()
	s.owner = p_owner
	s.pos = p_pos
	s.prev_pos = p_pos
	s.origin = p_pos
	s.height = p_height
	s.prev_height = p_height
	s.origin_h = p_height
	s.hit_height = p_height
	s.dir = p_dir.normalized()
	s.speed = p_speed
	s.vz = p_vz
	s.gravity = p_gravity
	return s


func hash_into(ctx: HashCtx) -> void:
	ctx.put_int(id)
	ctx.put_int(owner)
	ctx.put_vec2(pos)
	ctx.put_vec2(prev_pos)
	ctx.put_float(height)
	ctx.put_float(prev_height)
	ctx.put_vec2(dir)
	ctx.put_vec2(origin)
	ctx.put_float(origin_h)
	ctx.put_float(travelled)
	ctx.put_float(speed)
	ctx.put_float(vz)
	ctx.put_float(gravity)
	ctx.put_int(ticks)
	ctx.put_string(ammo)
	ctx.put_float(hit_height)
	ctx.put_int(aim_target)
	ctx.put_float(aim_height)
	ctx.put_bool(over_obstacle)
	ctx.put_string(prep)
	if smoke != "":   # only a smoke shell: the hash of a normal shell is unchanged
		ctx.put_string(smoke)
	ctx.put_int(over_ids.size())
	for i in over_ids:
		ctx.put_int(i)
	if gun != null and gun.deployed:   # only a shell fired deployed (artillery mode): every other shell hashes as before
		ctx.put_string(gun.id)
		ctx.put_string("deployed")
	if owner_unit >= 0:   # unit shells only: tank shells hash as before
		ctx.put_int(owner_unit)
		ctx.put_int(owner_team)
		ctx.put_string(ignore_obstacle)
		ctx.put_float(damage_mult)
		if structure_damage_mult != 1.0:   # only a siege-type unit's shell
			ctx.put_string("structure_mult")
			ctx.put_float(structure_damage_mult)
		if pen_mult != 1.0:   # only a stepped structure's shell
			ctx.put_string("pen")
			ctx.put_float(pen_mult)

class_name TankState
extends RefCounted
## Everything that changes about one tank. The view reads `pos`, `heading`, `speed`, `turret_yaw`, `hp`,
## `reload_left_s`, `alive` and the `prev_*` values (position / angles at the start of the last tick, for
## interpolation). Only the sim writes it.

var id: int = 0
var team: int = 0
## Tank data id (`pz4h`, ...).
var tank_id: String = ""
var pos: Vector2 = Vector2.ZERO
## Radians, 0 = north, clockwise positive.
var heading: float = 0.0
## Signed m/s along the heading (negative = reversing).
var speed: float = 0.0
## World yaw of the turret (casemate: of the gun), radians.
var turret_yaw: float = 0.0
var hp: int = 1
var max_hp: int = 1
## Seconds until the gun can fire again: the reload of a one-shot gun; for a magazine gun the pause to the next round
## (`reload_left_s` > 0 while `mag_left` > 0) or the magazine reload (`mag_left` is 0, see [method mag_reloading]).
var reload_left_s: float = 0.0
## Magazine gun only (ADR 0033): rounds left in the clip (full at spawn; 0 while the magazine reloads, it refills when
## `reload_left_s` runs out). 0 and meaningless for a one-shot gun. HUD: `mag_left` of `def.gun.mag_rounds`.
var mag_left: int = 0
var alive: bool = true
## Id of the tank that destroyed this one, -1 while alive.
var killed_by: int = -1
## Id of the wave unit / structure that destroyed this tank (match mode), -1 = none (then `killed_by` is the tank).
var killed_by_unit: int = -1
## Match mode: tick at which a destroyed tank respawns at its team's spawn, -1 while alive (or outside match mode).
var respawn_tick: int = -1
## Match mode: spawn protection (B193, [SpawnProtection]). First tick the protection no longer holds, -1 = not protected (the default,
## and after a firing, leaving the zone or the time). While >= 0 the tank takes no damage. `spawn_protect_pos` = the spawn point it left.
var spawn_protect_until_tick: int = -1
var spawn_protect_pos: Vector2 = Vector2.ZERO
## Artillery mode (ADR 0051): the tick before which every enemy team sees this tank whatever the range, line of sight, smoke or Ambush (set by
## each **deployed** shot, [method Vision.reveal_shooter]; read by [method Vision.is_revealed]). 0 = not revealed (never set, ran out - [method Abilities.step_statuses] clears it the tick it is no longer in the future - or the tank died). Hashed only
## while non-zero, so matches where nobody deploys keep their hashes.
var revealed_until_tick: int = 0
## Dispersion added by movement and turret turning, radians (decays over the gun's `recovery_s`).
var bloom_rad: float = 0.0
## State at the start of the last tick (view interpolation).
var prev_pos: Vector2 = Vector2.ZERO
var prev_heading: float = 0.0
var prev_turret_yaw: float = 0.0
## Last commanded values (a tank without a command keeps them).
var throttle: float = 0.0
var steer: float = 0.0
var aim_point: Vector2 = Vector2.ZERO
## False until the first command with an aim point: the turret then just rides the hull.
var has_aim: bool = false
var def: TankDef = null
## `last_combat_tick` of a tank that never fought.
const NO_COMBAT: int = -1000000

## Running statuses, sorted by id ([StatusState]; abilities and blinded).
var statuses: Array[StatusState] = []
## Cooldown key (lock group, else ability id) -> tick the ability is ready again.
var cooldowns: Dictionary = {}
## Status id -> tick until which a new application is refused (recovery immunity, `blinded`).
var immune_until: Dictionary = {}
## Healing below one HP waiting to be applied (Repair Aura, Field Repairs).
var heal_accum: float = 0.0
## HP healed since the last `tank_healed` event, and the tick that event was last sent (at most one per second).
var heal_report_hp: int = 0
var heal_report_tick: int = NO_COMBAT
## What healed most recently (`repair_aura` / `field_repairs`), for the `tank_healed` event.
var heal_report_source: String = ""
## Last tick this tank dealt or took damage (hit by / hit with a shell); [constant NO_COMBAT] = never.
var last_combat_tick: int = NO_COMBAT
## Crew level, XP, skills ([CrewState]).
var crew: CrewState = CrewState.new()
## Derived from the statuses at the start of each tick; not state, not hashed ([AbilityMods]).
var mods: AbilityMods = AbilityMods.new()
## Match economy (gold, owned tanks and upgrades, inventory, item statuses); null outside match mode (and then not hashed).
## Survives death and respawn.
var econ: TankEconomy = null


static func spawn(p_id: int, p_team: int, p_def: TankDef, p_pos: Vector2, p_heading: float) -> TankState:
	var t := TankState.new()
	t.id = p_id
	t.team = p_team
	t.tank_id = p_def.id
	t.def = p_def
	t.pos = p_pos
	t.heading = p_heading
	t.turret_yaw = p_heading
	t.hp = p_def.max_hp
	t.max_hp = p_def.max_hp
	t.mag_left = p_def.gun.mag_rounds if p_def.gun != null else 0   # (a def built by hand may have no gun)
	t.prev_pos = p_pos
	t.prev_heading = p_heading
	t.prev_turret_yaw = p_heading
	return t


## True while a magazine gun reloads its whole clip (no round left; false for a one-shot gun). HUD and audio.
func mag_reloading() -> bool:
	return def.gun != null and def.gun.mag_rounds > 0 and mag_left <= 0


## Turret pivot (gun origin) in the world.
func pivot() -> Vector2:
	return pos + SimMath.dir(heading) * def.pivot_offset_m


## Muzzle point in the world: where a shell starts (the turret pivot plus the barrel length along the turret yaw). The one
## formula for [method Gun.update], the bots and the HUD.
func muzzle() -> Vector2:
	return pivot() + SimMath.dir(turret_yaw) * def.barrel_length_m


## Hull box.
func hull_obb() -> Obb:
	return Obb.make(pos, heading, def.hull_length_m, def.hull_width_m)


## Turret box (oriented by the turret yaw, centred on the pivot moved `turret_box_offset_m` along the turret axis);
## null for casemate tanks.
func turret_obb() -> Obb:
	if not def.has_turret:
		return null
	return Obb.make(pivot() + SimMath.dir(turret_yaw) * def.turret_box_offset_m, turret_yaw, def.turret_length_m,
		def.turret_width_m)


func hash_into(ctx: HashCtx) -> void:
	ctx.put_int(id)
	ctx.put_int(team)
	ctx.put_string(tank_id)
	ctx.put_string(def.loadout["configuration"])
	ctx.put_string(def.loadout["gun"])
	ctx.put_string("")   # retired kit / engine slots: constant so state hashes stay comparable
	ctx.put_string("")
	if str(def.loadout.get("hull", "")) != "":   # the upgrade tree's keys: only when set, so a tank without them hashes as before
		ctx.put_string("hull")
		ctx.put_string(str(def.loadout["hull"]))
	if str(def.loadout.get("ammo", "")) != "":
		ctx.put_string("ammo")
		ctx.put_string(str(def.loadout["ammo"]))
	ctx.put_vec2(pos)
	ctx.put_float(heading)
	ctx.put_float(speed)
	ctx.put_float(turret_yaw)
	ctx.put_int(hp)
	ctx.put_float(reload_left_s)
	if def.gun != null and def.gun.mag_rounds > 0:   # only magazine guns: the hash of a one-shot gun is what it was before ADR 0033
		ctx.put_int(mag_left)
	ctx.put_bool(alive)
	ctx.put_int(killed_by)
	ctx.put_float(bloom_rad)
	ctx.put_vec2(prev_pos)
	ctx.put_float(prev_heading)
	ctx.put_float(prev_turret_yaw)
	ctx.put_float(throttle)
	ctx.put_float(steer)
	ctx.put_vec2(aim_point)
	ctx.put_bool(has_aim)
	ctx.put_int(statuses.size())
	for st in statuses:
		st.hash_into(ctx)
	_hash_ints(ctx, cooldowns)
	_hash_ints(ctx, immune_until)
	ctx.put_float(heal_accum)
	ctx.put_int(heal_report_hp)
	ctx.put_int(heal_report_tick)
	ctx.put_string(heal_report_source)
	ctx.put_int(last_combat_tick)
	crew.hash_into(ctx)
	# match mode only (both stay at their defaults otherwise, so duel / sandbox hashes are unchanged)
	if killed_by_unit >= 0 or respawn_tick >= 0:
		ctx.put_bool(true)
		ctx.put_int(killed_by_unit)
		ctx.put_int(respawn_tick)
	if spawn_protect_until_tick >= 0:
		ctx.put_bool(true)
		ctx.put_int(spawn_protect_until_tick)
		ctx.put_vec2(spawn_protect_pos)
	if revealed_until_tick != 0:
		ctx.put_bool(true)
		ctx.put_int(revealed_until_tick)
	if econ != null:
		econ.hash_into(ctx)


## String -> int dictionary in sorted key order.
static func _hash_ints(ctx: HashCtx, d: Dictionary) -> void:
	var keys: Array = d.keys()
	keys.sort()
	ctx.put_int(keys.size())
	for k: String in keys:
		ctx.put_string(k)
		ctx.put_int(int(d[k]))

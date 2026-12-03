class_name AbilityMods
extends RefCounted
## What a tank's running statuses change this tick: a small derived struct, not state (never hashed). [method compute]
## fills it from [member TankState.statuses] at the start of each tick (after the ability requests) and again on demand;
## [Movement], [Gun], [Shells] and [Vision] read `t.mods`. A fresh instance changes nothing.
##
## Strongest-of rules (design/proposals/abilities_upgrades.md section 2): the movement dispersion takes the smallest
## multiplier of Smooth Driving (crew), Stabilizer / Moving Fire and Steady Advance, not their product; the reverse top
## speed takes the larger of Sprint and Fighting Withdrawal; the recovery time of Quick Lay with Snap Lay never goes
## below `recovery_mult_floor`. Observe's sight bonus is not a mod: [Vision] reads the status itself ([method Abilities.sight_add]),
## so a status that ends between two ticks changes the sight at once.

## Forward top speed and acceleration multipliers (Sprint).
var speed_mult: float = 1.0
var accel_mult: float = 1.0
## Reverse top speed and reverse acceleration multipliers (Sprint, Fighting Withdrawal: the larger).
var rev_speed_mult: float = 1.0
var rev_accel_mult: float = 1.0
## The gun can't fire (Sprint).
var no_fire: bool = false
## Stabilizer / Moving Fire: multiplier on the movement dispersion.
var moving_disp_mult: float = 1.0
## Steady Advance: multiplier on the movement dispersion while |speed| <= `steady_speed_frac` x the forward top speed (0 = not running).
var steady_mult: float = 1.0
var steady_speed_frac: float = 0.0
## Multiplier on the gun's bloom recovery *time* from abilities (< 1 = faster).
var recovery_mult: float = 1.0
## True when one of them shortens the recovery (the floor then applies).
var recovery_boosted: bool = false
## Legacy Brace (old data with `partial_damage_mult`, the snapshot fixture; the live data no longer has the key): multiplier on the damage of `partial` hits taken.
var partial_damage_mult: float = 1.0
## Own ricochet points from running statuses (fraction, 0.25 = 25 points; Brace: `ricochet_add`); added to the tank's own chance
## in [method Armour.own_ricochet] (strongest-of when several statuses set it). 0 = none.
var ricochet_add: float = 0.0
## Multiplier on the dispersion cone of the next shot (prepared shots, the first shot from ambush).
var shot_disp_mult: float = 1.0
## Deploy (artillery mode, ADR 0051): the hull can't drive in any phase (throttle ignored, speed 0), and its steering is scaled by `turn_mult`
## (0 while deploying / packing, `deployed_turn_mult` while deployed, 1 otherwise).
var no_drive: bool = false
var turn_mult: float = 1.0
## Ability id of the pending prepared shot (`""` = none) and the ammo kind it fires (`""` = the gun's own).
var prep: String = ""
var prep_ammo: String = ""


## Derives the mods of [param t] from its statuses.
static func compute(t: TankState, ar: AbilityRules) -> AbilityMods:
	var m := AbilityMods.new()
	if ar == null or not ar.available:
		return m
	for s in t.statuses:
		var p := ar.params(s.ability)
		match s.id:
			"sprint":
				m.speed_mult = maxf(m.speed_mult, float(p["fwd_rev_speed_mult"]))
				m.rev_speed_mult = maxf(m.rev_speed_mult, float(p["fwd_rev_speed_mult"]))
				m.accel_mult = maxf(m.accel_mult, float(p["accel_mult"]))
				m.rev_accel_mult = maxf(m.rev_accel_mult, float(p["accel_mult"]))
				m.no_fire = m.no_fire or bool(p.get("no_fire", false))
			"fighting_withdrawal":
				var cap := maxf(t.def.max_fwd_mps / t.def.max_rev_mps, 1.0)   # reverse top speed <= own forward top speed
				m.rev_speed_mult = maxf(m.rev_speed_mult, minf(float(p["rev_speed_mult"]), cap))
				m.rev_accel_mult = maxf(m.rev_accel_mult, float(p["rev_accel_mult"]))
			"brace":
				m.ricochet_add = maxf(m.ricochet_add, float(p.get("ricochet_add", 0.0)))
				if p.has("partial_damage_mult"):   # legacy (snapshot data): cleanup with the old paths
					m.partial_damage_mult = minf(m.partial_damage_mult, float(p["partial_damage_mult"]))
			"stabilizer", "moving_fire":
				m.moving_disp_mult = minf(m.moving_disp_mult, float(p["moving_disp_mult"]))
				m.recovery_mult *= float(p["recovery_mult"])
				m.recovery_boosted = true
			"quick_lay":
				m.recovery_mult *= float(p["recovery_mult"])
				m.recovery_boosted = true
			"steady_advance":
				m.steady_mult = minf(m.steady_mult, float(p["moving_disp_mult"]))
				m.steady_speed_frac = float(p["max_speed_frac"])
			"deploy":
				m.no_drive = true
				if s.phase == Abilities.PHASE_DEPLOYED:
					m.turn_mult = minf(m.turn_mult, float(p["deployed_turn_mult"]))
				else:   # deploying / packing: no pivot and no fire
					m.turn_mult = 0.0
					m.no_fire = true
			"ambush":
				if s.phase == "active":
					m.shot_disp_mult *= float(p["first_shot_disp_mult"])
			_:
				if s.id == s.ability and str(ar.ability(s.ability).get("effect", "")) == "prepared_shot":
					m.shot_disp_mult *= float(p.get("disp_mult", 1.0))
					m.prep = s.id
					m.prep_ammo = str(p.get("ammo", ""))
	return m


## The multiplier on the gun's movement dispersion for [param t] now: the smallest of the crew's, Stabilizer's and
## Steady Advance's (the last only while creeping).
func moving_mult(t: TankState) -> float:
	var out := minf(t.def.crew_moving_disp_mult, moving_disp_mult)
	if steady_speed_frac > 0.0 and absf(t.speed) <= steady_speed_frac * t.def.max_fwd_mps:
		out = minf(out, steady_mult)
	return out


## The total multiplier on the gun's bloom recovery time: the crew's (Snap Lay) times the abilities', not below
## [param floor] while an ability shortens it.
func recovery_total(t: TankState, floor_mult: float) -> float:
	var total := t.def.crew_recovery_mult * recovery_mult
	if recovery_boosted:
		total = maxf(total, floor_mult)
	return total

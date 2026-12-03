class_name Abilities
extends RefCounted
## Ability rules (design/specs/crew_abilities.md, ADR 0021): validation of a `use` request, activation, cooldowns, statuses
## with start / end / break, healing, smoke. Stateless; the state is [member TankState.statuses] / `cooldowns` /
## `immune_until` and [member MatchState.smokes]. The numbers are `data/abilities.json` ([AbilityRules]); what the running
## statuses change is [AbilityMods], read by [Movement], [Gun], [Shells] and [Vision].
##
## **Timing.** An ability used in tick `T` (step 1b of [method Match.step]) with a duration of `D` ticks has `end_tick = T + D`
## and is in effect for the ticks `T .. T + D - 1`; it expires at the status step (6b) of tick `T + D - 1` (event tick), so
## from the next tick on nothing applies. A status applied by a **hit** (blinded: shell step 6 of tick `T`) lasts the same
## `D` whole ticks, but they are the ticks `T + 1 .. T + D` (tick `T`'s own sight and movement were done before the hit):
## `end_tick = T + 1 + D`, it expires at the status step of tick `T + D`. Either way a status acts on exactly `D` whole ticks.
## Cooldowns start at activation: ready again at tick `T + cooldown ticks`.
##
## **Events** (payloads in design/specs/architecture.md "As built"): `ability_used`, `ability_refused`, `status_applied`,
## `status_ended`, `status_phase`, `status_resisted`, `smoke_spawned`, `smoke_ended`, `tank_healed`.
##
## **Refusal reasons**, checked in this order: `dead`, `disabled` (setup abilities off), `no_ability` (no such slot or
## no ability in it), `not_implemented`, `locked` (crew level below the slot's unlock), `active` (the same status is
## running: no refresh), `prepared` (another prepared shot is pending), `cooldown` (incl. the lock group), `moving` (needs a
## stationary hull), `no_ammo` (HVAP with a gun that has no `apcr` table). **Deploy** (artillery mode): E while stationary starts deploying
## (`deploy_s`), E while deployed starts packing up (`pack_s`); both phases and "deployed" are the status `deploy` (`phase`); a request in the
## middle of deploying / packing is refused `active`; a gun without a `deployed` block `no_ability`.

const STATUS_BLINDED: String = "blinded"
const STATUS_AMBUSH: String = "ambush"
## Artillery mode (ADR 0051, design/specs/artillery.md): the Deploy status and its phases (`StatusState.phase`). No status = mobile.
const STATUS_DEPLOY: String = "deploy"
const PHASE_DEPLOYING: String = "deploying"
const PHASE_DEPLOYED: String = "deployed"
const PHASE_PACKING: String = "packing"


# --- queries ---------------------------------------------------------------------------------------------------

## The running status [param id] of [param t], or null.
static func status(t: TankState, id: String) -> StatusState:
	for s in t.statuses:
		if s.id == id:
			return s
	return null


## True while status [param id] runs on [param t].
static func has_status(t: TankState, id: String) -> bool:
	return status(t, id) != null


## True while [param t] is blinded (its sight is the blind range).
static func is_blinded(t: TankState) -> bool:
	return has_status(t, STATUS_BLINDED)


## True while [param t] is in active ambush (enemies see it only within the sight cap).
static func is_ambushed(t: TankState) -> bool:
	var s := status(t, STATUS_AMBUSH)
	return s != null and s.phase == "active"


## Observe's added sight range for [param t] (0 when not running).
static func sight_add(t: TankState, ar: AbilityRules) -> float:
	var s := status(t, "observe")
	return float(ar.params("observe").get("sight_add_m", 0.0)) if s != null else 0.0


## The Deploy phase of [param t]: `""` (mobile), `"deploying"`, `"deployed"` or `"packing"` ([constant PHASE_DEPLOYING] ...).
static func deploy_phase(t: TankState) -> String:
	var s := status(t, STATUS_DEPLOY)
	return s.phase if s != null else ""


## True while [param t] is **deployed** (the phase of the second composed definition: the deployed gun, [method Match.step] swaps the def).
static func is_deployed(t: TankState) -> bool:
	return deploy_phase(t) == PHASE_DEPLOYED


## Progress 0..1 of the running Deploy phase of [param t]: how far deploying / packing has come; 1 while deployed, 0 when mobile.
static func deploy_progress(state: MatchState, t: TankState) -> float:
	var s := status(t, STATUS_DEPLOY)
	if s == null:
		return 0.0
	if s.phase == PHASE_DEPLOYED:
		return 1.0
	return clampf(float(state.tick - s.start_tick) / float(maxi(s.end_tick - s.start_tick, 1)), 0.0, 1.0)


## Why a shop action of [param t] (`TankCommand.shop_action` / `shop_kind`) is refused by artillery mode: `"deployed"` for a tank or gun change
## (`buy_tank`, `switch_tank`, `equip_config`, `equip_gun`, `buy_upgrade` of a `configuration` / `gun`) while [param t] is not mobile (deploying,
## deployed or packing), `""` otherwise. Kit, engine and item actions stay allowed. The upgrade tree's `hull` / `ammo` changes are not listed here:
## [method Shop.check] answers `deployed` itself, at its place in the reason order (after `unknown` / `owned` / `requires`, before `xp` / `gold`). [method Match.step] checks it before [method Shop.execute]
## (reason `deployed`, `shop_refused`); a panel can ask it to grey its buttons.
static func shop_refusal(t: TankState, action: String, kind: String = "") -> String:
	if not has_status(t, STATUS_DEPLOY):
		return ""
	match action:
		"buy_tank", "switch_tank", "equip_config", "equip_gun":
			return "deployed"
		"buy_upgrade":
			if kind == "configuration" or kind == "gun":
				return "deployed"
	return ""


## The ability id of [param slot] (`"Q"` / `"E"`) of tank [param t]; `""` = none.
static func slot_ability(t: TankState, slot: String) -> String:
	if slot == "Q":
		return t.def.ability_q
	if slot == "E":
		return t.def.ability_e
	return ""


## True when [param t]'s hull is standing still: speed and (commanded) hull turn rate at most the `stationary` limits.
static func is_stationary(t: TankState, ar: AbilityRules) -> bool:
	return absf(t.speed) <= ar.stationary_speed_mps and absf(t.steer) * t.def.turn_rad_s <= ar.stationary_turn_rad_s


## Tick [param t]'s ability [param id] is ready again (0 = ready since the start).
static func ready_tick(t: TankState, ar: AbilityRules, id: String) -> int:
	return int(t.cooldowns.get(ar.cooldown_key(id), 0))


## Why [param slot] of [param t] can't be used now (see the class comment for the reasons), `""` when it can.
static func refusal(state: MatchState, t: TankState, slot: String) -> String:
	var ar := state.ability_rules
	if not t.alive:
		return "dead"
	if not state.abilities_enabled:
		return "disabled"
	var id := slot_ability(t, slot)
	if id == "" or ar == null or not ar.has_ability(id):
		return "no_ability"
	var a := ar.ability(id)
	if not bool(a["implemented"]):
		return "not_implemented"
	if t.crew.level < ar.unlock_of(id, slot):
		return "locked"
	var effect := str(a["effect"])
	if has_status(t, id):
		# Deploy: E while deployed packs up (always allowed, also when pushed); while deploying / packing it is "active"
		return "" if effect == "deploy" and deploy_phase(t) == PHASE_DEPLOYED else "active"
	if effect == "deploy" and not t.def.gun.has_deployed:
		return "no_ability"   # a gun without a `deployed` block can't deploy (the validator keeps such guns out of Deploy configurations)
	if effect == "prepared_shot" and not _pending_prep(t, ar).is_empty():
		return "prepared"
	if state.tick < ready_tick(t, ar, id):
		return "cooldown"
	if bool(ar.params(id).get("needs_stationary", false)) and not is_stationary(t, ar):
		return "moving"
	if id == "hvap" and t.def.gun.ammo_def(str(ar.params(id)["ammo"])) == null:
		return "no_ammo"
	return ""


## The id of the prepared-shot status [param t] has pending, `""` when none.
static func _pending_prep(t: TankState, ar: AbilityRules) -> String:
	for s in t.statuses:
		if s.id == s.ability and str(ar.ability(s.ability).get("effect", "")) == "prepared_shot":
			return s.id
	return ""


# --- requests --------------------------------------------------------------------------------------------------

## Handles the ability request of tank [param t] for this tick (`slot` "Q" / "E", `target` a world point): validates it,
## then either sends `ability_refused` (costs nothing) or activates it.
static func request(state: MatchState, t: TankState, slot: String, target: Vector2, rules: SimRules,
		events: Array[SimEvent]) -> void:
	var reason := refusal(state, t, slot)
	var id := slot_ability(t, slot)
	if reason != "":
		events.append(SimEvent.new(state.tick, &"ability_refused", {"tank": t.id, "slot": slot, "ability": id,
				"reason": reason}))
		return
	var ar := state.ability_rules
	var a := ar.ability(id)
	var p := ar.params(id)
	t.cooldowns[ar.cooldown_key(id)] = state.tick + ar.ticks(float(a["cooldown_s"]))
	events.append(SimEvent.new(state.tick, &"ability_used", {"tank": t.id, "slot": slot, "ability": id,
			"target": SimEvent.vec(target)}))
	match str(a["effect"]):
		"deploy":
			var running := status(t, id)
			if running != null:   # E while deployed: packing up
				running.phase = PHASE_PACKING
				running.start_tick = state.tick
				running.end_tick = state.tick + ar.ticks(float(p["pack_s"]))
				events.append(SimEvent.new(state.tick, &"status_phase", {"tank": t.id, "status": id, "phase": running.phase,
						"end_tick": running.end_tick}))
			else:
				_add_status(state, t, StatusState.make(id, state.tick, state.tick + ar.ticks(float(p["deploy_s"])), t.id, id, 0,
						PHASE_DEPLOYING), events)
		"smoke":
			var at := t.pos + SimMath.dir(t.heading) * float(p.get("offset_m", 0.0))
			var form := state.tick + ar.ticks(float(p["form_s"]))
			var sm := SmokeArea.make(state.next_smoke_id, t.id, t.team, at, float(p["radius_m"]), form,
					form + ar.ticks(float(p["duration_s"])))
			state.next_smoke_id += 1
			state.smokes.append(sm)
			events.append(SimEvent.new(state.tick, &"smoke_spawned", {"id": sm.id, "owner": t.id,
					"pos": SimEvent.vec(sm.pos), "radius_m": sm.radius_m, "form_tick": sm.form_tick,
					"end_tick": sm.end_tick}))
		"smoke_shell":
			_launch_smoke_shell(state, t, id, p, target, rules)
		"ambush":
			var arm := ar.ticks(float(p["arm_s"]))
			var end := state.tick + (arm if arm > 0 else ar.ticks(float(p["duration_s"])))
			_add_status(state, t, StatusState.make(id, state.tick, end, t.id, id, 0, "arming" if arm > 0 else "active"),
					events)
		"prepared_shot":
			var window := ar.ticks(float(p["window_s"]) + prep_bonus_s(t, id))
			_add_status(state, t, StatusState.make(id, state.tick, state.tick + window, t.id, id, int(p.get("charges", 0))),
					events)
		_:   # buff, aura
			var dur := ar.ticks(float(p["duration_s"]) + prep_bonus_s(t, id))
			_add_status(state, t, StatusState.make(id, state.tick, state.tick + dur, t.id, id), events)


## Smoke Shell: a smoke round leaves the muzzle of [param t] along its turret yaw, elevated by the gun's normal ballistics
## ([method Ballistics.launch]) to come down on the ground [param target] metres away, the distance from the muzzle to
## [param target] (the aim point of the command) limited to the ability's `range_m` and the gun's `max_range_m` (a short-range
## gun still forms its cloud). It is a [ShellState] with `smoke` set: no
## damage, no rng draw, and it does not touch the gun's reload (the ability has its own cooldown); where it lands the cloud forms
## ([method land_smoke_shell]). A shell that comes down short on a tank, wave unit or obstacle in its path forms the cloud there (it flies through a wreck, ADR 0043).
static func _launch_smoke_shell(state: MatchState, t: TankState, id: String, p: Dictionary, target: Vector2,
		rules: SimRules) -> void:
	var muzzle := t.muzzle()
	var dist := minf(muzzle.distance_to(target), minf(float(p["range_m"]), t.def.gun.max_range_m))
	var launch := Ballistics.launch(t.def.gun, rules, t.def.muzzle_height_m, dist, 0.0)
	var shell := ShellState.make(t.id, muzzle, t.def.muzzle_height_m, SimMath.dir(t.turret_yaw), float(launch["hspeed"]),
			float(launch["vz"]), float(launch["g"]))
	shell.id = state.next_shell_id
	state.next_shell_id += 1
	shell.ammo = "smoke"
	shell.smoke = id
	shell.gun = t.def.gun   # the flight reads the gun of the shot (a deployed one hashes, a mobile one does not)
	shell.launch_elevation_deg = float(launch["elevation_deg"])
	shell.reachable = bool(launch["reachable"])
	shell.clamped = bool(launch["clamped"])
	state.shells.append(shell)


## A smoke shell ([param shell], `smoke` = the ability id) landed at [param point]: its cloud forms there (`radius_m`,
## `form_s`, `duration_s` of the ability's params; `smoke_spawned`, owned by the shooter's tank and team).
static func land_smoke_shell(state: MatchState, shell: ShellState, point: Vector2, events: Array[SimEvent]) -> void:
	var ar := state.ability_rules
	var p := ar.params(shell.smoke)
	var owner := state.tanks[shell.owner]
	var form := state.tick + ar.ticks(float(p["form_s"]))
	var sm := SmokeArea.make(state.next_smoke_id, owner.id, owner.team, point, float(p["radius_m"]), form,
			form + ar.ticks(float(p["duration_s"])))
	state.next_smoke_id += 1
	state.smokes.append(sm)
	events.append(SimEvent.new(state.tick, &"smoke_spawned", {"id": sm.id, "owner": owner.id, "pos": SimEvent.vec(sm.pos),
			"radius_m": sm.radius_m, "form_tick": sm.form_tick, "end_tick": sm.end_tick}))


## Extra seconds of ability [param id] from the crew (Drill: Quick Lay's duration, Precision Shot's window), from the tank's
## def ([member TankDef.prep_add_s]); 0 for any other ability.
static func prep_bonus_s(t: TankState, id: String) -> float:
	return float(t.def.prep_add_s.get(id, 0.0))


## Adds [param s] to [param t] (list kept sorted by id; same id never stacks) and sends `status_applied`.
static func _add_status(state: MatchState, t: TankState, s: StatusState, events: Array[SimEvent]) -> void:
	var at := t.statuses.size()
	for i in t.statuses.size():
		if t.statuses[i].id > s.id:
			at = i
			break
	t.statuses.insert(at, s)
	events.append(SimEvent.new(state.tick, &"status_applied", {"tank": t.id, "status": s.id, "source": s.source,
			"end_tick": s.end_tick}))


## Removes status [param id] of [param t] with `status_ended` [param reason]; recovery immunity of blinded starts when it
## ends. Returns false when it was not running.
static func end_status(state: MatchState, t: TankState, id: String, reason: String, events: Array[SimEvent]) -> bool:
	for i in t.statuses.size():
		if t.statuses[i].id == id:
			t.statuses.remove_at(i)
			events.append(SimEvent.new(state.tick, &"status_ended", {"tank": t.id, "status": id, "reason": reason}))
			if id == STATUS_BLINDED and state.ability_rules != null and reason != "death":
				# the tick after this one is the first without the effect; immunity runs from there
				t.immune_until[id] = state.tick + 1 + state.ability_rules.blind_immunity_ticks
			return true
	return false


## Death clears every status (cooldowns keep running).
static func on_death(state: MatchState, t: TankState, events: Array[SimEvent]) -> void:
	while not t.statuses.is_empty():
		end_status(state, t, t.statuses[0].id, "death", events)
	t.mods = AbilityMods.new()
	t.revealed_until_tick = 0   # a deployed gun's reveal ends with the tank (a respawn is not revealed)


# --- per tick hooks --------------------------------------------------------------------------------------------

## Recomputes the derived [member TankState.mods] of every tank from its statuses.
static func refresh_mods(state: MatchState) -> void:
	for t in state.tanks:
		t.mods = AbilityMods.compute(t, state.ability_rules) if t.alive else AbilityMods.new()


## After [method Gun.update] fired [param shell] for [param t]: a prepared shot is consumed (HVAP: one charge per shell;
## `status_ended consumed` when the window's charges are used up) and ambush breaks (`fired`).
static func on_shot(state: MatchState, t: TankState, shell: ShellState, events: Array[SimEvent]) -> void:
	if shell.prep != "":
		var s := status(t, shell.prep)
		if s != null:
			s.charges -= 1
			if s.charges <= 0:
				end_status(state, t, shell.prep, "consumed", events)
	if has_status(t, STATUS_AMBUSH):
		end_status(state, t, STATUS_AMBUSH, "fired", events)


## Damage of a hit after the target's statuses: Brace scales `partial` results ([param result] = [method Armour.resolve] result).
static func modify_damage(target: TankState, result: String, damage: int) -> int:
	if result == "partial" and target.mods.partial_damage_mult != 1.0:
		return roundi(float(damage) * target.mods.partial_damage_mult)
	return damage


## After a hit was applied ([param damage] taken by [param target], which is alive when [param survived]): combat timers
## of both tanks, ambush breaks on damage, and the blinding of a Vision Port Shot (a `pen` / `partial` hit on a front face,
## unless blinded already or immune: `status_resisted`).
static func after_hit(state: MatchState, shooter: TankState, target: TankState, shell: ShellState, result: String,
		face: String, damage: int, survived: bool, events: Array[SimEvent]) -> void:
	shooter.last_combat_tick = state.tick
	target.last_combat_tick = state.tick
	if damage > 0 and has_status(target, STATUS_AMBUSH):
		end_status(state, target, STATUS_AMBUSH, "damaged", events)
	var ar := state.ability_rules
	if shell.prep == "" or ar == null or not survived:
		return
	if str(ar.params(shell.prep).get("on_front_hit", "")) != "blinded":
		return
	if face != "front" or (result != "pen" and result != "partial"):
		return
	if has_status(target, STATUS_BLINDED):
		events.append(SimEvent.new(state.tick, &"status_resisted", {"tank": target.id, "status": STATUS_BLINDED,
				"reason": "active"}))
	elif state.tick < int(target.immune_until.get(STATUS_BLINDED, 0)):
		events.append(SimEvent.new(state.tick, &"status_resisted", {"tank": target.id, "status": STATUS_BLINDED,
				"reason": "immune"}))
	else:
		# applied in step 6: the full duration runs over the next `blind_ticks` ticks (see the class comment)
		_add_status(state, target, StatusState.make(STATUS_BLINDED, state.tick, state.tick + 1 + ar.blind_ticks, shooter.id,
				shell.prep), events)


## The status step (6b of [method Match.step]): movement breaks (Observe, Ambush), healing (Repair Aura, Field Repairs;
## the strongest source per tank), expiry and Ambush arming, smoke expiry. Tanks in id order.
static func step_statuses(state: MatchState, rules: SimRules, events: Array[SimEvent]) -> void:
	var ar := state.ability_rules
	if ar == null:
		return
	for t in state.tanks:
		if t.revealed_until_tick > 0 and state.tick >= t.revealed_until_tick:
			t.revealed_until_tick = 0   # the reveal has run out (it already read as not revealed this tick): two tanks that behave alike hash alike
		if not t.alive or t.statuses.is_empty():
			continue
		var moved := absf(t.speed) > ar.stationary_speed_mps \
				or absf(SimMath.angle_diff(t.prev_heading, t.heading)) / rules.dt > ar.stationary_turn_rad_s
		if moved:
			for id in ["observe", STATUS_AMBUSH]:
				end_status(state, t, id, "moved", events)
	_heal(state, rules, events)
	for t in state.tanks:
		if not t.alive:
			continue
		var i := 0
		while i < t.statuses.size():
			var s := t.statuses[i]
			if s.end_tick >= 0 and state.tick + 1 >= s.end_tick:
				if s.id == STATUS_DEPLOY and s.phase == PHASE_DEPLOYING:   # deployed: the second definition starts next (Match swaps it), until packed up
					s.phase = PHASE_DEPLOYED
					s.start_tick = state.tick + 1
					s.end_tick = -1
					events.append(SimEvent.new(state.tick, &"status_phase", {"tank": t.id, "status": s.id, "phase": s.phase,
							"end_tick": s.end_tick}))
					i += 1
				elif s.id == STATUS_DEPLOY:   # packing is over
					end_status(state, t, s.id, "packed", events)
				elif s.id == STATUS_AMBUSH and s.phase == "arming":
					s.phase = "active"
					s.end_tick = state.tick + 1 + ar.ticks(float(ar.params(s.ability)["duration_s"]))
					events.append(SimEvent.new(state.tick, &"status_phase", {"tank": t.id, "status": s.id,
							"phase": s.phase, "end_tick": s.end_tick}))
					i += 1
				else:
					end_status(state, t, s.id, "expired", events)
			else:
				i += 1
	var kept: Array[SmokeArea] = []
	for sm in state.smokes:
		if state.tick + 1 >= sm.end_tick:
			events.append(SimEvent.new(state.tick, &"smoke_ended", {"id": sm.id}))
		else:
			kept.append(sm)
	state.smokes = kept


## Healing of this tick: each living tank takes the strongest of the Repair Aura of an ally (self included) in range with a
## clear line, its own Field Repairs (out of combat), a map repair yard it stands in (neutral `repair` objective, any team; a
## team-owned one is a heal point, not a yard) and, in match mode, a depot of its team ([method Depots.heal_rate], source `depot`)
## and the fountain at the HQ or the heal point ([method Depots.fountain_rate], source `fountain`); whole points move into hp, no
## overheal, `tank_healed` at most once a second per tank (the amounts summed; flushed when the healing stops). On equal rates
## the earlier source wins: aura, then Field Repairs, then the yard, then the depot, then the fountain.
static func _heal(state: MatchState, rules: SimRules, events: Array[SimEvent]) -> void:
	var ar := state.ability_rules
	var auras: Array[TankState] = []   # the living tanks running a Repair Aura (statuses do not change in here), in id order
	for a in state.tanks:
		if a.alive and not a.statuses.is_empty() and has_status(a, "repair_aura"):
			auras.append(a)
	var yards := state.map.repair_objectives()
	for r in state.tanks:
		if not r.alive:
			continue
		var rate := 0.0
		var source := ""
		for a in auras:
			if a.team != r.team:
				continue
			var p := ar.params("repair_aura")
			var frac := float(p["heal_frac_s"])
			if frac <= rate:
				continue
			if a.id != r.id and (a.pos.distance_to(r.pos) > float(p["radius_m"]) or not Vision.line_clear(state, a, r)):
				continue
			rate = frac
			source = "repair_aura"
		# Field Repairs: out of combat (no damage dealt or taken for the delay)
		if r.def.regen_frac_s > rate and state.tick - r.last_combat_tick >= ar.field_repairs_delay_ticks:
			rate = r.def.regen_frac_s
			source = "field_repairs"
		# Repair yard (map objective): any living tank inside the radius, the first strongest yard in map order wins
		for obj in yards:
			if obj.heal_frac_s > rate and obj.pos.distance_to(r.pos) <= obj.radius_m:
				rate = obj.heal_frac_s
				source = "repair_yard"
		if state.match_mode:   # a depot of the tank's team (match mode): `depot_heal_per_s`
			var depot_rate := Depots.heal_rate(state, r)
			if depot_rate > rate:
				rate = depot_rate
				source = "depot"
			var fountain_rate := Depots.fountain_rate(state, r)   # the own HQ (ADR 0042)
			if fountain_rate > rate:
				rate = fountain_rate
				source = "fountain"
		var healed := 0
		if rate > 0.0 and r.hp < r.max_hp:
			r.heal_accum += rate * float(r.max_hp) * rules.dt
			var whole := int(floorf(r.heal_accum))
			if whole > 0:
				healed = mini(whole, r.max_hp - r.hp)
				r.hp += healed
				r.heal_accum -= float(whole)
				r.heal_report_hp += healed
				r.heal_report_source = source
		if r.hp >= r.max_hp:
			r.heal_accum = 0.0
		if r.heal_report_hp > 0 and (rate <= 0.0 or r.hp >= r.max_hp or state.tick - r.heal_report_tick >= rules.tick_hz):
			events.append(SimEvent.new(state.tick, &"tank_healed", {"tank": r.id, "amount": r.heal_report_hp,
					"hp": r.hp, "source": r.heal_report_source}))
			r.heal_report_hp = 0
			r.heal_report_tick = state.tick

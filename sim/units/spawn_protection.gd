class_name SpawnProtection
extends RefCounted
## Spawn protection of respawned tanks (B193, design/specs/progression.md "Spawn protection"). Stateless; the state is
## `TankState.spawn_protect_until_tick` / `spawn_protect_pos`, the numbers `rules/match.json` / `rules/skirmish.json` `spawn_protection`
## (read into [MatchRules], off without the key).
##
## A tank that **respawns** ([method Respawn.step]; never the match start) takes no damage from any source until the first of:
## it fires its gun (`fired`), it is farther than `leave_radius_m` from its spawn point (`left`), `duration_s` have passed (`time`).
## Each end sends `spawn_protection_end {tank, reason}`. The only thing that lowers a tank's hp is a shell (tanks, wave vehicles and
## structures fire shells; there is no splash, HE area or damaging ability), so [method Shells._apply_hit] is the one gate: a shell that
## reaches a protected tank ends there with `shell_expired` reason `protected` (no damage, no blinding, no assist, no combat timer).
## Abilities and items do not end the protection (none of them damages anyone, and a heal or a smoke is harmless).
## The end checks run right after movement and collision of a tick, so a tank is protected for exactly `duration_s` of shell phases;
## the firing check runs when its shot leaves the barrel (that tick's shell phase already sees it unprotected).

const REASON_FIRED: String = "fired"
const REASON_LEFT: String = "left"
const REASON_TIME: String = "time"


## Starts the protection of tank [param t], which has just respawned at [param spawn] (no-op when the rules have no protection).
static func begin(state: MatchState, t: TankState, spawn: Vector2) -> void:
	if not state.match_rules.spawn_protection_on():
		return
	t.spawn_protect_until_tick = state.tick + state.match_rules.spawn_protect_ticks
	t.spawn_protect_pos = spawn


## True while [param t] is spawn protected.
static func is_protected(t: TankState) -> bool:
	return t.spawn_protect_until_tick >= 0


## Ends the protection of [param t] for [param reason] and tells the view.
static func end(state: MatchState, t: TankState, reason: String, events: Array[SimEvent]) -> void:
	t.spawn_protect_until_tick = -1
	events.append(SimEvent.new(state.tick, &"spawn_protection_end", {"tank": t.id, "reason": reason}))


## Ends the protection of the tanks that left the spawn zone or ran out of time (tank id order); call after movement and collision.
static func step(state: MatchState, events: Array[SimEvent]) -> void:
	for t in state.tanks:
		if t.spawn_protect_until_tick < 0:
			continue
		if not t.alive:
			t.spawn_protect_until_tick = -1   # (cannot happen while protected; keeps the state clean)
		elif t.pos.distance_to(t.spawn_protect_pos) > state.match_rules.spawn_protect_leave_m:
			end(state, t, REASON_LEFT, events)
		elif state.tick >= t.spawn_protect_until_tick:
			end(state, t, REASON_TIME, events)


## [param t] fired its gun: the protection ends.
static func on_shot(state: MatchState, t: TankState, events: Array[SimEvent]) -> void:
	if t.spawn_protect_until_tick >= 0:
		end(state, t, REASON_FIRED, events)

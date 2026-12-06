class_name AbilityInfo
extends RefCounted
## What the HUD shows about abilities, statuses and the crew, read from the sim state ([Abilities], [AbilityRules], [CrewState],
## [CrewRules]) and turned into plain dictionaries / strings. Pure and read-only: no rule lives here (the sim decides what
## is refused, how long things last and what a level costs). Texts come from `data/view/hud.json` (`ability_ui.texts`).

## Slot states of [method slot_info]; they follow [method Abilities.refusal], the sim decides.
const S_NONE: String = "none"                  # no ability in this slot
const S_UNAVAILABLE: String = "unavailable"    # known but not built yet (`implemented: false`)
const S_DISABLED: String = "disabled"          # the match has abilities off
const S_LOCKED: String = "locked"              # crew level below the unlock level
const S_ACTIVE: String = "active"              # its status is running
const S_COOLDOWN: String = "cooldown"
const S_READY: String = "ready"
const S_DEPLOYED: String = "deployed"          # Deploy (artillery mode) while deployed: pressing it again packs up (the sim says it is ready)
const S_BLOCKED: String = "blocked"            # off cooldown and unlocked, but the sim refuses it now (`reason`: moving / prepared / no_ammo / dead)


## The state of ability slot [param slot] (`"Q"` / `"E"`) of tank [param t]: `{slot, id, name, state, unlock_level,
## cooldown_left_s, cooldown_frac (left / total, 0..1), active_left_s, active_frac, phase, charges, reason}`. `state` and `reason`
## come from [method Abilities.refusal] (`reason` is `""` when the slot is ready, and the refusal reason for `blocked`).
static func slot_info(state: MatchState, t: TankState, slot: String) -> Dictionary:
	var out := {"slot": slot, "id": "", "name": "", "state": S_NONE, "unlock_level": 1, "cooldown_left_s": 0.0,
			"cooldown_frac": 0.0, "active_left_s": 0.0, "active_frac": 0.0, "phase": "", "charges": 0, "reason": ""}
	var ar := state.ability_rules
	var id := Abilities.slot_ability(t, slot)
	if ar == null or not ar.available or id == "" or not ar.has_ability(id):
		return out
	var a := ar.ability(id)
	out["id"] = id
	out["name"] = str(a["name"])
	var unlock := ar.unlock_of(id, slot)
	out["unlock_level"] = unlock
	var left_ticks := maxi(Abilities.ready_tick(t, ar, id) - state.tick, 0)
	var total_ticks := maxi(ar.ticks(float(a["cooldown_s"])), 1)
	out["cooldown_left_s"] = float(left_ticks) / float(ar.tick_hz)
	out["cooldown_frac"] = clampf(float(left_ticks) / float(total_ticks), 0.0, 1.0)
	var s := Abilities.status(t, id)
	if s != null:
		var p := status_progress(state, s)
		out["active_left_s"] = p["left_s"]
		out["active_frac"] = p["frac"]
		out["phase"] = s.phase
		out["charges"] = s.charges
	var reason := Abilities.refusal(state, t, slot)
	out["reason"] = reason
	match reason:
		"":
			out["state"] = S_DEPLOYED if id == Abilities.STATUS_DEPLOY and s != null and s.phase == Abilities.PHASE_DEPLOYED else S_READY
		"not_implemented":
			out["state"] = S_UNAVAILABLE
		"disabled":
			out["state"] = S_DISABLED
		"locked":
			out["state"] = S_LOCKED
		"active":
			out["state"] = S_ACTIVE
		"cooldown":
			out["state"] = S_COOLDOWN
		_:
			out["state"] = S_BLOCKED   # prepared / moving / no_ammo (and dead)
	return out


## Time left of status [param s] on the match clock: `{left_s, frac}` (`frac` = left / the length of the running phase, 0..1).
## Ambush is measured per phase (arming, then active); a status without an end (`end_tick < 0`) gives `left_s` -1, `frac` 1.
static func status_progress(state: MatchState, s: StatusState) -> Dictionary:
	var ar := state.ability_rules
	var hz := float(ar.tick_hz) if ar != null else 30.0
	if s.end_tick < 0:
		return {"left_s": -1.0, "frac": 1.0}
	var left := maxi(s.end_tick - state.tick, 0)
	var total := s.end_tick - s.start_tick
	if s.id == Abilities.STATUS_AMBUSH and ar != null and ar.has_ability(s.ability):
		var p := ar.params(s.ability)
		total = ar.ticks(float(p["duration_s"]) if s.phase == "active" else float(p["arm_s"]))
	return {"left_s": float(left) / hz, "frac": clampf(float(left) / float(maxi(total, 1)), 0.0, 1.0)}


## The statuses of [param t] for the icon row, in the sim's order: `[{id, name, left_s, frac, charges, phase}]`. Ambush and Deploy (their
## own labels) and blinded (the overlay) are left out.
static func status_icons(state: MatchState, t: TankState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ar := state.ability_rules
	for s in t.statuses:
		if s.id == Abilities.STATUS_AMBUSH or s.id == Abilities.STATUS_BLINDED or s.id == Abilities.STATUS_DEPLOY:
			continue
		var p := status_progress(state, s)
		var name := s.id
		if ar != null and ar.has_ability(s.ability):
			name = str(ar.ability(s.ability)["name"])
		out.append({"id": s.id, "name": name, "left_s": p["left_s"], "frac": p["frac"], "charges": s.charges, "phase": s.phase})
	return out


## The ambush status of [param t] as `{on, phase, left_s, frac}` (`on` false when it is not running; `phase` `arming` / `active`).
static func ambush_info(state: MatchState, t: TankState) -> Dictionary:
	var s := Abilities.status(t, Abilities.STATUS_AMBUSH)
	if s == null:
		return {"on": false, "phase": "", "left_s": 0.0, "frac": 0.0}
	var p := status_progress(state, s)
	return {"on": true, "phase": s.phase, "left_s": p["left_s"], "frac": p["frac"]}


## The Deploy phase of [param t] (artillery mode) for the cluster's tag: `{on, phase, left_s, frac}`; `phase` is `deploying`, `deployed` or `packing`
## ([Abilities] `PHASE_*`), `on` false while the tank is mobile (or dead). `left_s` / `frac` are those of the running phase (deployed has none: `left_s` -1).
static func deploy_info(state: MatchState, t: TankState) -> Dictionary:
	var s := Abilities.status(t, Abilities.STATUS_DEPLOY)
	if s == null or not t.alive:
		return {"on": false, "phase": "", "left_s": 0.0, "frac": 0.0}
	var p := status_progress(state, s)
	return {"on": true, "phase": s.phase, "left_s": p["left_s"], "frac": p["frac"]}


## The tag text of a [method deploy_info] ([param labels] = `hud.json` `ability_ui.deploy_label`): "DEPLOYING 2.4 s", "DEPLOYED", "PACKING UP 1.0 s";
## "" while mobile.
static func deploy_label_text(info: Dictionary, labels: Dictionary) -> String:
	if not bool(info["on"]):
		return ""
	match str(info["phase"]):
		Abilities.PHASE_DEPLOYING:
			return str(labels["deploying_format"]) % seconds_text(float(info["left_s"]))
		Abilities.PHASE_PACKING:
			return str(labels["packing_format"]) % seconds_text(float(info["left_s"]))
	return str(labels["deployed_text"])


## True when the own tank's model should shimmer: ambush is **active** (enemies see it only within the cap), not while arming.
static func shimmer_wanted(t: TankState) -> bool:
	return t.alive and Abilities.is_ambushed(t)


## The blinded status of [param t] as `{on, left_s, frac, elapsed_s}` (`frac` = left / its length).
static func blind_info(state: MatchState, t: TankState) -> Dictionary:
	var s := Abilities.status(t, Abilities.STATUS_BLINDED)
	if s == null or not t.alive:
		return {"on": false, "left_s": 0.0, "frac": 0.0, "elapsed_s": 0.0}
	var p := status_progress(state, s)
	var hz := float(state.ability_rules.tick_hz) if state.ability_rules != null else 30.0
	return {"on": true, "left_s": p["left_s"], "frac": p["frac"], "elapsed_s": float(maxi(state.tick - s.start_tick, 0)) / hz}


## The Brace state of [param t] as `{on, left_s}` (B297): `on` while a running status gives it ricochet points ([member AbilityMods.ricochet_add], Brace, the points the
## bots also read off a visible enemy); `left_s` the seconds the status has left, -1 when the points come from no `brace` status. Off while dead.
static func brace_info(state: MatchState, t: TankState) -> Dictionary:
	if not t.alive or t.mods.ricochet_add <= 0.0:
		return {"on": false, "left_s": 0.0}
	var s := Abilities.status(t, "brace")
	return {"on": true, "left_s": float(status_progress(state, s)["left_s"]) if s != null else -1.0}


## "12" for 12 s or more (rounded up), "4.3" below ten seconds: the number on a cooldown ring.
static func seconds_text(seconds: float) -> String:
	if seconds >= 10.0:
		return str(ceili(seconds - 0.001))
	return "%.1f" % maxf(seconds, 0.0)


## The short text of a refused ability use (`ability_refused` [param reason]) for [param slot] of [param t]; [param texts] =
## `hud.json` `ability_ui.texts` (placeholders `{s}` seconds of cooldown left at [param at_tick], `{level}` unlock level, `{name}`
## ability name). An unknown reason gives the reason itself; `dead` gives an empty text.
static func refusal_text(state: MatchState, t: TankState, slot: String, reason: String, at_tick: int, texts: Dictionary) -> String:
	var info := slot_info(state, t, slot)
	var template := str(texts.get(reason, reason))
	var hz := float(state.ability_rules.tick_hz) if state.ability_rules != null else 30.0
	var left_ticks := 0
	if state.ability_rules != null and info["id"] != "":
		left_ticks = maxi(Abilities.ready_tick(t, state.ability_rules, str(info["id"])) - at_tick, 0)
	var name := str(info["name"]) if info["id"] != "" else slot
	return template.replace("{s}", str(ceili(float(left_ticks) / hz - 0.001))).replace("{level}", str(info["unlock_level"])) \
			.replace("{name}", name)


## Crew line of [param t]: `{level, max_level, xp, needed, frac, maxed, xp_on}` (`frac` = xp / needed for the next level, 0 at the
## top level; `xp_on` = the match earns XP, else the level is a setting and no XP bar is shown).
static func crew_info(state: MatchState, t: TankState) -> Dictionary:
	var cr := state.crew_rules
	var max_level := cr.max_level if cr != null else 1
	var needed := cr.needed(t.crew.level) if cr != null else INF
	var maxed := t.crew.level >= max_level or needed == INF
	return {"level": t.crew.level, "max_level": max_level, "xp": t.crew.xp, "needed": 0.0 if maxed else needed,
			"frac": 0.0 if maxed else clampf(t.crew.xp / needed, 0.0, 1.0), "maxed": maxed, "xp_on": state.crew_xp}


## The open level-up offer of [param t] as cards `[{id, name, member, line, rank, max_rank}]` (`rank` = the current rank, the
## pick makes it rank + 1), from `crew.json` (the crew menu's entries). Empty when no offer is open.
static func offer_cards(state: MatchState, t: TankState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cr := state.crew_rules
	if cr == null:
		return out
	for id in t.crew.offers:
		var sk: Dictionary = cr.skills.get(id, {})
		out.append({"id": id, "name": str(sk.get("name", id)), "member": str(sk.get("member", "")), "line": str(sk.get("line", "")),
				"rank": int(t.crew.ranks.get(id, 0)), "max_rank": cr.max_rank(id)})
	return out


## Crew picks waiting for [param t]: the open offer plus the queued level-ups (0 = nothing to pick; picks never time out, ADR 0048).
static func pending_picks(t: TankState) -> int:
	return (1 if not t.crew.offers.is_empty() else 0) + t.crew.pending_levels

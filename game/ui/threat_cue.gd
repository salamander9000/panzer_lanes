class_name ThreatCue
extends RefCounted
## The threat cue's rules (ADR 0043), pure and read-only, no drawing ([ThreatCueLayer] draws it): which enemy guns the player SEES and
## that bear on the own tank right now, and what each would do to the face of the own hull it would hit. A gun bears when
## - the own tank is within its range ([member GunDef.max_range_m] from its muzzle),
## - its gun points at the own tank: the angle between the gun direction (`turret_yaw`, a casemate's gun yaw too) and the line to the
##   own tank is within `bearing_tol_deg` plus the angular half-size of the own hull at that distance ([method bears_on]),
## - one shell flight from its muzzle toward the own tank is not stopped by a house or wreck ([method ShotPreview.preview], one ray; the
##   preview's view is the player's team's, [method ShotPreview.view_state]: it only knows what the team sees, ADR 0016).
## The colour is [method Armour.expected_per_face] (the armour outline's query) of the enemy gun, with its default ammo, against the
## own hull from where the enemy stands: the visible face with the smallest impact angle is the face the shell hits. Only enemies in
## [param seen] are ever looked at. Style: `hud.json` `threat_cue`.

## What the enemy gun does to the face it would hit: `pen` (a clean penetration), `partial`, `none` (chip or ricochet: it cannot hurt).
const PEN: String = "pen"
const PARTIAL: String = "partial"
const NONE: String = "none"


## True when the gun of [param shooter] points at [param target] within [param tol_rad] plus the angular half-size of the target's hull
## (its bound radius) at that distance. The gun direction is `turret_yaw`, measured from the turret pivot.
static func bears_on(shooter: TankState, target: TankState, tol_rad: float) -> bool:
	var to := target.pos - shooter.pivot()
	var dist := to.length()
	if dist < 0.01:
		return true
	var half := atan2(target.def.bound_radius_m, dist)
	return absf(SimMath.dir(shooter.turret_yaw).angle_to(to)) <= tol_rad + half


## `{face, verdict, bounce}` what the gun of [param shooter] would do to the face of [param target]'s hull it would hit from where it stands now:
## [constant PEN] / [constant PARTIAL] / [constant NONE]; `face` front / side / rear; `bounce` the chance (0..1, [method Armour.expected_per_face]'s
## `ricochet_chance` of that face: the target's class, items and Brace) that the shell bounces off it (B296).
static func verdict_for(shooter: TankState, target: TankState, rules: ArmourRules) -> Dictionary:
	var per_face: Dictionary = Armour.expected_per_face(shooter.def.gun, shooter.pivot(), target, rules)["hull"]
	var face := "front"
	var best := INF
	for f: String in per_face:
		var e: Dictionary = per_face[f]
		if bool(e["visible"]) and float(e["h"]) < best:
			best = float(e["h"])
			face = f
	var result: String = per_face[face]["result"]
	return {"face": face, "verdict": PEN if result == "pen" else (PARTIAL if result == "partial" else NONE),
			"bounce": float(per_face[face].get("ricochet_chance", 0.0))}


## The `N %` text beside a chevron: [param chance] (0..1) in whole percent by [param format] (`threat_cue.bounce_format`), "" when it rounds to 0 (nothing is shown).
static func bounce_text(chance: float, format: String) -> String:
	var pct := clampi(roundi(chance * 100.0), 0, 100)
	return format % pct if pct > 0 else ""

## The threats on [param own] now: `[{id, verdict, face, dist, bounce}]` for every enemy in [param seen] (ids from [SightView]; any other enemy is
## never read) that bears on it (see the class doc), in id order. Empty while [param own] is dead. [param cull] (the HUD's
## [PreviewCull]) cuts the map down to the obstacles near each ray; null = the full map. [param cfg] = `hud.json` `threat_cue`.
static func evaluate(match: Match, own: TankState, seen: Array[int], cull: PreviewCull, cfg: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not own.alive:
		return out
	var tol := deg_to_rad(float(cfg["bearing_tol_deg"]))
	var view: MatchState = null
	for id in seen:
		var e := match.state.tanks[id]
		if not e.alive or e.team == own.team:
			continue
		var dist := e.muzzle().distance_to(own.pos)
		if dist > e.def.gun.max_range_m or not bears_on(e, own, tol):
			continue   # the cheap tests first: the flight is flown only for a gun that points at us
		if view == null:
			view = ShotPreview.view_state(match.state, own.team, seen)
		var v := view if cull == null else cull.view_for(view, e.muzzle(), e.turret_yaw, 0.0, e.def.gun.max_range_m, own.pos,
				match.rules.aim_snap_m + 1.0)
		if bool(ShotPreview.preview(v, e, own.pos, match.rules)["path_blocked"]):
			continue
		var vd := verdict_for(e, own, match.rules.armour)
		out.append({"id": id, "verdict": vd["verdict"], "face": vd["face"], "dist": dist, "bounce": vd["bounce"]})
	return out


## Levels for chevrons at the screen angles [param angles] (rad) so two within [param sep_rad] of each other do not overprint: each gets the
## smallest level (0, 1, ...) that no earlier chevron within [param sep_rad] has; the layer moves a level outward by its step.
static func stack_levels(angles: Array[float], sep_rad: float) -> Array[int]:
	var levels: Array[int] = []
	for i in angles.size():
		var used: Dictionary = {}
		for j in i:
			if absf(wrapf(angles[i] - angles[j], -PI, PI)) < sep_rad:
				used[levels[j]] = true
		var l := 0
		while used.has(l):
			l += 1
		levels.append(l)
	return levels


## True when the screen angle [param angle] (rad) is within [param clear_rad] of [param forward] (the hull's forward direction on the
## screen, where the forward marker stands): the arrowhead is then pushed outward so the two never overprint.
static func near_forward(angle: float, forward: float, clear_rad: float) -> bool:
	return absf(wrapf(angle - forward, -PI, PI)) <= clear_rad

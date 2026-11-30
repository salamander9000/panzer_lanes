class_name SpreadPreview
extends RefCounted
## What the gun's dispersion does to the aim line (View only; `hud.json` `spread_preview`). The HUD aim line is the shell with
## a zero error ([ShotPreview]); a real shot deviates by up to the yaw cone ([Gun.cone_rad]) sideways and the elevation cone
## ([Gun.vertical_cone_rad]) up and down, so a house corner beside the line can still stop it. This class samples the cone
## deterministically (no RNG) with the sim's own flight ([Ballistics.launch], [Ballistics.fly], exactly as [method Gun.update]
## makes a shell) against the team's view state ([ShotPreview.view_state]: an unseen enemy is absent) and answers: do the
## cone's edges reach the aim point, which share of the cone does, and where does the first blocked ray end.
##
## **Modes** (`spread_preview.mode`, a "+" separated list of the names below, or `all`): `ellipse` (only the ground ellipse of
## the spread, which is drawn in every mode), `cone` (A: the two yaw edge paths), `risk` (B: the aim line is green / yellow /
## red by [method status]), `chance` (C: the share of the cone that reaches the aim point as a percentage), `band` (D: a
## translucent band along the path, as wide as the yaw cone at each point).
##
## **Sampling**: `yaw_rays` x `vertical_rays` rays on an even grid over the cone (both ends included: `-1 .. +1` times the cone;
## the vertical count is made odd so the middle row is the zero elevation error). The two outer columns of the middle row are
## the cone edge paths. A ray is blocked by the same rule as the aim line ([method ShotPreview.preview]: a high or low
## obstacle, a wreck or an ally stops it more than `path_margin_m` short of the aim distance).

## The mode names a [code]spread_preview.mode[/code] list may contain.
const MODES: Array[String] = ["ellipse", "cone", "risk", "chance", "band"]


## The flags of a mode text: `{cone, risk, chance, band}` (bools; `ellipse` needs none, it is always drawn). `all` sets
## them all; unknown names set nothing (see [method is_valid]).
static func flags(mode: String) -> Dictionary:
	var f := {"cone": false, "risk": false, "chance": false, "band": false}
	for part in mode.to_lower().split("+", false):
		var token := part.strip_edges()
		if token == "all":
			for k: String in f:
				f[k] = true
		elif f.has(token):
			f[token] = true
	return f


## True when every name of [param mode] is a known mode (or `all`) and the list is not empty.
static func is_valid(mode: String) -> bool:
	var parts := mode.to_lower().split("+", false)
	if parts.is_empty():
		return false
	for part in parts:
		var token := part.strip_edges()
		if token != "all" and not MODES.has(token):
			return false
	return true


## True when [param f] ([method flags]) needs the sampled fan (risk colour or clear share) and not just the edge rays.
static func needs_fan(f: Dictionary) -> bool:
	return bool(f["risk"]) or bool(f["chance"])


## The samples of the cone of [param shooter] aiming at [param aim_point]; [param pv] is its [method ShotPreview.preview] (taken
## against [param view]), [param cfg] = `hud.json` `spread_preview` (`yaw_rays`, `vertical_rays`). With [param full_fan] false only
## the two edge rays are flown (mode `cone` / `band` alone). Returns:
## - `rays`: grid size (0 without the fan), `clear`: rays that reach the aim point, `clear_share`: their fraction (1.0 without a fan);
## - `centre_blocked`: the zero-error path is blocked (`pv.path_blocked`);
## - `status`: `blocked` (centre blocked), `partial` (centre clear, some ray or edge blocked), `clear` ([method status]);
## - `edge_paths`: the two edge flights (yaw -cone, +cone) as `Array[Vector3]`, `edge_ends`: where they end, `edge_blocked`: bools;
## - `first_partial_point`: the end of the blocked ray (any ray of the fan) nearest to the muzzle, `Vector3.INF` when none;
## - `cone_rad`, `vertical_cone_rad`: the cones used (incl. bloom and hull-down widening).
static func sample(view: MatchState, shooter: TankState, pv: Dictionary, rules: SimRules, cfg: Dictionary,
		full_fan: bool = true) -> Dictionary:
	var cone := Gun.cone_rad(shooter)
	var vcone := Gun.vertical_cone_rad(shooter, bool(pv["hull_down"]), rules)
	var n_yaw := maxi(int(cfg["yaw_rays"]), 2)
	var n_vert := maxi(int(cfg["vertical_rays"]), 1)
	if n_vert % 2 == 0:
		n_vert += 1
	var mid := n_vert >> 1
	var edge_paths: Array = [[] as Array[Vector3], [] as Array[Vector3]]
	var edge_ends: Array[Vector3] = [Vector3.INF, Vector3.INF]
	var edge_blocked: Array[bool] = [false, false]
	var first := Vector3.INF
	var first_d := INF
	var muzzle := shooter.muzzle()
	var clear := 0
	var total := 0
	var columns: Array[int] = [0, n_yaw - 1]   # the edge columns are always flown
	if full_fan:
		columns = []
		for i in n_yaw:
			columns.append(i)
	for i in columns:
		var yaw_f := -1.0 + 2.0 * float(i) / float(n_yaw - 1)
		var rows: Array[int] = []
		if full_fan:
			for j in n_vert:
				rows.append(j)
		else:
			rows.append(mid)
		for j in rows:
			var vert_f := 0.0 if n_vert == 1 else -1.0 + 2.0 * float(j) / float(n_vert - 1)
			var r := ray(view, shooter, pv, rules, yaw_f * cone, vert_f * vcone)
			total += 1
			var blocked: bool = r["blocked"]
			if not blocked:
				clear += 1
			else:
				var e: Vector3 = r["end"]
				var d := Vector2(e.x - muzzle.x, e.z - muzzle.y).length()
				if d < first_d:
					first_d = d
					first = e
			if j == mid and (i == 0 or i == n_yaw - 1):
				var k := 0 if i == 0 else 1
				edge_paths[k] = r["path"]
				edge_ends[k] = r["end"]
				edge_blocked[k] = blocked
	var centre_blocked: bool = pv["path_blocked"]
	var share := float(clear) / float(total) if full_fan else 1.0
	var any_blocked := clear < total or edge_blocked[0] or edge_blocked[1]
	return {"rays": total if full_fan else 0, "clear": clear, "clear_share": share, "centre_blocked": centre_blocked,
		"status": status(centre_blocked, any_blocked), "edge_paths": edge_paths, "edge_ends": edge_ends,
		"edge_blocked": edge_blocked, "first_partial_point": first, "cone_rad": cone, "vertical_cone_rad": vcone}


## `blocked` when the centre path is blocked, else `partial` when part of the cone is, else `clear`.
static func status(centre_blocked: bool, any_blocked: bool) -> String:
	if centre_blocked:
		return "blocked"
	return "partial" if any_blocked else "clear"


## One shell of [param shooter] with the yaw error [param yaw_err] and the elevation error [param elev_err] (rad), as [method
## Gun.update] launches it at the aim point of [param pv], flown through [param view]. Returns `{path, end, end_kind, blocked}`
## (`blocked` by the rule of [method ShotPreview.preview]).
##
## **Duplicated sim rules** (kept in step by a parity test, `test_ray_matches_shot_preview_*`; they could move into `sim/` later): the
## launch (`Ballistics.launch` + `Ballistics.fly` with the yaw / elevation error) is [method Gun.update]'s and [method
## ShotPreview.preview]'s, and the `blocked` rule below is `ShotPreview.preview`'s `blocker` (`obstacle` / `low_cover` / an ally tank
## more than `path_margin_m` short of the aim distance).
static func ray(view: MatchState, shooter: TankState, pv: Dictionary, rules: SimRules, yaw_err: float,
		elev_err: float) -> Dictionary:
	var gun := shooter.def.gun
	var muzzle := shooter.muzzle()
	var aim_dist: float = pv["aim_distance_m"]
	var l := Ballistics.launch(gun, rules, shooter.def.muzzle_height_m, aim_dist, float(pv["aim_height_m"]), elev_err)
	var res := Ballistics.fly(gun, rules, muzzle, shooter.def.muzzle_height_m, SimMath.dir(shooter.turret_yaw + yaw_err), l,
			view, shooter.id)
	var end: Vector3 = res["landing_point"]
	var reach := Vector2(end.x - muzzle.x, end.z - muzzle.y).length()
	var kind: String = res["end_kind"]
	var blocked := false
	if reach < aim_dist - rules.path_margin_m:
		if kind == "obstacle" or kind == "low_cover":
			blocked = true
		elif kind == "tank":
			for t in view.tanks:
				if t.id == int(res["end_id"]):
					blocked = t.team == shooter.team
	return {"path": res["path"], "end": end, "end_kind": kind, "blocked": blocked}


## The band along a path (mode `band`): for the points `from .. to` (inclusive) of [param path] the points `half` metres to
## the left and right of it across the line of fire of [param yaw], `half` = horizontal distance from [param muzzle] x
## tan([param cone]) but at least [param min_half_m]. Returns `{left: Array[Vector3], right: Array[Vector3]}` (world
## points, same heights as the path).
static func band(path: Array[Vector3], muzzle: Vector2, yaw: float, cone: float, min_half_m: float, from: int,
		to: int) -> Dictionary:
	var side := SimMath.dir(yaw).orthogonal()
	var left: Array[Vector3] = []
	var right: Array[Vector3] = []
	for i in range(maxi(from, 0), mini(to, path.size() - 1) + 1):
		var p := path[i]
		var d := Vector2(p.x - muzzle.x, p.z - muzzle.y).length()
		var half := maxf(d * tan(cone), min_half_m)
		left.append(Vector3(p.x + side.x * half, p.y, p.z + side.y * half))
		right.append(Vector3(p.x - side.x * half, p.y, p.z - side.y * half))
	return {"left": left, "right": right}


## Index of the first point of [param path] at or beyond [param dist] metres (horizontal) from its first point, -1 when it
## ends before (as `aim_index` of [method ShotPreview.preview], for the edge paths).
static func aim_index(path: Array[Vector3], dist: float) -> int:
	if path.is_empty():
		return -1
	var o := Vector2(path[0].x, path[0].z)
	for i in path.size():
		if Vector2(path[i].x, path[i].z).distance_to(o) >= dist:
			return i
	return -1


## The percentage shown for [param share] (0..1): rounded down, so one blocked ray never reads 100.
static func percent(share: float) -> int:
	return clampi(int(floor(share * 100.0 + 1.0e-6)), 0, 100)

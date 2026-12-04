class_name SpreadPreview
extends RefCounted
## What the gun's dispersion and the armour do to the aim line (View only; `hud.json` `spread_preview`). The HUD aim line is the
## shell with a zero error ([ShotPreview]); a real shot deviates by up to the yaw cone ([Gun.cone_rad]) sideways and the elevation
## cone ([Gun.vertical_cone_rad]) up and down, so a house corner beside the line can still stop it. This class samples the cone
## deterministically (no RNG) with the sim's own flight ([ShotPreview.ray]) against the team's view state ([ShotPreview.view_state]:
## an unseen enemy is absent) and answers: which share of the cone reaches the aim point and where does the first blocked ray end.
## It also turns the sim's predicted armour result ([ShotPreview.predict_any]: a tank, a wave vehicle or a structure) into the line colour and the number text.
##
## **Display** (ADR 0048 amendment 2026-12-03): the aim line in the predicted result's colour with a translucent **band** along the path,
## as wide as the yaw cone at each point, always drawn; a partly obstructed cone adds a warning mark and a dashed segment on the line. The
## percent readout ([method result_rows], the clear share) sits at the reticle: always (`spread_preview.readout` = `always`, the default;
## corrected 2026-12-03, David), only while Alt is held (`alt`) or never (`off`).
##
## **Sampling**: `yaw_rays` x `vertical_rays` rays on an even grid over the cone (both ends included: `-1 .. +1` times the cone;
## the vertical count is made odd so the middle row is the zero elevation error). A ray is blocked by the same rule as the aim line
## ([method ShotPreview.preview]: a high or low obstacle or an ally stops it more than `path_margin_m` short of the aim
## distance).

## The values `spread_preview.readout` may take: `always` (the readout is always shown), `alt` (only while Alt is held), `off` (never).
const READOUTS: Array[String] = ["always", "alt", "off"]
## The readout setting an unknown value falls back to.
const READOUT_DEFAULT: String = "always"
## The number of rows of the readout at the cursor: penetration, damage, bounce ([method result_rows]).
const ROWS: int = 3


## True when the percent readout is drawn: [param readout] is `always`, or `alt` and [param alt_held]. An unknown value counts as
## `always` ([constant READOUT_DEFAULT]); `off` never shows it.
static func readout_shown(readout: String, alt_held: bool) -> bool:
	var r := readout.to_lower().strip_edges()
	if not READOUTS.has(r):
		r = READOUT_DEFAULT
	return r == "always" or (r == "alt" and alt_held)


## The samples of the cone of [param shooter] aiming at [param aim_point]; [param pv] is its [method ShotPreview.preview] (taken
## against [param view]), [param cfg] = `hud.json` `spread_preview` (`yaw_rays`, `vertical_rays`). Returns:
## - `rays`: grid size, `clear`: rays that reach the aim point, `clear_share`: their fraction;
## - `centre_blocked`: the zero-error path is blocked (`pv.path_blocked`);
## - `status`: `blocked` (centre blocked), `partial` (centre clear, some ray blocked), `clear` ([method status]);
## - `first_partial_point`: the end of the blocked ray (any ray of the fan) nearest to the muzzle, `Vector3.INF` when none;
## - `cone_rad`, `vertical_cone_rad`: the cones used (incl. bloom).
static func sample(view: MatchState, shooter: TankState, pv: Dictionary, rules: SimRules, cfg: Dictionary) -> Dictionary:
	var cone := Gun.cone_rad(shooter)
	var vcone := Gun.vertical_cone_rad(shooter, rules)
	var n_yaw := maxi(int(cfg["yaw_rays"]), 2)
	var n_vert := maxi(int(cfg["vertical_rays"]), 1)
	if n_vert % 2 == 0:
		n_vert += 1
	var first := Vector3.INF
	var first_d := INF
	var muzzle := shooter.muzzle()
	var clear := 0
	var total := 0
	for i in n_yaw:
		var yaw_f := -1.0 + 2.0 * float(i) / float(n_yaw - 1)
		for j in n_vert:
			var vert_f := 0.0 if n_vert == 1 else -1.0 + 2.0 * float(j) / float(n_vert - 1)
			var r := ShotPreview.ray(view, shooter, pv, rules, yaw_f * cone, vert_f * vcone)
			total += 1
			if not bool(r["blocked"]):
				clear += 1
			else:
				var e: Vector3 = r["end"]
				var d := Vector2(e.x - muzzle.x, e.z - muzzle.y).length()
				if d < first_d:
					first_d = d
					first = e
	var centre_blocked: bool = pv["path_blocked"]
	return {"rays": total, "clear": clear, "clear_share": float(clear) / float(total), "centre_blocked": centre_blocked,
		"status": status(centre_blocked, clear < total), "first_partial_point": first, "cone_rad": cone,
		"vertical_cone_rad": vcone}


## `blocked` when the centre path is blocked, else `partial` when part of the cone is, else `clear`.
static func status(centre_blocked: bool, any_blocked: bool) -> String:
	if centre_blocked:
		return "blocked"
	return "partial" if any_blocked else "clear"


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


## The percentage shown for [param share] (0..1): rounded down, so one blocked ray never reads 100.
static func percent(share: float) -> int:
	return clampi(int(floor(share * 100.0 + 1.0e-6)), 0, 100)



## The line colour for a predicted hit ([method ShotPreview.predict_any]): [param colors] = `spread_preview.result_colors`,
## [param curve_r_min] = [method ArmourRules.curve_r_min] (the last point of `armour.damage_curve`, 0.7). `pen` -> `pen`; `partial` -> `partial_low` at `r = curve_r_min` blending to
## `partial_high` at `r = 1` (HE partials use the same blend, clamped); `chip`; `ricochet`; no hit on a visible enemy -> `none`.
static func result_color(pred: Dictionary, curve_r_min: float, colors: Dictionary) -> Color:
	if not bool(pred.get("hit", false)):
		return ViewUtil.color(colors["none"])
	match str(pred["result"]):
		"pen":
			return ViewUtil.color(colors["pen"])
		"partial":
			var x := clampf((float(pred["r"]) - curve_r_min) / maxf(1.0 - curve_r_min, 1.0e-6), 0.0, 1.0)
			return ViewUtil.color(colors["partial_low"]).lerp(ViewUtil.color(colors["partial_high"]), x)
		"chip":
			return ViewUtil.color(colors["chip"])
		"ricochet":
			return ViewUtil.color(colors["ricochet"])
	return ViewUtil.color(colors["none"])


## The rows of the readout at the cursor (ADR 0048 amendment 2026-12-04): always exactly [constant ROWS] entries, in the order penetration,
## damage, bounce; [param texts] = `spread_preview.texts`. Row 1 is `pen` / `partial` (printf: round(r x 100)), `chip` or `ricochet` (the word);
## row 2 is `damage` (printf the damage), empty for a ricochet; row 3 is `bounce` (printf the [method bounce_percent]), empty at chance 0 (side / rear hit,
## HE, a geometric ricochet). An empty row keeps its slot so the text does not jump. All three are `""` when [param pred] is no hit.
static func result_rows(pred: Dictionary, texts: Dictionary) -> PackedStringArray:
	var rows := PackedStringArray()
	rows.resize(ROWS)
	if not bool(pred.get("hit", false)):
		return rows
	var result := str(pred["result"])
	if not texts.has(result):
		return rows
	var dmg := int(pred["damage"])
	match result:
		"pen", "partial":
			rows[0] = str(texts[result]) % [roundi(float(pred["r"]) * 100.0)]
		_:
			rows[0] = str(texts[result])
	if result != "ricochet" and texts.has("damage"):
		rows[1] = str(texts["damage"]) % [dmg]
	var bounce := bounce_percent(pred)
	if bounce > 0 and texts.has("bounce"):
		rows[2] = str(texts["bounce"]) % [bounce]
	return rows


## The width in px of the widest row the readout can show at [param font_size]: every format of [param texts] filled with the worst-case
## numbers [param row_max] (`spread_preview.row_max`: `percent`, `damage`, `bounce`) and the words, measured with [param font]. The range text is
## anchored at this width so it does not move when the rows change.
static func rows_width(texts: Dictionary, row_max: Dictionary, font: Font, font_size: int) -> float:
	var worst: Array[String] = []
	for key: String in ["pen", "partial"]:
		if texts.has(key):
			worst.append(str(texts[key]) % [int(row_max["percent"])])
	for key: String in ["chip", "ricochet"]:
		if texts.has(key):
			worst.append(str(texts[key]))
	if texts.has("damage"):
		worst.append(str(texts["damage"]) % [int(row_max["damage"])])
	if texts.has("bounce"):
		worst.append(str(texts["bounce"]) % [int(row_max["bounce"])])
	var w := 0.0
	for t in worst:
		w = maxf(w, font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x)
	return w


## The ricochet chance of a predicted hit ([member ShotPreview.predict_any]'s `ricochet_chance`, 0..1) in whole percent; 0 when it is
## absent, 0 or rounds to 0 (nothing is shown then), and for a result that is already a (geometric) ricochet.
static func bounce_percent(pred: Dictionary) -> int:
	if str(pred.get("result", "")) == "ricochet":
		return 0
	return clampi(roundi(float(pred.get("ricochet_chance", 0.0)) * 100.0), 0, 100)


## The point of [param path] at horizontal distance [param dist] from [param muzzle] (linear between the path points); the first /
## last point when [param dist] is before / after the path.
static func point_at_distance(path: Array[Vector3], muzzle: Vector2, dist: float) -> Vector3:
	if path.is_empty():
		return Vector3.INF
	var prev := path[0]
	var prev_d := Vector2(prev.x - muzzle.x, prev.z - muzzle.y).length()
	if dist <= prev_d:
		return prev
	for i in range(1, path.size()):
		var p := path[i]
		var d := Vector2(p.x - muzzle.x, p.z - muzzle.y).length()
		if dist <= d:
			return prev.lerp(p, (dist - prev_d) / maxf(d - prev_d, 1.0e-9))
		prev = p
		prev_d = d
	return path[path.size() - 1]


## The dashes of the obstruction mark on the aim line: dashes of [param dash_m] separated by [param gap_m] over the horizontal
## distances `centre - half .. centre + half` from [param muzzle] (clamped to the path), as `[a, b]` pairs of world points on
## [param path] (the part past the path's end is left out). [param centre] is the horizontal distance of the blocked ray's end.
static func dash_segments(path: Array[Vector3], muzzle: Vector2, centre: float, half_m: float, dash_m: float,
		gap_m: float) -> Array:
	var out: Array = []
	if path.size() < 2 or dash_m <= 0.0:
		return out
	var last := path[path.size() - 1]
	var end_d := Vector2(last.x - muzzle.x, last.z - muzzle.y).length()
	var d := maxf(centre - half_m, 0.0)
	var stop := minf(centre + half_m, end_d)
	while d < stop:
		var d2 := minf(d + dash_m, stop)
		out.append([point_at_distance(path, muzzle, d), point_at_distance(path, muzzle, d2)])
		d += dash_m + maxf(gap_m, 0.0)
	return out

class_name ModelOutline
extends RefCounted
## The optional far-zoom outline of tank models: an inverted hull (back faces grown along the normals, drawn dark) laid over
## every mesh as `material_overlay`. Numbers: `data/view/models.json` `outline`, off by default.


## The shared outline material (unshaded, front faces culled, grown): its `grow_amount` is set per frame by the duel.
static func make_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.cull_mode = BaseMaterial3D.CULL_FRONT
	m.grow = true
	m.grow_amount = 0.05
	return m


## Grow distance (m) that shows about [param grow_px] screen pixels at [param px_per_m] pixels per metre, at least
## [param min_m].
static func grow_m(grow_px: float, px_per_m: float, min_m: float) -> float:
	return maxf(grow_px / maxf(px_per_m, 0.001), min_m)

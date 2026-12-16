class_name WorldKitView
extends Node3D
## Draws the world kit (`assets/models/world/*.glb`) on a map from the placements of [KitPlan]: buildings, walls, hedges, trees, rails,
## the bridge deck, rocks on the cliffs and the road-side clutter. Repeated props are **instanced**: one [MultiMeshInstance3D] per
## (prop, mesh part, map cell), so the cull / shadow cost follows the camera and the draw calls stay a handful per prop type; shared
## materials only. Tall props (`world.json` `map.kit.props.<id>.fair`) use the fair-view fade twin of their glb material ([FairView]); low
## ones keep the glb's own shared material. The match structures (HQ, depot) are individual nodes (they need their own team marker /
## wreck state), registered in [member structures]. Rules: none; it draws what the plan says.

## Obstacle id -> the [Node3D] of a match structure (HQ, depot) drawn by the kit.
var structures: Dictionary = {}
## Obstacle ids the kit draws (the [MapView] leaves them out of its prisms).
var covered: Dictionary = {}
## The placements drawn (structures included).
var items: Array[KitPlan.Item] = []
## Village kit use on this map ([method village_stats]): the map obstacles / dressing entries drawn from a village kit glb, and the ones drawn by today's stand-in because
## their `prop` is not in the kit, and the dressing entries nothing could stand in for (`skipped`). Printed once per build when there is any.
var village_drawn: int = 0
var village_fallback: int = 0
var village_skipped: int = 0
## Number of [MultiMeshInstance3D] nodes made and the instances in them (the draw-call cost of the kit, before culling).
var multimesh_count: int = 0
var instance_count: int = 0

## Destructible scenery (ADR 0068): obstacle id -> the [KitPlan.Item]s drawn for it, only for the obstacles with a `breakable_kind`.
var breakable_items: Dictionary = {}

var _fair_mats: Dictionary = {}   # source material -> its fade twin
var _lying_mats: Dictionary = {}  # "source id|lighten|desaturate" -> the lighter copy of a material for felled trees ([method lying_material])
var _tint_mats: Dictionary = {}   # "source id|tint" -> the tinted copy of a glb material (`kit.props.<id>.tint`)
var _props: Dictionary = {}       # prop id -> KitProp
var _kit_cfg: Dictionary = {}     # `map.kit`
var _slots: Dictionary = {}       # breakable obstacle id -> Array of [MultiMesh, instance index, Transform3D] (what [method hide_obstacle] zeroes)
var _held: Dictionary = {}        # obstacle id -> the slots hidden with `keep` (a shake animation; [method restore_obstacle] puts them back)


## Builds the kit of [param map]; [param map_cfg] = `world.json` `map`, [param overrides] = [method KitPlan.overrides] of the raw map data (forced `prop`s, frames, dressing), or a plain `{obstacle id: prop id}` dictionary.
func build(map: MapDef, map_cfg: Dictionary, overrides: Variant = {}) -> void:
	var manifest := VillageKit.load_manifest()
	var kit: Dictionary = VillageKit.apply(map_cfg["kit"], manifest)   # the village kit when it is delivered, else the config as it is
	if VillageKit.is_active(manifest):
		map_cfg = map_cfg.duplicate()
		map_cfg["kit"] = kit
	_kit_cfg = kit
	breakable_items.clear()
	_slots.clear()
	var dir := String(kit["dir"])
	var props: Dictionary = {}
	for id: String in kit["props"]:
		var pdir := String((kit["props"][id] as Dictionary).get("dir", dir))
		var p := KitProp.load_prop(pdir, id)
		if p == null:
			push_warning("WorldKitView: prop %s%s.glb is missing" % [pdir, id])
		else:
			props[id] = p
	_props = props
	var plan_stats: Dictionary = {}
	items = KitPlan.plan(map, map_cfg, props, overrides, plan_stats)
	var vids: Dictionary = (kit.get("village_kit", {}) as Dictionary).get("ids", {})
	var drawn: Dictionary = {}
	var fell: Dictionary = {}
	for it0 in items:
		if it0.fallback:
			fell[it0.source] = true
		elif vids.has(it0.prop):
			drawn[it0.source] = true
	village_drawn = drawn.size()
	village_fallback = fell.size()
	village_skipped = (plan_stats.get("skipped", []) as Array).size()
	if village_drawn + village_fallback + village_skipped > 0:
		print("kit: village props drawn %d, fallback %d, skipped %d" % [village_drawn, village_fallback, village_skipped])
	var look_of: Dictionary = {}
	var breakable: Dictionary = {}   # ids of the destructible obstacles (a map without any pays nothing below)
	for ob in map.obstacles:
		look_of[ob.id] = ob.look
		if ob.breakable_kind != &"":
			breakable[ob.id] = true
	var groups: Dictionary = {}   # "prop|part|cx|cz" -> Array[Transform3D]
	var owners: Dictionary = {}   # the same keys -> Array of the source id of each transform ("" = not destructible); only with `breakable`
	var cell := float(kit["cell_m"])
	for it in items:
		if look_of.has(it.source) and it.role != "rock":   # rocks dress a cliff, they do not replace it
			covered[it.source] = true
		if it.role == "stretch" and bool((kit["looks"].get(look_of.get(it.source, ""), {}) as Dictionary).get("structure", false)):
			_add_structure(it, props[it.prop], kit["props"][it.prop])
			continue
		var prop: KitProp = props[it.prop]
		var key_cell := "%d|%d" % [int(floor(it.xf.origin.x / cell)), int(floor(it.xf.origin.z / cell))]
		var is_breakable := breakable.has(it.source) and it.role != "rock"
		if is_breakable:
			if not breakable_items.has(it.source):
				breakable_items[it.source] = []
			(breakable_items[it.source] as Array).append(it)
		for part in prop.static_parts():   # a building with animation nodes is one merged mesh here (its parts are spawned only by a break animation)
			if not bool(part["visible"]):
				continue
			var key := "%s|%s|%s" % [it.prop, part["name"], key_cell]
			if not groups.has(key):
				groups[key] = []
			(groups[key] as Array).append(it.xf * (part["xform"] as Transform3D))
			if not breakable.is_empty():
				if not owners.has(key):
					owners[key] = []
				(owners[key] as Array).append(it.source if is_breakable else "")
	var keys: Array = groups.keys()
	keys.sort()   # a stable node order
	for key: String in keys:
		var bits := key.split("|")
		var prop: KitProp = props[bits[0]]
		var mm := _add_multimesh(key, prop, prop.static_part(bits[1]), kit["props"][bits[0]], groups[key])
		if owners.has(key):
			var who: Array = owners[key]
			for i in who.size():
				if who[i] != "":
					if not _slots.has(who[i]):
						_slots[who[i]] = []
					(_slots[who[i]] as Array).append([mm, i, (groups[key] as Array)[i]])


## Hides everything the kit drew for the destructible obstacle [param obstacle_id] (its instances in the shared MultiMeshes get a zero scale: no
## node is added or freed, so a break costs a few `set_instance_transform` calls). Returns the instances hidden (0 = the kit drew nothing for it).
## With [param keep] the slots stay known, so [method restore_obstacle] can show the obstacle again (a stand-in shakes in its place meanwhile).
func hide_obstacle(obstacle_id: String, keep: bool = false) -> int:
	var slots: Array = _slots.get(obstacle_id, [])
	for s: Array in slots:
		var mm: MultiMesh = s[0]
		var at: int = s[1]
		mm.set_instance_transform(at, Transform3D(Basis.from_scale(Vector3.ZERO), (s[2] as Transform3D).origin))
	if keep:
		if not slots.is_empty():
			_held[obstacle_id] = slots
	else:
		_held.erase(obstacle_id)
	_slots.erase(obstacle_id)
	return slots.size()


## Shows the obstacle [param obstacle_id] again after [method hide_obstacle] with `keep`; false when nothing was kept.
func restore_obstacle(obstacle_id: String) -> bool:
	if not _held.has(obstacle_id):
		return false
	var slots: Array = _held[obstacle_id]
	for s: Array in slots:
		(s[0] as MultiMesh).set_instance_transform(int(s[1]), s[2])
	_slots[obstacle_id] = slots
	_held.erase(obstacle_id)
	return true


## True while [method hide_obstacle] still has instances of [param obstacle_id] to hide.
func has_slots(obstacle_id: String) -> bool:
	return _slots.has(obstacle_id)


## The kit configuration in use (`world.json map.kit` with the village kit manifest merged in, [VillageKit]).
func config() -> Dictionary:
	return _kit_cfg


## Every loaded prop, id -> [KitProp].
func loaded_props() -> Dictionary:
	return _props


## The kit prop [param prop_id] (null when the kit has none, or its glb is missing).
func prop(prop_id: String) -> KitProp:
	return _props.get(prop_id)


## Puts prop [param prop_id] at [param xf] under [param parent]: one [MeshInstance3D] per visible part with the material and shadow switch the kit
## gives that prop (the fade twin for the tall ones). For a few loose pieces (broken-scenery dressing), not for bulk: use the MultiMeshes for that.
## [param part_post] (part name -> [Transform3D]) is applied in the world, in front of that part's transform (a lying tree squashes its crown with it).
func spawn_prop(prop_id: String, xf: Transform3D, parent: Node3D, part_post: Dictionary = {}) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var p: KitProp = _props.get(prop_id)
	if p == null:
		return out
	var cfg: Dictionary = (_kit_cfg["props"] as Dictionary)[prop_id]
	for part in p.parts:
		if not bool(part["visible"]):
			continue
		var mi := MeshInstance3D.new()
		mi.name = String(part["name"])   # (a stand-in's parts keep the glb's node names: `roof_left`, `beam_0`)
		mi.mesh = part["mesh"]
		mi.transform = (part_post.get(part["name"], Transform3D.IDENTITY) as Transform3D) * xf * (part["xform"] as Transform3D)
		mi.material_override = _material(bool(cfg["fair"]), (part["mesh"] as Mesh).surface_get_material(0), cfg.get("tint", []))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(cfg["shadows"]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		out.append(mi)
	return out


## The material the kit draws part [param part] of prop [param prop_id] with (the fade twin of a tall prop, the glb's own for a low one), for the settled pools.
func part_material(prop_id: String, part: Dictionary) -> Material:
	var cfg: Dictionary = (_kit_cfg["props"] as Dictionary)[prop_id]
	return _material(bool(cfg["fair"]), (part["mesh"] as Mesh).surface_get_material(0), cfg.get("tint", []))


## [method part_material] for a **lying** (felled) piece: lighter by [param lighten] (a multiplier) and desaturated by [param desaturate] (0..1, toward its own grey) so a cleared path of logs reads
## as open ground. One copy per source material; a fade-twin shader material takes the `lighten` / `desaturate` parameters, a plain material only the multiplier.
func lying_material(prop_id: String, part: Dictionary, lighten: float, desaturate: float) -> Material:
	var base := part_material(prop_id, part)
	var key := "%d|%s|%s" % [base.get_instance_id(), lighten, desaturate]
	if not _lying_mats.has(key):
		var m := base.duplicate()
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("lighten", lighten)
			(m as ShaderMaterial).set_shader_parameter("desaturate", desaturate)
		elif m is BaseMaterial3D:
			(m as BaseMaterial3D).albedo_color = (m as BaseMaterial3D).albedo_color * lighten
		_lying_mats[key] = m
	return _lying_mats[key]


## True when prop [param prop_id] casts shadows (`kit.props.<id>.shadows`).
func prop_shadows(prop_id: String) -> bool:
	return bool(((_kit_cfg["props"] as Dictionary)[prop_id] as Dictionary)["shadows"])


## The visibility range (m, 0 = none) of prop [param prop_id] (`kit.props.<id>.range_m`).
func prop_range_m(prop_id: String) -> float:
	return float(((_kit_cfg["props"] as Dictionary)[prop_id] as Dictionary)["range_m"])


## The MultiMesh cell size (m) of the kit (`kit.cell_m`).
func cell_m() -> float:
	return float(_kit_cfg["cell_m"])


func _add_multimesh(key: String, prop: KitProp, part: Dictionary, cfg: Dictionary, xfs: Array) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = part["mesh"]
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Kit_" + key.replace("|", "_").replace("-", "m")
	mmi.multimesh = mm
	mmi.material_override = _material(bool(cfg["fair"]), (part["mesh"] as Mesh).surface_get_material(0), cfg.get("tint", []))
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(cfg["shadows"]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = float(cfg["range_m"])
	add_child(mmi)
	multimesh_count += 1
	instance_count += xfs.size()
	return mm


## The glb's [param src] material, or its shared fade twin when [param fair].
## [param tint] (`kit.props.<id>.tint`, an rgb multiplier, may exceed 1) gives a low prop a lighter / different colour than the shared glb material (a copy per source and tint).
func _material(fair: bool, src: Material, tint: Array = []) -> Material:
	var base := _plain_material(fair, src)
	if tint.is_empty() or not (src is BaseMaterial3D):
		return base
	var key := "%d|%s|%s" % [src.get_instance_id(), fair, str(tint)]
	if not _tint_mats.has(key):
		var c := Color(float(tint[0]), float(tint[1]), float(tint[2]), 1.0) * (src as BaseMaterial3D).albedo_color
		var m := base.duplicate()
		if m is ShaderMaterial:   # the fade twin of a tall prop: its own tint parameter
			(m as ShaderMaterial).set_shader_parameter("albedo_tint", c)
		else:
			(m as BaseMaterial3D).albedo_color = c
		_tint_mats[key] = m
	return _tint_mats[key]


func _plain_material(fair: bool, src: Material) -> Material:
	if not fair or not (src is BaseMaterial3D):
		return src
	if not _fair_mats.has(src):
		_fair_mats[src] = FairView.textured_material(src as BaseMaterial3D)
	return _fair_mats[src]


## An HQ / depot: its own node (so the destroyed look and the team marker colour are per instance). Body and Wreck share the fade
## material, the TeamMarker gets the fade twin too (copied per structure when its team colour is first set).
func _add_structure(it: KitPlan.Item, prop: KitProp, cfg: Dictionary) -> void:
	var node := prop.scene.instantiate() as Node3D
	node.name = it.source
	node.transform = it.xf
	add_child(node)
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(i)
			if bool(cfg["fair"]) and src is BaseMaterial3D:
				m.set_surface_override_material(i, _material(true, src))
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(cfg["shadows"]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	structures[it.source] = node

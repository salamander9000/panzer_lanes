class_name GarageBuilder
extends RefCounted
## Builds one mixed tank for the modular garage (visual demo, design/specs/modular_garage.md): the hull and tracks of one
## base model, the turret mesh of another, the gun mesh of a third. Reads only the base `assets/models/tanks/<id>.glb`
## scenes (nodes `Hull` > `Turret` > `Gun` > `Muzzle`, `TrackL`, `TrackR`, `WheelsL`, `WheelsR`; contract:
## design/specs/art_style.md). Pure view code: no rules, no data numbers.
##
## Mounting (all at the parts' real scale, nothing is resized):
## - the **turret** is put at the *hull* model's own `Turret` node transform (local to its `Hull`);
## - the **gun** (with its `Muzzle`) is put at the *turret* model's own `Gun` node transform (local to its `Turret`).
## A tiny Pz II turret on a Tiger hull therefore sits on the Tiger's ring and looks tiny.

const MODEL_DIR: String = "res://assets/models/tanks/"


## The base model scene path of tank [param id].
static func scene_path(id: String) -> String:
	return MODEL_DIR + id + ".glb"


## True when the base model of [param id] has the nodes the garage needs (Hull, Turret, Gun, and the Gun under the Turret).
static func has_parts(id: String) -> bool:
	var ps := load(scene_path(id)) as PackedScene
	if ps == null:
		return false
	var root := ps.instantiate()
	var ok := root.find_child("Hull", true, false) is MeshInstance3D \
		and root.find_child("Turret", true, false) is MeshInstance3D \
		and root.find_child("Gun", true, false) is MeshInstance3D
	root.free()
	return ok


## A fresh mixed tank (root `Node3D` named "Tank", front = -Z, origin = hull centre on the ground) with the hull and tracks of
## [param hull_id], the turret of [param turret_id], the gun of [param gun_id] (tank ids, e.g. "tiger1"). Each assembled node
## carries the meta `garage_source` (the tank id it came from); the root has `hull_id`, `turret_id`, `gun_id`. Null when a model
## is missing or lacks a node.
static func build(hull_id: String, turret_id: String, gun_id: String) -> Node3D:
	var root := _instance(hull_id)
	var hull := root.find_child("Hull", true, false) as MeshInstance3D if root != null else null
	var hull_turret := root.find_child("Turret", true, false) as MeshInstance3D if root != null else null
	if hull == null or hull_turret == null:
		if root != null:
			root.free()
		push_error("GarageBuilder: model %s has no Hull / Turret" % hull_id)
		return null
	var turret_src := _instance(turret_id)
	var gun_src := _instance(gun_id)
	var turret := turret_src.find_child("Turret", true, false) as MeshInstance3D if turret_src != null else null
	var turret_gun := turret_src.find_child("Gun", true, false) as Node3D if turret_src != null else null
	var gun := gun_src.find_child("Gun", true, false) as MeshInstance3D if gun_src != null else null
	if turret == null or turret_gun == null or gun == null:
		for n: Node in [root, turret_src, gun_src]:
			if n != null:
				n.free()
		push_error("GarageBuilder: model %s / %s lacks Turret / Gun" % [turret_id, gun_id])
		return null
	# mount points, read before anything moves
	var turret_mount := hull_turret.transform   # in the hull's frame
	var gun_mount := turret_gun.transform       # in the turret's frame
	# the hull's own turret (and its gun) goes, the chosen turret takes its place
	hull_turret.get_parent().remove_child(hull_turret)
	hull_turret.free()
	turret.get_parent().remove_child(turret)
	turret_gun.get_parent().remove_child(turret_gun)
	turret_gun.free()
	turret.owner = null   # the importer's scene root; the moved nodes belong to the new tree
	gun.owner = null
	turret.transform = turret_mount
	hull.add_child(turret)
	# the chosen gun (it brings its Muzzle) on the turret's gun mount
	gun.get_parent().remove_child(gun)
	gun.transform = gun_mount
	turret.add_child(gun)
	turret_src.free()
	gun_src.free()
	root.name = "Tank"
	root.set_meta("hull_id", hull_id)
	root.set_meta("turret_id", turret_id)
	root.set_meta("gun_id", gun_id)
	_tag(hull, hull_id)
	_tag(turret, turret_id)
	_tag(gun, gun_id)
	return root


static func _instance(id: String) -> Node3D:
	var ps := load(scene_path(id)) as PackedScene
	if ps == null:
		return null
	return ps.instantiate() as Node3D


## Marks [param node] as coming from tank [param id]; the hull's tracks and wheels too (they ride along).
static func _tag(node: Node, id: String) -> void:
	node.set_meta("garage_source", id)
	if node.name == &"Hull":
		for c: Node in node.get_children():
			if c.name != &"Turret":
				c.set_meta("garage_source", id)

class_name SettledPool
extends Node3D
## The settled (permanent) pieces of broken scenery that are many: the stumps and lying trees of a forest of thousands of crushed trees. One [MultiMeshInstance3D] **chunk** per
## (piece key, map cell, growth step): a chunk is made when the one before is full and holds 32, 64, 128, then 256 pieces, so a cell with one tree costs 32 transforms and a
## cell with hundreds a handful of draw calls; `visible_instance_count` hides the unused slots and `custom_aabb` is the cell's box (an unused slot would otherwise stretch the box
## to the origin). Adding a piece is **O(1)**: one `set_instance_transform` and one counter, whatever is already there. No cap: the pieces are bounded by the map's trees.
## View only. The CPU-side copy of each transform (`Chunk.xfs`) is kept: a headless run cannot read a MultiMesh back, and the tests read it through [method transforms_of].

## The size of the chunks, by growth step.
const CHUNK_SIZES: Array[int] = [32, 64, 128, 256]
## Extra metres around the cell's box (a canopy overhangs, a tall tree stands up).
const AABB_PAD_M: float = 12.0
const AABB_HEIGHT_M: float = 40.0

## One MultiMesh of one piece in one cell.
class Chunk:
	extends RefCounted
	var piece: String = ""
	var mesh: Mesh = null
	var mm: MultiMesh = null
	var cap: int = 0
	var used: int = 0
	var xfs: Array[Transform3D] = []

var _chunks: Dictionary = {}     # "piece|cx|cz" -> Array[Chunk]
## Pieces shown so far (all keys).
var count: int = 0
## [MultiMeshInstance3D] nodes made so far (the draw-call cost before culling).
var chunk_count: int = 0


## Adds one piece: [param piece] identifies what it is (`tree_oak|Trunk`, `stump`), [param mesh] / [param material] / [param shadows] / [param range_end] (visibility range, 0 = none) are used
## the first time that piece appears in a cell, [param xf] is its world transform, [param cell_m] the cell size. Returns the chunk it went into.
func add(piece: String, mesh: Mesh, material: Material, shadows: bool, range_end: float, xf: Transform3D, cell_m: float) -> Chunk:
	var cx := int(floor(xf.origin.x / cell_m))
	var cz := int(floor(xf.origin.z / cell_m))
	var key := "%s|%d|%d" % [piece, cx, cz]
	var list: Array = _chunks.get(key, [])
	var ch: Chunk = list.back() if not list.is_empty() else null
	if ch == null or ch.used >= ch.cap:
		ch = _new_chunk(piece, mesh, material, shadows, range_end, cx, cz, cell_m, list.size())
		list.append(ch)
		_chunks[key] = list
	ch.mm.set_instance_transform(ch.used, xf)
	ch.used += 1
	ch.mm.visible_instance_count = ch.used
	ch.xfs.append(xf)
	count += 1
	return ch


## Every transform added under [param piece] (any cell), in the order added. For tests and tools; it walks the chunks.
func transforms_of(piece: String) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for key: String in _chunks:
		if key.begins_with(piece + "|"):
			for ch: Chunk in _chunks[key]:
				out.append_array(ch.xfs)
	return out


## Every piece as `{piece, mesh, xf}` (tests and tools; walks the chunks).
func entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for key: String in _chunks:
		for ch: Chunk in _chunks[key]:
			for xf in ch.xfs:
				out.append({"piece": ch.piece, "mesh": ch.mesh, "xf": xf})
	return out


func _new_chunk(piece: String, mesh: Mesh, material: Material, shadows: bool, range_end: float, cx: int, cz: int, cell_m: float, step: int) -> Chunk:
	var ch := Chunk.new()
	ch.piece = piece
	ch.mesh = mesh
	ch.cap = CHUNK_SIZES[mini(step, CHUNK_SIZES.size() - 1)]
	ch.mm = MultiMesh.new()
	ch.mm.transform_format = MultiMesh.TRANSFORM_3D
	ch.mm.mesh = mesh
	ch.mm.instance_count = ch.cap
	ch.mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Settled_%s_%d_%d_%d" % [piece.replace("|", "_"), cx, cz, step]
	mmi.multimesh = ch.mm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = range_end
	mmi.custom_aabb = AABB(Vector3(float(cx) * cell_m - AABB_PAD_M, -2.0, float(cz) * cell_m - AABB_PAD_M), Vector3(cell_m + 2.0 * AABB_PAD_M, AABB_HEIGHT_M, cell_m + 2.0 * AABB_PAD_M))
	add_child(mmi)
	chunk_count += 1
	return ch

class_name ObstacleDef
extends RefCounted
## One map obstacle: a convex shape, `high` (blocks tanks and all shells) or `low` (blocks tanks; shells only lose
## the hull hit behind it, see rules/sim.json `shells.low_cover_m`).

var id: String = ""
var high: bool = false
var poly: ConvexPoly = null

class_name LaneDef
extends RefCounted
## One lane of a map (data/README.md `maps/<id>.json` `lanes`): a named polyline with a width. The renderer and the bots
## may read it; the sim rules do not depend on it.

var id: String = ""
var name: String = ""
## Centre line, world metres `[x, z]`, in file order (>= 2 points).
var points: PackedVector2Array = PackedVector2Array()
var width_m: float = 0.0

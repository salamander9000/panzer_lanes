class_name ObstacleDef
extends RefCounted
## One map obstacle: a convex shape with a height. `high` / `low` is its class: both block tanks; only a `high` one stops
## shells and sight (a shell hits it when it is lower than `height_m` inside the footprint); a `low` one (wall, hedge)
## blocks movement only, ADR 0032 (the class also gives the default height, `rules/sim.json
## ballistics.obstacle_height_default_m`).

var id: String = ""
var high: bool = false
var poly: ConvexPoly = null
## Height of the obstacle (m, ADR 0020): a shell inside the footprint below this height hits it.
var height_m: float = 0.0
## What the shape is: `&"obstacle"` (default), `&"cliff"` (a tall obstacle, in [member MapDef.obstacles]), `&"water"`
## (in [member MapDef.water]: blocks tank movement only) or `&"ground"` (a view-only decal in [member MapDef.ground]).
var terrain: StringName = &"obstacle"
## View-only hint for the renderer (`house`, `river`, `road`, ...); the sim ignores it. "" = none.
var look: String = ""

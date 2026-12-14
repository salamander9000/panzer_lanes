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
## Destructible scenery (design/specs/destructible_scenery.md): `&"tree"`, `&"wall"`, `&"house"` or `&"fence"`, `&""` = not breakable (the default: every
## obstacle of every map but lanes_03). Set by [method MapDef.from_dict] from the map's `breakable` object.
var breakable_kind: StringName = &""
## House only: the ruin boxes ([ObstacleDef], `high`, look `ruin`, ids `<id>_remnant_<i>`) that replace it when it is broken.
var remnants: Array[ObstacleDef] = []
## Tree and fence only: any tank or wave vehicle hull contact breaks it and the tank is not pushed by it (`rules/scenery.json tank_contact`, set by [method Scenery.setup]).
var contact_break: bool = false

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
## A tree or fence with a crush class ([member crush_rule]) has it only when its class yields to any hull (`break_momentum` 0).
var contact_break: bool = false

# --- round 3 (design/specs/destructible_scenery.md "Round 3", ADR 0070) ---
## The `breakable.crush` class id of the map data (`&"tree_large"`, `&"wall_brick"`, ...); `&""` = none (a tree without it behaves as in round 2). The typed rule is [member crush_rule].
var crush_class: StringName = &""
## The [CrushClass] of [member crush_class] (set by [method Scenery.setup]); null = none.
var crush_rule: CrushClass = null
## Trees (and fences) wave vehicles break on contact, whatever their class (set by [method Scenery.setup]); a wall never.
var unit_break: bool = false
## Tree only: side (m) of the axis-aligned canopy square centred on the trunk that blocks sight and shells ([member sight_poly]); 0 = the trunk box is all there is.
var canopy_m: float = 0.0
## What sight and shells hit: the canopy square of a tree with `canopy_m`, else the same polygon as [member poly] (which is the **trunk** box hulls collide with). Read it with [method sight].
var sight_poly: ConvexPoly = null
## View-only data of a tree (written by the map generator): the prop id, the scale, the yaw in degrees and the forest group the tree belongs to ("" = none).
var tree_prop: String = ""
var tree_scale: float = 1.0
var tree_yaw_deg: float = 0.0
var group: String = ""
## Multiplier on the hit points of the kind (`breakable.hp_mult`, landmark buildings).
var hp_mult: float = 1.0
## True once a crush tree is broken: it **stays in** [member MapDef.obstacles] (the list and its indices do not change, the map's `version` does not move); everything that
## reads the obstacles skips it ([method MapDef.break_tree], [member MapDef.tree_break_log]). Any other obstacle is removed from the list when it breaks.
var broken: bool = false
## Position key of the obstacle in the map list (`index x ObstacleIndex.ORDER_STRIDE`; a house's remnants follow their house): the order every query of
## [ObstacleIndex] returns. Set by the index.
var order: int = 0
## Scratch of the collision phase: the obstacle is being broken at the end of the phase (noted by [method Scenery.note_ram] / [method Scenery.note_contact]), so no
## second hull is pushed by it this tick. Always false between ticks.
var pending: bool = false
## Scratch of [ObstacleIndex] queries (the last query that saw this obstacle: one entry per query however many cells it spans).
var query_stamp: int = 0


## The polygon sight lines and shells meet: the canopy of a tree, else [member poly].
func sight() -> ConvexPoly:
	return sight_poly if sight_poly != null else poly

class_name DepotState
extends RefCounted
## Ownership and capture progress of one `depot` objective of the map (match mode). In [member MatchState.depots] in map
## objective order.

## Capture state names of `capture_progress` events and [member report_state].
const STATE_IDLE: String = "idle"
const STATE_CAPTURING: String = "capturing"
const STATE_CONTESTED: String = "contested"
const STATE_DECAYING: String = "decaying"
## An enemy tank stands in the ring of a locked depot (no progress is made).
const STATE_LOCKED: String = "locked"

## Objective id (`depot_w`).
var id: String = ""
var pos: Vector2 = Vector2.ZERO
var radius_m: float = 0.0
## The team the map gives it to (the HQ gate looks at this), and the team that holds it now.
var map_team: int = 0
var owner: int = 0
## Capture progress of the enemy of [member owner], 0..1.
var progress: float = 0.0
## What the last `capture_progress` event said, and when (events are sent on a change and every N ticks while it moves).
var report_state: String = STATE_IDLE
var report_tick: int = -1000000
## Id of this depot's bunker unit (-1 = none); it follows the owner.
var bunker_unit: int = -1
## Ids of the front pillbox units that gate this depot (map objective `gates`, set once at setup; empty = never locked).
var gate_units: PackedInt32Array = PackedInt32Array()
## True while a living gate of the owner's team exists: the enemy cannot gain capture progress ([method Depots.step]). Recomputed every tick.
## Always false for a depot without gates.
var locked: bool = false
## How many gates were alive at the last tick, and whether `depot_lock` was ever sent (the first tick reports a locked depot once).
var gates_alive: int = 0
var lock_reported: bool = false


func hash_into(ctx: HashCtx) -> void:
	ctx.put_string(id)
	ctx.put_int(map_team)
	ctx.put_int(owner)
	ctx.put_float(progress)
	ctx.put_string(report_state)
	ctx.put_int(report_tick)
	ctx.put_int(bunker_unit)
	if not gate_units.is_empty():   # only a depot with front pillboxes: every other depot hashes as before
		ctx.put_string("gates")
		for g in gate_units:
			ctx.put_int(g)
		ctx.put_bool(locked)
		ctx.put_int(gates_alive)
		ctx.put_bool(lock_reported)

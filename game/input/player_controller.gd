class_name PlayerController
extends SeatController
## The human seat: keys (input map actions) and the aim point set by the duel each frame -> one [TankCommand] per tick.
##
## Scheme A: W/S throttle, A/D steer (tank controls). Scheme B: screen-relative, see [SchemeB].

enum Scheme { A, B }

## Active control scheme.
var scheme: Scheme = Scheme.A
## World point under the cursor (third person: ahead of the turret). Set by the duel every frame before stepping.
var aim_point: Vector2 = Vector2.ZERO
## True while the fire button is held (set by the duel from input events).
var fire_held: bool = false
## Scheme B tuning (`data/view/controls.json` `scheme_b`).
var scheme_b_tune: Dictionary = {}
## When false the controller returns no command (menus, start panel).
var enabled: bool = true

## Longest queue of ability presses (a press is never lost, but more than this in one tick is a stuck key).
const MAX_QUEUED_ABILITIES: int = 2
## Longest queue of item uses / shop actions: one of each goes out per tick, in the order they were asked (two clicks within one tick are
## both sent, one tick apart).
const MAX_QUEUED_ACTIONS: int = 4

var _fire_latch: bool = false
var _ability_queue: Array[String] = []
var _pick_index: int = -1
var _item_queue: Array[int] = []
var _shop_queue: Array[Dictionary] = []


## A click shorter than a tick still fires once (the next command carries it).
func press_fire() -> void:
	fire_held = true
	_fire_latch = true


func release_fire() -> void:
	fire_held = false


## Queues ability [param slot] (`"Q"` / `"E"`) for the next command: sent once per press, with the aim point (the cursor's ground
## point) as `ability_target`. At most one ability goes out per tick; a second press waits for the next tick. Ignored while disabled.
func press_ability(slot: String) -> void:
	if enabled and (slot == "Q" or slot == "E") and _ability_queue.size() < MAX_QUEUED_ABILITIES:
		_ability_queue.append(slot)


## Queues the pick of card [param index] (0-based) of the open level-up offer: the next command carries `crew_pick` with that
## offered skill (nothing when no offer is open or the index is out of range). Ignored while disabled.
func queue_pick(index: int) -> void:
	if enabled:
		_pick_index = index


## Queues the use of inventory slot [param slot] (0..3) for a following command (`TankCommand.use_item`; the sim refuses an empty slot).
func queue_item(slot: int) -> void:
	if enabled and slot >= 0 and _item_queue.size() < MAX_QUEUED_ACTIONS:
		_item_queue.append(slot)


## Queues one shop request for a following command (`shop_action`, `shop_kind`, `shop_id`, `shop_slot`; the sim checks and answers with
## `bought` / `shop_refused`). One goes out per tick.
func queue_shop(action: String, kind: String = "", id: String = "", slot: int = -1) -> void:
	if enabled and action != "" and _shop_queue.size() < MAX_QUEUED_ACTIONS:
		_shop_queue.append({"action": action, "kind": kind, "id": id, "slot": slot})


## Drops the queued ability presses, pick, item uses and shop requests (a new match, a pause).
func clear_queued() -> void:
	_ability_queue.clear()
	_pick_index = -1
	_item_queue.clear()
	_shop_queue.clear()


## The slot (`"Q"` / `"E"`) whose key [param event] is a fresh press of (not an echo), or `""`. [param keys] = `controls.json`
## `abilities.keys` (slot -> OS key name; physical keys, so the layout does not matter).
static func ability_slot_for(event: InputEvent, keys: Dictionary) -> String:
	if not (event is InputEventKey) or not (event as InputEventKey).pressed or (event as InputEventKey).echo:
		return ""
	var code := (event as InputEventKey).physical_keycode
	for slot: String in keys:
		if code == OS.find_keycode_from_string(str(keys[slot])):
			return slot
	return ""


## The 0-based card index whose key [param event] is a fresh press of, or -1. [param pick_keys] = `controls.json` `abilities.pick_keys`.
static func pick_index_for(event: InputEvent, pick_keys: Array) -> int:
	if not (event is InputEventKey) or not (event as InputEventKey).pressed or (event as InputEventKey).echo:
		return -1
	var code := (event as InputEventKey).physical_keycode
	for i in pick_keys.size():
		if code == OS.find_keycode_from_string(str(pick_keys[i])):
			return i
	return -1


func command_for(match: Match, tank_id: int) -> TankCommand:
	if not enabled:
		clear_queued()
		return null
	var tank := match.state.tanks[tank_id]
	var up := Input.is_action_pressed(&"move_forward")
	var down := Input.is_action_pressed(&"move_back")
	var left := Input.is_action_pressed(&"move_left")
	var right := Input.is_action_pressed(&"move_right")
	var throttle := 0.0
	var steer := 0.0
	if scheme == Scheme.A:
		throttle = float(int(up)) - float(int(down))
		steer = float(int(right)) - float(int(left))
	else:
		var ts := SchemeB.map(SchemeB.direction_of(up, down, left, right), SchemeB.is_reverse_only(up, down, left, right),
			tank.heading, tank.speed, tank.def.reverse_steer_inverted, scheme_b_tune)
		throttle = ts.x
		steer = ts.y
	var cmd := TankCommand.make(throttle, steer, aim_point, fire_held or _fire_latch)
	_fire_latch = false
	if not _ability_queue.is_empty():
		cmd.ability = _ability_queue.pop_front()
		cmd.ability_target = aim_point
	if _pick_index >= 0:
		if _pick_index < tank.crew.offers.size():
			cmd.crew_pick = tank.crew.offers[_pick_index]
		_pick_index = -1
	if not _item_queue.is_empty():
		cmd.use_item = _item_queue.pop_front()
	if not _shop_queue.is_empty():
		var req: Dictionary = _shop_queue.pop_front()
		cmd.shop_action = str(req["action"])
		cmd.shop_kind = str(req["kind"])
		cmd.shop_id = str(req["id"])
		cmd.shop_slot = int(req["slot"])
	return cmd

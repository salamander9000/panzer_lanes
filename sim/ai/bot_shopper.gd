class_name BotShopper
extends RefCounted
## The buying plan of a match bot (roadmap 3.7; plan data: `data/ai/builds.json` "shop"). It asks the shop's own query ([method Shop.check])
## before it names an action, so a bot never sends a request the sim would refuse: [method next_action] returns only actions that
## `Shop.check` allows right now (the caller sends them while the tank is within the shop range).
##
## **Plan**: per side and role an ordered list of steps `{family, config?}` (tank, and the configuration to field in it). A step is
## *reached* when the tank owns the family (and the configuration). The bot works on the steps above the highest one it has reached: it
## takes the highest of them that it can buy now (a T2 tank it can afford beats the interim T1 one), else it waits for the lowest. One
## action at a time: `buy_tank`, `switch_tank` (the family is owned, not fielded), `buy_upgrade configuration`, `equip_config`. When the
## plan is done it fields its best reached tank, then buys upgrades in the role's order (`engine`, `kit_front` / `kit_side`, one kit)
## and a repair kit once it owns a tank of `shop_kit_min_tier`. **Saving rule**: upgrades and items are only bought while the gold
## stays at or above the price of the tank it waits for, from `shop_save_window_s` before that tank's tier unlocks on (without tier
## timers: once that price is within `shop_save_window_s` of passive income, [method reserve_gold]).
## **Caps**: when the next step of the role is refused for `cap`, the roles of `fallback_roles` are tried in order; the role that gets an
## action (or has to wait) is remembered in [member role].

## The role the bot plays now (starts as the target role of its slot, changes on a cap fallback).
var role: String = ""
## The role of its slot; never changes.
var target_role: String = ""
## Roles taken because the planned one was capped (metrics, tests).
var cap_fallbacks: int = 0
var errors: PackedStringArray = PackedStringArray()

var _db: DataDB = null
var _p: MatchProfile = null
var _side: String = ""
var _plans: Dictionary = {}
var _fallback: Dictionary = {}
var _upgrades: Dictionary = {}
var _items: Array = []
## What the bot is saving for after the last [method _tank_action]: the price of the step it waits for, and its tier.
var _save_cost: int = 0
var _save_tier: int = -1
var _last_trip_tick: int = -1000000


func _init(db: DataDB, profile: MatchProfile, side: String, p_role: String) -> void:
	_db = db
	_p = profile
	_side = side
	role = p_role
	target_role = p_role
	var shop: Dictionary = db.ai("builds").get("shop", {})
	if shop.is_empty():
		errors.append("ai/builds.json has no 'shop' block")
		return
	_plans = (shop.get("plans", {}) as Dictionary).get(side, {})
	if _plans.is_empty():
		errors.append("ai/builds.json shop.plans has no side '%s'" % side)
	_fallback = shop.get("fallback_roles", {})
	_upgrades = shop.get("upgrades", {})
	_items = shop.get("items", [])


## The next thing to do at the shop, `{action, kind, id}` that [method Shop.check] allows now (inside the shop range), or `{}`. The plan
## tank first, then upgrades and items under the saving rule. Remembers a role change.
func next_action(state: MatchState, me: TankState) -> Dictionary:
	var act := _tank_action(state, me, false)
	if not act.is_empty():
		return act
	var up := _upgrade_action(state, me)
	if not up.is_empty():
		return up
	return _item_action(state, me)


## True when the plan's next tank action could be done right now at the HQ (gold, tier unlocked, caps) and the last shop trip is at least
## `shop_trip_gap_s` ago: time for a deliberate trip to the HQ ([method trip_started] records it).
func trip_wanted(state: MatchState, me: TankState) -> bool:
	if state.tick - _last_trip_tick < _p.shop_trip_gap_ticks:
		return false
	return plan_ready(state, me)


## True when the plan's next tank action could be done at the HQ right now (the range is not tested).
func plan_ready(state: MatchState, me: TankState) -> bool:
	return not _tank_action(state, me, true).is_empty()


## Notes that a deliberate shop trip starts now.
func trip_started(tick: int) -> void:
	_last_trip_tick = tick


## Gold the bot keeps for the tank it saves for (0 outside the saving window or when it saves for nothing). With tier timers the
## window is the last `shop_save_window_s` before that tank's tier unlocks. Without them (ADR 0050) it is the gold itself: the bot
## reserves once [param gold] plus the passive income of the next `shop_save_window_s` reaches the price, so a far-off tank does not
## stop every upgrade and item buy.
func reserve_gold(state: MatchState, gold: int) -> int:
	if _save_tier < 0 or _save_cost <= 0:
		return 0
	var r := state.economy
	if r != null and not r.tier_timers:
		var pays := floori(_p.shop_save_window_s * float(r.tick_hz) / float(r.passive_tick_ticks))
		return _save_cost if gold + Economy.passive_amount(state) * pays >= _save_cost else 0
	var in_s := Economy.tier_unlock_in_s(state, _save_tier)
	return _save_cost if in_s >= 0.0 and in_s <= _p.shop_save_window_s else 0


## The plan steps of [param r] on this side (`[]` when there is none).
func plan_of(r: String) -> Array:
	return _plans.get(r, [])


# --- the tank plan -------------------------------------------------------------------------------------------------

func _roles_to_try() -> Array[String]:
	var out: Array[String] = [role]
	for r: Variant in _fallback.get(role, []):
		if not out.has(str(r)):
			out.append(str(r))
	return out


## The action that moves the tank toward the plan; `{}` when it has to wait, the plan is done or every role is capped.
## [param remote]: ignore the shop range (a trip is planned) and remember nothing.
func _tank_action(state: MatchState, me: TankState, remote: bool) -> Dictionary:
	if not remote:
		_save_cost = 0
		_save_tier = -1
	var capped_first := false
	for r in _roles_to_try():
		var plan: Array = _plans.get(r, [])
		if plan.is_empty():
			continue
		var res := _next_for_role(state, me, plan, remote)
		var status: String = res["status"]
		if status == "cap":
			capped_first = true
			continue
		if not remote and role != r:
			role = r
			cap_fallbacks += 1 if capped_first else 0
		if status == "ready":
			return res["action"]
		return {}
	return {}


## `{status: ready|wait|cap|done, action?}` of the plan [param plan] for [param me]'s state.
func _next_for_role(state: MatchState, me: TankState, plan: Array, remote: bool) -> Dictionary:
	var top := -1
	for i in plan.size():
		var step: Dictionary = plan[i]
		var fam: OwnedFamily = me.econ.family(str(step["family"]))
		if fam != null and (not step.has("config") or fam.has_config(str(step["config"]))):
			top = i
	var first_wait := {}
	var first_reason := ""
	for i in range(plan.size() - 1, top, -1):
		var step: Dictionary = plan[i]
		var a := _step_action(me, str(step["family"]), str(step.get("config", "")))
		var reason := Shop.check(state, _db, me, a["action"], a["kind"], a["id"], -1, remote)
		if reason == "":
			return {"status": "ready", "action": a}
		first_wait = {"action": a, "step": step}   # the loop ends on the lowest unreached step
		first_reason = reason
	if not first_wait.is_empty():
		if first_reason == "cap":
			return {"status": "cap"}
		if not remote and (first_reason == "gold" or first_reason == "tier_locked"):
			var a: Dictionary = first_wait["action"]
			var info := Shop.roster_find(_db, _side, str((first_wait["step"] as Dictionary)["family"]))
			_save_cost = Shop.price(state, _db, me, a["action"], a["kind"], a["id"])
			_save_tier = int(info.get("tier", -1))
		return {"status": "wait"}
	if top >= 0:   # the plan is reached: field the best tank of it
		var step: Dictionary = plan[top]
		var a := _step_action(me, str(step["family"]), str(step.get("config", "")))
		if Shop.check(state, _db, me, a["action"], a["kind"], a["id"], -1, remote) == "":
			return {"status": "ready", "action": a}
	return {"status": "done"}


## The one action that moves [param me] toward owning and fielding step (`family`, `config`): buy the tank, switch to it, buy the
## configuration in it, equip it.
func _step_action(me: TankState, family: String, config: String) -> Dictionary:
	var fam := me.econ.family(family)
	if fam == null:
		return {"action": "buy_tank", "kind": "", "id": family}
	if me.tank_id != family:
		return {"action": "switch_tank", "kind": "", "id": family}
	if config != "" and not fam.has_config(config):
		return {"action": "buy_upgrade", "kind": "configuration", "id": config}
	if config != "" and str(me.def.loadout["configuration"]) != config:
		return {"action": "equip_config", "kind": "", "id": config}
	return {"action": "switch_tank", "kind": "", "id": family}   # fielded already: check says `owned`, nothing is sent


# --- upgrades and items -------------------------------------------------------------------------------------------

func _upgrade_action(state: MatchState, me: TankState) -> Dictionary:
	var data := _db.tank(me.tank_id)
	if not (data.get("upgrades") is Dictionary):
		return {}
	var order: Array = _upgrades.get(EconomyRules.norm_role(me.def.role), _upgrades.get(role, []))
	var reserve := reserve_gold(state, me.econ.gold)
	for kind: Variant in order:
		var cand := _upgrade_candidate(me, data, str(kind))
		if cand.is_empty():
			continue
		var reason := Shop.check(state, _db, me, cand["action"], cand["kind"], cand["id"])
		if reason == "gold":
			return {}   # saving up for the next upgrade of the order
		if reason != "":
			continue
		if int(Shop.price(state, _db, me, cand["action"], cand["kind"], cand["id"])) > me.econ.gold - reserve:
			return {}
		return cand
	return {}


## The next `buy_upgrade` / `equip_*` of upgrade kind [param kind] (`engine`, `kit_front`, `kit_side`) of the active family, `{}` when
## there is none (a kit is already fielded, everything owned and fielded).
func _upgrade_candidate(me: TankState, data: Dictionary, kind: String) -> Dictionary:
	var fam := me.econ.family(me.tank_id)
	var up: Dictionary = data["upgrades"]
	if kind == "engine":
		for e: Dictionary in up.get("engines", []):
			var id := str(e["engine"])
			if fam.has_engine(id):
				if str(me.def.loadout["engine"]) != id:
					return {"action": "equip_engine", "kind": "engine", "id": id}
				continue
			return {"action": "buy_upgrade", "kind": "engine", "id": id}
		return {}
	if str(me.def.loadout["kit"]) != "":
		return {}   # one kit slot: the first kind in the order wins
	var slot := "front" if kind == "kit_front" else "side"
	for e: Dictionary in up.get("kits", []):
		var id := str(e["kit"])
		if str(_db.kit(id).get("slot", "")) != slot:
			continue
		return {"action": "equip_kit", "kind": "kit", "id": id} if fam.has_kit(id) \
				else {"action": "buy_upgrade", "kind": "kit", "id": id}
	return {}


func _item_action(state: MatchState, me: TankState) -> Dictionary:
	if _best_tier(me) < _p.shop_kit_min_tier:
		return {}
	var reserve := reserve_gold(state, me.econ.gold)
	for id: Variant in _items:
		var item_id := str(id)
		if me.econ.carries_item(item_id):
			continue
		if Shop.check(state, _db, me, "buy_item", "", item_id) != "":
			continue
		if int(Shop.price(state, _db, me, "buy_item", "", item_id)) > me.econ.gold - reserve:
			continue
		return {"action": "buy_item", "kind": "", "id": item_id}
	return {}


## The highest tier among the families the tank owns.
func _best_tier(me: TankState) -> int:
	var best := 0
	for fid: String in me.econ.owned:
		best = maxi(best, int(_db.tank(fid).get("tier", 0)))
	return best

class_name ModularPlayground
extends RefCounted
## The modular progression playground (Phase A, `data/garage/playground.json`): a standalone garage where a tank is built from
## five independently tiered slots, `hull`, `turret`, `gun`, `engine` and `radio`, plus an integrated **casemate** option that
## replaces the turret. Purely abstract arcade numbers (no combat, no match integration). All numbers come from the data file.
##
## **Build shape** (a plain Dictionary, easy to save and compare):
## [codeblock]
## {"hull": {"family": "medium", "tier": 0}, "turret": {...}, "gun": {...}, "engine": {...}, "radio": {...}, "casemate": false}
## [/codeblock]
## **Mount and guns.** The gun families are light / medium / heavy plus the fictional `autocannon` and `howitzer`. Which gun a turret (or the
## casemate) may carry is the deny-list `rules.incompatible` (`{mount, gun, text, fix_gun, fix_mount}`; `mount` is a turret family or
## `casemate`). The mount of a build is its turret family, or `casemate` when the casemate is on: the turret entry then does not decide
## ([method mount_kind], [method gun_allowed]). Experimental table, see the spec.
##
## With `casemate` true the casemate stands in for the turret: its family and tier are always the hull's (so it needs a hull family
## listed in the data's `casemate.allowed_hulls`), it costs nothing to buy, and the `turret` entry is ignored (but kept, so
## switching the casemate off brings the owned turret back). Helpers: [method make_part], [method starter_build].
##
## **Modes.** `sandbox`: every family is owned at every tier, buying is free, gold is not used. `demo`: a finite budget
## (`rules.demo_budget`), only the starters owned at the start (T0 of each slot's starter family, T0 of engine and radio). Each mode keeps its own gold, ownership, equipped and
## pending build; [method set_mode] switches without losing the other. The saved builds are per session and shared by both modes.
##
## **One starter per slot** (ADR 0065). Tier 0 exists only in the slot's starter family (`rules.starter_family`: light hull, light turret,
## light gun; engine / radio have one family); every other family has no T0 (`null` in the data) and branches at T1, so `(medium, 0)`
## is not a part ([method has_part], reason code `no_tier0`). The starter is the shared root of every family and is never lost.
##
## **Ownership.** Owned tiers of a slot family are `0..max` ([method owned_max_tier]); lower tiers are always kept, nothing is
## ever sold. Buying tier t when tier m is owned costs the cumulative price of tiers m+1..t and grants all of them (a family
## without a T0 starts at m = 0 = nothing owned, so T1..t are paid). Re-equipping an owned tier is free.
##
## **Editing and applying.** [method select] / [method set_casemate] only edit the **pending** build (a preview: it may be invalid,
## [method validate] explains why). [method apply] is atomic: it validates the whole pending build (rules, capacity, gold), buys
## every unowned part and makes it the equipped build, or changes nothing. This lets the player change several slots at once
## (a bigger hull and a bigger gun) although each step alone would be over capacity.
##
## **Reason codes** of [method validate] (`{code, slot, text, hard, slots}`): `unknown_part` (slot has no such family / tier), `no_tier0` (T0 of a non-starter family, which does not exist),
## `casemate_hull` (casemate on a hull that cannot carry one), `incompatible` (a mount / gun pair the data forbids; the reason also carries the optional hints `fix_gun` / `fix_mount`),
## `over_capacity` (CP used above the hull's capacity), `no_gold` (the purchases cost more than the gold). `hard` is true for
## the structural ones, all but the last two (a combination that can never work); `slots` lists the slots involved.
## Pure and deterministic: no nodes, no clock, no RNG.

## Default location of the data file.
const DATA_PATH: String = "res://data/garage/playground.json"
const MODE_SANDBOX: String = "sandbox"
const MODE_DEMO: String = "demo"
## The purchasable slots, in display order.
const SLOTS: Array[String] = ["hull", "turret", "gun", "engine", "radio"]
## The keys of [method stats], in display order.
const STAT_KEYS: Array[String] = ["cp_used", "cp_capacity", "hp", "protection", "mobility", "vision", "turn", "firepower", "utility"]

var _data: Dictionary = {}
var _mode: String = MODE_SANDBOX
## mode -> `{gold: int, owned: {"slot/family": max_tier}, equipped: Dictionary, pending: Dictionary}`.
var _states: Dictionary = {}
var _saves: Array[Dictionary] = []
var _save_counter: int = 0
## What the getters read when the data failed to load (no mode state exists).
var _empty_state: Dictionary = {"gold": 0, "owned": {}, "equipped": {}, "pending": {}}


## [param data] is the parsed `playground.json` (see [method load_data] / [method from_file]). Starts in sandbox mode with both modes reset.
func _init(data: Dictionary = {}) -> void:
	_data = _intify(data) as Dictionary
	if not _data.is_empty():
		_states[MODE_SANDBOX] = _fresh_state(MODE_SANDBOX)
		_states[MODE_DEMO] = _fresh_state(MODE_DEMO)


## Parses a playground data file; an empty dictionary when it cannot be read or is not a JSON object.
static func load_data(path: String = DATA_PATH) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	return {}


## A playground built from the data file at [param path] (check [method is_loaded]).
static func from_file(path: String = DATA_PATH) -> ModularPlayground:
	return ModularPlayground.new(load_data(path))


## One `{family, tier}` entry of a build.
static func make_part(family: String, tier: int) -> Dictionary:
	return {"family": family, "tier": tier}


## True when the data was given (not an empty dictionary).
func is_loaded() -> bool:
	return not _data.is_empty()


# --- data accessors for the UI -----------------------------------------------------------------------------------

## The number of tiers (6: tiers 0..5).
func tier_count() -> int:
	var t: Variant = _data.get("tiers")
	return (t as Array).size() if t is Array else 0


## The family ids of [param slot] in the data file's order (hull / turret / gun: `light`, `medium`, `heavy`; engine / radio: `standard`).
func families(slot: String) -> Array[String]:
	var out: Array[String] = []
	var fams: Dictionary = _slot_families(slot)
	for k: String in fams:
		out.append(k)
	return out


## The display name of a family ("Medium hull"), "" when unknown.
func family_name(slot: String, family: String) -> String:
	var fams: Dictionary = _slot_families(slot)
	if not fams.has(family):
		return ""
	var fam: Variant = fams[family]
	return str((fam as Dictionary).get("name", family)) if fam is Dictionary else family


## The short identity text (`desc`) of a family ("Quick, light shots"), "" when it has none.
func family_desc(slot: String, family: String) -> String:
	var fams: Dictionary = _slot_families(slot)
	if not fams.has(family):
		return ""
	var fam: Variant = fams[family]
	return str((fam as Dictionary).get("desc", "")) if fam is Dictionary else ""


## What a build mounts the gun on: the casemate (`casemate`) when its casemate is on, else its turret family ("" when the turret is missing).
static func mount_kind(build: Dictionary) -> String:
	if bool(build.get("casemate", false)):
		return "casemate"
	var t: Variant = build.get("turret")
	return str((t as Dictionary).get("family", "")) if t is Dictionary else ""


## True when the data lets [param mount] (a turret family, or `casemate`) carry the gun family [param gun_family].
func gun_allowed(mount: String, gun_family: String) -> bool:
	return _incompatibility(mount, gun_family).is_empty()


## The starter family of [param slot] (data `rules.starter_family`; a slot with a single family, engine / radio, is its own starter), "" when unknown.
## Only this family has a tier 0.
func starter_family(slot: String) -> String:
	var sf: Variant = _rules().get("starter_family")
	if sf is Dictionary and (sf as Dictionary).get(slot) is String:
		return str(sf[slot])
	var fams := _slot_families(slot)
	return str(fams.keys()[0]) if fams.size() == 1 else ""


## The tier a switch to [param family] selects when [param from_tier] is pending: the same tier, but T1 when that is T0 and the family has no T0
## (only the starter family has one: other families branch at T1). Selecting never buys anything.
func tier_for_family(slot: String, family: String, from_tier: int) -> int:
	if from_tier < 1 and _slot_families(slot).has(family) and family != starter_family(slot):
		return 1
	return from_tier


## The family a part at [param tier] belongs to when [param family] is shown: the slot's starter family at tier 0 (the shared starter),
## else [param family] unchanged. This is what the T0 button selects whatever family is shown.
func family_for_tier(slot: String, family: String, tier: int) -> String:
	if tier == 0 and _slot_families(slot).has(starter_family(slot)):
		return starter_family(slot)
	return family


## The text of the `no_tier0` reason ("Medium hull starts at T1; T0 is the shared starter"): the single source for the UI.
func missing_part_text(slot: String, family: String) -> String:
	return "%s starts at T1; T0 is the shared starter" % family_name(slot, family)


## True when the part exists: the family and tier are in the data and the row is not a missing T0 (T0 only exists in the starter family).
func has_part(slot: String, family: String, tier: int) -> bool:
	return not _row(slot, family, tier).is_empty()


## A copy of the data row of a part (`price`, `capacity`, `cp`, ... of that slot), empty when unknown or when it does not exist (T0 of a non-starter family).
func part_info(slot: String, family: String, tier: int) -> Dictionary:
	return _row(slot, family, tier).duplicate()


## The casemate row of the family / tier of [param hull_family] (its `cp`, `hp`, ...), empty when the hull cannot carry one.
func casemate_info(hull_family: String, tier: int) -> Dictionary:
	return _casemate_row(hull_family, tier).duplicate()


## The hull families that may carry a casemate.
func casemate_hulls() -> Array[String]:
	var out: Array[String] = []
	var cm: Variant = _data.get("casemate")
	if cm is Dictionary and (cm as Dictionary).get("allowed_hulls") is Array:
		for h: Variant in (cm as Dictionary)["allowed_hulls"]:
			out.append(str(h))
	return out


## The demo budget in gold (data `rules.demo_budget`).
func demo_budget() -> int:
	return int(_rules().get("demo_budget", 0))


## A copy of the starter build from the data.
func starter_build() -> Dictionary:
	return _copy_build(_rules().get("starter_build", {}) as Dictionary)


# --- modes and state ---------------------------------------------------------------------------------------------

## Switches to `sandbox` or `demo` (anything else is ignored, returns false). The state of both modes is kept.
func set_mode(mode: String) -> bool:
	if mode != MODE_SANDBOX and mode != MODE_DEMO:
		return false
	_mode = mode
	return true


## The current mode, `sandbox` or `demo`.
func mode() -> String:
	return _mode


## Gold left in the current mode (always 0 in sandbox: gold is not used).
func gold() -> int:
	return int(_st().get("gold", 0))


## Puts the current mode back to its start: demo budget and tier 0 owned only (sandbox: everything owned), equipped = pending =
## starter build. The saved builds stay.
func reset() -> void:
	_states[_mode] = _fresh_state(_mode)


## A copy of the equipped build.
func equipped() -> Dictionary:
	return _copy_build(_st()["equipped"])


## A copy of the pending build (what the player is editing).
func pending() -> Dictionary:
	return _copy_build(_st()["pending"])


## Sets one slot of the pending build. Always allowed as a preview, also when the result is invalid or unowned. Returns false (and
## changes nothing) only when [param slot], [param family] or [param tier] do not exist in the data.
func select(slot: String, family: String, tier: int) -> bool:
	if _row(slot, family, tier).is_empty():
		return false
	var p: Dictionary = _st()["pending"]
	p[slot] = make_part(family, tier)
	return true


## Turns the casemate of the pending build on or off (also when the hull cannot carry one: [method validate] says so). The pending turret is kept.
func set_casemate(on: bool) -> void:
	if not is_loaded():
		return
	(_st()["pending"] as Dictionary)["casemate"] = on


## Pending := equipped.
func revert() -> void:
	var s := _st()
	s["pending"] = _copy_build(s["equipped"])


## The highest owned tier of a slot family (-1 for an unknown family). For the starter family tiers 0..max are owned; a family without a T0
## owns tiers 1..max, so 0 means nothing of it is owned. Sandbox: the top tier of everything (only existing parts count).
func owned_max_tier(slot: String, family: String) -> int:
	if not _slot_families(slot).has(family):
		return -1
	if _mode == MODE_SANDBOX:
		return tier_count() - 1
	return int((_st()["owned"] as Dictionary).get(_key(slot, family), 0))


# --- rules -------------------------------------------------------------------------------------------------------

## What the pending build would cost, `{gold, items}`: items are `{slot, family, tier, from_tier, price}` (one per slot that needs
## unowned tiers: `from_tier..tier` are bought together for `price`, the sum of their data prices). With the casemate on the turret is not bought. Sandbox: 0 / empty.
func purchase_cost(build: Dictionary) -> Dictionary:
	var items: Array[Dictionary] = []
	var total := 0
	if _mode == MODE_DEMO:
		for slot in SLOTS:
			if slot == "turret" and bool(build.get("casemate", false)):
				continue
			var part: Variant = build.get(slot)
			if not (part is Dictionary):
				continue
			var family := str(part.get("family", ""))
			var tier := int(part.get("tier", 0))
			if _row(slot, family, tier).is_empty():
				continue
			var owned := owned_max_tier(slot, family)
			if tier <= owned:
				continue
			var price := 0
			for t in range(owned + 1, tier + 1):
				price += int(_row(slot, family, t).get("price", 0))
			items.append({"slot": slot, "family": family, "tier": tier, "from_tier": owned + 1, "price": price})
			total += price
	return {"gold": total, "items": items}


## Why [param build] cannot be applied now, an array of `{code, slot, text, hard, slots}` (empty = valid). Includes the gold check of the current mode.
func validate(build: Dictionary) -> Array[Dictionary]:
	var reasons := rule_reasons(build)
	var cost := int(purchase_cost(build)["gold"])
	if cost > gold():
		reasons.append(_reason("no_gold", "", "Needs %d gold, you have %d" % [cost, gold()], false, []))
	return reasons


## Like [method validate] without the gold check: structure, casemate, incompatibilities and capacity (depends only on the data).
func rule_reasons(build: Dictionary) -> Array[Dictionary]:
	var reasons: Array[Dictionary] = []
	var casemate := bool(build.get("casemate", false))
	var broken := false
	for slot in SLOTS:
		if slot == "turret" and casemate:
			continue
		var part: Variant = build.get(slot)
		var ok := part is Dictionary and not _row(slot, str(part.get("family", "")), int(part.get("tier", -1))).is_empty()
		if not ok:
			broken = true
			if part is Dictionary:
				reasons.append(_missing_part_reason(slot, str(part.get("family", "")), int(part.get("tier", -1))))
			else:
				reasons.append(_reason("unknown_part", slot, "Unknown %s part" % slot, true, [slot]))
	if broken:
		return reasons
	var hull_family := str(build["hull"]["family"])
	var cm_bad := casemate and not casemate_hulls().has(hull_family)
	if cm_bad:
		reasons.append(_reason("casemate_hull", "casemate", "Casemate needs a %s hull" % " or ".join(casemate_hulls()), true, ["hull", "casemate"]))
	# the casemate is the mount when it is on (the turret family does not decide); a turret mount also involves the casemate toggle
	# (turning it on would change the mount)
	var inc := _incompatibility(mount_kind(build), str(build["gun"]["family"]))
	if not inc.is_empty():
		var involved: Array = ["gun", "casemate"] if casemate else ["turret", "gun", "casemate"]
		var rs := _reason("incompatible", "gun", str(inc.get("text", "Incompatible parts")), true, involved)
		rs["fix_gun"] = str(inc.get("fix_gun", ""))
		rs["fix_mount"] = str(inc.get("fix_mount", ""))
		reasons.append(rs)
	if cm_bad:
		return reasons   # no casemate numbers exist for this hull, so no capacity check
	var s := stats(build)
	if int(s["cp_used"]) > int(s["cp_capacity"]):
		reasons.append(_reason("over_capacity", "hull", "Over capacity: %d / %d CP" % [int(s["cp_used"]), int(s["cp_capacity"])], false, ["hull"]))
	return reasons


## The state of one option for the UI, evaluated as "the pending build with this part swapped in":
## `{owned, buy_cost, cp, capacity, blocked, reasons}`. `owned`: the tier is owned; `buy_cost`: cumulative gold from the current
## ownership (0 when owned, always 0 in sandbox); `cp`: what the part costs (0 for a hull); `capacity`: what a hull provides (0 otherwise);
## `reasons`: [method validate] of the swapped build; `blocked`: a hard reason involves this slot (light turret + heavy gun, casemate on a
## light hull). Capacity and gold problems are reported but never block, so several slots can be edited before applying.
func option_status(slot: String, family: String, tier: int) -> Dictionary:
	var row := _row(slot, family, tier)
	if row.is_empty():
		return {"owned": false, "buy_cost": 0, "cp": 0, "capacity": 0, "blocked": true,
			"reasons": [_missing_part_reason(slot, family, tier)]}
	var cand := pending()
	cand[slot] = make_part(family, tier)
	var buy := 0
	if _mode == MODE_DEMO and not (slot == "turret" and bool(cand.get("casemate", false))):   # a casemate build does not buy the turret
		var owned := owned_max_tier(slot, family)
		for t in range(owned + 1, tier + 1):
			buy += int(_row(slot, family, t).get("price", 0))
	return _status(row, owned_max_tier(slot, family) >= tier, buy, cand, slot)


## Like [method option_status] for the casemate toggle: [param on] true evaluates "the pending build with the casemate on", false "with the turret".
## `cp` is the casemate's CP for the pending hull (0 when the hull cannot carry one), `buy_cost` is always 0, `owned` true.
func casemate_option_status(on: bool) -> Dictionary:
	var cand := pending()
	cand["casemate"] = on
	var row := {}
	if on:
		row = _casemate_row(str(cand["hull"]["family"]), int(cand["hull"]["tier"]))
	return _status(row, true, 0, cand, "casemate")


## The numbers of a build: `{cp_used, cp_capacity, hp, protection, mobility, vision, turn, firepower, utility}`. `hp` is hull + turret
## (or casemate); `protection` is `weights.hull * hull + weights.turret * (turret or casemate)` (a float); `mobility` is the hull's plus the engine's bonus.
## Parts that do not exist count 0.
func stats(build: Dictionary) -> Dictionary:
	var hull := _build_row(build, "hull")
	var mount := _mount_row(build)
	var gun := _build_row(build, "gun")
	var engine := _build_row(build, "engine")
	var radio := _build_row(build, "radio")
	var w: Dictionary = _rules().get("protection_weights", {})
	return {
		"cp_used": int(mount.get("cp", 0)) + int(gun.get("cp", 0)) + int(engine.get("cp", 0)) + int(radio.get("cp", 0)),
		"cp_capacity": int(hull.get("capacity", 0)),
		"hp": int(hull.get("hp", 0)) + int(mount.get("hp", 0)),
		"protection": float(w.get("hull", 0.0)) * float(hull.get("protection", 0)) + float(w.get("turret", 0.0)) * float(mount.get("protection", 0)),
		"mobility": int(hull.get("mobility", 0)) + int(engine.get("mobility", 0)),
		"vision": int(mount.get("vision", 0)),
		"turn": int(mount.get("turn", 0)),
		"firepower": int(gun.get("firepower", 0)),
		"utility": int(radio.get("utility", 0)),
	}


## Per stat of [method stats]: `{from, to, delta}` (`to - from`) of build [param from_build] to [param to_build].
func compare(from_build: Dictionary, to_build: Dictionary) -> Dictionary:
	var a := stats(from_build)
	var b := stats(to_build)
	var out: Dictionary = {}
	for k in STAT_KEYS:
		out[k] = {"from": a[k], "to": b[k], "delta": b[k] - a[k]}
	return out


## Applies the pending build **atomically**: `{ok, reasons, spent, bought}`. It must pass [method validate] (rules, capacity, gold);
## then every unowned part is bought (gold deducted in demo, `bought` = the items of [method purchase_cost]), equipped := pending.
## On failure nothing changes (`ok` false, `reasons` filled). With the casemate on, an unowned pending turret is not bought: the
## equipped turret keeps its family and drops to the highest owned tier of it, or to the starter turret (T0) when that is below T1
## (nothing of the family owned, or the pending entry is a stale `(family, 0)` of a family without a T0, e.g. a recalled old build).
func apply() -> Dictionary:
	var s := _st()
	var pend: Dictionary = s["pending"]
	var reasons := validate(pend)
	if not reasons.is_empty():
		return {"ok": false, "reasons": reasons, "spent": 0, "bought": []}
	var cost := purchase_cost(pend)
	var owned: Dictionary = s["owned"]
	for it: Dictionary in cost["items"]:
		var key := _key(str(it["slot"]), str(it["family"]))
		owned[key] = maxi(int(owned.get(key, 0)), int(it["tier"]))
	s["gold"] = int(s["gold"]) - int(cost["gold"])
	var eq := _copy_build(pend)
	if bool(eq.get("casemate", false)):
		var tf := str(eq["turret"]["family"])
		var kept := mini(int(eq["turret"]["tier"]), owned_max_tier("turret", tf))
		if kept < 1 and tf != starter_family("turret"):
			eq["turret"] = make_part(starter_family("turret"), 0)   # nothing of that family is owned (no T0 outside the starter family)
		else:
			eq["turret"] = make_part(tf, kept)
	s["equipped"] = eq
	s["pending"] = _copy_build(eq)
	return {"ok": true, "reasons": [], "spent": int(cost["gold"]), "bought": cost["items"]}


# --- saved builds -------------------------------------------------------------------------------------------------

## Saves a copy of the **pending** build under [param name] (empty: "Build 1", "Build 2", ...; the number is a per-session counter and is not reused after a delete). Returns its index.
func save_build(name: String = "") -> int:
	var n := name
	if n == "":
		_save_counter += 1
		n = "Build %d" % _save_counter
	_saves.append({"name": n, "build": _copy_build(_st()["pending"])})
	return _saves.size() - 1


## The saved builds, `[{name, build}]` (copies), shared by both modes.
func saves() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in _saves:
		out.append({"name": s["name"], "build": _copy_build(s["build"])})
	return out


## Pending := saved build [param index] (no purchase until [method apply]). False for a bad index.
func recall(index: int) -> bool:
	if index < 0 or index >= _saves.size():
		return false
	_st()["pending"] = _copy_build(_saves[index]["build"])
	return true


## Removes saved build [param index]. False for a bad index.
func delete_save(index: int) -> bool:
	if index < 0 or index >= _saves.size():
		return false
	_saves.remove_at(index)
	return true


## A 64-bit hash of the whole state (both modes, saves, current mode) for determinism tests.
func state_hash() -> int:
	var ctx := HashCtx.new()
	ctx.put_string(_mode)
	for m in [MODE_DEMO, MODE_SANDBOX]:
		if not _states.has(m):
			continue
		var s: Dictionary = _states[m]
		ctx.put_int(int(s["gold"]))
		var owned: Dictionary = s["owned"]
		var keys := owned.keys()
		keys.sort()
		for k: String in keys:
			ctx.put_string(k)
			ctx.put_int(int(owned[k]))
		_hash_build(ctx, s["equipped"])
		_hash_build(ctx, s["pending"])
	ctx.put_int(_save_counter)
	for sv in _saves:
		ctx.put_string(str(sv["name"]))
		_hash_build(ctx, sv["build"])
	return ctx.digest()


# --- data validation (tools/validate_data.gd) ---------------------------------------------------------------------

## Structural check of a parsed `playground.json`; problems as readable lines, empty = fine. Never crashes on malformed input (wrong types
## give errors). Checks: keys and types, whole non-negative numbers, 6 tiers per family (a full row each, except the `null` T0 of every non-starter family), the starter family's tier 0 free, prices not falling with tier,
## hull capacity rising with tier and family weight, hull mobility falling with tier (heavy the most), casemate cp in (0, matching turret cp),
## rules, the demo budget buying at least the cheapest tier 1 part, `rules.starter_family` (a family per slot, the only one with a T0) and that the starter build is made of those starters and is valid.
static func validate_data(d: Dictionary) -> PackedStringArray:
	var errs := PackedStringArray()
	var rel := "garage/playground.json"
	for k in ["tiers", "slots", "casemate", "rules", "source"]:
		if not d.has(k):
			errs.append("%s: missing key '%s'" % [rel, k])
	if not errs.is_empty():
		return errs
	if not (d["source"] is String) or str(d["source"]) == "":
		errs.append("%s: 'source' must be a non-empty string" % rel)
	if not (d["tiers"] is Array):
		errs.append("%s: 'tiers' must be an array of the tier numbers" % rel)
		return errs
	var tiers: Array = d["tiers"]
	var n := tiers.size()
	if n < 2:
		errs.append("%s: tiers needs at least 2 entries" % rel)
		return errs
	for i in n:
		if not _is_whole(tiers[i]) or int(tiers[i]) != i:
			errs.append("%s: tiers must be the whole numbers 0..%d in order" % [rel, n - 1])
			return errs
	for k in ["slots", "casemate", "rules"]:
		if not (d[k] is Dictionary):
			errs.append("%s: '%s' must be an object" % [rel, k])
	if not errs.is_empty():
		return errs
	var slots: Dictionary = d["slots"]
	var need := {
		"hull": ["price", "capacity", "mobility", "hp", "protection"],
		"turret": ["price", "cp", "hp", "protection", "vision", "turn"],
		"gun": ["price", "cp", "firepower"],
		"engine": ["price", "cp", "mobility"],
		"radio": ["price", "cp", "utility"],
	}
	var rules_in: Dictionary = d["rules"]
	var sf_in: Variant = rules_in.get("starter_family")
	if not (sf_in is Dictionary):
		errs.append("%s: rules.starter_family is missing (an object: slot -> the family that has tier 0)" % rel)
	else:
		for k: Variant in sf_in:
			if not (k is String) or not need.has(k):
				errs.append("%s: rules.starter_family has an unknown slot '%s'" % [rel, str(k)])
	var starters: Dictionary = {}   # slot -> its starter family ("" = unknown, reported)
	for slot: String in SLOTS:
		if not (slots.get(slot) is Dictionary) or (slots[slot] as Dictionary).is_empty():
			errs.append("%s: slots.%s needs at least one family" % [rel, slot])
			continue
		var fams: Dictionary = slots[slot]
		var starter := ""
		var listed: Variant = (sf_in as Dictionary).get(slot) if sf_in is Dictionary else null
		if listed != null:
			if listed is String and fams.has(listed):
				starter = str(listed)
			else:
				errs.append("%s: rules.starter_family.%s must name a %s family" % [rel, slot, slot])
		elif fams.size() == 1:
			starter = str(fams.keys()[0])   # a single family is its own starter
		elif sf_in is Dictionary:
			errs.append("%s: rules.starter_family.%s is missing" % [rel, slot])
		starters[slot] = starter
		for fam: Variant in fams:
			var t0 := "any" if starter == "" else ("full" if str(fam) == starter else "none")
			errs.append_array(_check_family(fams[fam], "%s: slots.%s.%s" % [rel, slot, str(fam)], need[slot], n, true, t0))
	for slot: Variant in slots:
		if not need.has(str(slot)):
			errs.append("%s: unknown slot '%s'" % [rel, str(slot)])
	if not errs.is_empty():
		return errs
	# prices never fall with tier (every row is a whole non-negative number here)
	var cheapest_t1 := -1
	for slot: String in SLOTS:
		var fams: Dictionary = slots[slot]
		for fam: String in fams:
			var rows: Array = fams[fam]["tiers"]
			for t in range(_first_tier(rows) + 1, n):
				if int(rows[t]["price"]) < int(rows[t - 1]["price"]):
					errs.append("%s: slots.%s.%s price must not fall with tier (tier %d)" % [rel, slot, fam, t])
			if cheapest_t1 < 0 or int(rows[1]["price"]) < cheapest_t1:
				cheapest_t1 = int(rows[1]["price"])
	# hull monotonic constraints
	var hulls: Dictionary = slots["hull"]
	for fam: String in hulls:
		var rows: Array = hulls[fam]["tiers"]
		for t in range(_first_tier(rows) + 1, n):
			if int(rows[t]["capacity"]) <= int(rows[t - 1]["capacity"]):
				errs.append("%s: slots.hull.%s capacity must rise with tier (tier %d)" % [rel, fam, t])
			if int(rows[t]["mobility"]) >= int(rows[t - 1]["mobility"]):
				errs.append("%s: slots.hull.%s mobility must fall with tier (tier %d)" % [rel, fam, t])
	if hulls.has("light") and hulls.has("medium") and hulls.has("heavy"):
		for t in n:   # compared where all three exist (a family without T0 starts at tier 1)
			if not (hulls["light"]["tiers"][t] is Dictionary and hulls["medium"]["tiers"][t] is Dictionary and hulls["heavy"]["tiers"][t] is Dictionary):
				continue
			var cl := int(hulls["light"]["tiers"][t]["capacity"])
			var cmed := int(hulls["medium"]["tiers"][t]["capacity"])
			var ch := int(hulls["heavy"]["tiers"][t]["capacity"])
			if not (cl < cmed and cmed < ch):
				errs.append("%s: slots.hull capacity must be light < medium < heavy at tier %d" % [rel, t])
		var drop_l := int(hulls["light"]["tiers"][1]["mobility"]) - int(hulls["light"]["tiers"][n - 1]["mobility"])   # from tier 1: every family has it
		var drop_m := int(hulls["medium"]["tiers"][1]["mobility"]) - int(hulls["medium"]["tiers"][n - 1]["mobility"])
		var drop_h := int(hulls["heavy"]["tiers"][1]["mobility"]) - int(hulls["heavy"]["tiers"][n - 1]["mobility"])
		if not (drop_h > drop_m and drop_m > drop_l):
			errs.append("%s: slots.hull mobility must decline steepest for heavy, then medium, then light" % rel)
	# casemate
	var cm: Dictionary = d["casemate"]
	var allowed: Array = []
	if cm.get("allowed_hulls") is Array:
		allowed = cm["allowed_hulls"]
	var cfams: Dictionary = {}
	if cm.get("families") is Dictionary:
		cfams = cm["families"]
	else:
		errs.append("%s: casemate.families must be an object" % rel)
	if allowed.is_empty():
		errs.append("%s: casemate.allowed_hulls must list hull families" % rel)
	for h: Variant in allowed:
		var hs := str(h)
		if not (h is String) or not hulls.has(hs):
			errs.append("%s: casemate.allowed_hulls %s is not a hull family" % [rel, hs])
			continue
		if hs == str(starters.get("hull", "")):
			errs.append("%s: casemate.allowed_hulls %s is the starter hull family (the casemate has no tier 0)" % [rel, hs])
			continue
		if not cfams.has(hs) or not (slots["turret"] as Dictionary).has(hs):
			errs.append("%s: casemate.families needs '%s' (and a turret family of that name to compare with)" % [rel, hs])
			continue
		var crows := _check_family(cfams[hs], "%s: casemate.families.%s" % [rel, hs], ["cp", "hp", "protection", "vision", "turn"], n, false, "none")
		errs.append_array(crows)
		if not crows.is_empty():
			continue
		for t in n:
			if not (cfams[hs]["tiers"][t] is Dictionary) or not (slots["turret"][hs]["tiers"][t] is Dictionary):
				continue   # tier 0: the casemate follows a hull, and no non-starter hull has a T0
			var crow: Dictionary = cfams[hs]["tiers"][t]
			var cc := int(crow["cp"])
			var tc := int(slots["turret"][hs]["tiers"][t]["cp"])
			if cc <= 0 or cc >= tc:
				errs.append("%s: casemate.families.%s tier %d cp must be above 0 and below the matching turret's (%d)" % [rel, hs, t, tc])
			if crow.has("price") and not (_is_whole(crow["price"]) and int(crow["price"]) == 0):
				errs.append("%s: casemate.families.%s tier %d price must be 0 (it is never bought)" % [rel, hs, t])
	for f: Variant in cfams:
		if not allowed.has(f):
			errs.append("%s: casemate.families.%s is not in allowed_hulls" % [rel, str(f)])
	# rules
	var rules: Dictionary = d["rules"]
	var w: Variant = rules.get("protection_weights")
	if not (w is Dictionary) or not _is_num((w as Dictionary).get("hull")) or not _is_num((w as Dictionary).get("turret")):
		errs.append("%s: rules.protection_weights needs numbers hull and turret" % rel)
	elif float(w["hull"]) < 0.0 or float(w["turret"]) < 0.0 or absf(float(w["hull"]) + float(w["turret"]) - 1.0) > 1.0e-9:
		errs.append("%s: rules.protection_weights must be non-negative and sum to 1" % rel)
	var inc: Variant = rules.get("incompatible")
	if not (inc is Array):
		errs.append("%s: rules.incompatible must be an array" % rel)
	else:
		var seen_pairs: Dictionary = {}
		for i in (inc as Array).size():
			var r: Variant = inc[i]
			if not (r is Dictionary) or not (r.get("mount") is String) or not (r.get("gun") is String) or not (r.get("text") is String) \
					or not ((slots["turret"] as Dictionary).has(r["mount"]) or r["mount"] == "casemate") \
					or not (slots["gun"] as Dictionary).has(r["gun"]) or str(r["text"]) == "":
				errs.append("%s: rules.incompatible[%d] needs a mount (turret family or 'casemate'), a known gun family and text" % [rel, i])
				continue
			var pair := "%s/%s" % [r["mount"], r["gun"]]
			if seen_pairs.has(pair):
				errs.append("%s: rules.incompatible[%d] repeats the pair mount %s / gun %s (first at [%d])" % [rel, i, r["mount"], r["gun"], int(seen_pairs[pair])])
			seen_pairs[pair] = i
			for hk in ["fix_gun", "fix_mount"]:
				if r.has(hk) and not (r[hk] is String):
					errs.append("%s: rules.incompatible[%d].%s must be a string" % [rel, i, hk])
		if errs.is_empty():
			errs.append_array(_check_mount_coverage(slots, inc))
	var budget: Variant = rules.get("demo_budget")
	if not _is_whole(budget) or int(budget) < 0:
		errs.append("%s: rules.demo_budget must be a whole number >= 0" % rel)
	elif int(budget) < cheapest_t1:
		errs.append("%s: rules.demo_budget %d cannot buy the cheapest tier 1 part (%d)" % [rel, int(budget), cheapest_t1])
	var sb: Variant = rules.get("starter_build")
	if not (sb is Dictionary):
		errs.append("%s: rules.starter_build is missing" % rel)
	else:
		for slot in SLOTS:
			var p: Variant = (sb as Dictionary).get(slot)
			if not (p is Dictionary) or not (p.get("family") is String) or not _is_whole(p.get("tier")) or int(p["tier"]) != 0 \
					or not (slots[slot] as Dictionary).has(p["family"]):
				errs.append("%s: rules.starter_build.%s must be a known family at tier 0" % [rel, slot])
			elif str(starters.get(slot, "")) != "" and str(p["family"]) != str(starters[slot]):
				errs.append("%s: rules.starter_build.%s must be the starter family '%s' (only it has tier 0)" % [rel, slot, str(starters[slot])])
		if (sb as Dictionary).has("casemate") and not ((sb as Dictionary)["casemate"] is bool):
			errs.append("%s: rules.starter_build.casemate must be a bool" % rel)
	if not errs.is_empty():
		return errs
	var pg := ModularPlayground.new(d)
	for r in pg.rule_reasons(pg.starter_build()):
		errs.append("%s: rules.starter_build is invalid: %s" % [rel, r["text"]])
	return errs


## Every gun family must fit at least one mount (turret family or `casemate`) and every turret family and the casemate must carry at least one gun family,
## else the family could never be used.
static func _check_mount_coverage(slots: Dictionary, inc: Array) -> PackedStringArray:
	var errs := PackedStringArray()
	var rel := "garage/playground.json"
	var mounts: Array = (slots["turret"] as Dictionary).keys()
	mounts.append("casemate")
	for g: String in slots["gun"]:
		var any := false
		for m: String in mounts:
			var denied := false
			for r: Dictionary in inc:
				if r["mount"] == m and r["gun"] == g:
					denied = true
			any = any or not denied
		if not any:
			errs.append("%s: gun family '%s' fits no turret family and not the casemate (rules.incompatible)" % [rel, g])
	for m: String in mounts:
		var any := false
		for g: String in slots["gun"]:
			var denied := false
			for r: Dictionary in inc:
				if r["mount"] == m and r["gun"] == g:
					denied = true
			any = any or not denied
		if not any:
			errs.append("%s: mount '%s' carries no gun family (rules.incompatible)" % [rel, m])
	return errs


## 0 when tier 0 of [param rows] exists, 1 when it is `null` (the family starts at tier 1).
static func _first_tier(rows: Array) -> int:
	return 0 if rows[0] is Dictionary else 1


## Checks one family block `{name?, tiers: [row x n]}`: every row has all [param keys] as whole numbers >= 0; `price` (when listed) is 0 at tier 0.
## [param t0]: `full` (the starter family: tier 0 must be a row), `none` (any other family: tier 0 must be `null`) or `any` (not checked).
static func _check_family(fam: Variant, where: String, keys: Array, n: int, has_price: bool, t0: String = "any") -> PackedStringArray:
	var errs := PackedStringArray()
	if not (fam is Dictionary) or not ((fam as Dictionary).get("tiers") is Array):
		errs.append("%s: needs a 'tiers' array" % where)
		return errs
	if (fam as Dictionary).has("desc") and (not ((fam as Dictionary)["desc"] is String) or str((fam as Dictionary)["desc"]) == ""):
		errs.append("%s: 'desc' must be a non-empty string" % where)
	var rows: Array = fam["tiers"]
	if rows.size() != n:
		errs.append("%s: tiers has %d rows, need %d" % [where, rows.size(), n])
		return errs
	for t in n:
		if t == 0 and t0 == "none":
			if rows[0] != null:
				errs.append("%s: tier 0 must be null (only the starter family has a tier 0; families branch at tier 1)" % where)
			continue
		if t == 0 and t0 == "any" and rows[0] == null:
			continue
		if not (rows[t] is Dictionary):
			errs.append("%s: tier %d must be %s" % [where, t, "an object" if t > 0 or t0 != "full" else "an object (the starter family needs a tier 0)"])
			continue
		for k: String in keys:
			var v: Variant = (rows[t] as Dictionary).get(k)
			if not _is_whole(v):
				errs.append("%s: tier %d '%s' must be a whole number" % [where, t, k])
			elif int(v) < 0:
				errs.append("%s: tier %d '%s' must be >= 0" % [where, t, k])
		if has_price and t == 0 and _is_whole((rows[t] as Dictionary).get("price")) and int((rows[t] as Dictionary)["price"]) != 0:
			errs.append("%s: tier 0 is the free starter, price must be 0" % where)
	return errs


## True for an int, or a finite float with no fraction (and a magnitude an int holds safely).
static func _is_whole(v: Variant) -> bool:
	if v is int:
		return true
	return v is float and is_finite(v) and absf(v) < 9.0e15 and v == floorf(v)


static func _is_num(v: Variant) -> bool:
	return (v is int) or (v is float and is_finite(v))


# --- internals ---------------------------------------------------------------------------------------------------

## A deep copy of [param v] with whole-number floats (what the JSON parser gives for every number) turned into ints.
static func _intify(v: Variant) -> Variant:
	if v is Dictionary:
		var out: Dictionary = {}
		for k: Variant in v:
			out[k] = _intify(v[k])
		return out
	if v is Array:
		var arr: Array = []
		for x: Variant in v:
			arr.append(_intify(x))
		return arr
	if _is_whole(v) and v is float:
		return int(v)
	return v


## The `rules.incompatible` entry forbidding [param gun_family] on [param mount], empty when allowed.
func _incompatibility(mount: String, gun_family: String) -> Dictionary:
	var list: Variant = _rules().get("incompatible")
	if list is Array:
		for r: Variant in list:
			if r is Dictionary and str(r.get("mount", "")) == mount and str(r.get("gun", "")) == gun_family:
				return r
	return {}


func _rules() -> Dictionary:
	var r: Variant = _data.get("rules")
	return r if r is Dictionary else {}


func _st() -> Dictionary:
	if _states.has(_mode):
		return _states[_mode]
	return _empty_state


func _key(slot: String, family: String) -> String:
	return "%s/%s" % [slot, family]


func _slot_families(slot: String) -> Dictionary:
	var slots: Variant = _data.get("slots")
	if not (slots is Dictionary):
		return {}
	var fams: Variant = (slots as Dictionary).get(slot)
	return fams if fams is Dictionary else {}


func _row(slot: String, family: String, tier: int) -> Dictionary:
	var fams := _slot_families(slot)
	if not fams.has(family):
		return {}
	return _tier_row(fams[family], tier)


## Row [param tier] of a family block `{tiers: [...]}`, empty when the block is malformed or the tier is out of range.
func _tier_row(fam: Variant, tier: int) -> Dictionary:
	if not (fam is Dictionary) or not ((fam as Dictionary).get("tiers") is Array):
		return {}
	var rows: Array = fam["tiers"]
	if tier < 0 or tier >= rows.size() or not (rows[tier] is Dictionary):
		return {}
	return rows[tier]


func _casemate_row(hull_family: String, tier: int) -> Dictionary:
	var cm: Variant = _data.get("casemate")
	if not (cm is Dictionary) or not casemate_hulls().has(hull_family) or not ((cm as Dictionary).get("families") is Dictionary):
		return {}
	var fams: Dictionary = cm["families"]
	if not fams.has(hull_family):
		return {}
	return _tier_row(fams[hull_family], tier)


func _build_row(build: Dictionary, slot: String) -> Dictionary:
	var part: Variant = build.get(slot)
	if not (part is Dictionary):
		return {}
	return _row(slot, str(part.get("family", "")), int(part.get("tier", -1)))


## The turret row, or the casemate row (hull family and tier) when the build's casemate is on.
func _mount_row(build: Dictionary) -> Dictionary:
	if bool(build.get("casemate", false)):
		var hull: Variant = build.get("hull")
		if not (hull is Dictionary):
			return {}
		return _casemate_row(str(hull.get("family", "")), int(hull.get("tier", -1)))
	return _build_row(build, "turret")


func _status(row: Dictionary, owned: bool, buy: int, cand: Dictionary, slot: String) -> Dictionary:
	var reasons := validate(cand)
	var blocked := false
	for r in reasons:
		if bool(r["hard"]) and (r["slots"] as Array).has(slot):
			blocked = true
	return {"owned": owned, "buy_cost": buy, "cp": int(row.get("cp", 0)), "capacity": int(row.get("capacity", 0)),
		"blocked": blocked, "reasons": reasons}


func _reason(code: String, slot: String, text: String, hard: bool, involved: Array) -> Dictionary:
	return {"code": code, "slot": slot, "text": text, "hard": hard, "slots": involved}


## Why `(slot, family, tier)` is not a part: `no_tier0` for the missing T0 of a known non-starter family, else `unknown_part`.
func _missing_part_reason(slot: String, family: String, tier: int) -> Dictionary:
	var fams := _slot_families(slot)
	if tier == 0 and fams.has(family) and family != starter_family(slot):
		return _reason("no_tier0", slot, missing_part_text(slot, family), true, [slot])
	return _reason("unknown_part", slot, "Unknown %s part" % slot, true, [slot])


func _fresh_state(mode: String) -> Dictionary:
	var owned: Dictionary = {}
	for slot in SLOTS:
		for fam in families(slot):
			owned[_key(slot, fam)] = tier_count() - 1 if mode == MODE_SANDBOX else 0
	var start := starter_build()
	return {
		"gold": demo_budget() if mode == MODE_DEMO else 0,
		"owned": owned,
		"equipped": start,
		"pending": _copy_build(start),
	}


func _copy_build(b: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for slot in SLOTS:
		if b.get(slot) is Dictionary:
			var p: Dictionary = b[slot]
			out[slot] = make_part(str(p.get("family", "")), int(p.get("tier", 0)))
	out["casemate"] = bool(b.get("casemate", false))
	return out


func _hash_build(ctx: HashCtx, b: Dictionary) -> void:
	for slot in SLOTS:
		var p: Dictionary = b.get(slot, {})
		ctx.put_string(str(p.get("family", "")))
		ctx.put_int(int(p.get("tier", 0)))
	ctx.put_bool(bool(b.get("casemate", false)))

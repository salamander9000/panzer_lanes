class_name OwnedFamily
extends RefCounted
## What one tank (seat) owns inside one chassis family: configurations, guns, kits, engines, and the loadout it used last
## (ADR 0036: owned things stay usable and swap for free at the HQ; there is no refund). Gun ids are scoped by configuration
## (`"<configuration>/<gun>"`, see [method gun_key]): the same gun can sit in two configurations.

## Float tolerance of [method has_xp] (accumulated damage XP such as 99.99999999 must pay an upgrade of 100); not a game number.
const XP_EPS: float = 1.0e-6

var configs: Array[String] = []
var guns: Array[String] = []
var kits: Array[String] = []
var engines: Array[String] = []
## `{configuration, gun, kit, engine}` of the last time this family was left (or bought): what a switch back restores.
var last: Dictionary = {"configuration": "", "gun": "", "kit": "", "engine": ""}
## Configuration id -> the gun id last equipped in it (what [code]equip_config[/code] brings back).
var config_gun: Dictionary = {}
## Tank XP of this family ([TankXp]): earned while driving it, spent on its upgrades. Lost with the family when it is sold.
var xp: float = 0.0
## Gold fees paid on this family's XP upgrades (they count for its worth, bounty and sale: [method Economy.family_worth], [method Economy.family_sale_worth]).
var fees_paid: int = 0
## Index of the highest owned hull step (0 = step 1, owned with the tank; owning step k means owning 1..k). The highest owned step is always the
## fitted one (the loadout's `hull`): there is no going back.
var hull_step: int = 0
## Owned unlockable rounds, keys `"<configuration>/<gun>/<round>"` ([method round_key]). A gun's default round is not listed (always owned).
var rounds: Array[String] = []
## `"<configuration>/<gun>"` -> the round id last loaded in that gun (absent = the gun's default round).
var gun_ammo: Dictionary = {}


## The key of gun [param gun] of configuration [param config] in [member guns].
static func gun_key(config: String, gun: String) -> String:
	return "%s/%s" % [config, gun]


## The key of round [param round_id] of gun [param gun] in configuration [param config] in [member rounds].
static func round_key(config: String, gun: String, round_id: String) -> String:
	return "%s/%s/%s" % [config, gun, round_id]


## True when the family has at least [param cost] tank XP (within [constant XP_EPS]). Every XP check of the shop uses it.
func has_xp(cost: int) -> bool:
	return xp + XP_EPS >= float(cost)


func has_config(id: String) -> bool:
	return configs.has(id)


func has_gun(config: String, gun: String) -> bool:
	return guns.has(gun_key(config, gun))


func has_kit(id: String) -> bool:
	return kits.has(id)


func has_engine(id: String) -> bool:
	return engines.has(id)


func has_round(config: String, gun: String, round_id: String) -> bool:
	return rounds.has(round_key(config, gun, round_id))


func add_round(config: String, gun: String, round_id: String) -> void:
	var key := round_key(config, gun, round_id)
	if not rounds.has(key):
		rounds.append(key)


## Notes that [param round_id] is the round loaded in [param gun] of [param config] now ("" = the default round: the note is dropped).
func remember_round(config: String, gun: String, round_id: String) -> void:
	if round_id == "":
		gun_ammo.erase(gun_key(config, gun))
	else:
		gun_ammo[gun_key(config, gun)] = round_id


## The round to load with [param gun] of [param config]: the one last loaded in it while it is still owned, else "" (the default round).
func round_for_gun(config: String, gun: String) -> String:
	var r := str(gun_ammo.get(gun_key(config, gun), ""))
	return r if r != "" and has_round(config, gun, r) else ""


func add_config(id: String) -> void:
	if not configs.has(id):
		configs.append(id)


func add_gun(config: String, gun: String) -> void:
	var key := gun_key(config, gun)
	if not guns.has(key):
		guns.append(key)


func add_kit(id: String) -> void:
	if not kits.has(id):
		kits.append(id)


func add_engine(id: String) -> void:
	if not engines.has(id):
		engines.append(id)


## Notes that [param gun] is the gun in use in [param config] now.
func remember_gun(config: String, gun: String) -> void:
	config_gun[config] = gun


## The gun to equip with configuration [param config]: the last one used in it when it is still owned, else [param stock_gun].
func gun_for_config(config: String, stock_gun: String) -> String:
	var g := str(config_gun.get(config, ""))
	return g if g != "" and has_gun(config, g) else stock_gun


func hash_into(ctx: HashCtx) -> void:
	var cfgs: Array = config_gun.keys()
	cfgs.sort()
	ctx.put_int(cfgs.size())
	for c: String in cfgs:
		ctx.put_string(c)
		ctx.put_string(str(config_gun[c]))
	for list: Array[String] in [configs, guns, kits, engines]:
		ctx.put_int(list.size())
		for id in list:
			ctx.put_string(id)
	for key: String in ["configuration", "gun", "kit", "engine"]:   # `last.hull` / `last.ammo` are not hashed here: `hull_step` / `gun_ammo` (tree state below) cover them
		ctx.put_string(str(last.get(key, "")))
	if has_tree_state():
		# the upgrade tree's state, hashed only when it differs from the default so data without XP keeps its hashes
		ctx.put_string("tree")
		ctx.put_float(xp)
		ctx.put_int(fees_paid)
		ctx.put_int(hull_step)
		ctx.put_int(rounds.size())
		for id in rounds:
			ctx.put_string(id)
		var ammo_keys: Array = gun_ammo.keys()
		ammo_keys.sort()
		ctx.put_int(ammo_keys.size())
		for k: String in ammo_keys:
			ctx.put_string(k)
			ctx.put_string(str(gun_ammo[k]))


## True when any tank-tree field ([member xp], [member fees_paid], [member hull_step], [member rounds], [member gun_ammo]) is not its
## default: only then does [method hash_into] add them.
func has_tree_state() -> bool:
	return xp != 0.0 or fees_paid != 0 or hull_step != 0 or not rounds.is_empty() or not gun_ammo.is_empty()

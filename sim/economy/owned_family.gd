class_name OwnedFamily
extends RefCounted
## What one tank (seat) owns inside one chassis family: configurations, guns, kits, engines, and the loadout it used last
## (ADR 0036: owned things stay usable and swap for free at the HQ; there is no refund). Gun ids are scoped by configuration
## (`"<configuration>/<gun>"`, see [method gun_key]): the same gun can sit in two configurations.

var configs: Array[String] = []
var guns: Array[String] = []
var kits: Array[String] = []
var engines: Array[String] = []
## `{configuration, gun, kit, engine}` of the last time this family was left (or bought): what a switch back restores.
var last: Dictionary = {"configuration": "", "gun": "", "kit": "", "engine": ""}
## Configuration id -> the gun id last equipped in it (what [code]equip_config[/code] brings back).
var config_gun: Dictionary = {}


## The key of gun [param gun] of configuration [param config] in [member guns].
static func gun_key(config: String, gun: String) -> String:
	return "%s/%s" % [config, gun]


func has_config(id: String) -> bool:
	return configs.has(id)


func has_gun(config: String, gun: String) -> bool:
	return guns.has(gun_key(config, gun))


func has_kit(id: String) -> bool:
	return kits.has(id)


func has_engine(id: String) -> bool:
	return engines.has(id)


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
	for key: String in ["configuration", "gun", "kit", "engine"]:
		ctx.put_string(str(last.get(key, "")))

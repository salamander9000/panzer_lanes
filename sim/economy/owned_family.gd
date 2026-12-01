class_name OwnedFamily
extends RefCounted
## What one tank (seat) owns inside one chassis family: configurations, guns, kits, engines, and the loadout it used last
## (ADR 0035: owned things stay usable and swap for free at the HQ; there is no refund). Gun ids are scoped by configuration
## (`"<configuration>/<gun>"`, see [method gun_key]): the same gun can sit in two configurations.

var configs: Array[String] = []
var guns: Array[String] = []
var kits: Array[String] = []
var engines: Array[String] = []
## `{configuration, gun, kit, engine}` of the last time this family was left (or bought): what a switch back restores.
var last: Dictionary = {"configuration": "", "gun": "", "kit": "", "engine": ""}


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


func hash_into(ctx: HashCtx) -> void:
	for list: Array[String] in [configs, guns, kits, engines]:
		ctx.put_int(list.size())
		for id in list:
			ctx.put_string(id)
	for key: String in ["configuration", "gun", "kit", "engine"]:
		ctx.put_string(str(last.get(key, "")))

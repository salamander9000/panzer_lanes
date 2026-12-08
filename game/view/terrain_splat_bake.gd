class_name TerrainSplatBake
extends Resource
## A [TerrainSplat] baked to disk, one file per map (`assets/maps/splat/<map_id>.res`, a binary zstd-compressed resource, lossless): the
## three pictures and what the queries need. Rasterising the ground_c splat takes seconds on a big map; loading the bake takes tens of
## milliseconds, so the map loads fast and identically every time. View only.
##
## **Staleness key** ([method key_for]): SHA-256 over `BAKE_VERSION`, the bytes of `data/maps/<id>.json` and the canonical JSON (sorted keys)
## of the `map.terrain.splat` config the splat is rasterised with. A bake whose stored key differs from the one computed now is ignored and
## the splat is rasterised at runtime (TerrainView warns once: `tools/bake_splat.sh`). Look presets that change the splat config therefore
## simply fall back to the runtime build. Export: the `.res` files are resources and travel with the project; `data/maps/<id>.json` must be
## part of the export too (it is, as the game reads it), otherwise the key is "" and the runtime build is used.

## Folder of the baked files.
const DIR: String = "res://assets/maps/splat"
const MAP_DIR: String = "res://data/maps"

## The staleness key the splat was baked under.
@export var key: String = ""
@export var size: Vector2i = Vector2i.ZERO
@export var origin: Vector2 = Vector2.ZERO
@export var extent: Vector2 = Vector2.ONE
@export var a: PackedByteArray = PackedByteArray()
@export var b: PackedByteArray = PackedByteArray()
## Empty when the splat has no picture C (`track.enabled` false).
@export var c: PackedByteArray = PackedByteArray()
@export var track_on: bool = false
@export var track_max: float = 10.0


## The file of the bake of [param map_id].
static func path_for(map_id: String) -> String:
	return "%s/%s.res" % [DIR, map_id]


## The staleness key of [param map_id] rasterised with [param splat_cfg] (= `world.json` `map.terrain.splat`); `""` when `data/maps/<id>.json`
## cannot be read (a map that is not a shipped file, e.g. a test map: it has no bake).
static func key_for(map_id: String, splat_cfg: Dictionary) -> String:
	var map_path := "%s/%s.json" % [MAP_DIR, map_id]
	if map_id == "" or not FileAccess.file_exists(map_path):
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(("splat-bake-v%d\n" % TerrainSplat.BAKE_VERSION).to_utf8_buffer())
	ctx.update(FileAccess.get_file_as_bytes(map_path))
	ctx.update("\n".to_utf8_buffer())
	ctx.update(JSON.stringify(splat_cfg, "", true).to_utf8_buffer())
	return ctx.finish().hex_encode()


## What [method load_for] found: `splat` (null unless `state` is `fresh`) and `state`: `fresh` (loaded), `stale` (a file with another key),
## `missing` (no file), `unkeyed` (no map file, so no key: nothing to bake).
class Loaded extends RefCounted:
	var splat: TerrainSplat = null
	var state: String = "missing"


## Loads the bake of [param map_id] (the file [param path], default [method path_for]) when it exists and its key equals [method key_for] of
## [param splat_cfg].
static func load_for(map_id: String, splat_cfg: Dictionary, path: String = "") -> Loaded:
	var out := Loaded.new()
	var want := key_for(map_id, splat_cfg)
	if want == "":
		out.state = "unkeyed"
		return out
	if path == "":
		path = path_for(map_id)
	if not ResourceLoader.exists(path):
		return out
	var bake := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainSplatBake
	if bake == null or bake.key != want:
		out.state = "stale"
		return out
	out.splat = TerrainSplat.from_bake(bake)
	out.state = "fresh"
	return out


## Writes the bake of [param splat] (rasterised from [param map_id] with [param splat_cfg]) to [param path] (default [method path_for]).
## Returns the error code.
static func save(splat: TerrainSplat, map_id: String, splat_cfg: Dictionary, path: String = "") -> Error:
	var bake := splat.to_bake()
	bake.key = key_for(map_id, splat_cfg)
	if bake.key == "":
		return ERR_FILE_NOT_FOUND
	if path == "":
		path = path_for(map_id)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	return ResourceSaver.save(bake, path, ResourceSaver.FLAG_COMPRESS)

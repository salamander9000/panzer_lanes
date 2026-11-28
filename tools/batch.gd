extends SceneTree
## Headless AI-vs-AI batch tool (design/specs/ai_and_balance.md#batch-tool). Run via tools/batch.sh.
## Skeleton: parses and checks the command line; the batches themselves come with roadmap 1.7.

const USAGE := """usage:
  tools/batch.sh duel --a <tank> --b <tank> [--runs N] [--seed N] [--start headon|flank|random] [--level easy|normal|hard]
  tools/batch.sh match [--runs N] [--seed N] [--roster mirror|sides] [--bots 3v3]"""

## mode -> option -> allowed values ("int" = integer >= 0, "id" = lowercase id, "bots" = NvN, else a list)
const OPTIONS := {
	"duel": {
		"a": "id", "b": "id", "runs": "int", "seed": "int",
		"start": ["headon", "flank", "random"], "level": ["easy", "normal", "hard"],
	},
	"match": {
		"runs": "int", "seed": "int", "roster": ["mirror", "sides"], "bots": "bots",
	},
}
const REQUIRED := {"duel": ["a", "b"], "match": []}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var parsed := _parse(args)
	if parsed.has("error"):
		printerr("batch: " + str(parsed["error"]))
		printerr(USAGE)
		quit(1)
		return
	print("batch %s %s: not implemented yet (roadmap 1.7)" % [parsed["mode"], JSON.stringify(parsed["opts"])])
	quit(2)


## Returns {mode, opts} or {error}.
func _parse(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return {"error": "missing mode (duel or match)"}
	var mode := args[0]
	if not OPTIONS.has(mode):
		return {"error": "unknown mode '%s' (duel or match)" % mode}
	var allowed: Dictionary = OPTIONS[mode]
	var opts := {}
	var i := 1
	while i < args.size():
		var arg := args[i]
		if not arg.begins_with("--"):
			return {"error": "unexpected argument '%s'" % arg}
		var key := arg.substr(2)
		if not allowed.has(key):
			return {"error": "unknown option '%s' for %s" % [arg, mode]}
		if i + 1 >= args.size():
			return {"error": "option %s needs a value" % arg}
		var value := args[i + 1]
		var spec: Variant = allowed[key]
		if spec is Array:
			if not (spec as Array).has(value):
				return {"error": "%s must be one of %s, got '%s'" % [arg, ", ".join(spec), value]}
		elif spec == "int":
			if not value.is_valid_int() or value.to_int() < 0:
				return {"error": "%s must be a whole number >= 0, got '%s'" % [arg, value]}
		elif spec == "id":
			if not _is_id(value):
				return {"error": "%s must be a lowercase id, got '%s'" % [arg, value]}
		elif spec == "bots":
			var parts := value.split("v")
			if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
				return {"error": "%s must look like 3v3, got '%s'" % [arg, value]}
		if opts.has(key):
			return {"error": "option %s given twice" % arg}
		opts[key] = value
		i += 2
	for key: String in REQUIRED[mode]:
		if not opts.has(key):
			return {"error": "%s needs --%s" % [mode, key]}
	return {"mode": mode, "opts": opts}


func _is_id(s: String) -> bool:
	if s.is_empty():
		return false
	for c in s:
		if not (c >= "a" and c <= "z") and not (c >= "0" and c <= "9") and c != "_":
			return false
	return true

extends GutTest
## tools/check_local_only.sh, the guard of the public repo: reference audio (ref_* banks of copyrighted games, `crew_voices_game`) must never
## be tracked, by path or by content. Run on lists of paths and temp-dir files of our own (CHECK_LOCAL_ONLY_LIST), never on real reference audio.

const Util := preload("res://tests/unit/crew_voice_util.gd")
const ROOT := "user://crew_voice_test_guard"

var _dir: String


func before_each() -> void:
	Util.wipe(ROOT)
	DirAccess.make_dir_recursive_absolute(ROOT.path_join("local/ref_wt_en"))
	DirAccess.make_dir_recursive_absolute(ROOT.path_join("repo"))
	_dir = ProjectSettings.globalize_path(ROOT)


func after_each() -> void:
	Util.wipe(ROOT)


## Runs the guard on [param paths] as the tracked list, with the local dir [param local_dir] ("" = a dir that does not exist); returns {code, out}.
func _run(paths: Array[String], local_dir: String = "") -> Dictionary:
	var list := _dir.path_join("list.txt")
	var f := FileAccess.open(list, FileAccess.WRITE)
	f.store_string("\n".join(paths) + "\n")
	f.close()
	var out: Array = []
	var script := ProjectSettings.globalize_path("res://tools/check_local_only.sh")
	var code := OS.execute("bash", ["-c", "cd '%s' && CHECK_LOCAL_ONLY_LIST='%s' PL_LOCAL_AUDIO_DIR='%s' '%s' 2>&1" % [
		ProjectSettings.globalize_path("res://"), list, local_dir if local_dir != "" else _dir.path_join("no_such_dir"), script]], out, true)
	return {"code": code, "out": "".join(out)}


func _write(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()


func test_the_repo_itself_is_clean() -> void:
	var out: Array = []
	var code := OS.execute("bash", ["-c", "cd '%s' && tools/check_local_only.sh 2>&1" % ProjectSettings.globalize_path("res://")], out, true)
	assert_eq(code, 0, "".join(out))


func test_ordinary_paths_pass_and_a_missing_local_dir_is_fine() -> void:
	var r := _run(["assets/audio/voice/ours_ic_de/spotted_01.ogg", "data/view/crew_voice.json", "design/specs/crew_voice.md"] as Array[String])
	assert_eq(r["code"], 0, r["out"])
	assert_string_contains(r["out"], "OK")


func test_a_ref_bank_under_audio_voice_fails() -> void:
	var r := _run(["assets/audio/voice/ref_wt_en/spotted_01.ogg"] as Array[String])
	assert_eq(r["code"], 1)
	assert_string_contains(r["out"], "ref_wt_en")
	assert_eq(_run(["assets/audio/voice/ref_new_game/manifest.json"] as Array[String])["code"], 1, "any ref_* there, even one the data does not know")


func test_a_bank_id_or_the_cache_dir_name_anywhere_in_a_path_fails() -> void:
	assert_eq(_run(["tests/fixtures/ref_ro2_ru/x.ogg"] as Array[String])["code"], 1, "a local bank id as a path component")
	assert_eq(_run(["review/crew_voices_game/ref_wt_de/x.ogg"] as Array[String])["code"], 1)
	assert_eq(_run(["somewhere/crew_voices_game/note.txt"] as Array[String])["code"], 1)
	assert_eq(_run(["assets/audio/voice/ours_ic_de/ref_ro2.txt"] as Array[String])["code"], 0, "a FILE name is not a bank folder")


func test_a_tracked_copy_of_a_local_file_fails_even_when_renamed() -> void:
	var secret := Util.tone()   # our own tone standing in for a reference clip: 3.9 KB, above the size floor
	_write(_dir.path_join("local/ref_wt_en/spotted_01.ogg"), secret)
	_write(_dir.path_join("repo/innocent_name.bin"), secret)
	_write(_dir.path_join("repo/other.bin"), "something else entirely".to_utf8_buffer())
	var local := _dir.path_join("local")
	var bad := _run([_dir.path_join("repo/innocent_name.bin")] as Array[String], local)
	assert_eq(bad["code"], 1, bad["out"])
	assert_string_contains(bad["out"], "same content")
	var fine := _run([_dir.path_join("repo/other.bin")] as Array[String], local)
	assert_eq(fine["code"], 0, fine["out"])


func test_tiny_files_are_not_compared() -> void:
	_write(_dir.path_join("local/ref_wt_en/m.json"), "{}".to_utf8_buffer())
	_write(_dir.path_join("repo/empty_marker.json"), "{}".to_utf8_buffer())
	assert_eq(_run([_dir.path_join("repo/empty_marker.json")] as Array[String], _dir.path_join("local"))["code"], 0, "a 2-byte file could match by accident")

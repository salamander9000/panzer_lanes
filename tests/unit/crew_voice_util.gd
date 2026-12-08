extends RefCounted
## Helpers of the crew voice tests: temp-dir bank fixtures made of a tiny tone clip of our own (tests/fixtures/crew_voice/tone.ogg.bin,
## ffmpeg sine, 0.15 s). Never reads real reference audio.

const TONE_PATH: String = "res://tests/fixtures/crew_voice/tone.ogg.bin"


static func tone() -> PackedByteArray:
	return FileAccess.get_file_as_bytes(TONE_PATH)


## A bank folder [param bank_id] under [param base]: clips `<callout>_NN.ogg` (the tone) for every `{callout: count}`, a manifest naming them;
## the callouts in [param unwritten] are named in the manifest but their files are not written. Returns the bank folder.
static func make_bank(base: String, bank_id: String, language: String, callouts: Dictionary, unwritten: Array = []) -> String:
	var dir := base.path_join(bank_id)
	DirAccess.make_dir_recursive_absolute(dir)
	var manifest_callouts := {}
	for callout: String in callouts:
		var files: Array = []
		for i in int(callouts[callout]):
			var name := "%s_%02d.ogg" % [callout, i + 1]
			files.append(name)
			if callout not in unwritten:
				var f := FileAccess.open(dir.path_join(name), FileAccess.WRITE)
				f.store_buffer(tone())
				f.close()
		manifest_callouts[callout] = files
	var m := FileAccess.open(dir.path_join("manifest.json"), FileAccess.WRITE)
	m.store_string(JSON.stringify({"bank_id": bank_id, "language": language, "label": bank_id, "callouts": manifest_callouts,
		"clips": {}, "notes": "test fixture"}))
	m.close()
	return dir


## Removes [param path] and everything under it.
static func wipe(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for sub in DirAccess.get_directories_at(path):
		wipe(path.path_join(sub))
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)


## Bytes of a mono 16-bit PCM WAV with [param frames] silent frames at [param rate].
static func wav16(frames: int, rate: int = 22050) -> PackedByteArray:
	var b := PackedByteArray()
	var data_size := frames * 2
	b.append_array("RIFF".to_ascii_buffer())
	b.resize(b.size() + 4)
	b.encode_u32(4, 36 + data_size)
	b.append_array("WAVEfmt ".to_ascii_buffer())
	var fmt := PackedByteArray()
	fmt.resize(20)
	fmt.encode_u32(0, 16)
	fmt.encode_u16(4, 1)
	fmt.encode_u16(6, 1)
	fmt.encode_u32(8, rate)
	fmt.encode_u32(12, rate * 2)
	fmt.encode_u16(16, 2)
	fmt.encode_u16(18, 16)
	b.append_array(fmt)
	b.append_array("data".to_ascii_buffer())
	var sz := PackedByteArray()
	sz.resize(4)
	sz.encode_u32(0, data_size)
	b.append_array(sz)
	var data := PackedByteArray()
	data.resize(data_size)
	b.append_array(data)
	return b

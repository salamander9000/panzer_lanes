#!/usr/bin/env bash
# Guard for LOCAL-ONLY reference audio (design/process/ASSETS.md "Local-only reference audio"): the repo is public, the reference voice banks
# (ref_*, copyrighted games the owner has) live outside it and must never be tracked. Exit 1 when
#   1. git tracks a path with a component named like a local-only bank: `ref_*` anywhere under an `audio/voice` dir, any component
#      equal to a `where: "local"` bank id of data/view/crew_voice.json, or a component `crew_voices_game`;
#   2. the local dir exists and a tracked file has the same content (sha256) as a file in it (a renamed copy).
# The local dir is $PL_LOCAL_AUDIO_DIR, else `local_dir_default` of data/view/crew_voice.json. A missing dir passes (nothing to compare).
# Usage: tools/check_local_only.sh        (called by tools/validate_data.sh; tests/unit/test_crew_voice_local_only.gd runs it on a list)
set -euo pipefail
cd "$(dirname "$0")/.."

# The tracked files: `git ls-files`, or (tests) the newline-separated paths of the file $CHECK_LOCAL_ONLY_LIST.
if [[ -z "${CHECK_LOCAL_ONLY_LIST:-}" ]] && ! git rev-parse --git-dir >/dev/null 2>&1; then
	echo "check_local_only: not a git checkout, skipped"
	exit 0
fi

{
	if [[ -n "${CHECK_LOCAL_ONLY_LIST:-}" ]]; then tr '\n' '\0' < "$CHECK_LOCAL_ONLY_LIST"; else git ls-files -z; fi
} | python3 -c '
import hashlib, json, os, re, sys

tracked = [p for p in sys.stdin.buffer.read().decode("utf-8", "surrogateescape").split("\0") if p]
cfg = {}
try:
	with open("data/view/crew_voice.json", encoding="utf-8") as f:
		cfg = json.load(f)
except (OSError, ValueError):
	pass
local_ids = set()
for s in cfg.get("voice_sets", []):
	if isinstance(s, dict) and s.get("where") == "local":
		local_ids.update(b for b in s.get("banks", []) if isinstance(b, str))
bad = []
for path in tracked:
	parts = path.split("/")
	if "crew_voices_game" in parts:
		bad.append((path, "component crew_voices_game"))
	for i, c in enumerate(parts[:-1]):
		if c in local_ids:
			bad.append((path, "component %s is a local-only bank id" % c))
		if c == "voice" and i > 0 and parts[i - 1] == "audio" and i + 1 < len(parts) and parts[i + 1].startswith("ref_"):
			bad.append((path, "ref_* bank under audio/voice"))
	if re.search(r"(^|/)audio/voice/ref_", path):
		if (path, "ref_* bank under audio/voice") not in bad:
			bad.append((path, "ref_* bank under audio/voice"))

local_dir = os.environ.get("PL_LOCAL_AUDIO_DIR") or cfg.get("local_dir_default", "")
compared = 0
if local_dir and os.path.isdir(local_dir):
	MIN_BYTES = 512   # smaller files (empty markers, tiny json) collide by accident and are not worth hiding
	hashes = {}
	sizes = set()
	for root, _dirs, files in os.walk(local_dir):
		for name in files:
			full = os.path.join(root, name)
			try:
				size = os.path.getsize(full)
			except OSError:
				continue
			if size >= MIN_BYTES:
				sizes.add(size)
	if sizes:
		for root, _dirs, files in os.walk(local_dir):
			for name in files:
				full = os.path.join(root, name)
				try:
					if os.path.getsize(full) >= MIN_BYTES:
						with open(full, "rb") as f:
							hashes[hashlib.sha256(f.read()).hexdigest()] = full
				except OSError:
					pass
		for path in tracked:
			try:
				if not os.path.isfile(path) or os.path.getsize(path) not in sizes:
					continue
				with open(path, "rb") as f:
					digest = hashlib.sha256(f.read()).hexdigest()
			except OSError:
				continue
			compared += 1
			if digest in hashes:
				bad.append((path, "same content as local-only file %s" % hashes[digest]))

if bad:
	for path, why in bad:
		print("check_local_only: TRACKED local-only reference audio: %s (%s)" % (path, why), file=sys.stderr)
	print("check_local_only: FAILED: %d problem(s). Remove them from git (git rm --cached) and see design/process/ASSETS.md" % len(bad), file=sys.stderr)
	sys.exit(1)
print("check_local_only: OK (%d tracked paths, local dir %s%s)" % (len(tracked), local_dir or "-", "" if os.path.isdir(local_dir or "") else " absent"))
'

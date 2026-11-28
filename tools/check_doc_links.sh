#!/usr/bin/env bash
# Checks that relative links in the repo's Markdown files resolve to existing files (and that #anchors to
# headings in Markdown files exist). Skips external URLs, addons/, .godot/.
# Limits: inline links only (no reference-style links), no -1 suffixes for duplicate headings.
# Usage: tools/check_doc_links.sh [file.md ...]   (default: all tracked *.md). Exit 1 if any link is broken.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ "$#" -gt 0 ]; then
	files=("$@")
else
	mapfile -t files < <(git ls-files '*.md' | grep -v -E '^(design/legacy/|addons/|\.godot/)')
	# also new, not yet tracked files
	mapfile -t -O "${#files[@]}" files < <(git ls-files --others --exclude-standard '*.md' | grep -v -E '^(design/legacy/|addons/|\.godot/)' || true)
fi

python3 - "${files[@]}" <<'PY'
import os, re, sys

link_re = re.compile(r'(?<!!)\[[^\]]*\]\(([^)\s]+)(?:\s+"[^"]*")?\)|!\[[^\]]*\]\(([^)\s]+)\)')

def slug(h):
	h = h.strip().lower()
	h = re.sub(r'[^\w\- ]', '', h)
	return h.replace(' ', '-')

def anchors(path):
	out = set()
	try:
		with open(path, encoding='utf-8') as f:
			in_code = False
			for line in f:
				if line.lstrip().startswith('```'):
					in_code = not in_code
				if not in_code and line.startswith('#'):
					out.add(slug(line.lstrip('#')))
	except OSError:
		pass
	return out

bad = 0
for md in sys.argv[1:]:
	if not os.path.isfile(md):
		continue
	in_code = False
	with open(md, encoding='utf-8') as f:
		for n, line in enumerate(f, 1):
			if line.lstrip().startswith('```'):
				in_code = not in_code
				continue
			if in_code:
				continue
			line = re.sub(r'`[^`]*`', '', line)
			for m in link_re.finditer(line):
				target = m.group(1) or m.group(2)
				if re.match(r'^[a-z][a-z0-9+.-]*:', target, re.I) or target.startswith('<'):
					continue
				path, _, frag = target.partition('#')
				dest = md if path == '' else os.path.normpath(os.path.join(os.path.dirname(md), path))
				if not os.path.exists(dest):
					print(f'{md}:{n}: broken link -> {target}')
					bad += 1
				elif frag and dest.endswith('.md') and frag not in anchors(dest):
					print(f'{md}:{n}: missing anchor -> {target}')
					bad += 1
print(f'{len(sys.argv) - 1} files checked, {bad} broken link(s)')
sys.exit(1 if bad else 0)
PY

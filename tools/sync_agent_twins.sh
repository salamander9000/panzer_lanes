#!/usr/bin/env bash
# Regenerates the twins in .opencode/agents/ from the Claude originals <name>.md.
# Edit the original, then run this. Idempotent.
#
# GPT twins gpt-<name>.md (every original). Differences a twin gets:
#   - model: openai/gpt-6.1-sol#high (artist, modeller, critic: openai/gpt-6.2-astra#high)
#   - description prefixed with "GPT twin of `<name>` (...): use ONLY when ... Same job as `<name>`: "
#     (a leading "Opus " in the original description is dropped)
#   - "the main Opus session" / "The primary agent (Opus)" lose the model name
#   - orchestrator: delegates to the gpt- twins instead of the Claude agents
# Expert twin critic-expert.md (from critic.md): the same prompt on anthropic/claude-fable-5-2, description
#   prefixed with "Expert twin of `critic` (...)"; nothing else changes. It gets no GPT twin of its own.
# Usage: tools/sync_agent_twins.sh [name ...]   (default: every original)
set -euo pipefail
cd "$(dirname "$0")/../.opencode/agents"

GPT_MODEL="openai/gpt-6.1-sol#high"
GPT_ART_MODEL="openai/gpt-6.2-astra#high"
EXPERT_MODEL="anthropic/claude-fable-5-2"

if [ "$#" -gt 0 ]; then
	names=("$@")
else
	names=()
	for f in *.md; do
		case "$f" in gpt-*|critic-expert.md) continue ;; esac
		names+=("${f%.md}")
	done
fi

# twin <kind: gpt|expert> <original name> <destination file> <model>
twin() {
	KIND="$1" NAME="$2" TWIN_MODEL="$4" python3 - "$2.md" "$3" <<'PY'
import os, re, sys
src, dst = sys.argv[1], sys.argv[2]
kind, name, model = os.environ["KIND"], os.environ["NAME"], os.environ["TWIN_MODEL"]
text = open(src, encoding="utf-8").read()
m = re.match(r"^---\n(.*?)\n---\n", text, re.S)
if not m:
	sys.exit(f"{src}: no frontmatter")
front, body = m.group(1), text[m.end():]

def fix_front(line: str) -> str:
	if line.startswith("model:"):
		return f"model: {model}"
	if line.startswith("description:"):
		desc = line[len("description:"):].strip()
		if kind == "expert":
			return ("description: Expert twin of `%s` (%s, EXPENSIVE): only once per model, as the final gate for a tank "
				"or tank variant David will approve, after `%s` says ready; never for intermediate rounds. Same job as `%s`: %s"
				% (name, model, name, name, desc))
		desc = re.sub(r"^Opus ", "", desc)
		return ("description: GPT twin of `%s` (%s, for saving Claude tokens): use ONLY when the brief explicitly "
			"asks for the GPT/cheap variant, otherwise use `%s`. Same job as `%s`: %s" % (name, model, name, name, desc))
	return line

front = "\n".join(fix_front(l) for l in front.split("\n"))
if kind == "gpt":
	body = body.replace("The main Opus session", "The main session")
	body = body.replace("The primary agent (Opus)", "The primary agent")
if kind == "gpt" and name == "orchestrator":
	old = ("- Use the normal agents by default. Only use the `gpt-` twins (`gpt-coder`, `gpt-tester`, ...; same rules, "
		"cheaper) when your brief explicitly asks for them.")
	new = ("- You are the GPT twin: delegate to the `gpt-` twins (`gpt-coder`, `gpt-tester`, `gpt-reviewer`, "
		"`gpt-playtester`, `gpt-historian`, `gpt-balancer`, `gpt-modeller`, `gpt-critic`, `gpt-artist`) unless the brief says "
		"to use the Claude ones; `explore` stays as is and `critic-expert` has no GPT twin. The `gpt-` agents follow the "
		"same rules as their twins.")
	if old not in body:
		sys.exit(f"{src}: delegation line not found; update tools/sync_agent_twins.sh")
	body = body.replace(old, new)
out = f"---\n{front}\n---\n{body}"
old_out = open(dst, encoding="utf-8").read() if os.path.exists(dst) else None
if out != old_out:
	open(dst, "w", encoding="utf-8").write(out)
	print(f"wrote {dst}")
else:
	print(f"unchanged {dst}")
PY
}

for name in "${names[@]}"; do
	[ -f "$name.md" ] || { echo "missing $name.md" >&2; exit 1; }
	case "$name" in
		artist|modeller|critic) model="$GPT_ART_MODEL" ;;
		*) model="$GPT_MODEL" ;;
	esac
	twin gpt "$name" "gpt-$name.md" "$model"
	[ "$name" != "critic" ] || twin expert "$name" "critic-expert.md" "$EXPERT_MODEL"
done

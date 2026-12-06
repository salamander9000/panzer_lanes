# Workflow

How work flows in panzer_lanes and who does what. Checklist before a commit: [DEFINITION_OF_DONE.md](DEFINITION_OF_DONE.md).
Briefs: [BRIEF_TEMPLATE.md](BRIEF_TEMPLATE.md) (models: [MODEL_BRIEF_TEMPLATE.md](MODEL_BRIEF_TEMPLATE.md)). Art and media: [ASSETS.md](ASSETS.md);
models: [MODEL_GUIDE.md](MODEL_GUIDE.md), [TEXTURE_GUIDE.md](TEXTURE_GUIDE.md), [CRITIC_GUIDE.md](CRITIC_GUIDE.md). Why it is this lean:
[ADR 0013](../decisions/0013-lean-process-public-repo.md).

## Lifecycle

```
idea -> IDEAS.md -> shaped by the architect (asks David if it changes play or look) -> spec and/or ADR
     -> ROADMAP item -> orchestrator brief -> task worktree -> build (coder) -> verify at the brief's level
     -> commit on task/<task> -> rebase, shared docs, fast-forward main, push -> David plays / approves
```

Each [ROADMAP](../ROADMAP.md) phase ends with David playing it; the exit criterion is "fun", not "finished".

## Who decides what

- **David** sets direction: features, phases and their order, how it plays, looks and sounds; sign-offs in
  [APPROVALS](../APPROVALS.md); answers in [QUESTIONS](../QUESTIONS.md).
- **Agents** work autonomously within that. They stop and ask (options + a recommendation) only when the brief is
  unclear in a way that matters, or a choice would change how the game plays or looks in a way David didn't ask for.
  Everything else (technical approach, structure, tools, tests, first-guess numbers marked `estimated`) they decide;
  decisions that matter later get a short ADR ("Decided by: architect / orchestrator"). David can overrule any ADR.
- Git is the safety net: small commits, explicit paths, never force-push, `reset --hard`, `git clean` or rewrite history.

## Team

The main session (Opus) is the **architect**: owns GDD, ROADMAP, ADRs, specs; talks to David; briefs orchestrators;
commits small doc changes itself in `/data/panzer_lanes`. Subagents (`.opencode/agents/`):

| Agent | Edits | Use it for |
|-------|-------|-----------|
| `orchestrator` | yes, commits its own files | One self-contained task end to end (a phase item, a bug bundle, research + integration); delegates; updates ROADMAP / STATUS / APPROVALS / BUGS for its task |
| `coder` | `sim/`, `game/`, `tests/`, `tools/`, `data/` | One well-scoped piece + its GUT tests; runs the Smoke checks |
| `tester` | nothing | Independent PASS/FAIL: tests, determinism, edge cases (Full level) |
| `reviewer` | nothing | Diff review: determinism, rules leaking into `game/`, numbers in code, tests, docs, drift from GDD/specs |
| `playtester` | nothing | Plays through the Godot MCP on Xvfb: scenario, screenshots, bugs |
| `historian` | `data/` | Real tank figures with sources (armour, slopes, guns, penetration, speeds) |
| `balancer` | nothing | AI-vs-AI batches (`tools/batch.sh`), stats, proposed data changes |
| `modeller` | `assets/`, `design/models|reviews|concepts/`, `CREDITS.md` | Every 3D model (tanks and variants, wave vehicles, structures): references, blueprint planes, builder specs, overlay checks, renders, glb export ([ADR 0017](../decisions/0017-reference-driven-tank-models.md)) |
| `critic` | scratch only | Fresh-session look review of a model or a look with a fixed rubric; verdict and ranked findings. Every critic round |
| `critic-expert` | scratch only | The same critic on an expensive model: once per tank model, as the final gate before David ([CRITIC_GUIDE](CRITIC_GUIDE.md#4-critic-or-critic-expert)) |
| `artist` | `assets/`, `design/models|reviews|concepts/`, `CREDITS.md` | Concepts, textures, palette, Poly Haven assets, in-game shots; not models |

- **Models**: `modeller` builds, a critic judges, never the same session. The orchestrator runs the rounds: modeller
  round -> fresh critic on the modeller's critic pack -> the fix-now findings back to the modeller; findings marked
  as taste go to David.
- `gpt-*` twins (same prompts on a GPT model) only when David or the brief asks; `critic-expert` is the same kind of
  generated twin of `critic` on another Claude model. Regenerate them all with `tools/sync_agent_twins.sh` after
  editing an original. Which model each agent runs on is the `model:` line of its file in `.opencode/agents/`.
- MCP servers are visible only to the agents that need them (godot: playtester, artist, modeller; blender /
  playwright: artist, modeller; imagegen: artist). The architect, orchestrators and critics never call them: images
  belong in workers. Briefs ask for few, small screenshots and a written report; the modeller and the critics look
  as much as the model needs.
- Only orchestrators commit. Never two editing agents on the same files; split by folder.

## Working rules

- **Brief completely** with [BRIEF_TEMPLATE.md](BRIEF_TEMPLATE.md): children start with empty context.
- **Verify lean** ([levels](DEFINITION_OF_DONE.md#verification-levels)), one fix round, leftovers to [BUGS.md](../BUGS.md).
- **Determinism** is what makes batches and LAN possible: guard it in every `sim/` change.
- **Visual changes**: look at a screenshot or video before reporting to David. Xvfb `:99` renders in software
  (~1-2 s per frame), so it can't judge feel or fps; use the real desktop for that (`PL_DISPLAY=desktop`).
- **Fun checks** are David's: build the smallest playable thing, then ask him to play (`tools/play.sh`).
- **Report to David in plain language**: what changed, what to play or look at, what you need from him. Everything
  to look at is in `/data/panzer_lanes/review/` ([ASSETS](ASSETS.md#where-things-go)).

## Worktree per task

1. **Start**: `tools/worktree.sh new <task>` -> branch `task/<task>` from `origin/main`, worktree
   `/data/worktrees/pl-<task>/` (copies the `.godot` import cache). Never under `/data/art` or OpenCode's data dir.
2. **Work**: brief every child with the worktree as working directory (absolute paths, shell `workdir`,
   `git -C <wt>`, godot MCP `projectPath`). Commit on the task branch with explicit paths, in small steps.
3. **Finish**:
   - `git -C <wt> fetch` and `git -C <wt> rebase origin/main`;
   - `godot --headless --path <wt> --import` after every rebase or pull that brought in code (a new `class_name` is
     unknown to a stale class cache: scripts fail to parse and a test run crawls for hours while flooding the log);
     run the full suite with a time limit and a log file (`timeout 1500 tools/test.sh > out/full.log 2>&1`);
   - update the shared docs (ROADMAP, STATUS, APPROVALS, BUGS, ADR index) and commit;
   - rerun Smoke if the rebase brought in code;
   - `git -C <wt> push origin task/<task>:main` (fast-forward; if refused: fetch, rebase, push again);
   - `git -C /data/panzer_lanes pull --ff-only` (David plays from there; if it refuses because of uncommitted
     changes, leave it and say so); after asset changes also `godot --headless --path /data/panzer_lanes --import`;
   - `tools/worktree.sh done <task>`.

Exceptions: the architect's doc-only commits happen in `/data/panzer_lanes` on `main`. Single-user tools on this
machine (shared with hotf): one Blender, one GPU for imagegen, at most two Godot playtests on Xvfb `:99`.

## Git remote

`origin` = `git@github-panzer-lanes:salamander9000/panzer_lanes.git` (SSH alias in `~/.ssh/config` with this repo's
own deploy key). The repo is **public**: licence rules in [ASSETS.md](ASSETS.md).

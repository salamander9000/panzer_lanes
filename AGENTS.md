# panzer_lanes -- instructions for agents

**Panzer Lanes** is an arcade WW2 **tank MOBA** David is building for fun with AI agents. WASD drives the hull, the
mouse aims the turret, armour has front / side / rear / roof and angling matters. Few clear roles with several tiers;
during a match you tier up your tank, buy modules and fill an inventory with items and call-ins. Lanes with AI vehicle
waves, capturable depots, an HQ to destroy. Allies (US, UK, USSR) vs Germany, late war. First target: **David vs AI
bots**, AI-vs-AI headless batches for balance; LAN later (a LAN party, or David with his son).

Sister project: `/data/hotf` (Heroes of the Front). Separate game, separate repo; we borrow its working method and
some CC0 / CC BY assets, not its code.

## Start here

1. [design/STATUS.md](design/STATUS.md): where things stand, what's in progress, what waits on David.
2. This file: repo map, rules, commands.
3. [design/process/WORKFLOW.md](design/process/WORKFLOW.md): how work flows, team, worktrees, who decides what;
   before committing: [DEFINITION_OF_DONE.md](design/process/DEFINITION_OF_DONE.md).
4. Only what your task needs: [GDD](design/GDD.md), [ADRs](design/decisions/README.md),
   [specs](design/specs/README.md), [data/README.md](data/README.md), art and media: [ASSETS.md](design/process/ASSETS.md);
   models: [MODEL_GUIDE](design/process/MODEL_GUIDE.md), [TEXTURE_GUIDE](design/process/TEXTURE_GUIDE.md),
   [CRITIC_GUIDE](design/process/CRITIC_GUIDE.md).

## Where things are

| Path | What |
|------|------|
| `sim/` | Game rules. **Pure, deterministic GDScript**: `RefCounted` classes only, no nodes, no rendering, no `randf()` (seeded `RandomNumberGenerator` passed in), no clock reads, fixed 30 Hz tick. Runs headless. Driven only by commands ([architecture](design/specs/architecture.md)). |
| `sim/ai/` | Bots. They see what a player would see and send the same commands. |
| `game/` | Godot scenes, camera, input -> commands, rendering, HUD, effects, audio. A thin layer over `sim/`; never rules. |
| `data/` | All numbers as JSON (tanks, guns, modules, items, call-ins, rosters, waves, rules). Conventions: [data/README.md](data/README.md). |
| `tests/` | GUT tests (`tests/unit/`, `tests/sim/`). |
| `tools/` | Scripts: validate data, run tests, batches, screenshots, Godot launcher, worktrees, doc link check, agent twin sync. |
| `assets/` | Art and sound (binaries in Git LFS, `.gitattributes`); every build script in `assets/source/<category>/` (the tank builder lives there). |
| `addons/gut/` | GUT test framework (vendored, don't edit). |
| `.opencode/agents/` | Subagent prompts. Edit the Claude original, then `tools/sync_agent_twins.sh` regenerates the `gpt-*` twins. |
| `design/GDD.md` | The game as currently decided (decision table linking the ADRs). |
| `design/STATUS.md`, `ROADMAP.md` | Where things stand; phases and backlog. |
| `design/APPROVALS.md`, `QUESTIONS.md`, `IDEAS.md`, `BUGS.md` | David's sign-offs; open questions; idea inbox; known bugs. |
| `design/decisions/` | ADRs: why each decision was taken, by whom. |
| `design/specs/` | Feature designs: rules, contracts, data keys, tests. |
| `design/process/` | Workflow, definition of done, brief template, assets and media. |
| `design/models/`, `reviews/`, `concepts/` | Renders for one model; dated evidence (screens, videos); concept art. |
| `review/` (git-ignored) | **Everything David looks at**, topic-first folders per [ASSETS](design/process/ASSETS.md#where-things-go), index in `review/README.md` |
| `/data/art/work/panzer_lanes/` (outside git) | Scratch for art work (agents only). Raw downloads in `/data/art/cache/`. |

## Rules

- `sim/` deterministic: same data + seed + command stream => identical event log and state hash. Add a test for every rule.
- No tank, gun or rule numbers in code; put them in `data/` with honest `source` / `estimated` fields.
- Run `tools/validate_data.sh`, `tools/test.sh` and `tools/check_doc_links.sh` before every commit; verify at the level the brief names, Smoke by default.
- Every task in its own worktree (`tools/worktree.sh new <task>` -> `/data/worktrees/pl-<task>/`); only the
  architect's small doc-only commits happen in `/data/panzer_lanes`. `/tmp` is RAM: small short-lived files only.
- **Docs change in the same commit as the code** (spec, GDD, ROADMAP, STATUS, APPROVALS). Decisions -> ADR.
  Each fact lives in one place; elsewhere, link to it.
- Commit small with clear messages, explicit paths (`git -C <worktree> add <paths>`), never `git add -A` / `.`;
  never force-push, `reset --hard` or rewrite history.
- GDScript: static typing, tabs, `snake_case`, `class_name` for sim classes, `##` doc comments on public API.
- **The GitHub repo is public.** Only CC0 / CC BY assets and our own work go in, with a line in `CREDITS.md`.
  Never commit hotf's WW2 audio archive (`/data/art/archive/ww2-audio`, unlicensed) or anything from
  `/data/art/archive/`.
- **Local-only reference audio** (crew voice banks `ref_*` from games David owns, in `/data/art/cache/reference/crew_voices_game/`,
  override `PL_LOCAL_AUDIO_DIR`) is copyrighted: it is loaded at runtime from absolute paths, never put under the repo, `res://`,
  LFS, CREDITS or a commit, and the game and every check must pass without it. `tools/check_local_only.sh` (run by
  `tools/validate_data.sh`) fails when it is tracked ([ASSETS](design/process/ASSETS.md#local-only-reference-audio)).
- **GPU lock (all art work):** every GPU Blender run (Cycles CUDA / OPTIX and **EEVEE**; tanks, units, structures and bunkers, props, world) goes
  through the shared GPU lock. Light preview: `tools/gpu_preview.sh -- nice -n 10 blender ...`. Heavy, high-VRAM or **unknown
  size**: exclusive `flock /tmp/opencode/pl-bake.lock nice -n 10 blender ...`. Tank bake: `texture_bake.py ... --gpu-lock`. Use
  exactly one of the three, never one inside another. A task's own `heavy.lock` doesn't replace it. Exit 75 = nothing ran, 86 =
  discard the output
  ([TEXTURE_GUIDE "GPU lock"](design/process/TEXTURE_GUIDE.md#gpu-lock-bakes-and-previews)).
- Fun first: each phase ends with David playing it ([ROADMAP](design/ROADMAP.md)). Greybox before art.
- David sets direction (features, phases, feel and look); agents work autonomously within it and ask only when the
  brief is unclear in a way that matters or a choice would change how the game plays or looks
  ([WORKFLOW](design/process/WORKFLOW.md#who-decides-what)).
- New models: David approves renders of the first "finished" tanks before the style is rolled out ([ADR 0010](design/decisions/0010-stylised-low-poly-own-builder.md)).
  Real vehicles follow their drawings; fits and conversions the game invents are designed small and plausible
  ([ADR 0017](design/decisions/0017-reference-driven-tank-models.md)).

## Team (short)

The main session (Opus) is the **architect**: owns GDD / ROADMAP / ADRs / specs, talks to David, briefs
`orchestrator` subagents ([BRIEF_TEMPLATE](design/process/BRIEF_TEMPLATE.md)). Orchestrators delegate to `coder`,
`tester`, `reviewer`, `playtester`, `historian`, `balancer`, `modeller` (every 3D model), `critic`
(fresh look review of a model) and `artist` (other art), and commit their own work; no other subagent commits. `gpt-*` twins only when explicitly asked. The architect never calls the godot / blender / imagegen /
playwright MCPs itself (their images belong in subagents). Details: [WORKFLOW](design/process/WORKFLOW.md#team).

## Commands

```bash
tools/validate_data.sh          # after every data change; exit 1 on problems
tools/test.sh                   # all GUT tests, headless
tools/test.sh -gselect=test_armour
tools/check_doc_links.sh        # relative Markdown links resolve
tools/worktree.sh new|done|list <task>   # git worktree per task in /data/worktrees/pl-<task>/
tools/validate_data.sh tests/fixtures/data_valid   # validate another data dir
tools/worktree.sh done <task> --discard  # abandon a task (removes worktree + branch even if unmerged)
tools/batch.sh duel|match [options]      # headless AI-vs-AI batches, e.g. duel --a pz4h --b m4_75 --runs 200 --seed 1 --start headon --level normal
tools/shot.sh [res://scene.tscn] [frames] [out.png]   # render on Xvfb :99 (default main scene, 30 frames, /tmp/opencode/pl-shot.png), then look at the PNG
tools/play.sh [--windowed] [godot args]   # David plays: real desktop (X11), fullscreen, sound, log out/play.log; Steam entry "Panzer Lanes (dev)"
tools/gpu_preview.sh -- nice -n 10 blender ...   # LIGHT GPU previews, max two at once; bakes: texture_bake.py --gpu-lock, else flock (design/process/TEXTURE_GUIDE.md "GPU lock")
python3 tools/progression_convert.py   # draft numbers -> out/progression_data/ (progression overhaul; --self-test, --in-place for tu-content)
tools/sync_agent_twins.sh       # regenerate .opencode/agents/gpt-*.md
godot --headless --path . --import    # refresh import cache / class list after adding files
```

`godot` = Godot 4.7.2 at `/data/godot/` (on PATH). `tools/godot.sh` is the agents' launcher (Xvfb `:99`, silent audio;
`PL_DISPLAY=desktop` for the real GPU).

## Tools and MCP servers (`opencode.json`)

Shared with hotf on this machine; each server is visible only to the agents that need it: `godot` for `playtester`
`modeller` and `artist`; `blender` and `playwright` for `modeller` and `artist`; `imagegen` for `artist`. How the art tools work: `/data/hotf/tools/ART_TOOLS.md`. GPU: agents may use the GPU (renders, image generation, real-desktop runs, batches) at any time, even while David plays (David, 2026-11-30); stop tools when done. Xvfb `:99` (user service
`hotf-xvfb`) is shared with hotf: at most two Godot playtests at once across both projects. The godot MCP runs
without launch / run_script confirmation prompts (`GODOT_MCP_DISABLE_ELICITATION`, David 2026-11-29: agents may
run the MCPs without asking).

## CPU offload server

blackbird is overloaded; CPU-heavy jobs run on a second machine through `offload` (rules: `~/.config/opencode/AGENTS.md`, `offload --help`).
Same paths there, so only the prefix is new; only `--out` paths come back:

```bash
offload run --cores 8 --in WORK --out WORK --out TEX -- blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank ID --device CPU --no-export --work WORK --textures TEX
offload run --cores 8 --out OUT -- blender -t 8 -b --factory-startup -P assets/source/world/props/town/render_mt.py -- --device CPU --out OUT ...
offload run --cores 12 --out out/batch -- tools/batch.sh match --runs 12 --jobs 12 ...
offload run --cores 4 -- tools/test.sh
```

- The `--no-export` bake above is for textures only (look tests). For a real bake drop it and add an `--out` for each of the two glbs in
  `assets/models/tanks/`: bake and export must run on the same machine ([TEXTURE_GUIDE](design/process/TEXTURE_GUIDE.md), "Rules").
- Bakes with `--device CUDA` and `PL_DISPLAY=desktop` runs stay here. The `--jobs 2` limit is for batches on blackbird.
- **Batches from both machines can be compared:** seeds 1 and 2 (lanes_03 3v3, 8 min) gave identical result lines on both CPUs (2026-12-22, a
  small sample). If the same seed ever differs, report it as a bug. Pinned hashes are still re-pinned on blackbird.

## This machine (blackbird)

David's gaming PC, streamed to his laptop via Steam; its rules are in `~/blackbird/AGENTS.md`. Real desktop / real
GPU runs (`PL_DISPLAY=desktop tools/godot.sh`, movie writer) are allowed without asking when a check needs real
rendering: keep them short, close the window, use X11. System changes (packages, services, SSH keys) go into
`~/blackbird/CHANGELOG.md`. Big files on `/data`, not the system disk. Git pushes use the deploy key alias
`github-panzer-lanes` (`~/.ssh/config`).

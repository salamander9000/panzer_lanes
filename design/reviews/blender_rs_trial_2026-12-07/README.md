# Rust Blender MCP trial (2026-12-07)

> Trial server removed 2026-12-08 (David: keep the Python server); B326-B328 fixed, see [BUGS](../../BUGS.md).

Does **rust-blender-mcp 0.5.0** ([EL4CTEO/rust-blender-mcp](https://github.com/EL4CTEO/rust-blender-mcp), Apache-2.0)
serve our agents better than **mcp-for-blender 2.3.1** (`blender`, what we use now)? Asked by David on 2026-12-07; run
by an orchestrator with Claude `modeller` subagents only.

**Recommendation: don't adopt (keep the Python server).** Under the decision rule fixed in advance, neither
tokens nor wall time improved by 25 % over T1-T3. Tokens were +2 %, wall time -12 %, every task a tie (< 20 %). Quality
was no worse: T1 identical, T2 equal, and the critic preferred the Rust T3 sheet. Nothing blocked the Rust server:
builder scripts ran, it worked on `:99`, Poly Haven worked without a key, and it ran stably in all 10 runs. It was the
more reliable server (see "Reliability"), but that alone doesn't pass the rule.

## Method

- Same agent (`modeller`, Claude Opus), same brief per task. The briefs differ only in one "Tools" paragraph and the
  shutdown line (briefs: `/data/art/work/panzer_lanes/blender_rs_trial/metrics/briefs/`). Every run was a fresh
  subagent session with a fresh Blender. Runs were strictly one at a time, alternating which server went first, and no
  Blender was left running between runs (`metrics/prep.sh`).
- All Blender work went through the assigned MCP. Shell `blender` was forbidden; Python and PIL in the shell were
  allowed. Both servers drove a **windowed Blender 5.3 on Xvfb `:99`** (full UI), so the comparison is even.
- Tasks:
  - **T1**: run `build_pz4g.py` inside the live Blender, then `render_views.py` (game, front34, rear34, side, wire, poses).
    Compare with a headless `--factory-startup` reference build: sha256, triangles, objects, materials, pixel diff.
  - **T2**: add a fixed jerrycan box to a scratch copy of the spec, rebuild, check placement, run the overlay
    (`render_ortho.py` + `overlay.py`), render game + rear34 and a close-up.
  - **T3**: a six-panel review sheet plus a turret close-up of the committed `pz4g.glb`.
  - **T4**: import a Poly Haven texture at 1k onto a plane.
- Runs: 3 each of T1-T3 and 1 of T4 per server, 20 in total.
- Metrics come from OpenCode's local store, `~/.local/share/opencode/opencode.db` (read-only SQLite). Each assistant
  row of `session_message` carries `tokens` (input, output, reasoning, cache read / write), `cost` and timestamps.
  Tool calls are the `tool` rows of `session_part`. Script: `metrics/session_metrics.py`.
  - Wall time runs from the first message to the last assistant completion.
  - Image tokens can't be separated: OpenCode stores only totals per message.
  - "MCP calls" counts the `tools.<server>.*` names in the Code Mode source, so it is only approximate (helpers and
    loops hide calls).
- Quality: for T2 and T3, a fresh `critic` session per task got the median-token run of each server, labelled A / B at
  random (seed 20261208: A = Rust in both, mapping in `metrics/critic_mapping.json`).

## Results (medians)

| Task | Server | runs | tokens total | output | cost $ | turns | tool calls | wall s |
|---|---|---|---|---|---|---|---|---|
| T1 | blender (Python) | 3 | 334,077 | 4,452 | 0.209 | 12 | 11 | 192 |
| T1 | blender_rs (Rust) | 3 | 279,934 | 4,160 | 0.218 | 9 | 9 | 179 |
| T2 | blender (Python) | 3 | 600,683 | 7,418 | 0.400 | 18 | 17 | 194 |
| T2 | blender_rs (Rust) | 3 | 581,825 | 6,646 | 0.399 | 16 | 16 | 193 |
| T3 | blender (Python) | 3 | 1,459,724 | 11,163 | 0.879 | 27 | 35 | 547 |
| T3 | blender_rs (Rust) | 3 | 1,586,562 | 11,200 | 0.927 | 26 | 31 | 452 |
| T4 | blender (Python) | 1 | 326,007 | 3,539 | 0.203 | 11 | 10 | 48 |
| T4 | blender_rs (Rust) | 1 | 455,027 | 3,327 | 0.240 | 14 | 14 | 51 |

**T1-T3, sum of the medians:**

| | Python | Rust | Change |
|---|---|---|---|
| tokens | 2,394,484 | 2,448,321 | **+2.2 %** |
| wall | 933 s | 824 s | **-11.7 %** |
| cost | $1.49 | $1.54 | +3.8 % |

**Per task, Rust vs Python:**

| Task | tokens | wall | verdict |
|---|---|---|---|
| T1 | -16 % | -7 % | tie |
| T2 | -3 % | -1 % | tie |
| T3 | +9 % | -17 % | tie |

Every run's numbers are in [metrics.csv](metrics.csv). Tokens are almost all cache reads: the context is re-sent every
turn, so turns drive cost. Most of the wall time is Cycles CPU rendering, which is the same on both servers.

**Fixed tool-schema size** (`tools/list` + server instructions, minified JSON):

| Server | tools | tools/list | instructions |
|---|---|---|---|
| Rust | 21 | 71.5 KB (~18k tokens) | 3.8 KB |
| Python | 10 | 19.6 KB (~4.9k tokens) | 1.5 KB |

In our Code Mode setup the schemas are not preloaded: agents pay only for what `search()` returns. So the size didn't
show up as a cost. It would in a client that loads all MCP schemas up front.

## Quality

- **T1, identical output: yes for both** in geometry, materials and pixels. In 6/6 runs: 12786 tris, the same 8
  objects, `tank_palette` + `tank_track`, and a 0.000 pixel diff on every render. Bytes:
  - **Python:** 0/3 byte-identical. The add-on's scene properties (`blendermcp_use_polyhaven`,
    `blendermcp_server_running`) leak into every glb exported through that MCP as `scenes[0].extras` (+68 bytes).
  - **Rust:** 2/3 byte-identical. Run 1 had the same leak because its Blender also loaded the old add-on. After the
    config fix (empty user scripts dir), runs 2 and 3 matched the reference sha256 exactly.
- **T2 (critic, blind): equal.** The edits came out identical: overlay, deviation and game view are byte-identical,
  and rear34 is pixel-identical. Only the agents' own close-up framing differed, and neither framing was better.
  Overlay change in all six runs: side p95 6.7→7.3, front 1.1/6.7→1.7/7.3, rear 1.7/7.8→2.0/8.4, top unchanged.
- **T3 (critic, blind): Rust better.** It used a native-pixel game camera at the fitted 125 m distance (hull ~83 px at
  1440p), with one ground and light across all panels. The Python sheet used the 103 m default of `render_views.py`
  (hull ~100 px, about 20 % too big), showed the game view only at 2x, and mixed grey and green backgrounds. That
  difference comes from the agents' choices, not the tool: all three Rust runs computed the fit distance and all three
  Python runs took the script default. It does show the Rust runs were no worse.
- **T4: both work without an API key.** One import call each (0.33 s Rust, 0.49 s Python) built a full PBR material:
  colour, roughness, normal, displacement.
  - Rust caches the files in `/data/art/tools/rust-blender-mcp/xdg-data/.../assets/polyhaven/` and its reply lists them.
  - Python downloads into a temporary `/tmp` folder and packs the images into the .blend.

## Reliability

| | Python `blender` | Rust `blender_rs` |
|---|---|---|
| Failures caused by the server | **9 of 10 runs**: the first call after the on-demand start returned "Connection closed before receiving any data". Agents retried and lost ~1 turn each. | 0 |
| Timeouts / crashes | 0 / 0 | 0 / 0 |
| Limits met | 180 s per call: every T1 run split the renders into 3-4 calls | `exec` `timeout_s` up to "no limit": the six views went in 1-2 calls |
| Quirks | `search("blender")` also lists the Rust tools while both are installed | A failed `exec` rolls the whole call back, so Python references kept between calls die ("StructRNA has been removed"; 2 runs). `exec` globals don't persist between calls. Long change diffs after imports. |

Agents barely used the Rust server's typed tools (`look`, `measure`, `stage`, `batch`). For our work, running repo
scripts, `exec` is the whole interface, so the server's speed advantage in typed calls (milliseconds vs tens of ms) is
lost in Cycles render time and in the model's own turns.

## What would change the recommendation

- A workload of many small interactive edits (typed `object` / `mesh_edit` / `look` loops, not script runs), measured
  the same way, that comes out ≥ 25 % cheaper or faster.
- Or if the Python server's startup drop can't be fixed. The cheap fix to try first: the proxy waits for the socket
  plus a ping before forwarding the first call (B326). Then 9/10 runs would not lose a turn.
- The Rust server's no-timeout `exec` and clean exports are real advantages. They matter more if more agent work moves
  from headless shell runs (our default today, MODEL_GUIDE) to the live MCP.

## Setup (left installed for the trial; undo below)

- **Binaries:** `/data/art/tools/rust-blender-mcp/0.5.0/`, the release tarball plus `bmcp_bridge-linux-x64.so`, sha256
  checked against the GitHub release API digests. No Rust toolchain was needed.
- **Extension:** `rust-blender-mcp install` put it into the **private** Blender user config,
  `/data/art/tools/blender/user/extensions/user_default/rust_blender_mcp/`, enabled in `.../user/config/userpref.blend`
  (backup: `/data/art/tools/rust-blender-mcp/userpref.blend.bak-2026-12-07`).
  - Only Blenders started with `BLENDER_USER_EXTENSIONS=/data/art/tools/blender/user/extensions` load it, so
    `tools/blender.sh` and hotf are unaffected.
  - The installer's copy in `~/.local/share/rust-blender-mcp` was deleted. Runtime data (bridge copy, instance files,
    Poly Haven cache) goes to `XDG_DATA_HOME=/data/art/tools/rust-blender-mcp/xdg-data`.
  - Strictly, the extension isn't needed: the server injects its bridge into the Blender it launches itself.
- **MCP entry:** `blender_rs` in `/data/panzer_lanes/opencode.json` (commits 0fe8746, 109c1e1).
  - `--exec full`, because the builder and render scripts import modules and write files, which `guarded` refuses.
  - Blender 5.3 `/usr/local/bin/blender`, windowed on `DISPLAY=:99`, X11 forced (`WAYLAND_DISPLAY=hotf-no-wayland`).
  - `BLENDER_USER_SCRIPTS=/data/art/tools/rust-blender-mcp/user-scripts`, which is empty. Without that, its Blender
    also loaded the old `blender_mcp` add-on, which auto-starts a socket on port 9876. That would fight with
    `tools/blender.sh` and leaked scene properties into T1 run 1.
- **Permissions:** the existing `blender_*` deny rules (explore, general and every non-art agent's frontmatter) also
  match `blender_rs_*`, so only `modeller` and `artist` (and their twins) can use it. A modeller saw and called the
  tools without an OpenCode restart.
- **Launch:** windowed launch takes ~1 s. The windowed Blender outlives the MCP server, and `session close` only stops
  headless ones, so agents had to `kill` its pid.
- Recorded in `~/blackbird/CHANGELOG.md` (2026-12-07).

**Undo:**
1. Delete the `blender_rs` entry from `/data/panzer_lanes/opencode.json`.
2. Kill any `blender --python-expr ...bmcp_bridge...` process.
3. `rm -rf /data/art/tools/rust-blender-mcp /data/art/tools/blender/user/extensions`.
4. Optionally restore the prefs backup over `/data/art/tools/blender/user/config/userpref.blend`. If you skip it, the
   missing extension only gives a warning.

## Files

- [metrics.csv](metrics.csv): every run. [t3_sheets_python_vs_rust.jpg](t3_sheets_python_vs_rust.jpg): small evidence.
- Scratch (outside git): `/data/art/work/panzer_lanes/blender_rs_trial/`.
  - `blender/<task>/run<N>/` and `blender_rs/<task>/run<N>/`: run outputs.
  - `reference/`: headless reference build, renders and overlay.
  - `metrics/`: briefs, scripts, `runs.csv`, `metrics.csv`, `medians.md`, critic mapping.
  - `critic/`: the blind A/B packs.
  - `schema/`: `tools/list` dumps of both servers.
- For David: `/data/panzer_lanes/review/blender_rs_trial_2026-12-07/` (README copy, 01-04 side-by-side images).

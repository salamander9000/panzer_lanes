# Assets and media

Where art, sound, renders, screenshots and scratch go, and the licence rules. Style: [art_style](../specs/art_style.md).
How to build, texture and judge a model: [MODEL_GUIDE](MODEL_GUIDE.md), [TEXTURE_GUIDE](TEXTURE_GUIDE.md),
[CRITIC_GUIDE](CRITIC_GUIDE.md).

## Licence rules (the repo is public)

- Only **our own work**, **CC0** or **CC BY** (with attribution) goes into git. Every third-party file gets a row in
  [CREDITS.md](../../CREDITS.md) in the same commit (original link, author, licence, what we changed).
- Never commit anything from `/data/art/archive/` (e.g. hotf's WW2 audio archive: unlicensed, local listening only),
  Mixamo raw files, ripped game assets, or anything without a clear licence.
- From hotf we may copy its CC0 / CC BY files (Poly Haven textures, freesound CC0 / CC BY sounds) with their credit
  lines from `/data/hotf/CREDITS.md`. Not its Sketchfab tank models (different style).

## Local-only reference audio

Sounds of games David owns (crew voice banks `ref_ro2`, `ref_ro2_ru`, `ref_wt_de`, `ref_wt_en`, for comparing feel in play) are
**copyrighted and never enter the repo**: not git, not LFS, not `res://` (so no import), not `CREDITS.md`, not review
folders that are committed. They live only on the machine, in `/data/art/cache/reference/crew_voices_game/<bank_id>/`
(override the dir with the environment variable `PL_LOCAL_AUDIO_DIR`), and the game reads them at runtime from absolute
paths ([crew voice spec](../specs/crew_voice.md#local-only-rule)). A machine without them just does not list those sets;
the game, `tools/test.sh` and `tools/validate_data.sh` pass without them. Tests use fixtures made of our own tone, never
real reference files. `tools/check_local_only.sh` (called by `tools/validate_data.sh`, so before every commit) fails when
git tracks a `ref_*` folder under `assets/audio/voice/`, a path component equal to a local-only bank id or
`crew_voices_game`, or any file whose content equals a file of the local dir. Our own banks (`ours_*`) are normal assets.

## Where things go

**Rule (David, 2026-11-30): everything David looks at is in ONE folder, `/data/panzer_lanes/review/`**
(git-ignored, so it may hold third-party references and comparison sheets). One subfolder per topic
`<topic>_<YYYY-MM-DD>/`, numbered files (`01_*` first), and a row in [review/README.md](../../review/README.md), newest
first. Agents in worktrees write there by absolute path. The folders below are for history and the build, not for
David to browse.

**Folder naming (David, 2026-11-30): topic/name first, timestamp last.** For example,
`audio_research_2026-11-30/`, not `2026-11-30_audio_research/`. If multiple runs of the same topic need separate
folders on one day, append the time: `audio_research_2026-11-30_143000/` (24-hour `HHMMSS`, machine local time).
This applies to new folders in both `review/` and `design/reviews/`. Existing date-first folders and their links
stay unchanged unless a migration is explicitly requested.

| What | Where | In git |
|------|-------|--------|
| Build scripts (tank builder, prop builders, texture bakers) | `assets/source/<category>/` | yes |
| Tank specs for the builder | `assets/source/tanks/specs/` (or `data/tanks/` `model` block) | yes |
| Final models | `assets/models/<category>/<id>.glb` | yes (LFS) |
| Textures, palette | `assets/textures/` | yes (LFS) |
| Sounds | `assets/audio/<category>/` | yes (LFS) |
| Renders for one model's approval | `design/models/<id>/` + `README.md` | yes (LFS) |
| Dated evidence for a feature or look (screens, short videos) | `design/reviews/<topic>_<YYYY-MM-DD>/` + `README.md` | yes (LFS), keep small |
| Concepts, mockups | `design/concepts/<topic>/` | yes (LFS) |
| Raw downloads | `/data/art/cache/<source>/<id>/` | no |
| **For David to look at** (final renders, comparison sheets, screenshots, videos) | `/data/panzer_lanes/review/<topic>_<YYYY-MM-DD>/` | no (ignored) |
| Scratch, big intermediate files, .blend work files, earlier rounds | `/data/art/work/panzer_lanes/<topic>/` | no |
| Batch output | `out/` (git-ignored) | no |
| Temporary screenshots | `/tmp/opencode/<topic>/` (RAM; few small files, delete after) | no |

## Review folder README header

```
# <id or topic>
- Date: YYYY-MM-DD
- Made by: <agent> for <task>
- What: <one line>
- Source / licence: <own work | link + licence>
- Status: pending David | approved (APPROVALS row) | rejected
```

## Tools

Blender, imagegen (local SDXL on the 1080 Ti), Playwright and the Godot MCP are shared with hotf; how they start and
`/data/hotf/tools/ART_TOOLS.md`. GPU: agents may use the GPU (renders, image generation, real-desktop runs, batches) at any time, even while David plays (David, 2026-11-30); stop tools when done; this overrides the "don't while David plays" rule in hotf's notes for this project.

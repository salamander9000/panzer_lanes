# 0017: Reference-driven tank models (blueprint-plane method)

- Date: 2026-11-29
- Status: Accepted (David 2026-11-30 approved the Pz IV G look with changes, [APPROVALS](../APPROVALS.md) A4)
- Decided by: David (modelling method), orchestrator (per-tank builder module, critic rounds)

## Context

The first model (Pz IV H, parametric `build_tank.py`, no references) was rejected by David: "this is not resembling
pz4". Proportions were invented, every part was a generic parameter, and the skirts hid the running gear.

## Decision

- Every tank model starts from a real scale drawing (side / top / front / rear) and museum photos, cached outside git
  (`/data/art/cache/`), linked in the model README, never committed.
- David's blueprint-plane method: the cut views sit as scaled planes around the model origin (top on the ground, side
  and front upright); each part's vertices are placed on the drawn lines, top view first, then side, then front.
  The coordinates go into `assets/source/tanks/specs/<id>.json`; the builder rebuilds deterministically from them.
  Each round checks an orthographic overlay against the drawing.
- Proportions from the drawing win; the data file (`data/tanks/`) is aligned to the measured ring position, heights
  and gun length, and the builder checks model against data (2 cm).
- Look review by a fresh-session critic every round (model vs David's style reference vs museum photos, plus the game
  camera views), until it "clearly reads as" the tank; at most a few rounds.
- Per-tank builder module (`build_pz4g.py`) for now, reusing `build_tank.py` for palette, camo, export and node
  contract; generalising it for M4 / Tiger is decided after David approves the look.

## Consequences

More work per tank (references + 3-4 rounds) but no invented shapes; budget ~12k triangles where the running gear
needs it. Details: [art_style as built](../specs/art_style.md#as-built), [pz4g](../models/pz4g/README.md).

## Amendment (2026-11-30, David)
Edge highlights are part of the look: bevelled edges get a lighter worn-paint tone, and the render and game lighting
separate flat, sloped and side plates, so the plate structure reads from the game camera.

## Amendment (2026-11-30, David): modeller and critic agents
The method gets its own agents ([WORKFLOW, Team](../process/WORKFLOW.md#team)):
- `modeller` builds every 3D model. It carries the method in its prompt (before, each brief had to explain it to the
  general `artist`), runs at high effort and may look at its renders as often as the model needs.
- The fresh-session critic is now the `critic` agent with a fixed rubric: identity, proportions, style, game-camera
  read, variants, build faults. It separates faults from taste, and a finding that reverses an earlier critic goes to
  David instead of into another fix round (the Pz IV turret tone and the M4 edge wear went back and forth).
- The Claude critics run on a different model than the Claude modeller, so the two don't share blind spots: `critic`
  for routine checks, `critic-expert` for tanks before David's approval. David picked the models; they are the
  `model:` lines in `.opencode/agents/`. `gpt-modeller` and `gpt-critic` share one model, so a model built by the
  GPT twin is better judged by a Claude critic.
- **Designed parts** (David: "we will definitely need to invent some stuff sometimes; small, like howitzers on
  some tanks that did not have it, or maybe a little different turret, nothing big"). "No invented shapes" is about
  real vehicles: their proportions come from the drawing. Where the roster has a fit or conversion that never existed
  ([ROSTER_PROPOSAL](../ROSTER_PROPOSAL.md) "fictional fit" / "fictional conversion") or a paper project, the modeller
  designs that part: small, built from real pieces where they exist (the real gun on the real host), plausible for
  the nation and year, readable against its base at the game camera, and listed as designed in the spec and the
  model README. The critic judges such a part on plausibility and fit, not on a missing drawing.
- Not tested yet: whether a newer model builds better tanks than the current one. Before changing the modeller's
  model, give both the same brief and tank and let a critic judge blind.

## Amendment (2026-12-06, David): critic models and cost
- `critic` moves from Sonnet to Opus: judging images against drawings is where the stronger model pays, and the
  expert kept reversing round 1 (Jagdpanzer IV brake and Saukopf, Matilda flanks). It runs every round.
- `critic-expert` (Fable) is expensive: **once per tank model**, as the final gate after `critic` says ready; its
  fixes are checked by `critic`. It stays on a different model than the Opus modeller and critic, so the final gate
  keeps an independent eye ([CRITIC_GUIDE](../process/CRITIC_GUIDE.md#4-which-critic)).
- `artist` moves from Opus to Sonnet (mostly tool work: imagegen, Poly Haven, renders, sheets); `modeller` stays Opus.

## Amendment (2026-12-21, David): Opus 5.6, no critic-expert
- `modeller` and `critic` run on Claude Opus 5.6; the coding agents (`coder`, `tester`, `reviewer`, and the built-in
  `general` and `explore`) on Claude Sonnet 5.6.
- Same day: the rest follows. `orchestrator` and the project default model on Opus 5.6; `artist`, `balancer`,
  `historian`, `playtester` and `small_model` on Sonnet 5.6.
- `critic-expert` (Fable) is removed: no need for it any more. `critic` runs every round and its `ready for David` is
  the final gate. This replaces the `critic-expert` rules in the two amendments above.
- Consequence: the Claude modeller and critic share one model, so the independent eye is the fresh session, the
  references and David, not a different model.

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

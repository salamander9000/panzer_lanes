# 0001. Godot 4.7 + GDScript, separate repo from hotf
- Status: Accepted
- Date: 2026-11-28
- Decided by: David + architect
- Area: tech

## Context
David wants a tank MOBA next to hotf (Heroes of the Front, a realistic WW2 platoon game). hotf's repo, tools and
agent setup work well on this machine, but its code (infantry, squads, commanders) doesn't fit an action game.

## Decision
- Godot 4.7.2, GDScript with static typing, Forward+ renderer, same as hotf (tools, MCP, Xvfb all work).
- Own repository `salamander9000/panzer_lanes` at `/data/panzer_lanes`; no shared code with hotf.
- We copy hotf's working method (sim/game split, data in JSON, GUT, worktrees, agent team), its shared tools by
  path (Blender / imagegen / Playwright MCP) and selected CC0 / CC BY assets with their credits.

## Alternatives
- Unity / Unreal: more tank-game examples, but our tooling and agents are built around Godot.
- A folder inside hotf: mixes two games' docs, tests and process.

## Consequences
- New repo starts clean; anything taken from hotf is copied, with provenance.

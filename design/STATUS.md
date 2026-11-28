# Status

Where the project stands (updated 2026-11-28). Orchestrators update the area table and "In progress" at the end of
each task. New architect session: read this, then [ROADMAP.md](ROADMAP.md) and [AGENTS.md](../AGENTS.md).

**Direction (David, 2026-11-28):** arcade WW2 tank MOBA, WASD + mouse turret, armour angling, roles with tiers,
tier up + modules + inventory + call-ins, Allies (US, UK, USSR) vs Germany. David vs AI first, AI-vs-AI for balance,
LAN later. Greybox first; stylised low-poly ("not too low") art later. [GDD](GDD.md).

**Current phase: Phase 0, setup** ([ROADMAP](ROADMAP.md)).

## Areas

| Area | State | Where |
|------|-------|-------|
| Design | GDD, 13 ADRs, 7 specs written (Phase 1 specs ready to build) | `design/` |
| Agent setup | 8 agents + gpt twins adapted from hotf, `opencode.json` (MCP servers shared with hotf) | `.opencode/agents/`, `opencode.json` |
| Godot project | not created yet | - |
| Tools | `tools/godot.sh`, `tools/sync_agent_twins.sh`, `tools/check_doc_links.sh`; the rest is Phase 0 | `tools/` |
| Sim, game, data | nothing yet | - |

## In progress

Nothing. Next: Phase 0 items 0.2-0.5, then Phase 1.

## Waiting on David

- Asymmetry model (decide after Phase 2): [QUESTIONS](QUESTIONS.md).

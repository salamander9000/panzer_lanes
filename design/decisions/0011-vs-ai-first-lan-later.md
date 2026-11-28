# 0011. Player vs AI first, AI-vs-AI batches for balance, LAN later
- Status: Accepted
- Date: 2026-11-28
- Decided by: David
- Area: game

## Context
David wants to play with friends at a LAN party or with his son in a few months, but first to test the game
against AI and to balance it with tests.

## Decision
- Phases 1-4 are David vs bots; bots fill teammate and enemy seats.
- Bots use the same commands and see what a player sees; difficulty levels.
- Headless AI-vs-AI batches (`tools/batch.sh`) for duels and full matches are the balance tool.
- LAN in Phase 5: host-authoritative (the host runs the sim), clients send commands, get snapshots, predict their
  own driving/turret locally. 2-4 players per side, bots fill seats. No servers, matchmaking or anti-cheat.

## Alternatives
- 5v5 online first: too big; needs players, servers, netcode before we know it is fun.

## Consequences
- The sim is command-driven from day one (ADR 0002), so LAN needs no rewrite.

# 0005. Tank controls: W/S throttle, A/D turn the hull, mouse turret
- Status: Accepted
- Date: 2026-11-28
- Decided by: David + architect
- Area: game

## Context
David wants WASD + mouse turret. "WASD" can mean tank controls or screen-relative direction. Angling needs fine
hull control and reversing while facing the enemy.

## Decision
- W/S forward/reverse, A/D rotate the hull (pivot on the spot when standing), mouse aims the turret, LMB fires,
  1-4 items, B shop at the HQ.
- No strafing, no instant hull snap.
- Known risk: driving "down the screen" feels inverted with a north-up camera. Phase 1 tests a screen-relative
  scheme as an option and keeps whichever David prefers.

## Alternatives
- Screen-relative WASD (hull turns toward the key direction): easier at first, angling and reversing awkward.

## Consequences
- The armour outline (ADR 0006) teaches angling visually.
